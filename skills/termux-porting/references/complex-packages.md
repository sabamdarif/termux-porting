# Complex Package Patterns

## Git Submodules

`git+https://` source + init in `termux_step_post_get_source`:

```bash
TERMUX_PKG_SRCURL="git+https://github.com/foo/bar"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
termux_step_post_get_source() {
    git submodule update --init --recursive   # or: --init -- third_party/libfoo
}
```

SSH submodule URL (blocks in builder) → rewrite first:

```bash
git config submodule.third_party/foo.url https://github.com/foo/foo.git
git submodule update --init -- third_party/foo
```

## Host Builds (`TERMUX_PKG_HOSTBUILD`)

For tools that must run on the x86_64 host during build (code/proto generators, header gen).
**First check if a `*-cross-tools`/`*-cross` package already exists** — many do
(`wayland-scanner`; `gdbus-codegen`/`glib-genmarshal`/`glib-compile-schemas` via `glib-cross`;
`kconfig_compiler_kf6` via `kf6-kconfig-cross-tools`).

```bash
TERMUX_PKG_HOSTBUILD=true
termux_step_host_build() {
    cd "$TERMUX_PKG_SRCDIR"
    ./configure && make -j${TERMUX_PKG_MAKE_PROCESSES} mytool
}
termux_step_pre_configure() {
    export MY_TOOL="$TERMUX_PKG_HOSTBUILD_DIR/mytool"
}
```

## Host Build with Ubuntu Packages (`termux_download_ubuntu_packages`)

When host tools/libs aren't in the builder image, download Ubuntu `.deb`s into a fake rootfs.

```bash
TERMUX_PKG_HOSTBUILD=true

# Shared env — call from BOTH host_build and pre_configure to avoid drift.
_load_ubuntu_packages() {
    export HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"
    export LD_LIBRARY_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu:${HOSTBUILD_ROOTFS}/usr/lib"
    export PATH="${HOSTBUILD_ROOTFS}/usr/bin:$PATH"
}

termux_step_host_build() {
    [[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]] && return   # on-device has no Docker
    local -a ubuntu_packages=( "libfoo-dev" "libbar0" )   # list EVERY .deb incl. transitive
    termux_download_ubuntu_packages "${ubuntu_packages[@]}"
    local HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"

    # Mandatory: .pc files hardcode /usr; symlinks are relative and break.
    find "${HOSTBUILD_ROOTFS}" -type f -name '*.pc' | xargs -n1 sed -i -e "s|/usr|${HOSTBUILD_ROOTFS}/usr|g"
    find "${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu" -xtype l \
        -exec sh -c 'ln -snvf /usr/lib/x86_64-linux-gnu/$(readlink "$1") "$1"' sh {} \;

    _load_ubuntu_packages
    AR=; CC=; CFLAGS=; CPPFLAGS=; CXX=; CXXFLAGS=; LD=; LDFLAGS=; PKG_CONFIG=; STRIP=  # drop NDK toolchain
    export PKG_CONFIG_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu/pkgconfig"
    export CFLAGS="-I${HOSTBUILD_ROOTFS}/usr/include"
    cmake -G Ninja -S "${TERMUX_PKG_SRCDIR}" \
        -DCMAKE_PREFIX_PATH="${HOSTBUILD_ROOTFS}/usr" -DCMAKE_INSTALL_PREFIX="${HOSTBUILD_ROOTFS}/usr"
    ninja -j "${TERMUX_PKG_MAKE_PROCESSES}" install
    unset PKG_CONFIG_PATH CFLAGS
}

termux_step_pre_configure() {
    if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
        _load_ubuntu_packages
        export PATH="$TERMUX_PKG_HOSTBUILD_DIR:$PATH"
    fi
}
```

Rules: clear NDK vars before host build (else tools compile for ARM); if you call
`termux_setup_meson/cmake` inside host build, do it after clearing; fix `.pc`/symlinks after
extract; Ubuntu names must match Noble/24.04 (check packages.ubuntu.com or `apt-cache show`);
list transitive deps explicitly — add whatever `ldd`/linker errors report. Working example:
`x11-packages/awesome/`.

## Vendored / Bundled Libraries

**A — use system lib (preferred):**

```bash
# CMake:      -DUSE_SYSTEM_ZLIB=ON -DUSE_BUNDLED_LIBFOO=OFF
# Meson:      -Dzlib=system   (or -Duse_system_libs=true)
# Autotools:  --with-system-zlib --without-bundled-libfoo
```

**B — delete vendored copy** (no disable option):

```bash
termux_step_post_get_source() { rm -rf third_party/zlib; }
```

**C — keep it** only if heavily patched/divergent; then it needs its own Bionic fixes.

