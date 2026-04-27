# Chromium / Electron App Porting

Chromium-based apps (Chromium browser, Electron apps like VS Code / code-oss, etc.)
require compiling a full Chromium engine. This is the most complex porting scenario
in Termux due to Chromium's massive codebase and long build times.

**Credit:** This entire approach was pioneered by [@licy183](https://github.com/licy183)
who ported Chromium and code-oss to Termux. Study their work as the canonical reference:
- https://github.com/termux/termux-packages/tree/master/x11-packages/chromium-host-tools
- https://github.com/termux/termux-packages/tree/master/x11-packages/chromium

---

## Why Three Separate Packages

Chromium takes **6+ hours** to build. GitHub Actions has a **6-hour hard limit** per
workflow run. A single `build.sh` is impossible.

The solution is to split the build into three packages built in sequence:

```
Package 1: chromium-host-tools
  → Builds: V8 snapshot tools, code generators, SwiftShader, PDFium
  → Output: $TERMUX_PREFIX/opt/chromium-host-tools/
  → Build time: ~3–4 hours

Package 2: chromium  (depends on chromium-host-tools)
  → Builds: the actual chrome binary, using prebuilt tools from Package 1
  → Output: $TERMUX_PREFIX/lib/chromium/
  → Build time: ~4–5 hours

Package 3: your-electron-app  (depends on chromium or electron)
  → Builds: the app layer on top of the compiled Chromium/Electron engine
  → Build time: varies
```

Each package fits within the 6-hour limit because it only does part of the work.

---

## Package 1 — `chromium-host-tools`

### What it builds

Host-side (x86_64) tools that Chromium's build system needs to run during the
cross-compilation of the actual `chrome` binary:

- **V8 tools:** `mksnapshot`, `torque`, `bytecode_builtins_list_generator`,
  `gen-regexp-special-case` — generate V8 snapshots and bytecode
- **Host generators:** `make_top_domain_list_variables`, `generate_colors_info`,
  `character_data_generator`, `root_store_tool`, `transport_security_state_generator`,
  `top_domain_generator`
- **SwiftShader** — software Vulkan renderer (`.so` + ICD JSON)
- **PDFium** — compiled as a static library (`libpdfium.a`)
- **V8 snapshot data:** `snapshot_blob.bin`, `v8_context_snapshot.bin`

All outputs go to `$TERMUX_PREFIX/opt/chromium-host-tools/`.

### Key `build.sh` variables

```bash
TERMUX_PKG_HOSTBUILD=true
TERMUX_PKG_NO_STRIP=true
TERMUX_PKG_NO_ELF_CLEANER=true
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
```

### Patch organization

Chromium-host-tools maintains three patch directories applied in `termux_step_post_get_source`:

```
cr-patches/      — Chromium-specific Termux/Android/Bionic fixes (1000+ series)
                   Compiler patches (0xxx), Chromium core (1xxx), V8 (15xx),
                   ANGLE (16xx), SwiftShader (17xx), third-party libs (20xx), etc.
cxx-patches/     — C++23 compatibility fixes for base, chrome, blink, mojo, etc.
jumbo-patches/   — Unified/jumbo build fixes (group-base, net, v8, blink, etc.)
```

Apply all three in order:
```bash
termux_step_post_get_source() {
    for dir in cxx-patches cr-patches jumbo-patches; do
        for f in $(find "$TERMUX_PKG_BUILDER_DIR/$dir" -maxdepth 1 \
                       -type f -name '*.patch' | sort); do
            echo "Applying patch: $(basename $f)"
            patch -p1 --silent < "$f"
        done
    done

    # Replace vendored libs with system ones where possible
    python3 build/linux/unbundle/replace_gn_files.py \
        --system-libraries fontconfig

    # Free up disk space — the tarball is huge
    rm -f "$TERMUX_PKG_CACHEDIR/chromium-$TERMUX_PKG_VERSION-lite.tar.xz"
}
```

### Custom GN toolchain templates

Chromium uses GN (not CMake/Meson). A custom toolchain is required to point GN at
the NDK cross-compiler for the target and the host clang for host tools.

Two template files live in `toolchain-template/`:

**`host-toolchain.gn.in`** — host (x86_64) toolchain, used by both packages:
```gn
import("//build/config/sysroot.gni")
import("//build/toolchain/gcc_toolchain.gni")

gcc_toolchain("host") {
  cc  = "@HOST_CC@"
  cxx = "@HOST_CXX@"
  ld  = "@HOST_LD@"
  ar  = "@HOST_AR@"
  nm  = "@HOST_NM@"
  toolchain_args = {
    current_os     = "linux"
    current_cpu    = "x64"
    v8_current_cpu = "@V8_CURRENT_CPU@"
    is_clang       = @HOST_IS_CLANG@
    sysroot        = "@HOST_SYSROOT@"
  }
}
```

**`v8-toolchain.gn.in`** — V8 snapshot toolchain (only needed for 32-bit ARM target):
```gn
gcc_toolchain("@V8_TOOLCHAIN_NAME@") {
  cc  = "@V8_CC@"
  cxx = "@V8_CXX@"
  ld  = "@V8_LD@"
  ar  = "@V8_AR@"
  nm  = "@V8_NM@"
  toolchain_args = {
    current_os     = "linux"
    current_cpu    = "@V8_CURRENT_CPU@"
    v8_current_cpu = "@V8_V8_CURRENT_CPU@"
    is_clang       = @V8_IS_CLANG@
    sysroot        = "@V8_SYSROOT@"
  }
}
```

Placeholders are filled with `sed` during `termux_step_configure`.

### Merged sysroot pattern

Chromium needs a single sysroot containing both NDK headers/libs AND Termux-installed
library headers. Build it manually:

```bash
if [ ! -d "$TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH" ]; then
    mkdir -p $TERMUX_PKG_TMPDIR/sysroot/usr/{include,lib,bin}
    pushd $TERMUX_PKG_TMPDIR/sysroot

    # NDK headers and libs
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/* usr/include
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/$TERMUX_HOST_PLATFORM/* usr/include
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/$TERMUX_PKG_API_LEVEL/* usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_shared.so" usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_static.a" usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++abi.a" usr/lib/

    # Termux-installed libs (gtk3, pango, etc.)
    cp -Rf $TERMUX_PREFIX/include/* usr/include
    cp -Rf $TERMUX_PREFIX/lib/* usr/lib

    ln -sf /data ./data
    cp -Rf $TERMUX_PREFIX/bin/cups-config usr/bin/
    chmod +x usr/bin/cups-config

    popd
    mv $TERMUX_PKG_TMPDIR/sysroot $TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH
fi
```

### Dummy libraries pattern

Some Linux-standard libraries don't exist in Bionic or are handled differently.
Create dummy stubs so Chromium's build system finds them:

```bash
# librt — redirect to Bionic equivalents
echo "INPUT(-llog -liconv -landroid-shmem)" > "$TERMUX_PREFIX/lib/librt.so"

# libpthread and libresolv — empty archives (symbols are in libc on Android)
echo '!<arch>' > "$TERMUX_PREFIX/lib/libpthread.a"
echo '!<arch>' > "$TERMUX_PREFIX/lib/libresolv.a"

# libffi_pic — symlink to libffi (Chromium expects this name)
ln -sfr $TERMUX_PREFIX/lib/libffi.a $TERMUX_PREFIX/lib/libffi_pic.a
```

**Always clean these up in `termux_step_post_make_install`:**
```bash
termux_step_post_make_install() {
    rm $TERMUX_PREFIX/lib/lib{{pthread,resolv,ffi_pic}.a,rt.so}
}
```

### Key GN build args

Notable args used to make Chromium build on Termux (set in `args.gn`):

```gn
use_udev = false           # No udev on Android
use_ozone = true           # Use Ozone platform abstraction
ozone_platform = "x11"    # X11 via Termux:X11
ozone_platform_wayland = false  # TODO: enable when ready
ozone_platform_headless = true

use_allocator_shim = false
use_partition_alloc_as_malloc = false
use_qt5 = false
use_qt6 = false
use_alsa = false
use_pulseaudio = true
rtc_use_pipewire = false
use_vaapi = false

is_cfi = false             # Host clang doesn't support LTO/CFI well
use_thin_lto = false
use_jumbo_build = true     # Unified build — significantly reduces build time
pdf_is_complete_lib = true # PDFium as static lib
use_cxx23 = false          # NDK r29 doesn't support C++23 with Chromium yet

# Android target for Rust
custom_target_rust_abi_target = "$CARGO_TARGET_NAME"
```

### depot_tools setup

Chromium uses `depot_tools` (Google's build toolchain manager). Cache it:

```bash
export DEPOT_TOOLS_UPDATE=0
if [ ! -f "$TERMUX_PKG_CACHEDIR/.depot_tools-fetched" ]; then
    git clone https://chromium.googlesource.com/chromium/tools/depot_tools.git \
        $TERMUX_PKG_CACHEDIR/depot_tools
    touch "$TERMUX_PKG_CACHEDIR/.depot_tools-fetched"
fi
export PATH="$TERMUX_PKG_CACHEDIR/depot_tools:$PATH"
$TERMUX_PKG_CACHEDIR/depot_tools/ensure_bootstrap
```

### pkg-config isolation

Termux's `pkg-config` is a cross-compilation wrapper that points at device libs.
Chromium needs the **host** pkg-config for host tool compilation. Replace it:

```bash
# chromium-host-tools: use system pkg-config directly
rm -rf $TERMUX_PKG_CACHEDIR/host-pkg-config-bin
mkdir -p $TERMUX_PKG_CACHEDIR/host-pkg-config-bin
ln -s /usr/bin/pkg-config "$TERMUX_PKG_CACHEDIR/host-pkg-config-bin/pkg-config"
export PATH="$TERMUX_PKG_CACHEDIR/host-pkg-config-bin:$PATH"

# chromium (main package): extract the real host pkg-config from the wrapper
local _target_pkg_config=$(command -v pkg-config)
local _host_pkg_config="$(cat $_target_pkg_config | grep exec | awk '{print $2}')"
rm -rf $TERMUX_PKG_CACHEDIR/host-pkg-config-bin
mkdir -p $TERMUX_PKG_CACHEDIR/host-pkg-config-bin
ln -s $_host_pkg_config "$TERMUX_PKG_CACHEDIR/host-pkg-config-bin/pkg-config"
export PATH="$TERMUX_PKG_CACHEDIR/host-pkg-config-bin:$PATH"
```

---

## Package 2 — `chromium` (main package)

### What it builds on top of chromium-host-tools

- The `chrome` binary (cross-compiled for ARM64/ARM/x86_64)
- `chrome_crashpad_handler`, `headless_shell`, `chromedriver`
- All resource paks, locales, angle libs, vulkan libs, ffmpeg

### Key differences from chromium-host-tools

**Depends on prebuilt host tools:**
```bash
TERMUX_PKG_BUILD_DEPENDS="chromium-host-tools, libffi-static"
```

**Patches are shared** — `chromium` reads patches from `../chromium-host-tools/`:
```bash
termux_step_post_get_source() {
    for dir in cxx-patches cr-patches jumbo-patches; do
        for f in $(find "$TERMUX_PKG_BUILDER_DIR/../chromium-host-tools/$dir" \
                       -maxdepth 1 -type f -name '*.patch' | sort); do
            patch -p1 --silent < "$f"
        done
    done
    # Plus its own extra patches (9001-use-prebuilt-snapshot, etc.)
}
```

**Version guard** — both packages must be the same Chromium version:
```bash
termux_step_post_get_source() {
    local version_tools=$(. $TERMUX_SCRIPTDIR/x11-packages/chromium-host-tools/build.sh
                          echo ${TERMUX_PKG_VERSION})
    if [ "${version_tools}" != "${TERMUX_PKG_VERSION}" ]; then
        termux_error_exit "Version mismatch between chromium-host-tools and chromium."
    fi
}
```

**SwiftShader override** — uses the prebuilt SwiftShader from chromium-host-tools
instead of recompiling it:
```bash
termux_step_pre_configure() {
    mv $TERMUX_PKG_SRCDIR/third_party/swiftshader \
       $TERMUX_PKG_SRCDIR/third_party/swiftshader.unused
    mkdir -p $TERMUX_PKG_SRCDIR/third_party/swiftshader/
    cp -Rf $TERMUX_PKG_BUILDER_DIR/third_party_override/swiftshader/* \
           $TERMUX_PKG_SRCDIR/third_party/swiftshader/
}
```

**V8 toolchain for ARM** — arm32 needs a special V8 snapshot toolchain
(`clang_x86_v8_arm`) because V8 snapshots must run on x86 to generate ARM snapshots:

```bash
if [ "$TERMUX_ARCH" = "aarch64" ]; then
    _v8_toolchain_name="host"
elif [ "$TERMUX_ARCH" = "arm" ]; then
    build/linux/sysroot_scripts/install-sysroot.py --arch=i386
    _v8_toolchain_name="clang_x86_v8_arm"  # special cross-snapshot toolchain
elif [ "$TERMUX_ARCH" = "x86_64" ]; then
    _v8_toolchain_name="host"
fi
```

### Launcher script pattern

Chromium needs a wrapper script to set up the environment. Use a `.sh.in` template
with `@TERMUX_PREFIX@` placeholders substituted at install time:

```bash
# chromium-launcher.sh.in
#!/@TERMUX_PREFIX@/bin/sh
for f in @TERMUX_PREFIX@/etc/chromium/*.conf; do
    [ -f ${f} ] && . "${f}"
done
CHROMIUM_FLAGS=${CHROMIUM_USER_FLAGS:-"$CHROMIUM_FLAGS"}
export CHROME_WRAPPER=$(readlink -f "$0")
PROGDIR=${CHROME_WRAPPER%/*}
exec "$PROGDIR/chrome" \
    --extra-plugin-dir=@TERMUX_PREFIX@/lib/nsbrowser/plugins \
    ${CHROMIUM_FLAGS} "$@"
```

Install it:
```bash
sed "s|@TERMUX_PREFIX@|$TERMUX_PREFIX|g" \
    $TERMUX_PKG_BUILDER_DIR/chromium-launcher.sh.in \
    > $TERMUX_PREFIX/lib/chromium/chromium-launcher.sh
chmod +x $TERMUX_PREFIX/lib/chromium/chromium-launcher.sh
ln -sfr $TERMUX_PREFIX/lib/chromium/chromium-launcher.sh \
        $TERMUX_PREFIX/bin/chromium-browser
```

---

## Package 3 — Your Electron App (e.g. code-oss)

This is the app-level package. It depends on `chromium` (or a dedicated `electron`
package built the same way) and builds only the application layer on top of the
precompiled engine.

The code-oss / VS Code port will be documented here once reviewed.

---

## Auto-Update Pattern for Chromium Packages

Chromium releases frequently. Use the Chromium Dash API to find the latest stable:

```bash
termux_pkg_auto_update() {
    local latest_version="$(curl -s \
        'https://chromiumdash.appspot.com/fetch_releases?channel=Stable&platform=Linux&num=10&offset=0' \
        | jq -rc '.[].version' \
        | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n \
        | tail -n 1)"

    if ! termux_pkg_is_update_needed \
        "${TERMUX_PKG_VERSION#*:}" "${latest_version}"; then
        echo "INFO: No update needed. Already at version '${latest_version}'."
        return 0
    fi

    # Download tarball just to get the SHA256 — Chromium doesn't publish hashes
    local tmpdir="$(mktemp -d)"
    curl -sLo "${tmpdir}/tmpfile" \
        "https://commondatastorage.googleapis.com/chromium-browser-official/chromium-$latest_version-lite.tar.xz"
    local sha="$(sha256sum "${tmpdir}/tmpfile" | cut -d ' ' -f 1)"
    rm -fr "${tmpdir}"

    termux_pkg_upgrade_version "${latest_version}"
}
```

For the `chromium` package (not host-tools), auto-update reads the version from
the already-updated `chromium-host-tools`:
```bash
termux_pkg_auto_update() {
    local latest_version="$(. $TERMUX_SCRIPTDIR/x11-packages/chromium-host-tools/build.sh
                             echo ${TERMUX_PKG_VERSION})"
    ...
    termux_pkg_upgrade_version "${latest_version}"
}
```

---

## Common Chromium Porting Patches Reference

The `cr-patches/` in chromium-host-tools contains the canonical set of Termux/Android
fixes for Chromium and its bundled libraries. Before writing a new patch, check if the
fix already exists there. Key categories:

| Prefix | Category |
|---|---|
| `0001–0007` | Compiler / toolchain (target triple, clang dirs, Rust ABI, ELF-CREL) |
| `1001–1021` | Chromium core (sandbox, SHM, inotify, DNS, sysinfo, termios2, landlock) |
| `1501–1503` | V8 (pointer compression, `memfd_create`, trap handler) |
| `1601` | ANGLE (no Android JNI) |
| `1701–1703` | SwiftShader (no spawn, dynamic libs, no Android) |
| `2001–2021` | Third-party libs (weston, wayland, breakpad, crashpad, dav1d, dawn, etc.) |
| `2101–2103` | Mixed fixes (execinfo, EGL include, PulseAudio dynamic libs) |
| `6001` | Bug fixes |
| `7001–7005` | UB / C++ standard fixes |
| `8001` | Other third-party fixes |

Full patch list: https://github.com/termux/termux-packages/tree/master/x11-packages/chromium-host-tools/cr-patches
