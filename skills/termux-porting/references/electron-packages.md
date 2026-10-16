# Porting Electron Applications to Termux

Termux packages Electron applications using a **shared Electron runtime** (`electron<N>`, such as `electron42` or whatever latest version is available in Termux/TUR).

Rather than building a 6+ hour custom Chromium/Electron engine for every individual app, the application's JavaScript/TypeScript bundles and native Node addons are packaged and executed using the shared `electron<N>` binary.

---

## Core Principles & Architecture

### 1. Shared Runtime Ecosystem

Termux provides the following packages for each supported Electron major version (e.g. `42`):

- **`electron<N>`** (e.g., `electron42`): The precompiled Electron executable (`$TERMUX_PREFIX/bin/electron<N>`).
- **`electron<N>-headers`**: Node and V8 C/C++ header files used at build time to compile native addons against Electron's internal Node ABI.
- **`electron<N>-host-tools`**: Host tools and Node headers located at `$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`.
- **`termux_setup_electron`**: Built-in Termux build helper function that configures the build environment for cross-compiling Electron apps and native addons.

### 2. Architecture Constraints

- **Exclude `i686`**: Chromium and Electron dropped 32-bit x86 on Linux. Always set:
  ```bash
  TERMUX_PKG_EXCLUDED_ARCHES="i686"
  ```
- **No On-Device Builds**: Electron and native Node builds must run in the Docker cross-compilation environment:
  ```bash
  TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
  ```

---

## Anatomy of an Electron `build.sh`

### Header & Metadata

```bash
TERMUX_PKG_HOMEPAGE="https://example.com"
TERMUX_PKG_DESCRIPTION="My Electron App"
TERMUX_PKG_LICENSE="MIT"
TERMUX_PKG_LICENSE_FILE="LICENSE"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="1.0.0"
TERMUX_PKG_SRCURL="https://github.com/owner/repo/archive/refs/tags/v${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="<sha256-hash>"

# Set the Electron major version if overriding the default (defaults to 42)
# TERMUX_ELECTRON_MAJOR=42

# Runtime dependencies:
# Always depend on the matching electron<N> package and xdg-utils
# Include native libraries required by the app or its native addons (glib, libx11, etc.)
TERMUX_PKG_DEPENDS="electron42, libx11, xdg-utils"

# Build dependencies:
# Must include electron<N>-headers and pkg-config
TERMUX_PKG_BUILD_DEPENDS="electron42-headers, pkg-config"

TERMUX_PKG_BUILD_IN_SRC=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_AUTO_UPDATE=true
```

---

## The `termux_setup_electron` Helper

Call `termux_setup_electron` at the beginning of `termux_step_make()` (or `termux_step_pre_configure()`):

```bash
termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"
```

### What `termux_setup_electron` Does Automatically:

1. Calls `termux_setup_nodejs` to ensure host Node.js and npm are available.
2. Unsets `PREFIX` and `prefix` environment variables which conflict with npm/pnpm.
3. Maps `TERMUX_ARCH` to the corresponding Node and Electron architectures:
   - `aarch64` → `NPM_CONFIG_ARCH=arm64`, `TERMUX_ELECTRON_ARCH=arm64`
   - `arm` → `NPM_CONFIG_ARCH=arm`, `TERMUX_ELECTRON_ARCH=armv7l`
   - `x86_64` → `NPM_CONFIG_ARCH=x64`, `TERMUX_ELECTRON_ARCH=x64`
4. Exports `npm_config_nodedir`:
   ```bash
   export npm_config_nodedir="${TERMUX_PREFIX}/opt/electron${major}-host-tools/node_headers"
   ```
   This ensures native addons compile against Electron's Node.js headers rather than the host system's Node headers.
5. Injects `-L${TERMUX_PREFIX}/lib` into `CXX` so cross-compilers find Termux shared libraries.
6. Blocks accidental upstream Electron binary downloads:
   - Sets `ELECTRON_SKIP_BINARY_DOWNLOAD=1`.
   - Configures `ELECTRON_OVERRIDE_DIST_PATH` pointing to an empty dummy executable so upstream scripts (e.g. `electron-builder` or postinstall hooks) do not attempt to download glibc x86_64 prebuilt Electron binaries.
7. Logs the pinned version from `package.json` against the active Termux Electron version.

---

## Common Porting Scenarios & Patterns

### Scenario 1: Pure JavaScript / TypeScript Electron Apps

Many Electron apps contain no compiled C/C++ native addons; they consist entirely of web code (React, Vue, Vite, Webpack, etc.) running inside the Electron renderer/main process.

**Key workflow**:

