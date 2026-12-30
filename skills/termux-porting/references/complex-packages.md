# Building complex packages

## Git submodules

Use a `git+https://` source if the release archive lacks required submodules.
The [Git source helper](https://github.com/termux/termux-packages/blob/master/scripts/build/get_source/termux_git_clone_src.sh)
fetches them recursively. Check its log before adding another download step.
If a submodule uses SSH, check whether the helper retries over HTTPS.
A failure during cloning happens before `termux_step_post_get_source` runs.

## Host builds (`TERMUX_PKG_HOSTBUILD`)

Code and header generators run on the machine doing the build. An Android
executable usually cannot run on a Linux build host. See the
[host tool example](https://github.com/termux/termux-packages/pull/32411#issuecomment-6400942440). Check whether a `*-cross-tools` or `*-cross`
package already provides the tool. For example, `glib-cross` provides
`glib-genmarshal` and `glib-compile-schemas`. See the
[cross-compilation helpers](build-functions.md#cross-compilation-helpers)
before adding a host build.

Check whether the release already includes the generated files. A separate
build directory can make a build system regenerate them. Use a host build
only for tools that run on the host. Keep toolchain changes in the
package's own build directory. Never run `sudo` or modify the shared NDK
in a recipe. [Generation](https://github.com/termux/termux-packages/pull/12555#issuecomment-1290692655)
and [toolchain isolation](https://github.com/termux/termux-packages/pull/10736#discussion_r878916685)

The [host step](build-functions.md#choose-the-smallest-override) runs
before ordinary patches. For a source fix needed by the host tool, use
the [builder's pre-host patch step](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_handle_host_build.sh).
It applies `*.patch.beforehostbuild` to the shared source and substitutes
only `@TERMUX_PREFIX@`. Check that the fix also works for the target.

```bash
TERMUX_PKG_HOSTBUILD=true
termux_step_host_build() {
	cd "$TERMUX_PKG_HOSTBUILD_DIR"
	"$TERMUX_PKG_SRCDIR/configure"
	make -j "$TERMUX_PKG_MAKE_PROCESSES" mytool
}
termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		export MY_TOOL="$TERMUX_PKG_HOSTBUILD_DIR/mytool"
	fi
}
```

## Host builds with Ubuntu packages (`termux_download_ubuntu_packages`)

When the builder image lacks host tools or libraries, download Ubuntu `.deb`
packages and extract them into a separate directory.

```bash
TERMUX_PKG_HOSTBUILD=true

# Set the same paths in host_build and pre_configure.
_load_ubuntu_packages() {
	export HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"
	export LD_LIBRARY_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu:${HOSTBUILD_ROOTFS}/usr/lib"
	export PATH="${HOSTBUILD_ROOTFS}/usr/bin:$PATH"
}

termux_step_host_build() (
	[[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]] && return   # Skip inside on-device builds.
	local -a ubuntu_packages=( "libfoo-dev" "libbar0" )   # Include indirect dependencies.
	termux_download_ubuntu_packages "${ubuntu_packages[@]}"
	local HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"

	# Fix absolute paths in .pc files and broken relative symlinks.
	find "$HOSTBUILD_ROOTFS" -type f -name '*.pc' \
		-exec sed -i "s|=/usr|=$HOSTBUILD_ROOTFS/usr|g" {} +
	find "${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu" -xtype l \
		-print
	# Check each broken link and point it at the matching extracted library.

	_load_ubuntu_packages
	unset AR CC CFLAGS CPPFLAGS CXX CXXFLAGS LD LDFLAGS PKG_CONFIG STRIP
	export PKG_CONFIG_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu/pkgconfig"
	export CFLAGS="-I${HOSTBUILD_ROOTFS}/usr/include"
	cmake -G Ninja -S "${TERMUX_PKG_SRCDIR}" \
		-DCMAKE_PREFIX_PATH="${HOSTBUILD_ROOTFS}/usr" -DCMAKE_INSTALL_PREFIX="${HOSTBUILD_ROOTFS}/usr"
	ninja -j "${TERMUX_PKG_MAKE_PROCESSES}" install
	# The subshell keeps these changes out of the target build.
)

termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		_load_ubuntu_packages
		export PATH="$TERMUX_PKG_HOSTBUILD_DIR:$PATH"
	fi
}
```

If needed, run `termux_setup_meson` or `termux_setup_cmake` inside the
subshell after clearing the NDK variables. Use package names for the builder
image's Ubuntu release. Check
packages.ubuntu.com or run `apt-cache show` to find the names. List indirect
dependencies explicitly and use `ldd` or linker errors to find missing
libraries. See `x11-packages/awesome/` for a working example.

## Bundled libraries

Prefer the system library when the build supports it.

```bash
# CMake:      -DUSE_SYSTEM_ZLIB=ON -DUSE_BUNDLED_LIBFOO=OFF
# Meson:      -Dzlib=system   (or -Duse_system_libs=true)
# Autotools:  --with-system-zlib --without-bundled-libfoo
```

If no option selects the system library, check whether a small
[source patch](patch-workflow.md) can do it. Keep a bundled library if
upstream needs changes missing from the Termux version. Check for
[duplicate files](pr-checklist.md#check-the-recipe) before installation.

## Autotools

Check which files the recipe regenerates. When it runs `autoreconf`,
patch the relevant `configure.ac`, `Makefile.am` or macro and verify the
generated result. If it runs the shipped `configure` directly, a change
to `configure.ac` alone has no effect. Skip edits to files the builder
replaces, such as `config.guess` and `config.sub` by default.
[Generated files](https://github.com/termux/termux-packages/pull/30310#issuecomment-4871059712)
and [builder replacements](https://github.com/termux/termux-packages/pull/7903#discussion_r740036570)

Read `config.log` when a test fails during cross-compilation. Only set a
cache variable if you know the correct result for the target. For example,
use `ac_cv_func_malloc_0_nonnull=yes` if the test cannot run on the host
and you have verified that result for the target.
If a link test misses a function, check whether the NDK provides it
inline. Try the probe with the correct header and target API level.
[ngIRCd review](https://github.com/termux/termux-packages/pull/7903#issuecomment-956070473)

If libtool cannot build shared libraries, check `allow_undefined_flag`.
[Patch the source macro](patch-workflow.md) if it is wrong. Regenerate
`configure` with `autoreconf -fi` after the relevant patches have applied.
Check [when the build steps run](build-functions.md#build-steps-you-can-override)
before picking a hook.

## Shell completions

Check the release files and the program's help. If the program generates
completions, use a [host build](#host-builds-termux_pkg_hostbuild).
For Rust, use the host target
with `cargo run`. If you need to change build variables for this step, do
it in a subshell so the Android build keeps its settings.
[Build example](https://github.com/termux/termux-packages/pull/32404#discussion_r4222018444)

Use the installed command name in each filename. For a command named `foo`,
install the files under `$TERMUX_PREFIX` as follows.

| Shell | File                                       |
| ----- | ------------------------------------------ |
| Bash  | `share/bash-completion/completions/foo`    |
| Fish  | `share/fish/vendor_completions.d/foo.fish` |
| Zsh   | `share/zsh/site-functions/_foo`            |

## Rust

For a standard Cargo binary, check whether the [default install step](build-functions.md#choose-the-smallest-override)
can run `cargo install` in the directory containing `Cargo.toml`. Call
`termux_setup_rust` before that step. Use a custom build like the example
below when the package needs separate compilation and installation.

Keep crate changes local to the package. Do not edit the shared Cargo cache.
`cargo fetch` downloads crates into that cache. Editing them can break other
packages. [tuicr review](https://github.com/termux/termux-packages/pull/31574#discussion_r3997833782)

Use `cargo vendor` and point `Cargo.toml` at the local copy. Check each
version of the affected crate in `Cargo.lock`. Generate patches with
[savepatch](patch-workflow.md) and [apply the `*.vendor.diff` files](termux-paths.md#applying-diff-files-manually)
after vendoring. [Zed review](https://github.com/termux/termux-packages/pull/32216#discussion_r4167197430)

```bash
termux_step_make() {
	termux_setup_rust
	cargo build --jobs "$TERMUX_PKG_MAKE_PROCESSES" --target "$CARGO_TARGET_NAME" --release
}
termux_step_make_install() {
	install -Dm755 "target/${CARGO_TARGET_NAME}/release/mybinary" "$TERMUX_PREFIX/bin/mybinary"
}
```

- For `openssl-sys`, use `export OPENSSL_DIR="$TERMUX_PREFIX" OPENSSL_LIB_DIR="$TERMUX_PREFIX/lib" OPENSSL_INCLUDE_DIR="$TERMUX_PREFIX/include"`
- For `ring`, use a version that supports Android or try `aws-lc-rs`.
- If `cc` picks the wrong compiler, set variables for the actual target. For aarch64, use `export CC_aarch64_linux_android="$CC" CXX_aarch64_linux_android="$CXX" AR_aarch64_linux_android="$AR"`
- If `Cargo.lock` needs a change, update only the affected crate in the source repo and [save the change](patch-workflow.md).
- If a Wayland crate cannot import `rustix::shm`, check its
  [POSIX shared memory fallback](porting-problems.md#posix-shared-memory).

### Rust alignment assertions on i686

On `i686-linux-android`, an `f64` occupies 8 bytes but requires only
4-byte alignment. If `const_assert_eq!` fails, check the type's layout.
For types that should share the alignment of their `f64` fields, compare
their alignment with `core::mem::align_of::<f64>()` instead of a fixed
`8`. Keep the `size_of` checks and any stricter alignment the type requires.
See the [glam patch for TextureCraft](https://github.com/termux-user-repository/tur/pull/3415/changes#diff-6145145644b491a3e4fe249d5a6b77908493510f2a5436293d1024042c7bd65cR1).

## Go

If you bypass upstream's Makefile, preserve required generation steps and
version flags. Archives lack `.git`. Supply the selected version and revision
through upstream's variables or use a pinned Git source if it needs Git
metadata. Check the installed command's version output.
[Mangal review](https://github.com/termux/termux-packages/pull/11935#pullrequestreview-1109401114)

Keep cgo enabled where possible. A fully static binary can work in one
Termux installation and fail in the Google Play version. Check this before
setting `CGO_ENABLED=0`. [Go review](https://github.com/termux/termux-packages/pull/30312#discussion_r3470480564)

```bash
TERMUX_PKG_BUILD_IN_SRC=true

termux_step_pre_configure() {
	termux_setup_golang
}
termux_step_make() {
	go build -o mybinary ./cmd/mybinary
}
termux_step_make_install() {
	install -Dm700 mybinary "$TERMUX_PREFIX/bin/mybinary"
}
```

- For CGo, use `export CGO_CFLAGS="$CFLAGS" CGO_LDFLAGS="$LDFLAGS" CGO_ENABLED=1`
- If `os/user` needs `/etc/passwd`, try `os.Getenv("HOME")` or build with `-tags android`.
- For DNS resolver issues, try `export GOFLAGS="-tags netgo"`

## Haskell and Cabal

Prefer versioned Hackage archives. If a dependency needs a fix, unpack
the selected version locally, [apply the patch](termux-paths.md#applying-diff-files-manually)
and register that directory under `packages:` in `cabal.project.local`.
Check the build plan to confirm Cabal uses the patched copy. See
[hledger](https://github.com/termux/termux-packages/blob/master/packages/hledger/build.sh)
and the [dependency review](https://github.com/termux/termux-packages/pull/25265#issuecomment-3043368093).

## Python packages from PyPI

Before adding a separate recipe for a PyPI module, ask the user to try
`pip install NAME` on the device. If that fails, check the build requirements
and try `pip install --no-build-isolation NAME` with those requirements
installed. Check that the module imports or the command runs.
[Thonny review](https://github.com/termux/termux-packages/pull/31371#discussion_r3882435523)

If both methods fail, record the errors. A very slow
on-device build can also justify a separate recipe. Explain the cost in the
PR, as in the [PyNaCl example](https://github.com/termux/termux-packages/pull/31448#discussion_r3921234021).

Check which modules the host imports and which the app imports on Android.
Use the [Python dependency variables](build-variables.md#package-build-script-variables-buildsh)
for unmodified pip modules. Check the generated `postinst` before adding
another pip invocation. For packages with distribution aliases, verify
each installed `METADATA` file has the intended name.
[Calibre](https://github.com/termux/termux-packages/pull/31561#discussion_r3961005191)
and [OpenCV](https://github.com/termux/termux-packages/pull/32092#discussion_r4149383124)

## Python C/C++ extensions

```bash
TERMUX_PKG_BUILD_DEPENDS="python-cross-compilation-scripts, python-pip"
termux_step_make() {
	pip install --no-deps --no-build-isolation --target="$TERMUX_PKG_BUILDDIR/pip-target" "$TERMUX_PKG_SRCDIR"
}
```

When the builder provides `pip` for both build modes, use it so the recipe
also works on device. [Python review](https://github.com/termux/termux-packages/pull/31752#discussion_r4096144969)

Fix hardcoded paths in `setup.py` with a [source patch](patch-workflow.md).
Find which Termux package provides any missing native headers. For GLib,
`termux_setup_glib_cross_pkg_config_wrapper` sets `PKG_CONFIG_LIBDIR`.

## Meson wrap dependencies

Wraps in `subprojects/` can download dependencies at configure time. This fails
when network access is unavailable after the source download. Disable wrap
downloads and use system libraries if possible.

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="--wrap-mode=nodownload -Dfoo=system"
TERMUX_PKG_DEPENDS="libfoo"
```

If the build needs the bundled source, add it as a
[second archive](build-variables.md#packages-with-multiple-sources).
Check the extracted directory name and move it under `subprojects/`
using the name in the wrap file. Do this in `termux_step_post_get_source`.

## Android API levels

If Clang is missing `__ANDROID_MIN_SDK_VERSION__`, check the compiler
command first. Its Android target should include the selected
[API level](build-variables.md#package-build-script-variables-buildsh),
for example `aarch64-linux-android24`. Use the builder's target for the
current architecture. Fix a wrong target before adding flags. Do not
define the macro by hand or copy headers to hide the problem.
[Compiler target review](https://github.com/termux/termux-packages/pull/32643#discussion_r4882035207)

The default API level is 24. Raising it reduces the range of supported Android
versions. Consider whether a fallback can support older versions before raising it.

```bash
TERMUX_PKG_API_LEVEL=28
```

| Symbol                                              | Min API             |
| --------------------------------------------------- | ------------------- |
| `sendfile` (full)                                   | 21                  |
| `getifaddrs`/`freeifaddrs`, `pthread_barrierattr_*` | 24 (bugs before 28) |
| `pthread_getname_np`                                | 26                  |
| `posix_spawn`                                       | 28                  |
| `reallocarray`, `timespec_get`                      | 29                  |
| `mallinfo2`                                         | 31                  |

## If a fix is still missing

Search upstream issues for the failing symbol and terms such as "Android",
"Termux" or "NDK". Check whether upstream has already fixed the issue in
a later release. If so, [backport the fix](patch-workflow.md#write-one-fix)
to the selected version. Otherwise check the
[Bionic alternatives](porting-problems.md#bionic-libc-differences) and
[unsupported subsystems](porting-problems.md#disabling-unsupported-subsystems).
