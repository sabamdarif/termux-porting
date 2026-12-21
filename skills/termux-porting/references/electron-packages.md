# Electron package porting

Termux uses a shared Electron runtime for Electron apps. Each app package
contains its JavaScript or TypeScript bundles and native Node addons. The app
runs with the shared `electron<N>` binary.

## Choosing the Electron version

`electron<N>` means the electron package for major version `N`. Before writing
`build.sh`, check the available versions in the local `termux-packages/` checkout.

```bash
ls termux-packages/x11-packages/ | grep -E '^electron[0-9]+$'
```

Choose the newest version that supports the app. Replace `<N>` in the
examples with that major version. If the helper defaults to a different
version, set [`TERMUX_ELECTRON_MAJOR`](build-variables.md#package-build-script-variables-buildsh)
to the number you chose.

Check which of these packages and helpers are available for that version.

- `electron<N>`: the precompiled Electron executable, `$TERMUX_PREFIX/bin/electron<N>`.
- `electron<N>-headers`: Node and V8 C/C++ headers for compiling native addons
  against Electron's internal Node ABI.
- `electron<N>-host-tools`: host tools and Node headers at
  `$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`.
- `termux_setup_electron`: the build helper, in
  [build system setup](build-functions.md#build-system-setup).

## Architecture support

- Chromium and Electron dropped 32-bit x86 on Linux. Set
  `TERMUX_PKG_EXCLUDED_ARCHES="i686"`.
- Do not disable on-device builds just because the app uses Electron.
  Check whether the build can damage another package's files.
  [Vesktop review](https://github.com/termux/termux-packages/pull/32716#discussion_r4490715942)

`TERMUX_PKG_EXCLUDED_ARCHES` and its default are in
[build variables](build-variables.md#package-build-script-variables-buildsh).

## Dependencies

Use the matching Electron runtime and any libraries the app loads. Include
`xdg-utils` if the app uses it. For native addons, check for the matching
headers and `pkg-config`. See the [recipe example](#example-buildsh).

## The `termux_setup_electron` helper

Call the helper at the start of `termux_step_make()` or `termux_step_pre_configure()`.

```bash
termux_setup_electron "$TERMUX_PKG_SRCDIR/package.json"
```

The helper is in `scripts/build/setup/termux_setup_electron.sh`. It prepares the app for cross-compilation.

1. Calls `termux_setup_nodejs` so host Node.js and npm are available.
2. Unsets `PREFIX` and `prefix`, which conflict with npm/pnpm.
3. Maps Termux architecture names to Node and Electron names. It uses
   `arm64` for `aarch64`, `arm` or `armv7l` for `arm`, and `x64` for `x86_64`.
4. Reads the active Electron version from
   `x11-packages/electron<N>-host-tools/build.sh` and exports
   `npm_config_nodedir=$TERMUX_PREFIX/opt/electron<N>-host-tools/node_headers`
   so native addons compile against Electron's Node.js headers.
5. Appends `-L${TERMUX_PREFIX}/lib` to `CXX` so the cross-linker finds Termux
   shared libraries.
6. Blocks downloads of upstream Electron binaries. It sets
   `ELECTRON_SKIP_BINARY_DOWNLOAD=1` and points `ELECTRON_OVERRIDE_DIST_PATH` at
   an empty dummy executable, so `electron-builder` and postinstall hooks never
   fetch glibc x86_64 prebuilts.
7. Logs the Electron version in `package.json` and the active Termux Electron
   version.

## Common app types

### JavaScript or TypeScript apps

For apps without native addons, follow the [recipe example](#example-buildsh)
and omit the native build tools, headers and unpack option. Check whether
the build output includes all runtime dependencies. Keep any additional
`package.json` fields the app reads.

### `node-gyp` native addons

These apps use native Node C or C++ modules (`node-keytar`, `sqlite3`,
`better-sqlite3`, desktop integration libraries).

Cross-compile each addon with `node-gyp rebuild`. Pass
`--arch="${NPM_CONFIG_ARCH}"` and `--nodedir="${npm_config_nodedir}"`. The
`termux_setup_electron` helper exports both variables. Unpack `.node` files
when creating the asar archive. See the packaging section below.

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

Check these common Bionic problems.

- If GLib or GIO needs an explicit library path, [patch](patch-workflow.md)
  `binding.gyp` to add `-L<!(pkg-config --variable=libdir glib-2.0)`.
- If the app ships glibc binaries under `static/dist/` or `prebuilds/`, remove
  them and include only the `.node` files compiled for Bionic.

  ```bash
  rm -rf "$_app_dir/static/dist"
  mkdir -p "$_app_dir/static/dist"
  cp path/to/built.node "$_app_dir/static/dist/addon-${NPM_CONFIG_ARCH}.node"
  ```

### CMake or `cmake-js` native addons

Run the [CMake helper](build-functions.md#build-system-setup) inside the
build function. Use a subshell to keep the addon paths local.
It sets the Android target, the NDK sysroot and `CMAKE_SYSTEM_NAME=Android`.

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

Bionic provides pthread functions in `libc.so`. It has no
`libpthread.so`. If `CMakeLists.txt` or a `Find*.cmake` module links `pthread`, remove
the link in a patch or use `if(NOT ANDROID)` (per
[patch-workflow.md](patch-workflow.md)).

### Standalone helper binaries

Some apps start external native binaries with `child_process.spawn()`, such
as Git credential helpers or background processes.

Cross-compile the helper using `$CC` or `$CXX` and the standard `$CFLAGS`
and `$LDFLAGS`. Install it in `$_app_dir` and unpack it when creating the
asar archive. Restore executable permissions in `termux_step_make_install()`.

```bash
asar pack "$_pack_dir/app" "$_pack_dir/app.asar" \
	--unpack "**/*.node" \
	--unpack "**/build/helper-bin"
```

### Apps with multiple source archives

An app may use a companion library or module from a separate repository or archive. The
`TERMUX_PKG_VERSION`/`TERMUX_PKG_SRCURL`/`TERMUX_PKG_SHA256` Bash-array pattern
is in [packages with multiple sources](build-variables.md#packages-with-multiple-sources). Move the
secondary source into a fixed subdirectory during source setup.

```bash
termux_step_post_get_source() {
	if [[ -d "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" ]]; then
		mv "${TERMUX_PKG_SRCDIR}/companion-${TERMUX_PKG_VERSION[1]}" "${TERMUX_PKG_SRCDIR}/companion"
	fi
}
```

Then compile both components in `termux_step_make()`.

## Packaging

### Unpack native files

Android's dynamic linker (`dlopen()`) cannot load shared objects from inside a
virtual asar filesystem. The `.node` files and executables must exist on disk.
`--unpack "**/*.node"` makes asar generate `app.asar.unpacked/`, and Electron
redirects `require()` calls there.

### Create and install the archive

The `asar` glob matcher can skip hidden directories such as `~/.termux-build`.
Use a temporary directory outside that tree. The [recipe example](#example-buildsh)
installs the archive and any unpacked files under the app's `resources/`
directory. On a device, use a writable temporary directory under the Termux
prefix instead of the host's `/tmp`.

## Installation and launchers

### Launcher script

Install the launcher at `$TERMUX_PREFIX/bin/<pkg>`.

```sh
#!@TERMUX_PREFIX@/bin/sh

CHROME_DESKTOP="${CHROME_DESKTOP:-<pkg>.desktop}" \
GDK_BACKEND="${GDK_BACKEND:-x11}" \
exec "@TERMUX_PREFIX@/bin/electron<N>" "@TERMUX_PREFIX@/opt/<pkg>/resources/app.asar" "$@"
```

- `CHROME_DESKTOP` controls window grouping and desktop icons in X11 or Wayland window managers.
- `GDK_BACKEND="x11"` selects the X11 backend for Termux:X11 and Xwayland.
- `exec ... "$@"` replaces the shell with the Electron process and passes it
  the user's arguments.

Replace `@TERMUX_PREFIX@` in the launcher when you install it. The
[patch step](termux-paths.md#placeholders-in-patch-files) skips launcher scripts.

### The `.desktop` file

Use the upstream `.desktop` file if one exists. Expand any placeholders
when you install it, as in `x11-packages/code-oss/build.sh`.

```bash
sed "s|@@NAME@@|<pkg>|g
	s|@@EXEC@@|$TERMUX_PREFIX/bin/<pkg>|g
	s|@@ICON@@|<pkg>|g" resources/linux/app.desktop > "$TERMUX_PKG_TMPDIR/app.desktop"
install -Dm644 "$TERMUX_PKG_TMPDIR/app.desktop" "$TERMUX_PREFIX/share/applications/<pkg>.desktop"
```

For hardcoded `/usr` paths in the source, [generate a patch](patch-workflow.md).

### Cleanup on removal (`postrm`)

Let the package manager remove the files it installed. Use a
[removal script](build-functions.md#build-steps-you-can-override) only for
leftover files the app owns. Keep user data and other packages' files.

## Example `build.sh`

This draft assumes the app uses pnpm and bundles its JavaScript. Replace
the example metadata, Electron version and [checksum](build-variables.md#the-sha-256-placeholder).
Use the [launcher](#launcher-script) as `myapp-shim.sh` with the same app
name and Electron version. Adapt the build paths and tool versions to the
release.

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

	# Compile the required native addons here.

	pnpm build

	local _app_dir="$TERMUX_PKG_TMPDIR/app"
	rm -rf "$_app_dir"
	mkdir -p "$_app_dir"

	cp -r dist "$_app_dir/dist"
	cp LICENSE "$_app_dir/LICENSE"
	jq '{name, version, main, description, license}' package.json > "$_app_dir/package.json"

	# Copy the Android addons into the paths the app loads.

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

	# Install the upstream .desktop file (see "The .desktop file" above)
	sed "s|^Exec=.*|Exec=$TERMUX_PREFIX/bin/myapp %U|" \
		resources/linux/myapp.desktop > "$TERMUX_PKG_TMPDIR/myapp.desktop"
	install -Dm644 "$TERMUX_PKG_TMPDIR/myapp.desktop" \
		"$TERMUX_PREFIX/share/applications/myapp.desktop"
}
```