1. Install dependencies with `--ignore-scripts` so glibc-only prebuilt downloaders do not run.
2. Run the upstream build script (`pnpm build`, `npm run build`, `vite build`).
3. Prune `package.json` to retain only necessary metadata (`name`, `version`, `main`, `description`, `license`).
4. Pack `dist/` and assets into `app.asar`.

```bash
termux_step_make() {
	termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"

	local _tool_dir="$TERMUX_PKG_TMPDIR/tools"
	mkdir -p "$_tool_dir"
	npm install --prefix "$_tool_dir" pnpm@11.9.0 @electron/asar
	export PATH="$_tool_dir/node_modules/.bin:$PATH"

	pnpm install --frozen-lockfile --ignore-scripts
	pnpm build

	local _app_dir="$TERMUX_PKG_TMPDIR/app"
	rm -rf "$_app_dir"
	mkdir -p "$_app_dir"

	cp -r dist "$_app_dir/dist"
	cp LICENSE "$_app_dir/LICENSE"
	jq '{name, version, main, description, license}' package.json > "$_app_dir/package.json"

	local _pack_dir="$(mktemp -d /tmp/app.XXXXXX)"
	mv "$_app_dir" "$_pack_dir/app"
	asar pack "$_pack_dir/app" "$_pack_dir/app.asar"
	mv "$_pack_dir"/app.asar* "$TERMUX_PKG_TMPDIR/"
	rm -rf "$_pack_dir"
}
```

---

### Scenario 2: Electron Apps with `node-gyp` Native Addons

When the app depends on native Node C/C++ modules (e.g. `node-keytar`, `sqlite3`, `better-sqlite3`, desktop integration libraries):

**Key workflow**:

1. Cross-compile the addon with `node-gyp rebuild`.
2. Specify `--arch="${NPM_CONFIG_ARCH}"` and `--nodedir="${npm_config_nodedir}"`.
3. Provide `PKG_CONFIG_LIBDIR` and `-L${TERMUX_PREFIX}/lib` so the cross-linker finds Termux libraries.
4. Always unpack `.node` files when packing ASAR.

```bash
# Compile native addon
(
	cd node_modules/some-native-addon
	export NODE_PATH="$TERMUX_PKG_SRCDIR/node_modules"
	export PKG_CONFIG_LIBDIR="${TERMUX_PREFIX}/lib/pkgconfig:${TERMUX_PREFIX}/share/pkgconfig"
	export LDFLAGS="${LDFLAGS} -L${TERMUX_PREFIX}/lib"

	node-gyp rebuild \
		--arch="${NPM_CONFIG_ARCH}" \
		--nodedir="${npm_config_nodedir}"
)
```

**Common `node-gyp` Fixes on Android Bionic**:

- **Missing GLib library directory**: In `binding.gyp`, add `-L<!(pkg-config --variable=libdir glib-2.0)` if linking against GLib/GIO.
- **Dropping glibc prebuilts**: If the upstream app bundles prebuilt `.node` binaries under `static/dist/` or `prebuilds/`, purge them before packaging so only the cross-compiled Bionic `.node` binaries are included:
  ```bash
  rm -rf "$_app_dir/static/dist"
  mkdir -p "$_app_dir/static/dist"
  cp path/to/built.node "$_app_dir/static/dist/addon-${NPM_CONFIG_ARCH}.node"
  ```

---

### Scenario 3: Electron Apps with CMake / `cmake-js` Native Addons

Some native modules use CMake or `cmake-js` instead of `node-gyp`.

**Key workflow**:
Use Termux's built-in **`termux_step_configure_cmake`** helper inside a scoped subshell. This guarantees that Android NDK cross-compilation flags (`--target=$CCTERMUX_HOST_PLATFORM`, NDK sysroot, `CMAKE_SYSTEM_NAME=Android`) are properly configured:

```bash
(
	TERMUX_PKG_SRCDIR="$TERMUX_PKG_SRCDIR/path/to/addon"
	local _build_dir="$TERMUX_PKG_TMPDIR/addon-build"
	rm -rf "$_build_dir"
	mkdir -p "$_build_dir"
	cd "$_build_dir"

	local _node_addon_api_dir="$(find "$TERMUX_PKG_SRCDIR/node_modules" -type d -name "node-addon-api" | head -n 1)"

	TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
		-Daddon_only=ON
		-DCMAKE_JS_VERSION=7.3.0
		-DCMAKE_JS_INC=${npm_config_nodedir}/include/node;${_node_addon_api_dir}
		-DCMAKE_JS_LIB=
	"

	termux_step_configure_cmake
	ninja -j "${TERMUX_PKG_MAKE_PROCESSES}"
)
```

**Common CMake Addon Fixes**:

- **POSIX Threads (`-lpthread`)**: Android Bionic does not have `libpthread.so` (pthread is integrated directly into `libc.so`). If `FindPipeWire.cmake`, `FindPulseAudio.cmake`, or `CMakeLists.txt` links `pthread`, patch it out or guard with `if(NOT ANDROID)`.

---

### Scenario 4: Electron Apps with Standalone Helper Binaries

Some applications spawn external standalone native binaries via `child_process.spawn()` (e.g., git credential trampolines, helper daemons):

**Key workflow**:

1. Cross-compile the helper binary using standard `$CC` / `$CXX` with `$CFLAGS` / `$LDFLAGS`.
2. Install the compiled helper binary into `$_app_dir` (e.g. `$_app_dir/build/` or `$_app_dir/bin/`).
3. Unpack the binary when running `asar pack`:
   ```bash
   asar pack "$_pack_dir/app" "$_pack_dir/app.asar" \
       --unpack "**/*.node" \
       --unpack "**/build/helper-bin"
   ```
4. In `termux_step_make_install()`, ensure the unpacked binary retains executable permissions (`chmod 0755`).

---

### Scenario 5: Multi-Source Electron Applications

When an Electron application requires a companion library or internal module that upstream publishes as a separate git repository or tarball:

**Key workflow**:

1. Define bash arrays for `TERMUX_PKG_VERSION`, `TERMUX_PKG_SRCURL`, and `TERMUX_PKG_SHA256`:
   ```bash
   _COMPANION_VERSION="2.1.0"
   TERMUX_PKG_VERSION=(
       "1.0.0"
       "${_COMPANION_VERSION}"
   )
   TERMUX_PKG_SRCURL=(
       "https://github.com/owner/app/archive/refs/tags/v${TERMUX_PKG_VERSION[0]}.tar.gz"
       "https://github.com/owner/companion/archive/refs/tags/v${TERMUX_PKG_VERSION[1]}.tar.gz"
   )
   TERMUX_PKG_SHA256=(
       "sha256-of-app-tarball"
       "sha256-of-companion-tarball"
   )
   ```
2. Move the secondary source into a predictable subdirectory in `termux_step_post_get_source()`:
   ```bash
   termux_step_post_get_source() {
       if [[ -d "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" ]]; then
           mv "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" "${TERMUX_PKG_SRCDIR}/companion"
       fi
   }
   ```
3. Compile both components during `termux_step_make()`.

---

## Critical Packaging Rules

### 1. Mandatory `--unpack` for Native Files

> [!IMPORTANT]
> **Always unpack `.node` and executable files!**
> Android Bionic's dynamic linker (`dlopen()`) cannot load shared objects directly from inside a virtual ASAR filesystem. They must reside on disk.
> Specifying `--unpack "**/*.node"` instructs `asar` to generate `app.asar.unpacked/`. Electron automatically redirects `require()` calls to this folder.

### 2. Stage ASAR Packing from `/tmp`

