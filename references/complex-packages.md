# Complex Package Patterns

## Git Submodules

When upstream uses git submodules, use `git+https://` as the source URL and handle
submodule initialization in `termux_step_post_get_source`:

```bash
TERMUX_PKG_SRCURL="git+https://github.com/foo/bar"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"

termux_step_post_get_source() {
    git submodule update --init --recursive
}
```

If only specific submodules are needed (common for large projects):
```bash
termux_step_post_get_source() {
    git submodule update --init -- third_party/libfoo third_party/libbar
}
```

If a submodule URL uses SSH (blocks in the builder), rewrite it:
```bash
termux_step_post_get_source() {
    git config submodule.third_party/foo.url https://github.com/foo/foo.git
    git submodule update --init -- third_party/foo
}
```

---

## Host Builds (`TERMUX_PKG_HOSTBUILD`)

Some packages contain tools that must run on the **build host** (x86_64) during
the build — code generators, protocol compilers, test runners that generate headers.

```bash
TERMUX_PKG_HOSTBUILD=true

termux_step_host_build() {
    # Runs in $TERMUX_PKG_HOSTBUILD_DIR with the HOST toolchain
    cd "$TERMUX_PKG_SRCDIR"
    ./configure
    make -j${TERMUX_PKG_MAKE_PROCESSES} mytool
    # The host-built binary is then available for the cross-build step
}

termux_step_pre_configure() {
    # Tell the cross-build where to find the host tool
    export MY_TOOL="$TERMUX_PKG_HOSTBUILD_DIR/mytool"
}
```

Common cases requiring host builds:
- `wayland-scanner` (used by Wayland protocol packages)
- `gdbus-codegen`, `glib-genmarshal`, `glib-compile-schemas` — covered by `glib-cross`
- Custom code generators that produce C headers from `.proto`, `.xml`, `.y` files
- `kconfig_compiler_kf6` — covered by `kf6-kconfig-cross-tools`

**Before writing a host build:** check if a `*-cross-tools` or `*-cross` package already
exists in Termux for the tool you need. Many are already packaged.

---

## Host Build with Ubuntu Packages (`termux_download_ubuntu_packages`)

Some packages need host-side tools or libraries (Lua, ImageMagick, xcb headers, etc.)
that are **not** available inside the package-builder Docker image. The solution is to
download Ubuntu `.deb` packages into a fake rootfs directory during `termux_step_host_build`
and point the host build at that rootfs.

### The full pattern

```bash
TERMUX_PKG_HOSTBUILD=true

# Helper: set all env vars so both host build and cross build find the rootfs.
# Define this as a function so you can call it from BOTH termux_step_host_build
# AND termux_step_pre_configure without duplicating code.
_load_ubuntu_packages() {
    export HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"
    export LD_LIBRARY_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu"
    LD_LIBRARY_PATH+=":${HOSTBUILD_ROOTFS}/usr/lib"
    export PATH="${HOSTBUILD_ROOTFS}/usr/bin:$PATH"
    # Add any other env vars the package needs (LUA_PATH, MAGICK_CODER_MODULE_PATH, etc.)
}

termux_step_host_build() {
    # Skip entirely when building on-device — no host build needed there.
    if [[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]]; then
        return
    fi

    local -a ubuntu_packages=(
        "libfoo-dev"
        "libbar0"
        "libbaz1"
        # List every .deb the host build needs, including transitive dependencies.
        # Find the full list by attempting the build and noting what's missing,
        # or by running `apt-cache depends --recurse <package>` on Ubuntu.
    )

    # Downloads and extracts all .deb files into:
    # $TERMUX_PKG_HOSTBUILD_DIR/ubuntu_packages/
    termux_download_ubuntu_packages "${ubuntu_packages[@]}"

    local HOSTBUILD_ROOTFS="${TERMUX_PKG_HOSTBUILD_DIR}/ubuntu_packages"

    # Fix .pc files — they hardcode /usr, make them point into the rootfs instead.
    find "${HOSTBUILD_ROOTFS}" -type f -name '*.pc' | \
        xargs -n 1 sed -i -e "s|/usr|${HOSTBUILD_ROOTFS}/usr|g"

    # Fix broken symlinks — Ubuntu .debs use relative symlinks that break
    # when extracted outside of a real root filesystem.
    find "${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu" -xtype l \
        -exec sh -c 'ln -snvf /usr/lib/x86_64-linux-gnu/$(readlink "$1") "$1"' sh {} \;

    _load_ubuntu_packages

    # Reset cross-compilation toolchain variables so the host build uses the
    # system compiler, not the Android NDK cross-compiler.
    AR=; CC=; CFLAGS=; CPPFLAGS=; CXX=; CXXFLAGS=; LD=; LDFLAGS=; PKG_CONFIG=; STRIP=

    # Now run the actual host build (cmake/meson/make as appropriate).
    # Point PKG_CONFIG_PATH and CFLAGS at the rootfs, not at Termux libs.
    export PKG_CONFIG_PATH="${HOSTBUILD_ROOTFS}/usr/lib/x86_64-linux-gnu/pkgconfig"
    export CFLAGS="-I${HOSTBUILD_ROOTFS}/usr/include"

    cmake \
        -G Ninja \
        -S "${TERMUX_PKG_SRCDIR}" \
        -DCMAKE_PREFIX_PATH="${HOSTBUILD_ROOTFS}/usr" \
        -DCMAKE_INSTALL_PREFIX="${HOSTBUILD_ROOTFS}/usr"
    ninja -j "${TERMUX_PKG_MAKE_PROCESSES}" install

    unset PKG_CONFIG_PATH CFLAGS
}

termux_step_pre_configure() {
    # Make the cross-build find any runtime tools installed into the rootfs
    # (e.g. a code generator built during host build).
    if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
        _load_ubuntu_packages
        export PATH="$TERMUX_PKG_HOSTBUILD_DIR:$PATH"
    fi
}
```

