# Electron package porting

Termux ships a shared `electron<N>` runtime instead of bundling Chromium inside every Electron app. Each app package installs its JavaScript/TypeScript bundle (`app.asar`), any Android-compiled native Node addons, and a launcher script that runs `$TERMUX_PREFIX/bin/electron<N>`.

## Choosing the Electron version

`electron<N>` is the Electron package for major version `N`. Check which versions exist in the local `termux-packages/` checkout first:

```bash
ls termux-packages/x11-packages/ | grep -E '^electron[0-9]+$'
```

Pick the newest compatible version and replace `<N>` in examples below with that number. If `termux_setup_electron` defaults to a different version, set [`TERMUX_ELECTRON_MAJOR`](build-variables.md#language-and-framework-variables).

Confirm these companion packages exist for your chosen version:

- `electron<N>`: precompiled Electron binary (`$TERMUX_PREFIX/bin/electron<N>`).
- `electron<N>-headers`: Node and V8 headers for compiling native addons against Electron's Node ABI.
- `electron<N>-host-tools`: host tools and headers at `$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`.
- `termux_setup_electron`: build helper in `scripts/build/setup/termux_setup_electron.sh`.

## Architecture support

- Chromium and Electron dropped 32-bit x86 on Linux, so set `TERMUX_PKG_EXCLUDED_ARCHES="i686"` (see [Build system and architecture variables](build-variables.md#build-system-and-architecture-variables)).
- Do **not** set `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true` just because an app uses Electron. Only set it if building on a device could damage files owned by other packages.

## Dependencies

- Put `electron<N>`, any shared libraries loaded by native addons, and `xdg-utils` (if used) in `TERMUX_PKG_DEPENDS`.
- For apps with native addons, add `electron<N>-headers` and `pkg-config` to `TERMUX_PKG_BUILD_DEPENDS`.

## The `termux_setup_electron` helper

Call `termux_setup_electron` at the start of `termux_step_make()` or `termux_step_pre_configure()`:

```bash
termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"
```

What `scripts/build/setup/termux_setup_electron.sh` sets up for you:

1. Runs `termux_setup_nodejs` for host Node.js and npm.
2. Unsets `PREFIX` and `prefix` so they do not confuse npm or pnpm.
3. Maps Termux architectures to Node and Electron names (`aarch64` to `arm64`, `arm` to `arm` or `armv7l`, and `x86_64` to `x64`).
4. Exports `npm_config_nodedir=$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers` for Electron ABI compilation.
5. Appends `-L${TERMUX_PREFIX}/lib` to `CXX` so the cross-linker finds Termux libraries.
6. Sets `ELECTRON_SKIP_BINARY_DOWNLOAD=1` and `ELECTRON_OVERRIDE_DIST_PATH` to a dummy executable so postinstall hooks and `electron-builder` never download glibc x86_64 Electron binaries.
7. Logs both the Electron version requested by `package.json` and the active Termux version.

## Common app types

### JavaScript or TypeScript apps

If the app has no native addons, follow the [example `build.sh`](#example-buildsh) without `electron<N>-headers`, `node-gyp`, or `--unpack`. Confirm the packaged `dist/` and `package.json` contain every file and field the app reads at runtime.

### `node-gyp` native addons

For native modules containing `binding.gyp`, cross-compile each addon with `node-gyp rebuild` using `NPM_CONFIG_ARCH` and `npm_config_nodedir` exported by `termux_setup_electron`:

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

Common Bionic fixes for `node-gyp`:

- If GLib or GIO fails to link, [patch](patch-workflow.md) `binding.gyp` to add `-L<!(pkg-config --variable=libdir glib-2.0)`.
- Remove any prebuilt glibc binaries shipped under `static/dist/` or `prebuilds/` and copy only your Bionic-compiled `.node` file in their place:

```bash
rm -rf "$_app_dir/static/dist"
mkdir -p "$_app_dir/static/dist"
cp path/to/built.node "$_app_dir/static/dist/addon-${NPM_CONFIG_ARCH}.node"
```

### CMake or `cmake-js` native addons

Use `termux_step_configure_cmake` inside a **subshell** so overriding `TERMUX_PKG_SRCDIR` and `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` stays local to the addon:

```bash
(
	local _addon_api_dir
	_addon_api_dir="$(find "$TERMUX_PKG_SRCDIR/node_modules" -type d -name node-addon-api -print -quit)"
	TERMUX_PKG_SRCDIR="$TERMUX_PKG_SRCDIR/path/to/addon"
	local _build_dir="$TERMUX_PKG_TMPDIR/addon-build"
	rm -rf "$_build_dir"
	mkdir -p "$_build_dir"
	cd "$_build_dir"

	TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
		-Daddon_only=ON
		-DCMAKE_JS_VERSION=7.3.0
		-DCMAKE_JS_INC=${npm_config_nodedir}/include/node;${_addon_api_dir}
		-DCMAKE_JS_LIB=
	"

	termux_step_configure_cmake
	ninja -j "${TERMUX_PKG_MAKE_PROCESSES}"
)
```

Bionic puts pthread functions inside `libc.so` and has no separate `libpthread.so`. If a `CMakeLists.txt` or `Find*.cmake` links `pthread`, [patch it](patch-workflow.md) with `if(NOT ANDROID)` or remove the explicit `pthread` link.

### Standalone helper binaries

When an app spawns external executables with `child_process.spawn()`, cross-compile them with `$CC`/`$CXX` and `$CFLAGS`/`$LDFLAGS`, place them inside `$_app_dir`, unpack them when creating `app.asar`, and verify executable permissions during installation:

```bash
asar pack "$_pack_dir/app" "$_pack_dir/app.asar" \
	--unpack "**/*.node" \
	--unpack "**/build/helper-bin"
```

### Apps with multiple source archives

If the app pulls a companion module from a separate archive, declare parallel arrays as shown in [Packages with multiple sources](build-variables.md#packages-with-multiple-sources) and rename the secondary directory in `termux_step_post_get_source()`:

```bash
termux_step_post_get_source() {
	if [[ -d "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" ]]; then
		mv "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" "${TERMUX_PKG_SRCDIR}/companion"
	fi
}
```

## Packaging with `asar`

- **Unpack native files.** Android's dynamic linker (`dlopen()`) cannot load shared libraries or executables from inside a virtual `app.asar` archive. Pass `--unpack "**/*.node"` (and any helper binary globs) so `asar` writes `app.asar.unpacked/` on disk, where Electron redirects `require()` calls automatically.
- **Avoid hidden build directories.** The `asar` glob matcher can skip files under hidden directories like `~/.termux-build`. Stage the `asar pack` input in a temporary directory outside `~/.termux-build` (use `$TERMUX_PREFIX/tmp` during on-device builds, and `/tmp` during Docker builds).

## Installation and launchers

### Launcher script

Install a shim script at `$TERMUX_PREFIX/bin/<pkg>`:

```sh
#!@TERMUX_PREFIX@/bin/sh

CHROME_DESKTOP="${CHROME_DESKTOP:-<pkg>.desktop}" \
GDK_BACKEND="${GDK_BACKEND:-x11}" \
exec "@TERMUX_PREFIX@/bin/electron<N>" "@TERMUX_PREFIX@/opt/<pkg>/resources/app.asar" "$@"
```

- `CHROME_DESKTOP` sets window grouping and icons in window managers.
- `GDK_BACKEND="x11"` picks X11 for Termux:X11 and Xwayland.
- `exec ... "$@"` replaces the shell process and forwards user arguments.
- Substitute `@TERMUX_PREFIX@` with `sed` during `termux_step_make_install()`, because the [patch step](termux-paths.md#placeholders-in-patch-files) does not touch launcher files.

### Desktop file

Adapt upstream's `.desktop` file when present and expand placeholders during installation:

```bash
sed "s|@@NAME@@|<pkg>|g
	s|@@EXEC@@|$TERMUX_PREFIX/bin/<pkg>|g
	s|@@ICON@@|<pkg>|g" resources/linux/app.desktop > "$TERMUX_PKG_TMPDIR/app.desktop"
install -Dm644 "$TERMUX_PKG_TMPDIR/app.desktop" "$TERMUX_PREFIX/share/applications/<pkg>.desktop"
```

Fix any hardcoded `/usr` paths inside upstream source code with a [patch](patch-workflow.md).

### Cleanup on removal

Let dpkg and Pacman remove package-owned files automatically. Add a `postrm` hook in `termux_step_create_debscripts` only for leftover runtime files owned strictly by the app, never deleting user data or other packages' files.

## Example `build.sh`

This template assumes a pnpm app with a companion `myapp-shim.sh` [launcher](#launcher-script). Replace metadata, `<N>`, tool versions, and the [SHA-256 placeholder](build-variables.md#the-sha-256-placeholder) with values verified for the target release:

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
TERMUX_PKG_AUTO_UPDATE=true

termux_step_make() {
	termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"

	local _tool_dir="$TERMUX_PKG_TMPDIR/tools"
	mkdir -p "$_tool_dir"
	npm install --prefix "$_tool_dir" pnpm@11.9.0 @electron/asar node-gyp
	export PATH="$_tool_dir/node_modules/.bin:$PATH"

	pnpm install --frozen-lockfile --ignore-scripts

	# Compile any required native addons here.

	pnpm build

	local _app_dir="$TERMUX_PKG_TMPDIR/app"
	rm -rf "$_app_dir"
	mkdir -p "$_app_dir"

	cp -r dist "$_app_dir/dist"
	cp LICENSE "$_app_dir/LICENSE"
	jq '{name, version, main, description, license}' package.json > "$_app_dir/package.json"

	# Copy Android-built .node addons into the paths the app expects.

	local _pack_dir _tmp=/tmp
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]]; then
		_tmp="$TERMUX_PREFIX/tmp"
	fi
	_pack_dir="$(mktemp -d "$_tmp/app.XXXXXX")"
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
	mkdir -p "$dest/resources"
	cp -r "$TERMUX_PKG_TMPDIR"/app.asar* "$dest/resources/"

	sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
		"$TERMUX_PKG_BUILDER_DIR/myapp-shim.sh" \
		> "$TERMUX_PREFIX/bin/myapp"
	chmod 0755 "$TERMUX_PREFIX/bin/myapp"

	install -Dm644 build/icon.svg \
		"$TERMUX_PREFIX/share/icons/hicolor/scalable/apps/myapp.svg"

	sed "s|^Exec=.*|Exec=$TERMUX_PREFIX/bin/myapp %U|" \
		resources/linux/myapp.desktop > "$TERMUX_PKG_TMPDIR/myapp.desktop"
	install -Dm644 "$TERMUX_PKG_TMPDIR/myapp.desktop" \
		"$TERMUX_PREFIX/share/applications/myapp.desktop"
}
```

## Edge cases to check

- [ ] `TERMUX_PKG_EXCLUDED_ARCHES="i686"` is set.
- [ ] All `.node` addons and spawned binaries are compiled for Bionic (no glibc prebuilts left behind) and unpacked via `asar pack --unpack`.
- [ ] `asar pack` runs in a non-hidden temporary directory (`$TERMUX_PREFIX/tmp` on device, `/tmp` in Docker).
- [ ] `@TERMUX_PREFIX@` in the launcher script is expanded with `sed` during installation, and the installed binary is executable (`0755`).
