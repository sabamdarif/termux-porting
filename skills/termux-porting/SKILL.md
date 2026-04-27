---
name: termux-porting
description: >
  Expert guide for porting and patching Linux applications to run under Termux on Android,
  with minimal code changes. Use this skill whenever the user wants to: port a Linux app to
  Termux, patch a package to build under Android/NDK, write or fix a Termux build.sh or
  build.gradle for a package, debug cross-compilation errors, create .patch files for Termux,
  handle Termux-specific filesystem paths, deal with KDE/Qt packages on Termux, work with
  GObject Introspection for Termux, write termux_step_* functions, or ask anything about
  Termux package building, the package-builder Docker image, NDK cross-compilation, or
  Termux's prefix filesystem layout. Always trigger on any mention of Termux packaging,
  build.sh, termux_step_, TERMUX_PKG_, Android NDK cross-compilation, or porting Linux
  software to Android/Termux.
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

## Workflow: Porting a New Package

### Step 0 — Verify Workspace Structure

**Before doing anything else, confirm the user has the correct directory layout.**
Ask them to run `ls` in their root working folder and check that it matches this structure:

```
<ROOT-FOLDER>/
├── <package-source-dir>/     ← upstream source code (cloned or extracted)
└── termux-packages/          ← user's fork of https://github.com/termux/termux-packages
```

**Both must be siblings under the same root folder — not nested inside each other.**

If the structure is wrong or incomplete, **stop and tell the user exactly what to do**
before proceeding. Use this exact guidance:

---

**If `termux-packages/` is missing:**
```bash
# Fork https://github.com/termux/termux-packages on GitHub first, then:
git clone https://github.com/<your-username>/termux-packages.git
```

**If the package source directory is missing:**
```bash
# For a tarball release:
wget https://example.com/foo-1.0.tar.gz
tar xf foo-1.0.tar.gz
# Results in foo-1.0/ next to termux-packages/

# For a git repo:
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

**If the user says "this package is based on X" or "X is already in Termux" — do BOTH checks below, in order. Do not skip either.**

---

**1. Check the Termux repo for the related package.**

Fetch and read the existing package's `build.sh` and every patch file before writing a single line:

```
https://github.com/termux/termux-packages/tree/master/packages/<pkgname>/
https://github.com/termux/termux-packages/tree/master/x11-packages/<pkgname>/
https://github.com/termux/termux-packages/tree/master/root-packages/<pkgname>/
```

Extract from it:
- How deps are listed (`TERMUX_PKG_DEPENDS`, `TERMUX_PKG_BUILD_DEPENDS`)
- Which configure flags are set (`TERMUX_PKG_EXTRA_CONFIGURE_ARGS`)
- Which `termux_step_*` functions are used and why
- What patches exist and what problem each one solves
- Any host build setup, GIR handling, or cross pkg-config wrappers

The new package is likely a fork, plugin, or sibling of this package — it will need the same or very similar fixes. Reuse patches where applicable.

**2. Also check Arch Linux for the same package — always, even when a Termux reference exists.**

The Arch PKGBUILD will reveal deps and configure flags that the Termux package may not have
(because Termux disabled features), upstream patches, and the canonical source URL:

```
https://archlinux.org/packages/<pkgname>/
https://aur.archlinux.org/packages/<pkgname>/
https://gitlab.archlinux.org/archlinux/packaging/packages/<pkgname>/
```

Cross-reference both. Termux tells you what to patch for Android; Arch tells you what the
full upstream build looks like and what you may be missing.

---

**If no Termux reference is given — check Arch Linux only.**
Termux's package system is closely modelled on Arch — the PKGBUILD will give you deps,
source URL, configure flags, patches, and submodule quirks almost directly translatable
to `build.sh`.

**Where to find the Arch package:**
- https://archlinux.org/packages/ — official packages
- https://aur.archlinux.org/ — AUR (community packages)
- https://gitlab.archlinux.org/archlinux/packaging/packages/ — source with patches

**Also always check if Termux already has something related:**
- https://github.com/termux/termux-packages/tree/master/packages
- https://github.com/termux/termux-packages/tree/master/x11-packages
- https://github.com/termux/termux-packages/tree/master/root-packages

**What to extract from the Arch PKGBUILD:**

| Arch field | Maps to Termux |
|---|---|
| `depends` | `TERMUX_PKG_DEPENDS` (map pkg names to Termux equivalents) |
| `makedepends` | `TERMUX_PKG_BUILD_DEPENDS` |
| `optdepends` | `TERMUX_PKG_RECOMMENDS` |
| `source` | `TERMUX_PKG_SRCURL` + `TERMUX_PKG_SHA256` |
| `pkgver` | `TERMUX_PKG_VERSION` |
| `pkgrel` | `TERMUX_PKG_REVISION` |
| `url` | `TERMUX_PKG_HOMEPAGE` |
| `license` | `TERMUX_PKG_LICENSE` (use SPDX identifier) |
| `-D` flags in `build()` | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` |
| `.patch` files in `prepare()` | Reuse or adapt as Termux patches |
| `git submodule` in `prepare()` | Use `git+https://...` as `TERMUX_PKG_SRCURL`, handle submodules in `termux_step_post_get_source` |