### Key rules

**Always define `_load_ubuntu_packages` as a separate function.**
You need the same env vars in both `termux_step_host_build` (to run the host tools)
and `termux_step_pre_configure` (so the cross-build can find any generated artifacts).
Putting it in one function avoids drift.

**Always clear the NDK toolchain variables before the host build.**
The builder exports `CC`, `CXX`, `AR`, `LDFLAGS`, etc. pointing at the Android NDK.
If you don't clear them, host tools will be compiled for ARM instead of x86_64:
```bash
AR=; CC=; CFLAGS=; CPPFLAGS=; CXX=; CXXFLAGS=; LD=; LDFLAGS=; PKG_CONFIG=; STRIP=
```
If you call `termux_setup_meson` or `termux_setup_cmake` inside the host build, do it
**after** clearing these variables, and unset them again afterward if needed.

**Always fix `.pc` files and symlinks after extracting Ubuntu debs.**
`termux_download_ubuntu_packages` extracts the debs but does not relocate them — all
`.pc` files still say `prefix=/usr`. The `sed` + `find` lines above are mandatory for
pkg-config to work correctly from the fake rootfs.

**Skipping on-device builds.**
Always add this guard at the top of `termux_step_host_build` — on-device builds don't
have Docker and can't run `termux_download_ubuntu_packages`:
```bash
if [[ "$TERMUX_ON_DEVICE_BUILD" == "true" ]]; then
    return
fi
```

**Finding the right Ubuntu package names.**
The package names must match what is in Ubuntu's current APT repos (Ubuntu Noble / 24.04
is used inside the builder). If a package name has changed (e.g. `libjxr0t64` instead of
`libjxr0`), check https://packages.ubuntu.com or run `apt-cache show <name>` inside the
builder image.

**Including transitive dependencies.**
Unlike `apt install`, `termux_download_ubuntu_packages` does **not** automatically pull in
dependencies. You must list every required `.deb` explicitly, including shared libraries
that the main package depends on at runtime. Start with the obvious packages, attempt the
build, and add whatever `ldd` or linker errors complain about.

### Real example: awesome window manager

