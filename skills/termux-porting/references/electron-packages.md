# Electron Package Porting Reference

Termux packages Electron apps on a shared Electron runtime instead of building a
custom Chromium engine per app. The app's JavaScript/TypeScript bundles and
native Node addons are packaged and run with the shared `electron<N>` binary.

## The Electron Version Is Never Hardcoded

`electron<N>` means the electron package for major version `N`. Before writing
any `build.sh`, find the current `N` from the local `termux-packages/` checkout:

```bash
ls termux-packages/x11-packages/ | grep -E '^electron[0-9]+$'
```

Use the highest version found. Every `electron<N>` below stands for that result.
If the helper default ever differs from the newest package, set
`TERMUX_ELECTRON_MAJOR=<N>` in `build.sh` (see the helper section in
[build-functions.md](build-functions.md)).

For each supported major version Termux ships:

- `electron<N>`: the precompiled Electron executable, `$TERMUX_PREFIX/bin/electron<N>`.
- `electron<N>-headers`: Node and V8 C/C++ headers for compiling native addons
  against Electron's internal Node ABI.
- `electron<N>-host-tools`: host tools and Node headers at
  `$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`.
- `termux_setup_electron`: the build helper, in
  [build-functions.md](build-functions.md) under Build System Setup.

## Architecture Constraints

- Chromium and Electron dropped 32-bit x86 on Linux. Always set
  `TERMUX_PKG_EXCLUDED_ARCHES="i686"`.
- Electron and native Node builds run only in the Docker cross-compilation
  environment. Always set `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true`.

Both variables with their defaults are in
[build-variables.md](build-variables.md).

## Anatomy of an Electron `build.sh`

Fill the header fields per the general rules in the SKILL.md Flow A Step 4
minimum block (HOMEPAGE, DESCRIPTION, LICENSE, MAINTAINER, SHA256 placeholder).
Electron-specific lines:

```bash
TERMUX_PKG_VERSION="1.0.0"
TERMUX_PKG_SRCURL="https://github.com/owner/repo/archive/refs/tags/v${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"

# Always depend on the matching electron<N> package and xdg-utils,
# plus the native libraries the app or its native addons link (glib, libx11, ...)
TERMUX_PKG_DEPENDS="electron<N>, libx11, xdg-utils"

# Build deps must include electron<N>-headers and pkg-config
TERMUX_PKG_BUILD_DEPENDS="electron<N>-headers, pkg-config"

TERMUX_PKG_BUILD_IN_SRC=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_AUTO_UPDATE=true
```

## The `termux_setup_electron` Helper

Call it at the start of `termux_step_make()` (or `termux_step_pre_configure()`):

```bash
termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"
```

What it does (source: `scripts/build/setup/termux_setup_electron.sh`; listed in
[build-functions.md](build-functions.md)):

1. Calls `termux_setup_nodejs` so host Node.js and npm are available.
2. Unsets `PREFIX` and `prefix`, which conflict with npm/pnpm.
3. Maps `TERMUX_ARCH` to Node and Electron arches: `aarch64` → `arm64`,
   `arm` → `arm`/`armv7l`, `x86_64` → `x64`.
4. Reads the active Electron version from
   `x11-packages/electron<N>-host-tools/build.sh` and exports
   `npm_config_nodedir=$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`
   so native addons compile against Electron's Node.js headers, not the host's.
5. Appends `-L${TERMUX_PREFIX}/lib` to `CXX` so the cross-linker finds Termux
   shared libraries.
6. Blocks upstream Electron binary downloads: sets
   `ELECTRON_SKIP_BINARY_DOWNLOAD=1` and points `ELECTRON_OVERRIDE_DIST_PATH` at
   an empty dummy executable, so `electron-builder` and postinstall hooks never
   fetch glibc x86_64 prebuilts.
7. Logs the `package.json` pinned version against the active Termux Electron
   version.

## Common Porting Scenarios

### Scenario 1, Pure JavaScript / TypeScript Apps

No compiled C/C++ native addons, only web code (React, Vue, Vite, Webpack)
running in the Electron main/renderer processes.

Workflow:

1. Install dependencies with `--ignore-scripts` so glibc-only prebuilt
   downloaders do not run.
2. Run the upstream build script (`pnpm build`, `npm run build`, `vite build`).
3. Prune `package.json` to the needed metadata (`name`, `version`, `main`,
   `description`, `license`).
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

### Scenario 2, `node-gyp` Native Addons

The app depends on native Node C/C++ modules (`node-keytar`, `sqlite3`,
`better-sqlite3`, desktop integration libraries).

Workflow: cross-compile each addon with `node-gyp rebuild`, passing
`--arch="${NPM_CONFIG_ARCH}"` and `--nodedir="${npm_config_nodedir}"` (both
exported by `termux_setup_electron`), and always unpack `.node` files when
packing the asar (see the packaging rules below).