**Package name mapping — common differences:**

| Arch | Termux |
|---|---|
| `glib2` | `glib` |
| `cairo` | `libcairo` |
| `gobject-introspection` (makedep) | `g-ir-scanner` (build dep) + `gobject-introspection` (runtime dep) |
| `gtk3`, `gtk4` | same |
| `libpeas` | same |

After gathering info from Arch, also read the upstream `README`/`meson.build`/`CMakeLists.txt`
to identify features that won't work on Android (udev, systemd, polkit, hardware X11 modules)
that Arch doesn't need to worry about.

### Step 2 — Create `build.sh`

Translate the Arch PKGBUILD into a Termux `build.sh`. Example — `gedit`:

```bash
# Arch: url + pkgdesc + license + pkgver
TERMUX_PKG_HOMEPAGE=https://gedit-technology.github.io/apps/gedit/
TERMUX_PKG_DESCRIPTION="GNOME Text Editor"
TERMUX_PKG_LICENSE="GPL-2.0"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="50.0"

# Arch source was git+https with submodules — use same in Termux
TERMUX_PKG_SRCURL="git+https://gitlab.gnome.org/World/gedit/gedit"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
TERMUX_PKG_AUTO_UPDATE=true

# Arch depends → TERMUX_PKG_DEPENDS (map names: cairo→libcairo, glib2→glib, etc.)
TERMUX_PKG_DEPENDS="gdk-pixbuf, glib, gobject-introspection, gsettings-desktop-schemas, gspell, gtk3, libcairo, libgedit-amtk, libgedit-gfls, libgedit-gtksourceview, libgedit-tepl, libpeas, pango"

# Arch makedepends → TERMUX_PKG_BUILD_DEPENDS (gobject-introspection → g-ir-scanner + glib-cross)
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"

# Arch optdepends → TERMUX_PKG_RECOMMENDS
TERMUX_PKG_RECOMMENDS="gedit-help"

# GIR settings (needed because gedit uses gobject-introspection)
TERMUX_PKG_VERSIONED_GIR=false
TERMUX_PKG_DISABLE_GIR=false

# Arch build() -D flags → TERMUX_PKG_EXTRA_CONFIGURE_ARGS (drop gtk_doc, tests)
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Dgtk_doc=false
"

termux_step_pre_configure() {
    termux_setup_gir
    termux_setup_glib_cross_pkg_config_wrapper
}
```

Subpackage (`gedit-help.subpackage.sh`) for optional large content:
```bash
TERMUX_SUBPKG_INCLUDE="share/help/"
TERMUX_SUBPKG_DESCRIPTION="Gedit help files"
TERMUX_SUBPKG_PLATFORM_INDEPENDENT=true
```

**Key translation decisions shown here:**
- `gtk_doc=false` — never build docs in Termux
- `require_all_tests=true` removed — never run tests during cross-compilation
- `gobject-introspection` makedep splits into `g-ir-scanner` (build) + runtime dep
- `glib-cross` added alongside `glib` — needed for cross pkg-config wrapper
- Help files split into a subpackage — keeps main install size small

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

Generated with `git diff` or `diff -u`. Save with the helper script (see below).

### Step 5 — Install `savepatch` (one-time setup)

`savepatch` is a small bash helper bundled with this skill. It takes a git commit hash,
derives a numbered filename from the commit subject, and writes the patch to a `patches/`
folder. Install it once on your machine:

```bash
# Copy from the skill's scripts folder to somewhere on your PATH
cp /path/to/termux-porting/scripts/savepatch ~/.local/bin/savepatch
chmod +x ~/.local/bin/savepatch
```

Or if you have the `.skill` file installed, the script is at:
`~/.config/claude/skills/termux-porting/scripts/savepatch`

**Usage:**
```bash
savepatch <commit-hash>
# Example:
savepatch 43184d474a753ede9c2ccecb1396e24604bd613e
# → saves patches/0001-termux-fix-glob-for-android-bionic.patch
```

It auto-increments the numeric prefix (`0001-`, `0002-`, ...) based on existing files in
`patches/`, and derives the filename from the commit subject line.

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

---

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

## Complex Packages

For patterns not covered in the main workflow — git submodules, host builds, vendored
libraries, autotools quirks, Rust/Go/Python extensions, Meson wrap dependencies, API
level constraints, and the "when it seems impossible" troubleshooting ladder — read
[references/complex-packages.md](references/complex-packages.md).

---

## Package Naming & Finding Packages

Termux generally uses the same package names as Arch Linux. To verify:
- Check folder names at: `https://github.com/termux/termux-packages` under `packages/`, `root-packages/`, and `x11-packages/`
- Reference how Arch Linux maintains their packages; Termux sometimes reuses Arch patches

---

## Step 6 — Create the Package Folder Structure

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

## Step 7 — Test the Build

**Never run the build yourself. Always tell the user to run it and then stop and wait.**

Once the package folder is ready, give the user this command and ask them to run it:

```bash
# From your termux-packages repo root:
./build-package.sh -a aarch64 <pkgname>

# If dependencies are already in the Termux repo (faster):
./build-package.sh -a aarch64 -I <pkgname>
```

Common arch values: `aarch64` (most devices, default), `arm`, `x86_64`, `i686`.

If the Docker builder image hasn't been pulled yet:
```bash
docker pull ghcr.io/termux/package-builder:latest
```

After giving the command, **stop completely and ask the user:**

> "Please run that now and let me know what happens — paste the full output if there's an error."

**Do not proceed, do not guess what might happen, do not pre-emptively suggest fixes.**
Wait for the user to report back with either a success or the actual build log.
Everything after this point depends entirely on what the real build output says.

---

## Step 8 — Patch Feedback Loop

### If the user says YES ✅

Each logical fix should be its own commit and its own patch file. Commit and save them one at a time:

```bash
# For each individual fix, stage only the relevant files
git add path/to/changed/file.c meson.build   # only files for THIS fix
git commit -m "termux: fix glob for android bionic"

# Save that specific commit as a patch
savepatch $(git rev-parse HEAD)
# → saves e.g. patches/0001-termux-fix-glob-for-android-bionic.patch
```

Repeat for each separate fix — one commit, one patch file:
```bash
git add meson_options.txt src/udev-manager.c
git commit -m "termux: make udev optional"
savepatch $(git rev-parse HEAD)
# → patches/0002-termux-make-udev-optional.patch
```

Never mix unrelated changes into a single commit/patch. Good commit message prefixes:
- `termux: fix ...` for Bionic/Android compat fixes
- `termux: disable ...` for features being turned off
- `termux: replace hardcoded paths` for path patches

Once all patches are saved, copy them all into the package folder alongside `build.sh`:

```bash
cp patches/*.patch ~/termux-packages/x11-packages/foo/
# (or packages/foo/ or root-packages/foo/)
```

### If the user says NO ❌

Ask the user to share the full error log. Then:
1. Read the error carefully — identify whether it's a linker error, missing header, configure
   failure, runtime crash, or something else
2. Diagnose using [references/porting-problems.md](references/porting-problems.md)
   for Bionic/NDK/OS-level issues, or [references/complex-packages.md](references/complex-packages.md)
   for build system, language runtime, or complex dependency issues
3. Propose a targeted fix — a new or updated patch, a new configure flag, or a new dependency
4. Walk the user through applying the fix
5. Tell the user to run `./build-package.sh -a aarch64 <pkgname>` again, then **stop and wait for them to report back**.

There is always a solution. Repeat this loop until the build succeeds and the package
installs and runs correctly.

---

## Build Variables Reference

Read [references/build-variables.md](references/build-variables.md) for the full list of
`TERMUX_PKG_*` and `TERMUX_*` variables, and [references/build-functions.md](references/build-functions.md)
for all utility and step functions.
