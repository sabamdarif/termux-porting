# Electron / Chromium App Porting

Electron apps bundle a full Chromium engine. Compiling that engine takes 6+ hours,
which exceeds GitHub Actions' hard per-job limit. The solution is to split the port
across multiple packages that chain together.

**Canonical reference** — always read these before writing anything:

- [`x11-packages/chromium-host-tools`](https://github.com/termux/termux-packages/tree/master/x11-packages/chromium-host-tools)
- [`x11-packages/chromium`](https://github.com/termux/termux-packages/tree/master/x11-packages/chromium)
- [`x11-packages/electron-host-tools-for-code-oss`](https://github.com/termux/termux-packages/tree/master/x11-packages/electron-host-tools-for-code-oss)
- [`x11-packages/electron-for-code-oss`](https://github.com/termux/termux-packages/tree/master/x11-packages/electron-for-code-oss)
- [`x11-packages/code-oss`](https://github.com/termux/termux-packages/tree/master/x11-packages/code-oss)

Credit: this approach was pioneered by [@licy183](https://github.com/licy183).

---

## Porting a New Electron App — Step-by-Step

### Step 1 — Find the required Electron and Chromium versions

In the app's repo, check `package.json` (or `.nvmrc` / `electron` field under
`devDependencies`) to find the exact Electron version it requires.

Then look up which Chromium version that Electron release bundles:

```
https://releases.electronjs.org/releases/stable
```

Find your Electron version in the list — the `chromium` column is the Chromium version.

### Step 2 — Check what Chromium version Termux currently has

```bash
grep TERMUX_PKG_VERSION termux-packages/x11-packages/chromium/build.sh
# e.g. TERMUX_PKG_VERSION="131.0.6778.108"
```

**Case A — Termux's Chromium matches (or is close enough):**
Go straight to Step 3.

**Case B — Termux's Chromium is newer than what the app's Electron needs:**
You need the patches from the older Chromium version. Find the git commit in
`termux-packages` where `chromium-host-tools` had that version:

```bash
cd termux-packages
git log --oneline x11-packages/chromium-host-tools/build.sh | head -40
# For each candidate commit, check the version:
git show <commit-hash>:x11-packages/chromium-host-tools/build.sh | grep TERMUX_PKG_VERSION
```

Once found, extract **only the patch directories and swiftshader override** — not
`build.sh`, which you will take from `electron-host-tools-for-code-oss` instead:

```bash
# Extract patch directories from the old commit:
git checkout <commit-hash> -- \
    x11-packages/chromium-host-tools/cr-patches \
    x11-packages/chromium-host-tools/jumbo-patches \
    x11-packages/chromium/cr-patches \
    x11-packages/chromium/third_party_override

# Move them into your new package:
cp -r x11-packages/chromium-host-tools/cr-patches \
      x11-packages/electron-host-tools-for-<pkgname>/
cp -r x11-packages/chromium-host-tools/jumbo-patches \
      x11-packages/electron-host-tools-for-<pkgname>/
cp -r x11-packages/chromium/third_party_override \
      x11-packages/electron-for-<pkgname>/

# Restore termux-packages to HEAD afterward:
git checkout HEAD -- x11-packages/chromium-host-tools x11-packages/chromium
```

These patch directories become your complete patch set — `cr-patches/` and
`jumbo-patches/` are shared by both `electron-host-tools-for-<pkgname>` and
`electron-for-<pkgname>` (Package 2 reads them from Package 1's dir at build time).

**Case C — The app needs a newer Electron than Termux's Chromium supports:**
Downgrade the Electron version in the app to the closest version that matches
Termux's current Chromium. Check the Electron release table for the nearest older
release whose `chromium` field matches. Then write a patch that replaces the version
string in the app's `package.json`:

```diff
--- a/package.json
+++ b/package.json
   "devDependencies": {
-    "electron": "32.0.0",
+    "electron": "31.7.6",
   }
```

Add this as `0001-downgrade-electron.patch` in the app package's patch directory.
Document in `build.sh` why the downgrade exists and what version to upgrade to when
Termux's Chromium is next bumped.

### Step 3 — Create the three package directories

```bash
mkdir -p termux-packages/x11-packages/electron-host-tools-for-<pkgname>
mkdir -p termux-packages/x11-packages/electron-for-<pkgname>
mkdir -p termux-packages/x11-packages/<pkgname>
```

### Step 4 — Copy and adapt `electron-host-tools-for-code-oss` → `electron-host-tools-for-<pkgname>`

The patches come from **Chromium** (Step 2). The `build.sh` comes from
**`electron-host-tools-for-code-oss`**. These are two separate sources — do not
mix them up.

```bash
# Copy the build.sh and supporting files from the code-oss reference:
cp termux-packages/x11-packages/electron-host-tools-for-code-oss/build.sh \
   termux-packages/x11-packages/electron-host-tools-for-<pkgname>/build.sh
# Copy any toolchain-template/, host-tools.txt, etc. the same way.

# The cr-patches/ and jumbo-patches/ were already placed here in Step 2 (Case B),
# or are copied from current chromium-host-tools/ if versions match (Case A):
cp -r termux-packages/x11-packages/chromium-host-tools/cr-patches \
      termux-packages/x11-packages/electron-host-tools-for-<pkgname>/
cp -r termux-packages/x11-packages/chromium-host-tools/jumbo-patches \
      termux-packages/x11-packages/electron-host-tools-for-<pkgname>/
```

Then edit `build.sh` — the only things that change from the code-oss version are:

- `TERMUX_PKG_VERSION` → the Electron version the app needs
- Every occurrence of `code-oss` in variable values, install paths, and opt dir names
  → replace with `<pkgname>`
- `TERMUX_PKG_DESCRIPTION` / `TERMUX_PKG_HOMEPAGE` → app-specific values

The build logic, toolchain setup, and gclient fetch pattern stay identical.
Read `electron-host-tools-for-code-oss/build.sh` line by line and substitute
the name — do not invent new logic.

### Step 5 — Copy and adapt `electron-for-code-oss` → `electron-for-<pkgname>`

Same separation as Step 4: `build.sh` from `electron-for-code-oss`, patch
directories and `third_party_override/` from `chromium/` (already placed in Step 2).

```bash
cp termux-packages/x11-packages/electron-for-code-oss/build.sh \
   termux-packages/x11-packages/electron-for-<pkgname>/build.sh
# third_party_override/ was already copied in Step 2 (Case B),
# or copy from current chromium/ if versions match (Case A):
cp -r termux-packages/x11-packages/chromium/third_party_override \
      termux-packages/x11-packages/electron-for-<pkgname>/
```

Edit `build.sh`: replace every `code-oss` occurrence with `<pkgname>`. The 9xxx
patches, SwiftShader override, shared-patch loop, and version guard all stay
identical in structure — only the path strings change.

The `BUILD_DEPENDS` line must reference `electron-host-tools-for-<pkgname>`,
not `electron-host-tools-for-code-oss`.

### Step 6 — Write the app package (`<pkgname>`)

This is the only package where you write original logic. Use `code-oss/build.sh`
as the structural reference but replace:

- The source URL and version with the app's own repo and release
- The gulp/npm build target with whatever the app uses
- `npm_config_nodedir` path: `$TERMUX_PREFIX/lib/<pkgname>/node_headers`
- The `DEPENDS` line: `electron-for-<pkgname>, ...`
- Install paths and symlinks: app-specific

Add patches for any Bionic issues specific to the app's native addons — these go
in `<pkgname>/` alongside `build.sh`, not in the electron patch directories.

### Step 7 — Build in order

Never run the builds yourself. Tell the user to run each command and stop to wait
for their report before proceeding to the next step.

Tell the user:

```
Please run from inside termux-packages/:
  ./scripts/run-docker.sh ./build-package.sh -I -a aarch64 electron-host-tools-for-<pkgname>
Then paste the output (success or error).
```

Wait for their reply. If it succeeded, tell them:

```
Please run from inside termux-packages/:
  ./scripts/run-docker.sh ./build-package.sh -I -a aarch64 electron-for-<pkgname>
Then paste the output.
```

Wait again. If that succeeded:

```
Please run from inside termux-packages/:
  ./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>
Then paste the output.
```

Each package must install successfully before the next one builds. If any step
fails, diagnose the error from the output the user pastes before asking them to
retry.

---

## The Three-Package Pattern

Every Electron port follows this structure:

```
Package 1: your-app-host-tools
  → Role: build V8 tools and host code generators on x86_64
  → Output: $TERMUX_PREFIX/opt/your-app-host-tools/
  → Time: ~3-4 hours

Package 2: your-app (the Electron binary)
  → Role: cross-compile the Electron engine, using Package 1 prebuilts
  → BUILD_DEPENDS: your-app-host-tools
  → Output: $TERMUX_PREFIX/lib/your-app/
  → Time: ~4-5 hours

Package 3: your-app-ui (the actual application)
  → Role: build only the JS/native app layer on top of the engine
  → DEPENDS: your-app (runtime)
  → Time: minutes
```

Package 3 is the one users install. Packages 1 and 2 exist solely to fit the
engine build within the CI time limit. At runtime, only Packages 2 and 3 are
installed on the device; Package 1 is build-time-only.

---

## Package 1 — Host Tools

### What it does

Builds everything that must run on the **x86_64 build host** during cross-compilation:
V8 snapshot generators, protocol/codegen tools, SwiftShader, and optionally PDFium.
Outputs go to `$TERMUX_PREFIX/opt/<name>/` so Package 2 can find them.

### Key `build.sh` variables

```bash
TERMUX_PKG_HOSTBUILD=true                     # runs termux_step_host_build on host
TERMUX_PKG_NO_STRIP=true                      # host binaries must not be ARM-stripped
TERMUX_PKG_NO_ELF_CLEANER=true               # same reason
TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true
TERMUX_PKG_EXCLUDED_ARCHES="i686"
```

### What goes into `opt/`

- V8 tools: `mksnapshot`, `torque`, `bytecode_builtins_list_generator`, `gen-regexp-special-case`
- Host generators: any GN `compiled_action()` tool that produces C/H files at build time
- Prebuilt data: `snapshot_blob.bin`, `v8_context_snapshot.bin`
- SwiftShader: `libvk_swiftshader.so`, `vk_swiftshader_icd.json`

For Electron (not plain Chromium), also: `node_js2c` and `node_headers/`.

The full list is whatever `compiled_action()` targets exist in the upstream GN build.
Check the reference packages for the current enumeration.

### Source fetching for Electron

Electron uses `gclient sync` via `depot_tools` rather than a tarball, because its
source tree spans many repos. Override `termux_step_get_source`:

```bash
termux_step_get_source() {
    __setup_depot_tools
    termux_setup_nodejs  # Electron needs Node during source sync
    mkdir -p "$TERMUX_PKG_CACHEDIR/tmp-checkout"
    pushd "$TERMUX_PKG_CACHEDIR/tmp-checkout"
    gclient config --name "src/electron" --unmanaged https://github.com/electron/electron
    gclient sync --with_branch_heads --with_tags --no-history \
        --revision "v$TERMUX_PKG_VERSION"
    popd
    ln -sfr "$TERMUX_PKG_CACHEDIR/tmp-checkout/src" "$TERMUX_PKG_SRCDIR"
}
```

`--no-history` is passed to save time and disk. As a side effect `git describe --tags`
breaks — patch the version lookup to read from a static file instead.

---

## Package 2 — The Engine Binary

### How it uses Package 1

```bash
TERMUX_PKG_BUILD_DEPENDS="your-app-host-tools, ..."
```

The 9xxx patches then redirect every GN `compiled_action()` target to copy prebuilts
from `$TERMUX_PREFIX/opt/your-app-host-tools/` instead of building from source.

### The 9xxx prebuilt integration patches

These live only in Package 2. Their job: replace live GN `compiled_action()` rules
with copy-from-prebuilt stubs. The exact filenames change each version — read them
directly. The conceptual jobs they always cover:

- V8 context snapshot → copy `snapshot_blob.bin` from opt dir
- V8 generators (`torque`, `mksnapshot`, etc.) → copy from opt dir
- Host code generators (domain lists, colour tables, root store) → copy from opt dir
- PDFium (if used) → link prebuilt static archive from opt dir
- Electron only: `node_js2c` → copy from opt dir

### SwiftShader prebuilt override

Too slow to recompile in Package 2. Replace the source tree with a stub `BUILD.gn`
that copies the prebuilt `.so` from the opt dir:

```bash
# In termux_step_pre_configure (or post_get_source if BUILD_IN_SRC=true):
mv "$TERMUX_PKG_SRCDIR/third_party/swiftshader" \
   "$TERMUX_PKG_SRCDIR/third_party/swiftshader.unused"
mkdir -p "$TERMUX_PKG_SRCDIR/third_party/swiftshader/"
cp -Rf "$TERMUX_PKG_BUILDER_DIR/third_party_override/swiftshader/"* \
       "$TERMUX_PKG_SRCDIR/third_party/swiftshader/"
```

### Version guard

Packages 1 and 2 must always be the same version:

```bash
local version_tools=$(. "$TERMUX_SCRIPTDIR/x11-packages/your-app-host-tools/build.sh"
                      echo "${TERMUX_PKG_VERSION}")
if [ "${version_tools}" != "${TERMUX_PKG_VERSION}" ]; then
    termux_error_exit "Version mismatch: host-tools=${version_tools} engine=${TERMUX_PKG_VERSION}"
fi
```

### Shared patches

Both packages apply the same Chromium/Bionic patches. Package 2 reads them directly
from Package 1's directory to avoid duplication:

```bash
for dir in cr-patches electron-patches jumbo-patches; do
    for f in $(find "$TERMUX_PKG_BUILDER_DIR/../your-app-host-tools/$dir" \
                   -maxdepth 1 -type f -name '*.patch' | sort); do
        patch --silent -p1 < "$f"
    done
done
```

---

## Package 3 — The App Layer

The app package does not touch Chromium/GN at all. It builds only the
JavaScript/TypeScript application with npm and gulp, using the engine from Package 2
as its runtime.

```bash
TERMUX_PKG_BUILD_IN_SRC=true
TERMUX_PKG_HOSTBUILD=true
TERMUX_PKG_DEPENDS="your-app, ..."

termux_step_host_build() {
    _setup_nodejs     # pin to exact version matching .nvmrc
    npm install node-gyp
}

termux_step_configure() {
    _setup_nodejs
    export PATH="$TERMUX_PKG_HOSTBUILD_DIR/node_modules/.bin:$PATH"
}

termux_step_make() {
    # Points native addons at the Electron Node ABI, not system Node
    export npm_config_nodedir="$TERMUX_PREFIX/lib/your-app/node_headers"
    npm install
    npm run gulp your-app-linux-$ARCH-min
}
```

**`npm_config_nodedir`** is critical. Without it, native addons compile against the
system Node.js ABI and crash at runtime inside Electron.

**Pin the Node.js version.** The `.nvmrc` in the app repo specifies which Node major
the build requires. Download and use that exact version — never the system Node.js.

**Version guard.** Before building, assert that `devDependencies.electron` in
`package.json` matches `TERMUX_PKG_VERSION` of Package 2.

### Install

The app only installs resources; the binary lives in Package 2:

```bash
# Copy app resources into the engine's resources dir
cp -r build-output/resources/* "$TERMUX_PREFIX/lib/your-app/resources/"

# Fix hardcoded paths in the launcher script
sed -i "s|/usr/bin|$TERMUX_PREFIX/bin|g
        s|/usr/share/your-app|$TERMUX_PREFIX/lib/your-app|g
        s|/proc/version|/dev/null|g" \
    "$TERMUX_PREFIX/lib/your-app/bin/your-app"

ln -sfr "$TERMUX_PREFIX/lib/your-app/bin/your-app" "$TERMUX_PREFIX/bin/your-app"
```

---

## Cross-Cutting Build Patterns

These apply to Packages 1 and 2.

### Merged sysroot

Chromium does not use the normal NDK sysroot. It needs a merged sysroot with both
NDK headers and all Termux library headers. Build once and cache:

```bash
if [ ! -d "$TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH" ]; then
    mkdir -p "$TERMUX_PKG_TMPDIR/sysroot/usr/{include,lib,bin}"
    pushd "$TERMUX_PKG_TMPDIR/sysroot"
    cp -R "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/"* usr/include/
    cp -R "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/include/$TERMUX_HOST_PLATFORM/"* usr/include/
    cp -R "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/$TERMUX_PKG_API_LEVEL/"* usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_shared.so" usr/lib/
    cp "$TERMUX_STANDALONE_TOOLCHAIN/sysroot/usr/lib/$TERMUX_HOST_PLATFORM/libc++_static.a" usr/lib/
    cp -Rf "$TERMUX_PREFIX/include/"* usr/include/
    cp -Rf "$TERMUX_PREFIX/lib/"* usr/lib/
    ln -sf /data ./data
    popd
    mv "$TERMUX_PKG_TMPDIR/sysroot" "$TERMUX_PKG_CACHEDIR/sysroot-$TERMUX_ARCH"
fi
```

### Dummy libraries

Bionic merges `libpthread`, `librt`, and `libresolv` into `libc`. Chromium's linker
scripts still ask for them by name. Create stubs before the build:

```bash
echo "INPUT(-llog -liconv -landroid-shmem)" > "$TERMUX_PREFIX/lib/librt.so"
echo '!<arch>' > "$TERMUX_PREFIX/lib/libpthread.a"
echo '!<arch>' > "$TERMUX_PREFIX/lib/libresolv.a"
ln -sfr "$TERMUX_PREFIX/lib/libffi.a" "$TERMUX_PREFIX/lib/libffi_pic.a"
```

Always clean up in `termux_step_post_make_install`:

```bash
termux_step_post_make_install() {
    rm "$TERMUX_PREFIX/lib/"{libpthread.a,libresolv.a,libffi_pic.a,librt.so}
}
```

### Unversioned `.so` in `dlopen()` calls

Termux libraries have no version suffixes. Every `dlopen("libfoo.so.1")` call in
Chromium must be patched:

```c
#ifdef __TERMUX__
  static void* handle = dlopen("libfoo.so", RTLD_LAZY);
#else
  static void* handle = dlopen("libfoo.so.1", RTLD_LAZY);
#endif
```

This is one of the most common recurring patches across all Chromium versions.

### `__TERMUX__` vs `__ANDROID__` guard rule

- Use `#ifdef __TERMUX__` when Termux needs behaviour different from **both** desktop Linux and Android (e.g. disable sandbox, disable `/dev/shm`).
- Use `defined(__ANDROID__) && !defined(__TERMUX__)` when Android-specific code (JNI, ATrace, system properties) must **not** run in Termux.

### Key `args.gn` settings

```gn
use_udev = false
use_ozone = true
ozone_platform = "x11"         # Termux:X11
ozone_platform_wayland = false
use_allocator_shim = false
use_partition_alloc_as_malloc = false
use_alsa = false
use_pulseaudio = true
rtc_use_pipewire = false
use_vaapi = false
is_cfi = false
use_thin_lto = false
use_jumbo_build = true          # cuts build time ~40%
treat_warnings_as_errors = false
custom_target_rust_abi_target = "$CARGO_TARGET_NAME"
```

---

## Dependency Chain and Build Order

```
your-app-host-tools   ← build first; outputs land in opt/
       ↓  BUILD_DEPENDS
your-app              ← build second; 9xxx patches pull from opt/
       ↓  DEPENDS (runtime)
your-app-ui           ← build last; npm/gulp on top of the engine
```

1. Build and install `your-app-host-tools`
2. Build and install `your-app` (Electron engine binary)
3. Build `your-app-ui` (the user-facing application package)