> [!TIP]
> The `asar` glob matcher skips directory components starting with a dot (such as Termux's build path `~/.termux-build`). Always move the staging folder to `/tmp` before running `asar pack`:

```bash
local _pack_dir
_pack_dir="$(mktemp -d /tmp/app.XXXXXX)"
mv "$_app_dir" "$_pack_dir/app"
asar pack "$_pack_dir/app" "$_pack_dir/app.asar" --unpack "**/*.node"
mv "$_pack_dir"/app.asar* "$TERMUX_PKG_TMPDIR/"
rm -rf "$_pack_dir"
```

---

## Installation, Launcher Shim, and Debscripts

### 1. File Placement in `termux_step_make_install()`

Install both `app.asar` and `app.asar.unpacked/` into `$TERMUX_PREFIX/opt/<pkg>/resources/`:

```bash
local dest="$TERMUX_PREFIX/opt/<pkg>"
rm -rf "$dest"
mkdir -p "$dest/resources"
cp -r "$TERMUX_PKG_TMPDIR"/app.asar* "$dest/resources/"
```

### 2. The Launcher Shim Script

Create a launcher script placed at `$TERMUX_PREFIX/bin/<pkg>`:

```sh
#!@TERMUX_PREFIX@/bin/sh

CHROME_DESKTOP="${CHROME_DESKTOP:-<pkg>.desktop}" \
GDK_BACKEND="${GDK_BACKEND:-x11}" \
exec "@TERMUX_PREFIX@/bin/electron42" "@TERMUX_PREFIX@/opt/<pkg>/resources/app.asar" "$@"
```

_Key environment variables:_

- **`CHROME_DESKTOP`**: Ensures proper window grouping and desktop icons under Wayland / X11 window managers.
- **`GDK_BACKEND="x11"`**: Forces GTK/Electron to use the X11 backend (compatible with Termux:X11 and Xwayland).
- **`exec "@TERMUX_PREFIX@/bin/electron<N>" ... "$@"`**: Replaces the shell with the Electron process and passes user arguments through.

### 3. Cleanup on Removal (`postrm`)

Implement `termux_step_create_debscripts()` to ensure the `/opt` folder is deleted when the package is uninstalled:

```bash
termux_step_create_debscripts() {
	cat <<- EOF > postrm
	#!$TERMUX_PREFIX/bin/sh
	if [ "\$1" = "remove" ] || [ "\$1" = "purge" ]; then
		rm -rf "$TERMUX_PREFIX/opt/<pkg>"
	fi
	EOF
}
```

---

## Complete Reference `build.sh`

```bash
TERMUX_PKG_HOMEPAGE="https://example.com"
TERMUX_PKG_DESCRIPTION="My Electron Application"
TERMUX_PKG_LICENSE="GPL-3.0-or-later"
TERMUX_PKG_LICENSE_FILE="LICENSE"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="1.0.0"
TERMUX_PKG_SRCURL="https://github.com/example/app/archive/refs/tags/v${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="<sha256-hash>"
TERMUX_PKG_DEPENDS="electron42, glib, libx11, xdg-utils"
TERMUX_PKG_BUILD_DEPENDS="electron42-headers, pkg-config"
TERMUX_PKG_BUILD_IN_SRC=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_AUTO_UPDATE=true

termux_step_make() {
	termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"

	local _tool_dir="$TERMUX_PKG_TMPDIR/tools"
	mkdir -p "$_tool_dir"
	npm install --prefix "$_tool_dir" pnpm@11.9.0 @electron/asar node-gyp
	export PATH="$_tool_dir/node_modules/.bin:$PATH"

	pnpm install --frozen-lockfile --ignore-scripts

	# (Optional) Compile native addons with node-gyp or termux_step_configure_cmake

	pnpm build

	local _app_dir="$TERMUX_PKG_TMPDIR/app"
	rm -rf "$_app_dir"
	mkdir -p "$_app_dir"

	cp -r dist "$_app_dir/dist"
	cp LICENSE "$_app_dir/LICENSE"
	jq '{name, version, main, description, license}' package.json > "$_app_dir/package.json"

	# Clean host or prebuilt glibc binaries and install target .node addons
	rm -rf "$_app_dir/static/dist"
	mkdir -p "$_app_dir/static/dist"
	# cp path/to/addon.node "$_app_dir/static/dist/addon-${NPM_CONFIG_ARCH}.node"

	# Pack asar from /tmp with unpacked native modules
	local _pack_dir
	_pack_dir="$(mktemp -d /tmp/app.XXXXXX)"
	mv "$_app_dir" "$_pack_dir/app"
	asar pack "$_pack_dir/app" "$_pack_dir/app.asar" --unpack "**/*.node"
	mv "$_pack_dir"/app.asar* "$TERMUX_PKG_TMPDIR/"
	rm -rf "$_pack_dir"
}

termux_step_make_install() {
	if [[ ! -e "$TERMUX_PKG_TMPDIR/app.asar" ]]; then
		termux_error_exit "app.asar not found in $TERMUX_PKG_TMPDIR"
	fi

	local dest="$TERMUX_PREFIX/opt/myapp"
	rm -rf "$dest"
	mkdir -p "$dest/resources"
	cp -r "$TERMUX_PKG_TMPDIR"/app.asar* "$dest/resources/"

	sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
		"$TERMUX_PKG_BUILDER_DIR/myapp-shim.sh" \
		> "$TERMUX_PREFIX/bin/myapp"
	chmod 0755 "$TERMUX_PREFIX/bin/myapp"

	install -Dm644 build/icon.svg \
		"$TERMUX_PREFIX/share/icons/hicolor/scalable/apps/myapp.svg"

	cat > "$TERMUX_PREFIX/share/applications/myapp.desktop" <<-DESKTOP
	[Desktop Entry]
	Name=My App
	GenericName=Application
	Comment=$TERMUX_PKG_DESCRIPTION
	Exec=$TERMUX_PREFIX/bin/myapp %U
	Icon=myapp
	Type=Application
	Categories=Utility;
	StartupWMClass=myapp
	DESKTOP
}

termux_step_create_debscripts() {
	cat <<- EOF > postrm
	#!$TERMUX_PREFIX/bin/sh
	if [ "\$1" = "remove" ] || [ "\$1" = "purge" ]; then
		rm -rf "$TERMUX_PREFIX/opt/myapp"
	fi
	EOF
}
```
