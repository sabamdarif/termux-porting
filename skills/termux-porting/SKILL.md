---
name: termux-porting
description: >
  Expert guide for porting and patching Linux applications to run under Termux on Android,
  with minimal code changes. Use this skill whenever the user wants to: port a Linux app to
  Termux, patch a package to build under Android/NDK, write or fix a Termux build.sh or
  build.gradle for a package, debug cross-compilation errors (Exec format error, MIME cache
  errors, undefined symbols), create .patch files for Termux, handle Termux-specific
  filesystem paths, deal with KDE/Qt packages on Termux, work with GObject Introspection
  for Termux, port GNOME/GTK Python apps, port Electron/Chromium apps, upgrade existing
  Termux ports to new versions, write termux_step_* functions, or ask anything about Termux
  package building, the package-builder Docker image, NDK cross-compilation, or Termux's
  prefix filesystem layout. Always trigger on any mention of Termux packaging, build.sh,
  termux_step_, TERMUX_PKG_, Android NDK cross-compilation, gnome.post_install errors,
  host_machine.system() checks, or porting Linux software to Android/Termux.
---

# Termux Porting Skill

This skill guides you in porting Linux applications to Termux with minimal code changes,
producing correct `build.sh` files, unified-format patch files, and proper `build.gradle`
or `CMake` configure flags.

**Termux is not a normal Linux.** Keep these differences in mind at all times:

| Normal Linux | Termux |
|---|---|
| Root `/` | `$PREFIX` = `/data/data/com.termux/files/usr` |
| `/usr/bin`, `/usr/lib` | `$PREFIX/bin`, `$PREFIX/lib` |
| `/home/user` | `$TERMUX_HOME` = `/data/data/com.termux/files/home` |
| glibc | Bionic (Android's libc) — many GNU extensions missing |
| Full POSIX | Partial POSIX — no `glob`, limited signals, etc. |

**Build environment:** Cross-compilation inside `ghcr.io/termux/package-builder:latest` Docker image,
using Android NDK on top of the latest Ubuntu LTS. Key variable: `$TERMUX_PREFIX` (inside the builder).

---

## Non-Negotiable Rules

These apply to every single porting task, no exceptions:

1. **Always read `references/arch-termux-reference.md` before writing a single line of `build.sh`.**
   Every new package port starts there — field mapping, dep name lookup, source URL rules,
   worked example. If you skip it you are guessing at information that is written down.

2. **Never run `./scripts/run-docker.sh ./build-package.sh` yourself. Ever. Under any circumstances.**
   Do not run it "just to check", do not run it to get an error message, do not run it even
   if the user seems to expect you to. Always write out the exact command, hand it to the user,
   and stop talking. Wait for them to paste the output back.

3. Never fill in `TERMUX_PKG_SHA256` unless you already have the archive. Leave the placeholder.

4. **Always check the local codebase first — never go remote unless local is broken.**
   When porting or fixing any package, the very first action is to locate and read
   the actual files on disk: the `termux-packages/` folder and the package source
   directory. Read `build.sh`, patches, and source files from the local tree.
   Only fall back to the remote repo (GitHub, upstream) if the local copy is
   confirmed missing, corrupted, or incomplete.

5. **Detect whether the user is building locally (Docker) or via GitHub Actions before
   Step 7.** The command to run and the way to get output differs completely. Detection
   happens at Step 7 — not earlier. See Step 7 for the detection procedure.

---

## Workflow: Porting a New Package

### Step 0 — Verify Workspace Structure

🛑 **Before doing anything else — before reading a PKGBUILD, before checking deps,
before writing a single line — locate and confirm the local codebase on disk.**

Ask the user to run `ls` in their root working folder and verify both folders exist:

```
<ROOT-FOLDER>/
├── <package-source-dir>/     ← upstream source code (cloned or extracted)
└── termux-packages/          ← user's fork of https://github.com/termux/termux-packages
```

**Both must be siblings under the same root folder — not nested inside each other.**

---

Once confirmed, all subsequent file reads — `build.sh`, patches, source files,
`meson.build`, `CMakeLists.txt`, anything — must come from these local folders.
**Do not fetch from GitHub or any remote URL to inspect file contents unless the
local copy is confirmed missing, corrupted, or incomplete.**

If the structure is wrong or incomplete, **stop and tell the user exactly what to do**
before proceeding. Use this exact guidance:

---

**If `termux-packages/` is missing:**

Clone your fork of `https://github.com/termux/termux-packages` into the root working
folder (the same folder where the package source directory lives), so both sit side by side.

**If the package source directory is missing:**

Always prefer the release tarball over a git clone (faster, stable SHA256).
Check `https://github.com/<owner>/<repo>/releases/latest` for the source archive.

```bash
# Download and extract the release tarball:
wget https://github.com/<owner>/<repo>/releases/download/v1.0/<repo>-1.0.tar.gz
tar xf <repo>-1.0.tar.gz
# Results in <repo>-1.0/ next to termux-packages/

# Then git-init it so you can commit changes and generate patches with savepatch:
cd <repo>-1.0
git init
git add -A
git commit -m "orig"
# Now edit files, commit, and run savepatch as normal
```

```bash
# Only use a git clone if no release tarball exists at all:
git clone https://github.com/upstream/foo.git
# Results in foo/ next to termux-packages/
```

**If they are nested (e.g. source is inside `termux-packages/`):**
```bash
# Move the source out to the root folder:
mv termux-packages/foo ../foo
```

**The correct layout should look like:**
```
my-porting-workspace/
├── foo-1.0/               ← package source (name matches the package + version)
└── termux-packages/       ← your fork
    └── packages/
    └── x11-packages/
    └── root-packages/
```

The package folder for the new port goes inside the appropriate subdirectory of
`termux-packages/` — **not** at the root level:
- GUI/X11 apps → `termux-packages/x11-packages/<pkgname>/`
- Root-only tools → `termux-packages/root-packages/<pkgname>/`
- Everything else → `termux-packages/packages/<pkgname>/`

**Do not proceed to Step 1 until this structure is confirmed.**

---

### Step 1 — Research: Find the Best Reference

🛑 **STOP. Read [references/arch-termux-reference.md](references/arch-termux-reference.md) in full before continuing.**

This is mandatory for every new package port. It contains the complete Arch↔Termux
field mapping, package name lookup procedure, source URL priority rules (tarball vs git),
PKGBUILD → `build.sh` translation rules, and a full worked example. There is no shortcut.

**Do in this order — do not skip either:**
1. Search the user's local `termux-packages/` folder for any existing port of this package
   (including `disabled-packages/`). If found, read its `build.sh` and every patch file.
2. Find and read the Arch PKGBUILD for this package (official repo or AUR). It gives you
   the authoritative dep list, configure flags, patches, and source URL.

**Do not proceed to Step 2 until both checks are done.**

### Step 2 — Create `build.sh`

Translate the Arch PKGBUILD using the field mapping in
[references/arch-termux-reference.md](references/arch-termux-reference.md).

Minimum required variables for any package:

```bash
TERMUX_PKG_HOMEPAGE=""
TERMUX_PKG_DESCRIPTION=""
TERMUX_PKG_LICENSE=""
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION=""
TERMUX_PKG_SRCURL=""
# Only fill SHA256 if you already have the source archive in hand.
# Never download it just to get the hash — leave this placeholder instead
# and let the user run: sha256sum <source.tar.gz>
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
TERMUX_PKG_DEPENDS=""
```

Choose the right build system setup function (call in `termux_step_pre_configure` if needed):
- CMake → `termux_setup_cmake` (usually auto-detected)
- Meson → `termux_setup_meson`; also add `export TERMUX_MESON_ENABLE_SOVERSION=1` for libraries
- Vala → add `valac` to `TERMUX_PKG_BUILD_DEPENDS`; enable vapi unless it causes build failures
- Rust → `termux_setup_rust`
- Go → `termux_setup_golang`
- Node → `termux_setup_nodejs`
- Blueprint (`.blp` UI files) → `termux_setup_bpc`

For packages that should auto-update when new upstream versions are released, add:
```bash
TERMUX_PKG_AUTO_UPDATE=true
```

### Step 3 — Identify What Needs Patching

Common issues to look for:
- Hardcoded `/usr`, `/etc`, `/var`, `/tmp` paths → replace with `$PREFIX` equivalents
- Use of `glob`/`globfree` → missing in Bionic; needs `-landroid-glob` + `libandroid-glob` dep
- Use of `getpwuid`, `getgrgid` → limited in Bionic
- `execinfo.h` / `backtrace()` → not available
- Assuming `/proc/self/exe` or other `/proc` entries
- Features that require X11, D-Bus, systemd, udev, logind → disable with CMake/meson flags first

### Step 4 — Write Minimal Patches

**Rules:**
1. Make the fewest changes necessary — do not refactor
2. Never break existing logic or features that work on Linux
3. Wrap Android-specific code in `#ifdef __ANDROID__` or `#ifdef __BIONIC__` blocks
4. Only create a Termux-specific reimplementation if the changes would be so massive that future version upgrades become impractical
5. Don't indent unnecessarily — extra whitespace creates noise in patch context lines
6. Disable features that are impossible on Android rather than trying to emulate them, *unless* that feature is required by other components

**One patch per problem — never bundle unrelated changes into one file.**
Split patches by their purpose, for example:

| Patch file | What it fixes |
|---|---|
| `0001-fix-glob-for-android.patch` | Link against `libandroid-glob` |
| `0002-disable-udev.patch` | Make udev optional via build flag |
| `0003-fix-hardcoded-paths.patch` | Replace `/usr`, `/etc`, `/tmp` with `@TERMUX_PREFIX@` |
| `0004-disable-systemd.patch` | Guard systemd includes behind `HAVE_SYSTEMD` |

This makes each patch self-contained — when upgrading to a new upstream version, you can
apply, skip, or update each patch independently without untangling unrelated changes.

**Patch format — Unified diff:**
```
--- a/path/to/file.c
+++ b/path/to/file.c
@@ -N,M +N,M @@
 context line
-removed line
+added line
 context line
```

**How to create a patch — strict workflow:**

`savepatch` is a small bash helper bundled with this skill at `scripts/savepatch`.
It takes a git commit hash, derives a numbered filename from the commit subject,
and writes the patch to a `patches/` folder. Install it once:
```bash
cp /path/to/termux-porting/scripts/savepatch ~/.local/bin/savepatch
chmod +x ~/.local/bin/savepatch
```

1. Make your changes inside the **package source directory** (never inside `termux-packages/`)
2. Stage and commit only the files for this one fix:
   ```bash
   git add path/to/changed/file.c
   git commit -m "termux: fix glob for android bionic"
   ```
3. Run `savepatch` with that commit hash:
   ```bash
   savepatch $(git rev-parse HEAD)
   # → writes patches/0001-termux-fix-glob-for-android-bionic.patch
   ```
4. **Copy** (do not move) the patch into the termux-packages folder:
   ```bash
   cp patches/0001-termux-fix-glob-for-android-bionic.patch \
      ../termux-packages/x11-packages/<pkgname>/
   ```
5. **Do not discard or reset your changes after committing.** The next fix must be
   committed on top of the previous one. If two patches touch the same file or nearby
   lines, the second patch's context lines must reflect the already-patched state —
   otherwise `git apply` will fail when applying both patches in sequence.

Repeat steps 1–5 for every separate fix. Each commit builds on the last.

Good commit message prefixes:
- `termux: fix ...` for Bionic/Android compat fixes
- `termux: disable ...` for features being turned off
- `termux: replace hardcoded paths` for path patches

---

## Cross-Compilation Errors — Quick Reference

The most common errors and their fixes are listed here. For the full reference
(including NDK compiler issues, pkg-config failures, D-Bus, RTLD flags, Android
OS-level restrictions, and all Bionic differences), read
[references/porting-problems.md](references/porting-problems.md).

### `ld.lld: error: undefined symbol: glob, globfree`
```bash
LDFLAGS+=" -landroid-glob"
TERMUX_PKG_DEPENDS+=" libandroid-glob"
```

### Missing `__environ` / `environ`
```bash
LDFLAGS+=" -landroid-support"
TERMUX_PKG_DEPENDS+=" libandroid-support"
```

### `error: 'execinfo.h' file not found`
Disable backtraces via configure flag, or patch with `#ifdef __BIONIC__` guard.

### Hardcoded `/usr/share/locale` or `OSError: [Errno 22]` from `bindtextdomain`
```diff
-#define LOCALEDIR "/usr/share/locale"
+#define LOCALEDIR "@TERMUX_PREFIX@/share/locale"
```
For Python apps that crash at launch: wrap `locale.bindtextdomain()` in `try/except OSError`.
Full decision tree: [references/porting-problems.md](references/porting-problems.md) → *Locale / Gettext Support*.

### Hardcoded `/usr` or `/etc` paths
Patch with `@TERMUX_PREFIX@` placeholders (substituted at build time).

### CMake `Could NOT find Foo` — library exists but not detected
```bash
termux_step_pre_configure() {
    termux_setup_glib_cross_pkg_config_wrapper  # for GLib
    termux_setup_wayland_cross_pkg_config_wrapper  # for Wayland
    # Or: export PKG_CONFIG_LIBDIR="$TERMUX_PREFIX/lib/pkgconfig"
}
```

### Atomic ops: `undefined reference to '__atomic_load_8'`
```bash
LDFLAGS+=" -latomic"
```

### Warnings-as-errors breaking the build
```bash
CFLAGS+=" -Wno-error"
CXXFLAGS+=" -Wno-error"
```

## KDE / Qt Packages

See [references/kde-porting.md](references/kde-porting.md) for full details.

Quick checklist:
- Set `-DCMAKE_SYSTEM_NAME=Linux` to prevent KDE from detecting Android and disabling features
- Use `-DKDE_INSTALL_QMLDIR=lib/qt6/qml` and `-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins`
- For any package using `kconfig_compiler_kf6`, add `kf6-kconfig-cross-tools` to `TERMUX_PKG_BUILD_DEPENDS`
  and conditionally set `-DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/`
- Disable hardware modules like `-DBUILD_KCM_MOUSE_X11=OFF` where not applicable

---

## GObject Introspection (GIR)

GIR cannot be cross-compiled inside the builder — the scanner must execute the compiled
code, which requires running ARM binaries on an x86_64 host. The solution is to generate
the GIR XML dump files on a native Linux PC and commit them to the package folder.

Full instructions: [references/gir.md](references/gir.md)

---

## Electron / Chromium Applications

Electron apps bundle a full Chromium engine. Compiling takes 6+ hours, exceeding
CI time limits, so the port is split across three packages (host-tools → engine → app).

Full instructions: [references/electron-packages.md](references/electron-packages.md)

---

## Complex Packages

For patterns not covered in the main workflow — git submodules, host builds, vendored
libraries, autotools quirks, Rust/Go/Python extensions, Meson wrap dependencies, API
level constraints, and the "when it seems impossible" troubleshooting ladder — read
[references/complex-packages.md](references/complex-packages.md).

---

## Package Naming & Subdir Selection

See [references/arch-termux-reference.md](references/arch-termux-reference.md) for the full
package name mapping table (Arch → Termux) and subdir selection rules (`packages/`,
`x11-packages/`, `root-packages/`). Termux generally uses the same names as Arch Linux.

---

## Step 5 — Create the Package Folder Structure

Once `build.sh` and all patches are ready, create the correct folder inside the
`termux-packages` repo clone. Choose the right channel:

| Channel | Folder | When to use |
|---|---|---|
| Main | `packages/<pkgname>/` | CLI tools, libraries, most packages |
| X11 | `x11-packages/<pkgname>/` | GUI apps needing X11/Wayland display |
| Root | `root-packages/<pkgname>/` | Packages requiring root access |

The folder layout:

```
packages/foo/
├── build.sh          ← package metadata + build steps
├── 0001-some-fix.patch
├── 0002-another-fix.patch
└── foo-dev.subpackage.sh   ← optional, for -dev subpackages
```

Patches go directly alongside `build.sh` — no subdirectory needed. The build system
applies all `*.patch` files in the package folder automatically at `termux_step_patch_package`.

---

## Step 6 — Test the Build

🛑 **You must never run this command yourself. Not once. Not ever. Hand it to the user and stop.**

#### Detect the Build Environment first

Before giving any command, confirm how the user is building. If it hasn't come up yet:

**Option A — ask directly:**
> "Are you building locally with Docker, or via GitHub Actions?"

**Option B — detect from the system** (if context is still unclear):
```bash
# Ask the user to run both:
docker info 2>/dev/null | grep -i "server version" && echo "Docker running" || echo "Docker not running/not installed"
docker images 2>/dev/null | grep -i "termux/package-builder" && echo "Builder image present" || echo "Builder image not found"
```

| Result | Conclusion |
|--------|-----------|
| Docker running + builder image present | Local Docker — use `./scripts/run-docker.sh` |
| Docker running, image missing | Local Docker — tell them to run `docker pull ghcr.io/termux/package-builder:latest` first |
| Docker not installed / not running | GitHub Actions — see below |

---

#### If building locally (Docker)

All build commands must go through `./scripts/run-docker.sh` from inside `termux-packages/`.
Never run them on the host directly — the host has no cross-compilation toolchain or sysroot.

**To check whether a package exists in Termux, always use the folder + `build.sh` method
(see `references/arch-termux-reference.md`). Never use `pkg-config`, `dpkg`, or any
other runtime tool inside the builder to look up package availability — those check the
builder sysroot state, not whether the package is actually maintained in termux-packages.**

Give the user the exact command to run:

```bash
# From inside your termux-packages/ directory:
cd termux-packages
./scripts/run-docker.sh ./build-package.sh -a aarch64 <pkgname>

# If dependencies are already installed on the device (faster, skips dep build):
./scripts/run-docker.sh ./build-package.sh -a aarch64 -I <pkgname>
```

#### If building via GitHub Actions

You cannot run any inspection commands directly. Instead:
- Tell the user to push the current `build.sh` and patches to their fork and trigger the workflow
- Ask them to download the full log (Actions tab → failed job → Download logs) and paste the relevant portion
- Diagnose entirely from the pasted log

---

After giving the command, **stop completely and ask the user:**

> "Please run that now and let me know what happens — paste the full output if there's an error."

**Do not proceed, do not guess what might happen, do not pre-emptively suggest fixes.**
Wait for the user to report back with either a success or the actual build log.
Everything after this point depends entirely on what the real build output says.

---

## Step 7 — Patch Feedback Loop

### If the build succeeds ✅

Congratulations — the package is ready. If additional patches are needed later
(e.g. runtime issues on the device), follow the patch workflow in Step 4.

### If the build fails ❌

Ask the user to share the full error log. Then:
1. Read the error carefully — identify whether it's a linker error, missing header, configure
   failure, runtime crash, or something else
2. Diagnose using [references/porting-problems.md](references/porting-problems.md)
   for Bionic/NDK/OS-level issues, or [references/complex-packages.md](references/complex-packages.md)
   for build system, language runtime, or complex dependency issues
3. Propose a targeted fix — a new or updated patch, a new configure flag, or a new dependency
4. Create patches using the workflow from Step 4 (commit → `savepatch` → copy)
5. Tell the user to run `cd termux-packages && ./scripts/run-docker.sh ./build-package.sh -a aarch64 <pkgname>` again, then **stop and wait for them to report back**.

There is always a solution. Repeat this loop until the build succeeds and the package
installs and runs correctly.

---

## Upgrading an Existing Port

When a package already exists in Termux and needs a version bump:

1. **Update `TERMUX_PKG_VERSION`** in `build.sh` to the new version
2. **Update `TERMUX_PKG_SRCURL`** if the URL pattern changed
3. **Clear `TERMUX_PKG_SHA256`** — set it to the placeholder and let the user
   download the new tarball and run `sha256sum` on it
4. **Check if existing patches still apply** — download the new source, apply each
   patch with `git apply --check`, and fix any that fail:
   - If the patch context has shifted, update the context lines
   - If upstream merged the fix, drop the patch entirely
   - Renumber remaining patches to stay sequential (`0001-`, `0002-`, ...)
5. **Check for new dependencies** — compare the old and new `meson.build`/`CMakeLists.txt`
   for added `dependency()` calls or new `find_package()` requirements
6. **Re-run the build** and go through the Step 7 feedback loop as normal

When dropping a patch that upstream merged:
```bash
# Remove the merged patch
rm termux-packages/x11-packages/<pkgname>/0002-fix-foo.patch
---

## Build Variables Reference

Read [references/build-variables.md](references/build-variables.md) for the full list of
`TERMUX_PKG_*` and `TERMUX_*` variables, and [references/build-functions.md](references/build-functions.md)
for all utility and step functions.
