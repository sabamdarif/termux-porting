# Complex packages and build ecosystems

Use this reference as Termux-specific knowledge for non-trivial build systems, host tools, and language ecosystems (Rust, Go, Python, Haskell). Verify details against the local `termux-packages/` checkout and adapt patterns to the specific package.

## Sources and build systems

### Git submodules

If upstream's release tarball omits required Git submodules, switch `TERMUX_PKG_SRCURL` to a pinned `git+https://` URL. The [Git source helper](https://github.com/termux/termux-packages/blob/master/scripts/build/get_source/termux_git_clone_src.sh) clones submodules recursively.

- Check the helper's log before writing manual clone commands.
- Note that clone errors (including SSH submodule URLs) happen before `termux_step_post_get_source()` runs.

### Bundled libraries

Prefer packaged Termux libraries over bundled copies whenever upstream supports a flag for them:

```bash
# CMake:     -DUSE_SYSTEM_ZLIB=ON -DUSE_BUNDLED_LIBFOO=OFF
# Meson:     -Dzlib=system   (or -Duse_system_libs=true)
# Autotools: --with-system-zlib --without-bundled-libfoo
```

- If no flag exists, check whether a small [source patch](patch-workflow.md) can switch to the system library.
- Keep a bundled library only when upstream relies on custom changes missing from the Termux version.
- Check for [duplicate installed files](pr-checklist.md#check-the-recipe) so bundled headers or libraries do not collide with existing Termux packages.

### Meson wrap dependencies

Meson `.wrap` files under `subprojects/` try to download sources at configure time, which fails during offline build phases.

- Disable wrap downloads and use system libraries whenever possible:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="--wrap-mode=nodownload -Dfoo=system"
TERMUX_PKG_DEPENDS="libfoo"
```

- If the project requires the wrapped source, declare it as a [second source archive](build-variables.md#packages-with-multiple-sources) and move its extracted directory into `subprojects/<wrap-directory-name>` inside `termux_step_post_get_source()`.

### Autotools

- **Check whether `configure` is regenerated.** If the recipe runs `autoreconf`, patch `configure.ac`, `Makefile.am`, or `.m4` macros and verify the regenerated script. If the recipe runs upstream's shipped `configure` directly, patching `configure.ac` alone has no effect. Skip files the builder replaces automatically (`config.guess` and `config.sub`).
- **Cross-compile cache variables.** Read `config.log` when a configure probe fails. Set a cache variable (such as `ac_cv_func_malloc_0_nonnull=yes`) only after verifying that result is true on Android Bionic. If a link probe misses a function, check whether the NDK defines it as an inline header function at the target API level.
- **Libtool shared libraries.** If libtool refuses to build shared libraries, check `allow_undefined_flag`, [patch the source macro](patch-workflow.md) if broken, and run `autoreconf -fi` after patches apply (see [build step order](build-functions.md#build-steps-you-can-override)).

## Host builds and generated files

### Host builds with `TERMUX_PKG_HOSTBUILD`

Cross-compilation runs on an `x86_64` Linux host, so code generators compiled for Android cannot run during the build (on-device builds can usually run them directly).

Before adding `TERMUX_PKG_HOSTBUILD=true`:

1. Check if a Termux `*-cross` or `*-cross-tools` package already provides the host tool (for example, `glib-cross` provides `glib-compile-schemas` and `glib-genmarshal`). See [Cross-compilation helpers](build-functions.md#cross-compilation-helpers).
2. Check whether the release archive already ships pre-generated files (sometimes building in a separate directory triggers unnecessary regeneration).

When you do need a host build:

- Build only the host tool inside `$TERMUX_PKG_HOSTBUILD_DIR`. Never run `sudo` or modify the shared NDK.
- `termux_step_host_build` runs **before** normal `*.patch` files are applied. If the host build itself needs a source fix, name the patch `*.patch.beforehostbuild` (see [termux_step_handle_host_build.sh](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_handle_host_build.sh)). That step expands only `@TERMUX_PREFIX@`, and the patch stays applied for the target build too.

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

### Host builds with Ubuntu packages

If the Docker builder image lacks Linux host libraries or tools needed by `termux_step_host_build`, extract Ubuntu `.deb` packages into `$TERMUX_PKG_HOSTBUILD_DIR/ubuntu_packages` using `termux_download_ubuntu_packages`.

```bash
TERMUX_PKG_HOSTBUILD=true

# Reuse the same host paths in both host_build and pre_configure.
_load_ubuntu_packages() {
	export HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"
	export LD_LIBRARY_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu:${HOSTBUILD_ROOTFS}/usr/lib"
	export PATH="${HOSTBUILD_ROOTFS}/usr/bin:$PATH"
}

termux_step_host_build() (
	[[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]] && return
	local -a ubuntu_packages=("libfoo-dev" "libbar0")
	termux_download_ubuntu_packages "${ubuntu_packages[@]}"
	local HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"

	# Rewrite absolute paths in .pc files and inspect broken relative symlinks.
	find "$HOSTBUILD_ROOTFS" -type f -name '*.pc' \
		-exec sed -i "s|=/usr|=$HOSTBUILD_ROOTFS/usr|g" {} +
	find "${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu" -xtype l -print

	_load_ubuntu_packages
	unset AR CC CFLAGS CPPFLAGS CXX CXXFLAGS LD LDFLAGS PKG_CONFIG STRIP
	export PKG_CONFIG_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu/pkgconfig"
	export CFLAGS="-I${HOSTBUILD_ROOTFS}/usr/include"
	cmake -G Ninja -S "${TERMUX_PKG_SRCDIR}" \
		-DCMAKE_PREFIX_PATH="${HOSTBUILD_ROOTFS}/usr" \
		-DCMAKE_INSTALL_PREFIX="${HOSTBUILD_ROOTFS}/usr"
	ninja -j "${TERMUX_PKG_MAKE_PROCESSES}" install
	# Using a subshell keeps unset/host variables out of the target build.
)

termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		_load_ubuntu_packages
		export PATH="$TERMUX_PKG_HOSTBUILD_DIR:$PATH"
	fi
}
```

- List indirect Ubuntu dependencies explicitly (check `apt-cache show`, `packages.ubuntu.com`, or `ldd` errors for the builder's Ubuntu release).
- If needed, call `termux_setup_cmake` or `termux_setup_meson` inside the subshell after clearing the NDK variables.

### Shell completions

Check whether the release archive ships completions or whether the CLI generates them (for example `foo completions bash`).

- For cross-builds where the binary generates completions, run a [host build](#host-builds-with-termux_pkg_hostbuild) (or host-target `cargo run` for Rust) inside a subshell so Android build variables stay intact.
- Install completions under `$TERMUX_PREFIX` using the actual command name (here `foo`):

| Shell | Install path under `$TERMUX_PREFIX`        |
| ----- | ------------------------------------------ |
| Bash  | `share/bash-completion/completions/foo`    |
| Fish  | `share/fish/vendor_completions.d/foo.fish` |
| Zsh   | `share/zsh/site-functions/_foo`            |

## Language ecosystems

### Rust

For standard Cargo binaries, check whether the [default install step](build-functions.md#choose-the-smallest-override) works after calling `termux_setup_rust`. Use custom `termux_step_make` and `termux_step_make_install` functions when the package needs extra build steps or files:

```bash
termux_step_make() {
	termux_setup_rust
	cargo build --jobs "$TERMUX_PKG_MAKE_PROCESSES" --target "$CARGO_TARGET_NAME" --release
}