## Autotools

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="--disable-nls --disable-rpath --enable-shared --disable-static"
```

Cross-compile `configure` checks that misfire on Bionic → override via cache vars:

```bash
termux_step_pre_configure() {
    export ac_cv_func_malloc_0_nonnull=yes ac_cv_func_realloc_0_nonnull=yes
    export ac_cv_func_mmap_fixed_mapped=yes gl_cv_func_working_mkstemp=yes
}
```

libtool won't build shared libs:

```bash
termux_step_pre_configure()  { sed -i 's/^allow_undefined_flag=.*/allow_undefined_flag=/' "$TERMUX_PKG_SRCDIR/libtool.m4" 2>/dev/null || true; }
termux_step_post_configure() { sed -i 's/^allow_undefined_flag=.*/allow_undefined_flag=/' libtool; }
```

Missing/outdated `configure`: `termux_step_post_get_source() { autoreconf -fi; }`

## Rust

```bash
termux_step_make() {
    termux_setup_rust
    cargo build --jobs "$TERMUX_PKG_MAKE_PROCESSES" --target "$CARGO_TARGET_NAME" --release
}
termux_step_make_install() {
    install -Dm755 "target/${CARGO_TARGET_NAME}/release/mybinary" "$TERMUX_PREFIX/bin/mybinary"
}
```

Issues:

- `openssl-sys` → `export OPENSSL_DIR=$TERMUX_PREFIX OPENSSL_LIB_DIR=$TERMUX_PREFIX/lib OPENSSL_INCLUDE_DIR=$TERMUX_PREFIX/include`
- `ring` → pin an Android-supporting version or swap to `aws-lc-rs`
- `cc` picks wrong compiler → `export CC_aarch64_linux_android="$CC" CXX_aarch64_linux_android="$CXX" AR_aarch64_linux_android="$AR"`
- Cargo.lock conflicts → `termux_step_post_get_source() { cargo update --manifest-path Cargo.toml; }`

## Go

```bash
termux_step_make() {
    termux_setup_golang
    export GOPATH="$TERMUX_PKG_BUILDDIR/go"
    go build -v -o "$TERMUX_PKG_BUILDDIR/mybinary" ./cmd/mybinary
}
```

Issues:

- CGo → `export CGO_CFLAGS="$CFLAGS" CGO_LDFLAGS="$LDFLAGS" CGO_ENABLED=1`
- `os/user` (no `/etc/passwd`) → patch to `os.Getenv("HOME")` or build `-tags android`
- DNS resolver → `export GOFLAGS="-tags netgo"`

## Python C/C++ Extensions

```bash
TERMUX_PKG_BUILD_DEPENDS="python-pip, python-cross-compilation-scripts"
termux_step_make() {
    pip install --no-deps --no-build-isolation --target="$TERMUX_PKG_BUILDDIR/pip-target" "$TERMUX_PKG_SRCDIR"
}
```

`setup.py` hardcodes paths → `sed -i "s|/usr|$TERMUX_PREFIX|g" setup.py` in pre_configure.
Needs native headers → add the `-dev` build dep; GLib packages get `PKG_CONFIG_LIBDIR` from
`termux_setup_glib_cross_pkg_config_wrapper`.

## Meson Wrap Dependencies

`subprojects/` downloads at configure time — fails (no internet post-source).
**A — disable wrap, use system lib:**

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="--wrap-mode=nodownload -Dfoo=system"
TERMUX_PKG_DEPENDS+=" libfoo"
```

**B — pre-download the wrap source:**

```bash
TERMUX_PKG_SRCURL=( "https://.../bar/v1.0.tar.gz" "https://.../baz/v2.0.tar.gz" )
TERMUX_PKG_SHA256=( "abc123..." "def456..." )
termux_step_post_get_source() {
    mkdir -p subprojects/packagefiles
    mv "$TERMUX_PKG_CACHEDIR/baz-v2.0.tar.gz" subprojects/
}
```

## Android API > 24

Default is 24. Raise only when needed (reduces supported Android versions); prefer stubbing.

```bash
TERMUX_PKG_API_LEVEL=28
```

| Symbol                                              | Min API        |
| --------------------------------------------------- | -------------- |
| `sendfile` (full)                                   | 21             |
| `getifaddrs`/`freeifaddrs`, `pthread_barrierattr_*` | 24 (buggy <28) |
| `pthread_getname_np`                                | 26             |
| `posix_spawn`                                       | 28             |
| `reallocarray`, `timespec_get`                      | 29             |
| `mallinfo2`                                         | 31             |

## Complex Patch Sets

Strictly ordered, `savepatch` per commit:

```
0001-termux-fix-glob-bionic.patch
0002-termux-disable-udev.patch
0003-termux-fix-hardcoded-paths.patch
```

Patches conflict on version bump → `git rebase --onto` to replay, then re-`savepatch`.
Upstream merged a fix → drop that patch, renumber:

```bash
for f in patches/0003-* patches/0004-*; do
    num=$(echo "$f" | grep -o '[0-9]\+' | head -1)
    mv "$f" "${f/$num/$(printf '%04d' $((10#$num - 1)))}"
done
```

## When It Seems Impossible

Escalate in order:

1. Copy the fix from an existing Termux port using the same problem library.
2. Search upstream issues for "android"/"termux"/"NDK" — backport landed fixes.
3. Isolate the failing `.c`/`.cpp`; wrap non-Bionic bits in `#ifdef __ANDROID__`.
4. Stub the missing POSIX function (many live in `libandroid-support`).
5. Disable the feature (udev/D-Bus/logind/kernel iface), not the package.
6. `termux_setup_proot` for runtime fake-root/user needs.
7. Pre-build the one stubborn host tool natively on ARM64, commit it as a bootstrap artifact.
