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
producing correct `build.sh` files, unified-format patch files, and proper configure flags.

**Termux is not a normal Linux.** Keep these differences in mind at all times:

| Normal Linux | Termux |
|---|---|
| Root `/` | `$PREFIX` = `/data/data/com.termux/files/usr` |
| `/usr/bin`, `/usr/lib` | `$PREFIX/bin`, `$PREFIX/lib` |
| `/home/user` | `$TERMUX_HOME` = `/data/data/com.termux/files/home` |
| glibc | Bionic (Android's libc) — many GNU extensions missing |
| Full POSIX | Partial POSIX — no `glob`, limited signals, etc. |

**Path Replacements** — all hardcoded Linux paths in source code must be patched:

| Linux Path | Termux Replacement |
|---|---|
| `/usr/` | `@TERMUX_PREFIX@/` |
| `/etc` | `@TERMUX_PREFIX@/etc` |
| `/tmp` | `@TERMUX_PREFIX@/tmp` |
| `/home` | `@TERMUX_HOME@` |
| `/opt` | `@TERMUX_PREFIX@/opt` |
| `/lib`, `/lib64` | `@TERMUX_PREFIX@/lib` (no lib64) |
| `/bin` | `@TERMUX_PREFIX@/bin` |

The `@TERMUX_PREFIX@` and `@TERMUX_HOME@` placeholders are substituted by the build
system from `$TERMUX_PREFIX` and `$TERMUX_HOME`.

**Build environment:** Cross-compilation inside `ghcr.io/termux/package-builder:latest`
Docker image, using Android NDK on top of the latest Ubuntu LTS.

---

## Non-Negotiable Rules

1. **Never run `./scripts/run-docker.sh ./build-package.sh` yourself. Ever.**
   Always write the command, hand it to the user, and stop. Wait for them to report back.

2. Never fill in `TERMUX_PKG_SHA256` unless you already have the archive. Leave the placeholder.

3. **Always check the local codebase first — never go remote unless local is broken.**
   Read `build.sh`, patches, and source files from the local `termux-packages/` tree.

4. **Always use `savepatch` to generate patch files.** See
   [references/patch-workflow.md](references/patch-workflow.md) for the full workflow.

---

## Reference Files — When to Read Each

Not all references are needed for every package. Read them based on the package type
and what stage of porting you are in.

**ALWAYS read before writing `build.sh`:**

| File | What it provides |
|---|---|
| [arch-termux-reference.md](references/arch-termux-reference.md) | Arch↔Termux field mapping, dep name lookup, source URL rules, worked example |
| [build-variables.md](references/build-variables.md) | Full list of `TERMUX_PKG_*` and `TERMUX_*` variables |
| [build-functions.md](references/build-functions.md) | All step functions and utility functions |
| [porting-problems.md](references/porting-problems.md) | Bionic libc gaps, Android OS restrictions, `/proc` limitations, locale/gettext fixes, pkg-config/CMake discovery failures — essential knowledge for any port |

**ALWAYS read before creating patches:**

| File | What it provides |
|---|---|
| [patch-workflow.md](references/patch-workflow.md) | Patch format, savepatch usage, one-patch-per-problem rule, commit conventions |
| [complex-packages.md](references/complex-packages.md) | Host builds, vendored libraries, autotools/Rust/Go/Python quirks, Meson wrap deps, API level constraints, troubleshooting ladder |

**Read only when the package type requires it:**

| File | Read when… |
|---|---|
| [qt-porting.md](references/qt-porting.md) | Package uses Qt (Qt5/Qt6), KDE, KF5, or KF6 frameworks |
| [gir.md](references/gir.md) | Package uses GObject Introspection — detected by `gnome.generate_gir()` in meson.build, `gobject-introspection` in Arch makedepends, or `.gir`/`.typelib` files in install. **Must read** — GIR requires manual user steps. |
| [electron-packages.md](references/electron-packages.md) | Package is Electron or Chromium-based |

This approach keeps context usage efficient — large references are read at the stage
where their content is actually actionable, not all upfront.

---

## Workflow: Porting a New Package

### Step 0 — Source Acquisition

When the user says "port X" they may provide a URL. Handle it as follows:

**If the user provides a URL:**
1. Determine if it's a git repo URL (github.com, gitlab.com, etc.)
2. If git repo → check for release tarballs first:
   ```
   https://github.com/<owner>/<repo>/releases/latest
   ```
3. If a source tarball is available → download and extract it (always prefer tarballs)
4. If no tarball exists → clone the repo
5. After extracting a tarball, initialize a git repo so patches can be committed:
   ```bash
   cd <package-source-dir>
   git init && git add -A && git commit -m "orig"
   ```

**If the user provides no URL:**
1. Search for the package on GitHub/GitLab by name
2. Find the releases page → download tarball if available
3. If no tarball → clone the repo
4. Git-init as above if from tarball

**Always prefer tarball over git clone** — tarballs are faster, have stable SHA256,
and don't carry full history. Only use git clone when no tarball exists at all.

---

### Step 1 — Verify Workspace Structure

Confirm both folders exist as siblings:

```
<ROOT-FOLDER>/
├── <package-source-dir>/     ← upstream source (from Step 0)
└── termux-packages/          ← user's fork of termux/termux-packages
```

**If `termux-packages/` is missing:** tell the user to clone their fork.
**If source is inside `termux-packages/`:** tell the user to move it out.

The package folder for the new port goes inside the appropriate subdirectory:
- GUI/X11 apps → `termux-packages/x11-packages/<pkgname>/`
- Root-only tools → `termux-packages/root-packages/<pkgname>/`
- Everything else → `termux-packages/packages/<pkgname>/`

**Do not proceed until this structure is confirmed.**

---

### Step 2 — Research the Package

**Do these in order — do not skip any:**

1. **Read the mandatory references** listed in the table above (arch-termux-reference.md,
   build-variables.md, build-functions.md)

2. **Search the local `termux-packages/` folder** for any existing port of this package
   (including `disabled-packages/`). If found, read its `build.sh` and every patch file.

3. **Find and read the Arch PKGBUILD** for this package (official repo or AUR). It gives
   you the authoritative dep list, configure flags, patches, and source URL.

4. **Read the package's build system config** — the actual `meson.build`, `CMakeLists.txt`,
   `configure.ac`, `Cargo.toml`, `setup.py`, or whatever the package uses. This tells you:
   - What dependencies it actually needs (verify against the Arch PKGBUILD)
   - What configure options are available (for `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`)
   - What features can be disabled
   - What might break on Android (hardcoded paths, systemd/udev checks, etc.)

5. **Read the conditional references** — based on what you learned from the source:
   - Uses Qt or KDE? → read `qt-porting.md`
   - Uses GIR (`gnome.generate_gir()`, `gobject-introspection` makedep)? → **must read** `gir.md`
   - Electron app? → read `electron-packages.md`
   - Anticipate specific issues? → grep `complex-packages.md` or `porting-problems.md`

---

### Step 3 — Build Dependency Graph

Before writing `build.sh`, map out every dependency:

1. List all `depends` and `makedepends` from the Arch PKGBUILD
2. Cross-reference with what you found in the build system config (step 2.4)
3. For **each** dependency, check existence in `termux-packages/`:
   ```bash
   ls termux-packages/packages/ termux-packages/x11-packages/ | grep -i <dep-name>
   ```
4. Classify each:
   - ✅ **Available** — folder exists with a `build.sh`
   - ⚠️ **Disabled** — found in `disabled-packages/` (needs fixing first)
   - ❌ **Missing** — not found anywhere (needs porting first)

5. Present the dependency graph to the user
6. **Port missing/disabled dependencies first** — each one goes through Steps 0–8
   recursively. Only continue with the main package after all deps build successfully.

---

### Step 4 — Write `build.sh`

Translate the Arch PKGBUILD using the field mapping from
[arch-termux-reference.md](references/arch-termux-reference.md).

Minimum required variables:

```bash
TERMUX_PKG_HOMEPAGE=""
TERMUX_PKG_DESCRIPTION=""
TERMUX_PKG_LICENSE=""
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION=""
TERMUX_PKG_SRCURL=""
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
TERMUX_PKG_DEPENDS=""
```

Choose the right build system setup function (call in `termux_step_pre_configure` if needed):
- CMake → `termux_setup_cmake` (usually auto-detected)
- Meson → `termux_setup_meson`; also `export TERMUX_MESON_ENABLE_SOVERSION=1` for libraries
- Vala → add `valac` to `TERMUX_PKG_BUILD_DEPENDS`
- Rust → `termux_setup_rust`
- Go → `termux_setup_golang`
- Node → `termux_setup_nodejs`
- Blueprint (`.blp` UI files) → call `termux_setup_bpc` in `termux_step_pre_configure`

**Set `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` carefully** — use the flags you found by reading
the package's build system config in Step 2. Don't guess at flag names.

For auto-updating packages: `TERMUX_PKG_AUTO_UPDATE=true`

---

### Step 5 — Write Patches

Read [references/patch-workflow.md](references/patch-workflow.md) before creating any patches.

Common issues to patch:
- Hardcoded `/usr`, `/etc`, `/var`, `/tmp` → `@TERMUX_PREFIX@` (see path table above)
- `glob`/`globfree` → needs `-landroid-glob` + `libandroid-glob` dep
- `execinfo.h` / `backtrace()` → not available in Bionic
- Features requiring systemd, udev, polkit → disable with build flags first
- Features requiring `/proc` access → graceful fallback

**Always use `savepatch`** to generate patches. Never create patch files by hand.

---

### Step 6 — Create Package Folder

Place `build.sh` and all patches in the correct `termux-packages/` subdirectory:

```
x11-packages/foo/
├── build.sh
├── 0001-fix-glob-bionic.patch
├── 0002-disable-udev.patch
└── foo-dev.subpackage.sh   ← optional
```

Patches go directly alongside `build.sh` — no subdirectory. The build system applies
all `*.patch` files automatically.

---

### Step 7 — Hand Off Build to User

🛑 **Never run the build yourself.**

First, detect the build environment:

> "Are you building locally with Docker, or via GitHub Actions?"

**If Docker:** give this command:
```bash
cd termux-packages
./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>
```

**If GitHub Actions:** tell the user to push and trigger the workflow, then download
and share the build log.

After giving the command, **stop and ask:**

> "Please run that and let me know what happens — paste the full output if there's
> an error. What worked and what didn't? Did it build successfully?"

**Do not proceed until the user reports back.**

---

### Step 8 — Feedback Loop

#### If the build succeeds ✅

The package is ready. If additional dependencies still need porting, go back to
Step 0 for the next one.

#### If the build fails ❌

1. Ask the user to share the full error log
2. Read the error — identify linker error, missing header, configure failure, etc.
3. Search the reference files for the specific error:
   - Grep `porting-problems.md` for the error symbol/message
   - Grep `complex-packages.md` for build system patterns
4. Propose a targeted fix — new patch, configure flag, or dependency
5. **Create patches using `savepatch`** (see [patch-workflow.md](references/patch-workflow.md))
6. Hand the build command back to the user and **stop and wait**

**Repeat until ALL packages — missing dependencies AND the main package — build
and install successfully. Only then is the porting task complete.**

---

## Qt / KDE Packages

See [references/qt-porting.md](references/qt-porting.md) for the full Qt/KDE porting
guide including CMake flags, KF6 host tooling, and hardware module disabling.
This applies to **any Qt app** — not just KDE.

---

## GObject Introspection (GIR)

GIR cannot be cross-compiled inside the builder — it requires the user to build
the package natively on their Linux PC to generate `.xml` dump files.

**If the package uses GIR** (check for `gnome.generate_gir()` in `meson.build`,
`gobject-introspection` in Arch `makedepends`, or any `.gir`/`.typelib` installs),
you **must read [references/gir.md](references/gir.md)** and walk the user through
the XML generation process step by step. Do not skip this.

---

## Electron / Chromium Applications

Full instructions: [references/electron-packages.md](references/electron-packages.md)

---

## Upgrading an Existing Port

When a package already exists in Termux and needs a version bump:

1. **Update `TERMUX_PKG_VERSION`** in `build.sh`
2. **Update `TERMUX_PKG_SRCURL`** if the URL pattern changed
3. **Clear `TERMUX_PKG_SHA256`** — set to placeholder, let the user run `sha256sum`
4. **Check if existing patches still apply** — download new source, apply each patch
   with `git apply --check`, fix any that fail:
   - Context shifted → update context lines
   - Upstream merged the fix → drop the patch
   - Renumber remaining patches (`0001-`, `0002-`, ...)
5. **Check for new dependencies** — compare old and new build configs
6. **Re-run the build** and go through the feedback loop
