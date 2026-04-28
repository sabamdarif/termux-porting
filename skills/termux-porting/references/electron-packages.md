# Chromium / Electron App Porting

Chromium-based apps (Chromium browser, Electron apps like VS Code / code-oss, etc.)
require compiling a full Chromium engine. This is the most complex porting scenario
in Termux due to Chromium's massive codebase and long build times.

**Credit:** This entire approach was pioneered by [@licy183](https://github.com/licy183)
who ported Chromium and code-oss to Termux. Always treat their packages as the
canonical reference:
- https://github.com/termux/termux-packages/tree/master/x11-packages/chromium-host-tools
- https://github.com/termux/termux-packages/tree/master/x11-packages/chromium

---

## Why Three Separate Packages

Chromium takes **6+ hours** to build. GitHub Actions has a **6-hour hard limit** per
workflow run. A single `build.sh` is impossible. The solution:

```
Package 1: chromium-host-tools
  → Builds: V8 snapshot tools, code generators, SwiftShader, PDFium
  → Output: $TERMUX_PREFIX/opt/chromium-host-tools/
  → Build time: ~3-4 hours

Package 2: chromium  (TERMUX_PKG_BUILD_DEPENDS="chromium-host-tools, ...")
  → Builds: the actual chrome binary, reusing prebuilts from Package 1
  → Output: $TERMUX_PREFIX/lib/chromium/
  → Build time: ~4-5 hours

Package 3: your-electron-app  (depends on chromium or electron)
  → Builds: the app layer on top of the compiled engine
```

---

## Package 1 — `chromium-host-tools`

### Purpose and outputs

Builds **host-side tools** (x86_64) and **prebuilt artifacts** needed by the main
chromium cross-compilation. Everything goes to `$TERMUX_PREFIX/opt/chromium-host-tools/`.

**V8 tools** (in `$cr_v8_toolchain/` subdir):
- `mksnapshot` — generates V8 heap snapshots
- `torque` — V8 Torque language compiler
- `bytecode_builtins_list_generator`
- `gen-regexp-special-case`

**Host generators** (in `host/` subdir) — full list from `host-tools.txt`:
```
host/brotli, host/flatc, host/cppgen_plugin, host/ipc_plugin
host/nasm, host/protoc, host/protoc-gen-js, host/protozero_plugin
host/wayland_scanner
host/character_data_generator, host/generate_colors_info
host/make_top_domain_list_variables, host/root_store_tool
host/top_domain_generator, host/transport_security_state_generator
```

**Prebuilt data files** (root of opt dir):
- `snapshot_blob.bin`, `v8_context_snapshot.bin`
- `libvk_swiftshader.so`, `vk_swiftshader_icd.json`
- `obj/third_party/pdfium/libpdfium.a`

### Key `build.sh` variables

```bash
TERMUX_PKG_HOSTBUILD=true
TERMUX_PKG_NO_STRIP=true
TERMUX_PKG_NO_ELF_CLEANER=true
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
```

---

## Patch Organization (`cr-patches/`)

The `0000-patches-desc` file defines the numbering scheme — follow it strictly:

```
0001-0999  Building system / toolchain patches
1001-1499  Chromium core (base, content, net, services, ui, chrome/)
1500-1599  ANGLE, blink, SwiftShader, V8
1601-1699  ANGLE only
1700-1799  SwiftShader only
2001-2999  Third-party bundled libraries
2101-2199  Mixed / cross-component patches
6001-6999  Cherry-picks or reverts of upstream commits
7001-7999  Compiler feature/bug fixes
8001-8999  Missing includes or namespace fixes
9001-9999  chromium package only — prebuilt integration patches
```

### What each category actually does

**0001-0007 Compiler/toolchain:**
- `0001` — Set Android target triple in the NDK toolchain
- `0002` — Disable Clang warnings that become errors
- `0003` — Use custom libc++ for V8 builds
- `0004` — Fix Clang lib directory path
- `0005` — Set custom Rust ABI target triple
- `0006` — Fix Rust dependency resolution
- `0007` — Disable ELF CREL relocations (not supported by Android linker)

**1001-1021 Chromium core — the essential Termux fixes:**

| Patch | What it does |
|---|---|
| `1001-disable-sandbox` | Appends `--no-sandbox` at startup via `#ifdef __TERMUX__`; removes sandbox-disable warnings (setuid sandbox blocked by Android SELinux) |
| `1002-disable-shm` | Disables `/dev/shm` usage under `__TERMUX__` (Android blocks it) |
| `1003-fix-type-for-inotify` | Uses `uint32_t` for inotify watch descriptor (matches Bionic) |
| `1005-impl-dns` | Replaces Linux DNS config reader with Fuchsia stub; hardcodes `8.8.8.8` as nameserver (Android 8+ blocks `getprop net.dns*`) |
| `1006-impl-scoped-file` | Disables Android fdsan via `dlopen("libc.so")` + `android_fdsan_set_error_level` |
| `1007-impl-sysinfo` | Implements `HardwareModelName()` using `__system_property_get` for Termux |
| `1008-no-futimes` | Uses `futimens` instead of `futimes` (missing from Bionic API < 26) |
| `1011-no-set-process-title` | Disables `setproctitle` (not in Bionic) |
| `1012-redefine-termios2` | Guards `termios2` include under `!defined(__TERMUX__)` |
| `1013-1017 *-fix-dynamic-loaded-libraries` | Replaces versioned sonames (`.so.0`, `.so.1`) with unversioned `.so` in dlopen calls (Termux has no versioned symlinks): libsecret, libunity, libgio, libgdk_pixbuf, libgdk-3, libgtk-3/4, libXcursor, libX11-xcb |
| `1018-no-landlock` | Disables Landlock sandbox check (unavailable in Android kernel) |
| `1019-dummy-hid-service` | Provides `HidServiceDummy` returning null (no `/dev/input` without root) |
| `1020-no-pthread-mutexattr-protocol` | Disables priority-inheritance locks (not in Bionic) |
| `1021-net-address-tracker` | Android SELinux blocks NETLINK_ROUTE multicast and RTM_GETLINK; falls back to one-shot dump and infers online interfaces from assigned addresses |

**1501-1503 V8:**
- `1502` — `memfd_create` syscall fallback for API < 30

**1601 ANGLE:**
- Removes Android JNI calls (not needed for desktop OpenGL)

**1701-1703 SwiftShader:**
- `1701` — Replaces `posix_spawn` with `fork/exec` for API < 28
- `1702` — Unversioned `.so` dlopen for SwiftShader deps
- `1703` — Removes Android-specific code paths

**2001-2021 Third-party libs — repeating patterns:**

| Pattern | Affected libraries |
|---|---|
| `memfd_create` syscall fallback (API < 26 or < 30) | weston (2001), wayland (2003), crashpad (2007), Ozone/Wayland (1016) |
| `posix_spawn` → `fork/exec` fallback | crashpad (2008), SwiftShader (1701) |
| `!defined(__TERMUX__)` guard on `#ifdef __ANDROID__` | minigbm (2013), perfetto (2014), tflite (2019), vk-layers (2017), vulkan-utility-libs |
| `pthread_getaffinity_np` removed | dav1d (2010) |
| `elf_prstatus` struct guard | breakpad (2004) |
| Missing ELF symbol visibility macros | crashpad (2005) |
| `getdtablesize` removed | crashpad (2006) |
| cpuinfo ARM properties direct include | cpuinfo (2009) |
| `aligned_alloc` → `memalign` | dawn (2016) |
| Android JNI removed | dawn (2012) |
| Thread name via `prctl(PR_GET_NAME)` | perfetto (2015) |
| `lutimes` missing on Android | unrar (2018) |
| ATrace profiler removed | tflite (2019) |
| libsync API guard | libsync (2021) |

**2101-2103 Mixed:**
- `2101` — Guards `execinfo.h`/`backtrace()` behind `__GLIBC__` (not in Bionic)
- `2102` — EGL platform detection: adds `!defined(__TERMUX__)` to Android EGL path guard in 4 header copies (khronos, angle, dawn, angle/glmark2)
- `2103` — PulseAudio: `libpulse.so` instead of `libpulse.so.0` for both Chromium media and WebRTC

**The `__TERMUX__` vs `__ANDROID__` decision rule:**
- Use `#ifdef __TERMUX__` when Termux needs behaviour different from **both** Linux and Android
- Use `defined(__ANDROID__) && !defined(__TERMUX__)` when Android-specific code (JNI, ATrace, system properties, Android logging) must NOT run in Termux

---

## GN Build System and Custom Toolchains

Chromium uses GN (Generate Ninja). Configuration is entirely through `.gn` files
and `args.gn` — not CMake or Meson.

### Two toolchain templates (in `toolchain-template/`)

**`host-toolchain.gn.in`** — x86_64 host toolchain (identical in both packages):
```gn
import("//build/config/sysroot.gni")
import("//build/toolchain/gcc_toolchain.gni")

gcc_toolchain("host") {
  cc = "@HOST_CC@";  cxx = "@HOST_CXX@"
  ld = "@HOST_LD@";  ar = "@HOST_AR@";  nm = "@HOST_NM@"
  toolchain_args = {
    current_os = "linux";  current_cpu = "x64"
    v8_current_cpu = "@V8_CURRENT_CPU@"
    is_clang = @HOST_IS_CLANG@
    sysroot = "@HOST_SYSROOT@"
  }
}
```

**`v8-toolchain.gn.in`** — V8 snapshot toolchain (only needed for arm32):
```gn
gcc_toolchain("@V8_TOOLCHAIN_NAME@") {
  cc = "@V8_CC@";  cxx = "@V8_CXX@"
  ld = "@V8_LD@";  ar = "@V8_AR@";  nm = "@V8_NM@"
  toolchain_args = {
    current_os = "linux"
    current_cpu    = "@V8_CURRENT_CPU@"
    v8_current_cpu = "@V8_V8_CURRENT_CPU@"
    is_clang = @V8_IS_CLANG@
    sysroot  = "@V8_SYSROOT@"
  }
}
```

### V8 toolchain selection by arch

```bash
if [ "$TERMUX_ARCH" = "aarch64" ]; then
    _target_cpu="arm64";  _v8_toolchain_name="host"
elif [ "$TERMUX_ARCH" = "arm" ]; then
    # arm32: V8 snapshots must run on x86, so install i386 sysroot
    build/linux/sysroot_scripts/install-sysroot.py --arch=i386
    _target_cpu="arm";  _v8_current_cpu="x86"
    _v8_toolchain_name="clang_x86_v8_arm"
    _v8_sysroot_path="$_i386_sysroot_path"
elif [ "$TERMUX_ARCH" = "x86_64" ]; then
    _target_cpu="x64";  _v8_toolchain_name="host"
fi
```

---

## Package 2 — The Four 9xxx Prebuilt Integration Patches

These patches are **unique to the `chromium` package** and are the core of the
split-build strategy. They replace live GN `compiled_action()` rules with copy-from-prebuilt stubs.

**`9001` — V8 context snapshot:**
Wraps original `generate_v8_context_snapshot` in `if (use_v8_context_snapshot && false)`
to disable it, then adds a new action that copies
`$TERMUX_PREFIX/opt/chromium-host-tools/snapshot_blob.bin` instead.

**`9002` — Host code generators:**
Adds `compiled_action_prebuilt()` template — identical to `compiled_action()` but
resolves tool path to `@TERMUX_PREFIX@/opt/chromium-host-tools/host/<name>`.
Applied to: `generate_chrome_colors_info`, `character_data`, `gen_root_store_inc`,
`generate_transport_security_state`, `generate_top_domains_trie`,
`generate_top_domain_list_variables_file`.

**`9003` — V8 generators:**
Replaces deps on `torque`, `mksnapshot`, `bytecode_builtins_list_generator`,
`gen-regexp-special-case` with copy actions pointing to the host-tools opt dir.
Uses `if (false) { ... }` blocks to disable original build-from-source deps.

**`9004` — PDFium prebuilt:**
Replaces `component("pdfium")` with `group("pdfium")` that links against:
`@TERMUX_PREFIX@/opt/chromium-host-tools/obj/third_party/pdfium/libpdfium.a`

### SwiftShader prebuilt override

`third_party_override/swiftshader/src/Vulkan/` contains a replacement `BUILD.gn`
that copies `libvk_swiftshader.so` and `vk_swiftshader_icd.json` from the
chromium-host-tools opt dir instead of recompiling SwiftShader.

In `termux_step_pre_configure`:
```bash
mv $TERMUX_PKG_SRCDIR/third_party/swiftshader $TERMUX_PKG_SRCDIR/third_party/swiftshader.unused
mkdir -p $TERMUX_PKG_SRCDIR/third_party/swiftshader/
cp -Rf $TERMUX_PKG_BUILDER_DIR/third_party_override/swiftshader/* \
       $TERMUX_PKG_SRCDIR/third_party/swiftshader/
```

### Version guard

```bash
local version_tools=$(. $TERMUX_SCRIPTDIR/x11-packages/chromium-host-tools/build.sh
                      echo ${TERMUX_PKG_VERSION})
if [ "${version_tools}" != "${TERMUX_PKG_VERSION}" ]; then
    termux_error_exit "Version mismatch between chromium-host-tools and chromium."
fi
```

---

## Merged Sysroot Pattern

Chromium needs a unified sysroot containing both NDK headers and all Termux library
headers/libs. Build it manually in `termux_step_configure`:

```bash
if [ ! -d "$TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH" ]; then
    mkdir -p $TERMUX_PKG_TMPDIR/sysroot/usr/{include,lib,bin}
    pushd $TERMUX_PKG_TMPDIR/sysroot
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/* usr/include
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/$TERMUX_HOST_PLATFORM/* usr/include
    cp -R $TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/$TERMUX_PKG_API_LEVEL/* usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_shared.so" usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_static.a" usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++abi.a" usr/lib/
    cp -Rf $TERMUX_PREFIX/include/* usr/include
    cp -Rf $TERMUX_PREFIX/lib/* usr/lib
    ln -sf /data ./data
    cp -Rf $TERMUX_PREFIX/bin/cups-config usr/bin/ && chmod +x usr/bin/cups-config
    popd
    mv $TERMUX_PKG_TMPDIR/sysroot $TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH
fi
```

---

## Dummy Libraries Pattern

```bash
# librt — redirect to Bionic equivalents
echo "INPUT(-llog -liconv -landroid-shmem)" > "$TERMUX_PREFIX/lib/librt.so"
# libpthread, libresolv — empty archives (merged into libc in Bionic)
echo '!<arch>' > "$TERMUX_PREFIX/lib/libpthread.a"
echo '!<arch>' > "$TERMUX_PREFIX/lib/libresolv.a"
# libffi_pic — Chromium expects this name
ln -sfr $TERMUX_PREFIX/lib/libffi.a $TERMUX_PREFIX/lib/libffi_pic.a
```

**Always clean up in `termux_step_post_make_install`:**
```bash
termux_step_post_make_install() {
    rm $TERMUX_PREFIX/lib/lib{{pthread,resolv,ffi_pic}.a,rt.so}
}
```

---

## Dynamic Library Soname Pattern

Termux packages install libraries without version suffixes. Fix every `dlopen()` call:

```c
#ifdef __TERMUX__
  static void* handle = dlopen("libfoo.so", RTLD_LAZY);
#else
  static void* handle = dlopen("libfoo.so.1", RTLD_LAZY);
#endif
```

Libraries requiring this treatment in Chromium:
`libsecret-1`, `libunity`, `libgio-2.0`, `libgdk_pixbuf-2.0`, `libgdk-3`,
`libgtk-3`, `libgtk-4`, `libXcursor`, `libX11-xcb`, `libvulkan`, `libpulse`

---

## Key GN `args.gn` Settings and Why

```gn
use_udev = false                # No udev on Android
use_ozone = true                # Use Ozone platform abstraction
ozone_platform = "x11"         # X11 via Termux:X11
ozone_platform_wayland = false  # TODO: enable when ready
ozone_platform_headless = true

use_allocator_shim = false      # Android allocator differs
use_partition_alloc_as_malloc = false
use_qt5 = false; use_qt6 = false
use_alsa = false; use_pulseaudio = true
rtc_use_pipewire = false
use_vaapi = false               # No VA-API on Android

is_cfi = false                  # Host clang doesn't support CFI well
use_thin_lto = false
use_jumbo_build = true          # Unified build - cuts build time ~40%
pdf_is_complete_lib = true      # PDFium as static lib
use_cxx23 = false               # NDK r29 + Chromium C++23 = broken

angle_enable_vulkan = true
angle_enable_swiftshader = true
angle_enable_abseil = false

is_component_ffmpeg = true      # Chrome-branded ffmpeg for all codecs
ffmpeg_branding = "Chrome"
proprietary_codecs = true

custom_target_rust_abi_target = "$CARGO_TARGET_NAME"
build_tflite_with_opencl = false
build_tflite_with_nnapi = true

treat_warnings_as_errors = false
```

---

## Auto-Update Pattern

```bash
termux_pkg_auto_update() {
    local latest_version="$(curl -s \
        'https://chromiumdash.appspot.com/fetch_releases?channel=Stable&platform=Linux&num=10&offset=0' \
        | jq -rc '.[].version' \
        | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n | tail -n 1)"

    if ! termux_pkg_is_update_needed "${TERMUX_PKG_VERSION#*:}" "${latest_version}"; then
        echo "INFO: No update needed."; return 0
    fi

    # Must download to compute SHA256 — Chromium doesn't publish hashes separately
    local tmpdir="$(mktemp -d)"
    curl -sLo "${tmpdir}/tmpfile" \
        "https://commondatastorage.googleapis.com/chromium-browser-official/chromium-$latest_version-lite.tar.xz"
    local sha="$(sha256sum "${tmpdir}/tmpfile" | cut -d' ' -f1)"
    rm -fr "${tmpdir}"

    termux_pkg_upgrade_version "${latest_version}"
}
```

For `chromium` (not host-tools), read version from the already-updated sibling:
```bash
local latest_version="$(. $TERMUX_SCRIPTDIR/x11-packages/chromium-host-tools/build.sh
                         echo ${TERMUX_PKG_VERSION})"
```

---

## Package 3 — Your Electron App (e.g. code-oss)

To be documented after code-oss review. The general pattern: depend on a
pre-packaged `electron` (built the same way as chromium but with the Electron
framework layer), and build only the app JS/native layer on top.


---

## Package 3 — `electron-host-tools-for-code-oss`

This is the Electron equivalent of `chromium-host-tools`. It builds V8 tools,
host generators, SwiftShader, PDFium, `node_js2c`, and Electron node headers.

### Key differences from `chromium-host-tools`

**Source is fetched via `gclient`**, not a tarball. Electron uses Google's
`depot_tools` + `gclient` to sync the source tree including all dependencies:

```bash
termux_step_get_source() {
    __setup_depot_tools  # clone depot_tools to cache, ensure_bootstrap

    termux_setup_nodejs  # Electron needs Node.js during source sync

    rm -rf "$TERMUX_PKG_CACHEDIR/tmp-checkout"
    mkdir -p "$TERMUX_PKG_CACHEDIR/tmp-checkout"
    pushd "$TERMUX_PKG_CACHEDIR/tmp-checkout"
    gclient config --name "src/electron" --unmanaged https://github.com/electron/electron
    gclient sync --with_branch_heads --with_tags --no-history \
        --revision v$TERMUX_PKG_VERSION
    popd

    # Pack refs to avoid '.git/packed-refs is dirty' errors
    cd "$TERMUX_PKG_CACHEDIR/tmp-checkout/src"
    git pack-refs --all
    cd electron && git pack-refs --all

    ln -sfr $TERMUX_PKG_CACHEDIR/tmp-checkout/src $TERMUX_PKG_SRCDIR
}
```

**`--no-history`** means git history is omitted — which is why the `9001` electron
patch replaces `git describe --tags` with `cat ELECTRON_VERSION` to get the version.

**Three patch directories**, applied in `termux_step_post_get_source`:
- `cr-patches/` — same Chromium Bionic/NDK fixes as chromium-host-tools
- `electron-patches/` — Electron-specific fixes (see below)
- `jumbo-patches/` — same jumbo build unifications + `9001-electron.patch`

**Extra host tool: `node_js2c`** — Electron bundles Node.js and needs `node_js2c`
(compiles JS files into C arrays embedded in the binary):

```bash
# Built in termux_step_make:
time ninja -C out/Release third_party/electron_node:run_node_js2c

# Installed to opt dir alongside V8 tools:
cp out/Release/$cr_v8_toolchain/node_js2c "$_install_prefix/$cr_v8_toolchain/"
```

**Node headers are installed to `$TERMUX_PREFIX/lib/code-oss/`** so that `code-oss`
can use them to compile native Node addons against the right Electron Node.js ABI:

```bash
cp -Rf out/Release/gen/node_headers $TERMUX_PREFIX/lib/code-oss/
```

**PDFium is commented out** — unlike Chromium, Electron doesn't need it.

### Electron-specific patches (`electron-patches/`)

| Patch | What it does |
|---|---|
| `9001-electron-getversion-from-file` | Replaces `git describe --tags` with `cat ELECTRON_VERSION` (no git history available because `--no-history` was passed to gclient) |
| `9002-v8-fix-trap-handler` | V8 trap handler fix for Android |
| `9003-cares-config` | Fixes c-ares DNS library config for Android |
| `9004-electron-disable-sandbox` | Appends `--no-sandbox` and `--disable-seccomp-filter-sandbox` unconditionally under `__TERMUX__` (setuid sandbox and seccomp-bpf both blocked by Android SELinux) |
| `9005-node-as-posix` | Removes `&& !defined(__ANDROID__)` from `NODE_IMPLEMENTS_POSIX_CREDENTIALS` check — Node.js incorrectly excludes Android from POSIX credentials, but Termux needs them |
| `9006-gtk-fix-dynamic-loaded-libraries` | Unversioned `.so` dlopen for GTK in Electron's browser client |
| `9007-duplicated-symbol-in-logging` | Renames `GetLogFileName()` to `GetLogFileName_Chrome()` in `chrome/common/logging_chrome.*` and `GetLogFileName_Electron()` in `electron/shell/common/logging.*` to resolve duplicate symbol link error when both Chromium and Electron define the same function name |
| `9008-fix-include-in-electron_main_delegate.cc` | Missing include fix |
| `9009-fix-include-in-file_dialog.h` | Missing include fix |

### `electron_js2c_toolchain` — why it exists

Electron uses its own `electron_js2c_toolchain` GN variable (distinct from
`v8_snapshot_toolchain`) to control which toolchain builds `node_js2c`. The
`9001-use-electron_js2c_toolchain-on-electron_node.patch` in
`electron-host-tools-for-code-oss/` fixes `third_party/electron_node/unofficial.gni`
to use `$electron_js2c_toolchain` instead of `$host_toolchain`:

```diff
-  ":node_js2c($host_toolchain)",
+  ":node_js2c($electron_js2c_toolchain)",
```

This ensures `node_js2c` is built with the V8 snapshot toolchain (x86 for arm32
targets) rather than always x64, which matters when arm32 snapshots need to be
generated by x86 code.

---

## Package 4 — `electron-for-code-oss`

This is the Electron equivalent of `chromium` (Package 2). It depends on
`electron-host-tools-for-code-oss` and builds the actual `electron` binary using
prebuilts for all V8/host tools.

### Key differences from `electron-host-tools-for-code-oss`

**`TERMUX_PKG_BUILD_IN_SRC=true`** — both electron packages build in-source
(unlike chromium which uses a separate `TERMUX_PKG_BUILDDIR`).

**Shared patches** — reads all three patch dirs from
`../electron-host-tools-for-code-oss/`:
```bash
for dir in cr-patches electron-patches jumbo-patches; do
    for f in $(find "$TERMUX_PKG_BUILDER_DIR/../electron-host-tools-for-code-oss/$dir" \
                   -maxdepth 1 -type f -name '*.patch' | sort); do
        patch --silent -p1 < "$f"
    done
done
```

**SwiftShader override** — done in `termux_step_post_get_source` (not
`pre_configure` like Chromium), because with `BUILD_IN_SRC=true` the source
directory is the build directory:
```bash
mv $TERMUX_PKG_SRCDIR/third_party/swiftshader \
   $TERMUX_PKG_SRCDIR/third_party/swiftshader.unused
mkdir -p $TERMUX_PKG_SRCDIR/third_party/swiftshader/
cp -Rf $TERMUX_PKG_BUILDER_DIR/third_party_override/swiftshader/* \
       $TERMUX_PKG_SRCDIR/third_party/swiftshader/
```

**Also strips `.git` folders** to save disk space (host-tools keeps them):
```bash
find . -type d -name ".git" -exec rm -rf {} +
```

**`prebuilt_js2c_binary` is set** (the critical addition vs host-tools):
```gn
prebuilt_js2c_binary = "$TERMUX_PREFIX/opt/electron-host-tools-for-code-oss/$_v8_toolchain_name/node_js2c"
```

### The five 9xxx prebuilt integration patches

**`9001-use-prebuilt-snapshot`** — Same mechanism as Chromium 9001 but points to
`electron-host-tools-for-code-oss` opt dir. Also disables the `mksnapshot.zip`
and `testing_build` group targets with `if (false) {}` blocks since these are
build artifacts not needed at runtime.

**`9002-use-prebuilt-cross-tools`** — Adds `compiled_action_prebuilt()` template
pointing to `@TERMUX_PREFIX@/opt/electron-host-tools-for-code-oss/host/<name>`.
Applied to: `generate_chrome_colors_info`, `character_data`, `gen_root_store_inc`,
`generate_transport_security_state`, `generate_top_domains_trie`,
`generate_top_domain_list_variables_file`.

**`9003-v8-use-prebuilt-cross-tools`** — Same V8 prebuilt wiring as Chromium 9003
but pointing to `electron-host-tools-for-code-oss`. Uses `if (false) {}` +
`arg0_prefix` pattern to redirect `torque`, `mksnapshot`, `bytecode_builtins_list_generator`,
`gen-regexp-special-case` to the prebuilt opt dir.

**`9004-use-prebuilt-js2c-binary`** — Adds `prebuilt_js2c_binary` declare arg to
`electron/build/js2c_toolchain.gni`. When it's non-empty, skips building
`node_js2c` from source and uses the prebuilt binary from
`electron-host-tools-for-code-oss` instead. Patches both `electron/BUILD.gn`
and `third_party/electron_node/unofficial.gni`.

**`9010-no-wayland`** — Disables Wayland detection in Electron's `x11_util.cc`
under `__TERMUX__`:
```c
-#if BUILDFLAG(IS_LINUX)
+#if BUILDFLAG(IS_LINUX) && !defined(__TERMUX__)
  static const bool is = ui::GetOzonePlatformId() == ui::kPlatformWayland;
```

### Electron GN args differences from Chromium

```gn
import("//electron/build/args/release.gn")  # ← Electron-specific base args
override_electron_version = "$TERMUX_PKG_VERSION"

# js2c toolchain (same as v8_snapshot_toolchain)
electron_js2c_toolchain = "$TERMUX_PKG_CACHEDIR/custom-toolchain:$_v8_toolchain_name"

# prebuilt js2c path (set when building electron-for-code-oss, empty for host-tools)
prebuilt_js2c_binary = "$TERMUX_PREFIX/opt/electron-host-tools-for-code-oss/$_v8_toolchain_name/node_js2c"

use_bundled_fontconfig = false  # ← Electron-specific (not in Chromium)

# PDFium disabled in Electron (commented out)
# pdf_is_complete_lib = true
```

### Install layout

Unlike Chromium which goes to `$TERMUX_PREFIX/lib/chromium/`, Electron installs
to `$TERMUX_PREFIX/lib/code-oss/`:

```bash
# The electron binary is renamed to code-oss
mv $_install_prefix/electron $_install_prefix/code-oss

# Resources directory is emptied — code-oss (Package 5) fills it
rm -rf $_install_prefix/resources/*
```

---

## Package 5 — `code-oss` (VS Code OSS)

This is the application layer. It uses the Electron engine from Package 4 and
builds only the VS Code JavaScript/TypeScript application on top.

### Build approach

Unlike the Electron packages (GN + Ninja), code-oss builds with **npm + gulp**
(standard VS Code build system):

```bash
TERMUX_PKG_BUILD_IN_SRC=true
TERMUX_PKG_HOSTBUILD=true

termux_step_host_build() {
    _setup_nodejs_22   # Downloads Node.js 22.x to cache
    npm install node-gyp   # Only installs node-gyp for host
}

termux_step_configure() {
    _setup_nodejs_22
    export PATH="$TERMUX_PKG_HOSTBUILD_DIR/node_modules/.bin:$PATH"
}

termux_step_make() {
    export npm_config_nodedir=$TERMUX_PREFIX/lib/code-oss/node_headers
    export CXXFLAGS="$CXXFLAGS -DSPDLOG_USE_STD_FORMAT=1"
    npm install
    npm run gulp vscode-linux-$CODE_ARCH-min
}
```

**`npm_config_nodedir`** — points npm to the Electron node headers installed by
`electron-host-tools-for-code-oss`. This ensures native addons are compiled
against the Electron Node.js ABI, not the system Node.js.

**`_setup_nodejs_22`** — downloads a specific Node.js version for the build host
(must match `.nvmrc` in the VS Code repo). **Do not use system Node.js** — version
mismatch causes subtle build failures.

### Version guards

Two version guards in `termux_step_post_get_source`:
1. `.nvmrc` must contain Node.js major version 22
2. `package.json` `devDependencies.electron` version must match
   `electron-host-tools-for-code-oss` `TERMUX_PKG_VERSION`

### code-oss patches

| Patch | What it does |
|---|---|
| `0001` | Sets telemetry off by default (reorders enum so OFF is first) |
| `0002` | Disables natural language search and crash reporter telemetry defaults |
| `0003` | Redirects extensions gallery from Visual Studio Marketplace to open-vsx.org (VS Code OSS can't use Microsoft's marketplace) |
| `0004` | Adds `case 'android':` to `userDataPath.ts` platform switch — without it VS Code throws "Platform not supported" on Android |
| `0005` | Replaces `pthread_cancel` with `atomic<bool> interrupted` in `native-keymap` X11 keyboard listener (Bionic doesn't support thread cancellation) |
| `0006` | Clears `npm_config_nodedir` for host-side build steps in `postinstall.ts` |
| `0007` | Also clears `CPPFLAGS` and `CFLAGS` for host-side npm build steps (NDK flags must not leak into host native addon compilation) |
| `0008` | Redirects gulp's build output root to `package-build-root/` inside the source dir instead of the parent directory |
| `0009` | Replaces `@vscode/vsce-sign` with `node-ovsx-sign` for extension signature verification (open-vsx uses a different API) |

### Install layout and symlinks

```bash
# Copy VS Code resources into the electron-for-code-oss resources dir
cp -r package-build-root/VSCode-linux-$CODE_ARCH/resources/* \
   $TERMUX_PREFIX/lib/code-oss/resources/

# Fix paths in the start script
sed -i "s|/usr/bin|$TERMUX_PREFIX/bin|g
        s|/usr/share/code-oss|$TERMUX_PREFIX/lib/code-oss|g
        s|/proc/version|/dev/null|g" \
    $TERMUX_PREFIX/lib/code-oss/bin/code-oss

# Replace bundled ripgrep with Termux's
ln -sfr $TERMUX_PREFIX/bin/rg \
    $TERMUX_PREFIX/lib/code-oss/resources/app/node_modules/@vscode/ripgrep/bin/rg

# Three binary names all point to code-oss
ln -sfr $TERMUX_PREFIX/lib/code-oss/bin/code-oss $TERMUX_PREFIX/bin/code-oss
ln -sfr $TERMUX_PREFIX/bin/code-oss $TERMUX_PREFIX/bin/code
ln -sfr $TERMUX_PREFIX/bin/code-oss $TERMUX_PREFIX/bin/vscode
```

The `code-is-code-oss` subpackage owns the `bin/code` and `bin/vscode` symlinks
and conflicts with any standalone `code` package.

---

## Full Dependency Chain Summary

```
electron-host-tools-for-code-oss  (gclient sync → build V8 tools + node_js2c)
         ↓ BUILD_DEPENDS
electron-for-code-oss              (gclient sync → build electron binary)
         ↓ DEPENDS (runtime)
code-oss                           (git clone → npm install → gulp build)
```

Build order for a new port following this pattern:
1. Build and install `electron-host-tools-for-code-oss` first
2. Build and install `electron-for-code-oss` (uses prebuilts from step 1)
3. Build `your-app` using the electron binary and node headers from steps 1-2