```bash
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

Common fixes on Bionic:

- Missing GLib library directory: in `binding.gyp`, add
  `-L<!(pkg-config --variable=libdir glib-2.0)` when linking GLib/GIO.
- Bundled glibc prebuilts under `static/dist/` or `prebuilds/`: purge them so
  only the cross-compiled Bionic `.node` ships:

  ```bash
  rm -rf "$_app_dir/static/dist"
  mkdir -p "$_app_dir/static/dist"
  cp path/to/built.node "$_app_dir/static/dist/addon-${NPM_CONFIG_ARCH}.node"
  ```

### Scenario 3, CMake / `cmake-js` Native Addons

Use Termux's built-in `termux_step_configure_cmake` helper (in
[build-functions.md](build-functions.md), Overridable Build Steps) inside a
scoped subshell. It applies the Android NDK cross flags (`--target`,
NDK sysroot, `CMAKE_SYSTEM_NAME=Android`) for you:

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

Common CMake addon fix: Bionic has no `libpthread.so`, pthread is inside
`libc.so`. If `CMakeLists.txt` or a `Find*.cmake` module links `pthread`, patch
it out or guard with `if(NOT ANDROID)` (per
[patch-workflow.md](patch-workflow.md)).

### Scenario 4, Standalone Helper Binaries

The app spawns external native binaries via `child_process.spawn()` (git
credential trampolines, helper daemons).

Workflow: cross-compile the helper with the standard `$CC`/`$CXX` and
`$CFLAGS`/`$LDFLAGS`, install it into `$_app_dir`, unpack it at asar time, and
restore executable permissions in `termux_step_make_install()`:

```bash
asar pack "$_pack_dir/app" "$_pack_dir/app.asar" \
	--unpack "**/*.node" \
	--unpack "**/build/helper-bin"
```

### Scenario 5, Multi-Source Applications

A companion library or internal module lives in a separate repo or tarball. The
`TERMUX_PKG_VERSION`/`TERMUX_PKG_SRCURL`/`TERMUX_PKG_SHA256` Bash-array pattern
is in [build-variables.md](build-variables.md), Multi-Source Packages. Move the
secondary source into a predictable subdirectory in
`termux_step_post_get_source()`:

```bash
termux_step_post_get_source() {
	if [[ -d "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" ]]; then
		mv "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" "${TERMUX_PKG_SRCDIR}/companion"
	fi
}
```

Then compile both components in `termux_step_make()`.

## Packaging Rules

### Always Unpack Native Files

Android's dynamic linker (`dlopen()`) cannot load shared objects from inside a
virtual asar filesystem; `.node` files and executables must exist on disk.
`--unpack "**/*.node"` makes asar generate `app.asar.unpacked/`, and Electron
redirects `require()` calls there.

### Stage asar Packing from `/tmp`

The `asar` glob matcher skips directory components starting with a dot, such as
Termux's build path `~/.termux-build`. Always stage in `/tmp`:

```bash
local _pack_dir
_pack_dir="$(mktemp -d /tmp/app.XXXXXX)"
mv "$_app_dir" "$_pack_dir/app"
asar pack "$_pack_dir/app" "$_pack_dir/app.asar" --unpack "**/*.node"
mv "$_pack_dir"/app.asar* "$TERMUX_PKG_TMPDIR/"
rm -rf "$_pack_dir"
```

## Installation, Launcher Shim, and Debscripts

### File Placement

Install `app.asar` and `app.asar.unpacked/` into
`$TERMUX_PREFIX/opt/<pkg>/resources/` in `termux_step_make_install()`:

```bash
local dest="$TERMUX_PREFIX/opt/<pkg>"
rm -rf "$dest"
mkdir -p "$dest/resources"
cp -r "$TERMUX_PKG_TMPDIR"/app.asar* "$dest/resources/"
```

### The Launcher Shim

Ship a launcher at `$TERMUX_PREFIX/bin/<pkg>`:

```sh
#!@TERMUX_PREFIX@/bin/sh

CHROME_DESKTOP="${CHROME_DESKTOP:-<pkg>.desktop}" \
GDK_BACKEND="${GDK_BACKEND:-x11}" \
exec "@TERMUX_PREFIX@/bin/electron<N>" "@TERMUX_PREFIX@/opt/<pkg>/resources/app.asar" "$@"
```

- `CHROME_DESKTOP`: window grouping and desktop icons under X11/Wayland WMs.
- `GDK_BACKEND="x11"`: force the X11 backend for Termux:X11 and Xwayland.
- `exec ... "$@"`: replace the shell with the Electron process, passing user
  arguments through.

The `@TERMUX_PREFIX@` placeholder substitution for shim files shipped in the
package folder works as in any patch; see
[termux-paths.md](termux-paths.md).

### The `.desktop` File

Never write a `.desktop` file with a heredoc in `build.sh`. Use the one upstream
ships. If it has placeholder variables, substitute them with `sed` and install
it, the way `x11-packages/code-oss/build.sh` does:

```bash
sed -i "s|@@NAME@@|<pkg>|g
	s|@@EXEC@@|$TERMUX_PREFIX/bin/<pkg>|g
	s|@@ICON@@|<pkg>|g" resources/linux/app.desktop
install -Dm600 resources/linux/app.desktop $TERMUX_PREFIX/share/applications/<pkg>.desktop
```

If upstream hardcodes `/usr` paths instead of placeholders, fix them in a patch
(per [patch-workflow.md](patch-workflow.md)) or with `sed` the same way.

### Cleanup on Removal (`postrm`)

Delete the `/opt` folder on uninstall via `termux_step_create_debscripts()`
(in [build-functions.md](build-functions.md), Overridable Build Steps):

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

## Complete Reference `build.sh`

```bash
TERMUX_PKG_HOMEPAGE="https://example.com"
TERMUX_PKG_DESCRIPTION="My Electron Application"
TERMUX_PKG_LICENSE="GPL-3.0-or-later"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="1.0.0"
TERMUX_PKG_SRCURL="https://github.com/example/app/archive/refs/tags/v${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
TERMUX_PKG_DEPENDS="electron<N>, glib, libx11, xdg-utils"
TERMUX_PKG_BUILD_DEPENDS="electron<N>-headers, pkg-config"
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

	# Install the upstream .desktop file (see "The .desktop File" above)
	sed -i "s|^Exec=.*|Exec=$TERMUX_PREFIX/bin/myapp %U|" resources/linux/myapp.desktop
	install -Dm600 resources/linux/myapp.desktop \
		"$TERMUX_PREFIX/share/applications/myapp.desktop"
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