termux_step_make_install() {
	install -Dm755 "target/${CARGO_TARGET_NAME}/release/mybinary" "$TERMUX_PREFIX/bin/mybinary"
}
```

Common Rust porting notes:

- **Never patch the shared Cargo cache.** `cargo fetch` writes to a shared cache. Instead, run `cargo vendor`, point `Cargo.toml` at the vendored directory, check all versions of the crate in `Cargo.lock`, generate `*.vendor.diff` with [`scripts/savepatch`](patch-workflow.md), and [apply them after vendoring](termux-paths.md#applying-diff-files-manually).
- **`openssl-sys`.** Export `OPENSSL_DIR="$TERMUX_PREFIX" OPENSSL_LIB_DIR="$TERMUX_PREFIX/lib" OPENSSL_INCLUDE_DIR="$TERMUX_PREFIX/include"`.
- **`ring`.** Use an Android-compatible version or switch to `aws-lc-rs` if upstream supports it.
- **`cc` crate picks the wrong compiler.** Export target-specific variables, such as `CC_aarch64_linux_android="$CC" CXX_aarch64_linux_android="$CXX" AR_aarch64_linux_android="$AR"`.
- **`Cargo.lock` updates.** Update only the affected crate in the source repo and save the change as a patch.
- **Shared memory crates.** Check [POSIX shared memory](porting-problems.md#posix-shared-memory) and [`memfd_create` on Android](porting-problems.md#memfd_create-on-android).

#### Rust alignment assertions on `i686`

On `i686-linux-android`, an `f64` is 8 bytes wide but has only 4-byte alignment. If `const_assert_eq!` fails on `i686`, check the struct layout. For types whose alignment should match `f64`, compare against `core::mem::align_of::<f64>()` instead of a hardcoded `8` (keep `size_of` checks and stricter explicit alignments intact). Test on both `i686` and a 64-bit target.

### Go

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

Common Go porting notes:

- **Bypassing upstream Makefiles.** Preserve code generation steps and version `-ldflags`. Release tarballs lack `.git`, so pass the version/revision variables directly (or use a pinned Git source if Git metadata is required) and verify `foo --version`.
- **Keep CGo enabled when possible.** Pure static Go binaries (`CGO_ENABLED=0`) can fail on Google Play Termux builds even if they work on F-Droid builds. If upstream sets `CGO_ENABLED=0`, inspect the binary with `file` and test on supported Termux variants.
- **CGo flags.** `export CGO_CFLAGS="$CFLAGS" CGO_LDFLAGS="$LDFLAGS" CGO_ENABLED=1`.
- **`os/user` needing `/etc/passwd`.** Fall back to `os.Getenv("HOME")` or try `-tags android`.
- **DNS resolution failures.** Try `export GOFLAGS="-tags netgo"`.

### Python packages from PyPI

Before creating a dedicated Termux recipe for a PyPI package, ask the user to test on-device installation:

1. Try `pip install NAME`.
2. If that fails, install its build dependencies and try `pip install --no-build-isolation NAME`, then verify the module imports or runs.
3. If both fail (or if on-device compilation is prohibitively slow), record the errors or build time and device details for the PR justification.

For packaged Python apps:

- Use the [Python dependency variables](build-variables.md#language-and-framework-variables) (`TERMUX_PKG_PYTHON_*`) for unmodified pip modules instead of writing custom `postinst` pip commands (check the builder's generated `postinst` first).
- Separate host-side build imports from device runtime imports.
- When a package uses distribution aliases, verify each installed `METADATA` file has the expected distribution name.

### Python C and C++ extensions

```bash
TERMUX_PKG_BUILD_DEPENDS="python-cross-compilation-scripts, python-pip"

termux_step_make() {
	pip install --no-deps --no-build-isolation --target="$TERMUX_PKG_BUILDDIR/pip-target" "$TERMUX_PKG_SRCDIR"
}
```

- Use the builder's `pip` wrapper so the recipe works in both cross-builds and on-device builds.
- Fix hardcoded paths in `setup.py` with a [source patch](patch-workflow.md).
- For GLib extensions, call `termux_setup_glib_cross_pkg_config_wrapper` so `PKG_CONFIG_LIBDIR` points at the right files.

### Haskell and Cabal

Prefer versioned Hackage archives. If a Haskell dependency requires a patch, unpack that exact version locally, [apply the `.diff` manually](termux-paths.md#applying-diff-files-manually), and register its directory under `packages:` in `cabal.project.local`. Inspect the Cabal build plan to verify it selects the patched local copy.