The `awesome` package needs Lua 5.4, ImageMagick, and a large set of xcb/xkb headers
available on the host to generate documentation and icon assets during the build. None
of these are in the builder image, so they are downloaded as Ubuntu debs. See the
[awesome build.sh](https://github.com/termux/termux-packages/tree/master/x11-packages/awesome/)
in the termux-packages repo for the full working example of this pattern.

---

## Vendored / Bundled Libraries

Some packages bundle copies of libraries (in `third_party/`, `vendor/`, `external/`,
`subprojects/` directories). Strategy:

### Option A — Use the Termux package (preferred)

Tell the build system to use the system library instead of the vendored one:

**CMake:**
```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DUSE_SYSTEM_ZLIB=ON
-DUSE_BUNDLED_LIBFOO=OFF
"
```

**Meson:**
```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Duse_system_libs=true
"
# Or per-library:
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Dzlib=system
-Dlibfoo=system
"
```

**Autotools:**
```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
--with-system-zlib
--without-bundled-libfoo
"
```

### Option B — Delete the vendored copy

If the build system doesn't have an option to disable a vendored library, delete it
so the build fails fast on the bundled copy and falls through to the system one:

```bash
termux_step_post_get_source() {
    rm -rf third_party/zlib
}
```

### Option C — Keep the vendored copy

Only when the bundled version is heavily patched or the API differs significantly
from the system version. In this case, make sure the vendored copy builds correctly
under the NDK (it may need its own Bionic fixes).

---

## Autotools Packages

Autotools packages are handled automatically by the build system, but often need
extra help:

### Basic setup
```bash
# Usually no special setup needed — the builder calls:
# ./configure --host=$TERMUX_HOST_PLATFORM --prefix=$TERMUX_PREFIX ...
# Pass extra flags via:
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
--disable-nls
--disable-rpath
--enable-shared
--disable-static
"
```

### `configure` checks that fail on Bionic

The `AC_FUNC_*` and `AC_CHECK_*` macros often can't detect Bionic capabilities
correctly during cross-compilation. Override them via cache variables:

```bash
termux_step_pre_configure() {
    export ac_cv_func_malloc_0_nonnull=yes
    export ac_cv_func_realloc_0_nonnull=yes
    export ac_cv_func_mmap_fixed_mapped=yes
    export ac_cv_func_getpgrp_void=yes
    export ac_cv_func_setpgrp_void=yes
    export gl_cv_func_working_mkstemp=yes
}
```

### `libtool` shared library issues

If libtool refuses to build shared libraries for Android:
```bash
termux_step_pre_configure() {
    # Force libtool to build shared libs
    sed -i 's/^allow_undefined_flag=.*/allow_undefined_flag=/' \
        "$TERMUX_PKG_SRCDIR/libtool.m4" 2>/dev/null || true
}

termux_step_post_configure() {
    # Also patch the generated libtool script
    sed -i 's/^allow_undefined_flag=.*/allow_undefined_flag=/' libtool
}
```

### `autoreconf` needed

If upstream `configure` is missing or outdated:
```bash
termux_step_post_get_source() {
    autoreconf -fi
}
```

---

## Rust Packages

```bash
TERMUX_PKG_BUILD_DEPENDS="rust"  # only if cargo is a build dep, not runtime

termux_step_make() {
    termux_setup_rust
    cargo build --jobs "$TERMUX_PKG_MAKE_PROCESSES" \
        --target "$CARGO_TARGET_NAME" \
        --release
}

termux_step_make_install() {
    install -Dm755 "target/${CARGO_TARGET_NAME}/release/mybinary" \
        "$TERMUX_PREFIX/bin/mybinary"
}
```

### Common Rust porting issues

**`openssl-sys` fails to find OpenSSL:**
```bash
termux_step_pre_configure() {
    export OPENSSL_DIR="$TERMUX_PREFIX"
    export OPENSSL_LIB_DIR="$TERMUX_PREFIX/lib"
    export OPENSSL_INCLUDE_DIR="$TERMUX_PREFIX/include"
}
```

**`ring` crate fails to compile:**
`ring` bundles assembly that may not support the Android target. Pin to a version
that supports Android or patch `Cargo.toml` to use `aws-lc-rs` instead.

**`cc` crate picks wrong compiler:**
```bash
termux_step_pre_configure() {
    export CC_aarch64_linux_android="$CC"
    export CXX_aarch64_linux_android="$CXX"
    export AR_aarch64_linux_android="$AR"
}
```
Replace `aarch64` with the target arch as needed.

**Cargo.lock conflicts:**
```bash
termux_step_post_get_source() {
    cargo update --manifest-path Cargo.toml
}
```

---

## Go Packages

```bash
termux_step_make() {
    termux_setup_golang
    export GOPATH="$TERMUX_PKG_BUILDDIR/go"
    go build -v -o "$TERMUX_PKG_BUILDDIR/mybinary" ./cmd/mybinary
}

termux_step_make_install() {
    install -Dm755 "$TERMUX_PKG_BUILDDIR/mybinary" "$TERMUX_PREFIX/bin/mybinary"
}
```

### Common Go porting issues

**CGo with Bionic headers:**
```bash
termux_step_pre_configure() {
    export CGO_CFLAGS="$CFLAGS"
    export CGO_LDFLAGS="$LDFLAGS"
    export CGO_ENABLED=1
}
```

**`os/user` package fails (no `/etc/passwd` on Android):**
Patch the Go source to use `os.Getenv("HOME")` instead of `user.Current()`, or
build with `-tags android` if upstream supports it.

**Missing `net` package DNS resolver:**
```bash
# Force pure-Go DNS resolver (avoids CGo /etc/resolv.conf lookup)
export GOFLAGS="-tags netgo"
```

---

## Python Extension Packages (C/C++)

```bash
TERMUX_PKG_BUILD_DEPENDS="python-pip, python-cross-compilation-scripts"

termux_step_make() {
    pip install --no-deps --no-build-isolation \
        --target="$TERMUX_PKG_BUILDDIR/pip-target" \
        "$TERMUX_PKG_SRCDIR"
}
```

### When `setup.py` hardcodes paths

```bash
termux_step_pre_configure() {
    # Override prefix in setup.py
    sed -i "s|/usr|$TERMUX_PREFIX|g" setup.py
}
```

### When a Python package requires native headers

Add the relevant `-dev` package to `TERMUX_PKG_BUILD_DEPENDS` and ensure
`PKG_CONFIG_LIBDIR` is set correctly (usually handled by `termux_setup_glib_cross_pkg_config_wrapper`
for GLib-based packages).

---

## Packages with Meson Wrap Dependencies

Meson's `subprojects/` system downloads additional sources during configure. This
fails inside the builder (no internet after source download). Handle it:

### Option A — Disable the wrap (use system library)
```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
--wrap-mode=nodownload
-Dfoo=system
"
TERMUX_PKG_DEPENDS+=" libfoo"
```

### Option B — Pre-download the wrap source

```bash
TERMUX_PKG_SRCURL=(
    "https://gitlab.gnome.org/foo/bar/archive/v1.0.tar.gz"
    "https://github.com/dep/baz/archive/v2.0.tar.gz"
)
TERMUX_PKG_SHA256=(
    "abc123..."
    "def456..."
)

termux_step_post_get_source() {
    # Move the second source into subprojects/
    mkdir -p subprojects/packagefiles
    mv "$TERMUX_PKG_CACHEDIR/baz-v2.0.tar.gz" subprojects/
    # Meson will find it without downloading
}
```

---

## Packages That Require Android API > 24

The default API level is 24. Some functions only appear at higher levels:

| Symbol | Minimum API |
|--------|-------------|
| `posix_spawn` | 28 |
| `pthread_getname_np` | 26 |
| `getifaddrs`, `freeifaddrs` | 24 (but buggy before 28) |
| `reallocarray` | 29 |
| `timespec_get` | 29 |
| `sendfile` (full) | 21 |
| `mallinfo2` | 31 |
| `pthread_barrierattr_*` | 24 |

To raise the API level for a package that genuinely needs it:
```bash
TERMUX_PKG_API_LEVEL=28
```

Only raise when necessary — it reduces the number of Android versions the package
supports. If a function can be stubbed or worked around, prefer that instead.

---

## Packages with Complex Patch Sets

When a package needs many patches, keep them strictly ordered and named:

```
0001-termux-fix-glob-bionic.patch
0002-termux-disable-udev.patch
0003-termux-disable-systemd.patch
0004-termux-fix-hardcoded-paths.patch
0005-termux-disable-polkit.patch
0006-termux-fix-atomic-operations.patch
```

Use `savepatch` for each commit. If patches conflict with each other during rebase
(e.g., when upgrading the package version), use `git rebase` with `--onto` to
replay them cleanly, then re-run `savepatch` for the updated commits.

When upstream merges a fix from your patch set, drop that patch and renumber:
```bash
# Renumber patches after dropping 0002:
for f in patches/0003-* patches/0004-* patches/0005-*; do
    num=$(echo "$f" | grep -o '^patches/[0-9]*' | grep -o '[0-9]*')
    new=$((10#$num - 1))
    mv "$f" "${f/$num/$(printf '%04d' $new)}"
done
```

---

## When It Seems Impossible

If a package refuses to build no matter what, escalate through these steps in order:

1. **Check existing Termux ports of similar packages** — search x11-packages and packages
   for anything that imports the same problematic library. Copy their fix verbatim.

2. **Check upstream Android/NDK issues** — search the package's issue tracker for
   "android", "termux", "NDK". Many packages have landed Android fixes that just need
   backporting.

3. **Isolate the failing translation unit** — narrow down which `.c` / `.cpp` file
   fails and why. Sometimes it's one file using a non-Bionic extension; wrapping it in
   `#ifdef __ANDROID__` is enough.

4. **Stub the missing function** — if a POSIX function is missing from Bionic, provide
   a minimal stub in a new `.c` file and link it in. Many such stubs already exist in
   `libandroid-support`.

5. **Disable the feature, not the package** — almost every feature that "requires" udev,
   D-Bus, logind, or a kernel interface can be made optional. It's better to ship the
   package with that feature disabled than not ship it at all.

6. **Use proot** — if the package absolutely needs to exec something as a different user
   or needs a fake root filesystem layout, `termux_setup_proot` can help at runtime.

7. **Pre-build binaries for the problematic sub-tool** — if only one host tool in the
   build pipeline refuses to cross-compile, build it natively on an ARM64 Linux machine
   and commit the binary to the package folder as a bootstrap artifact.
