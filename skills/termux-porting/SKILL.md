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

# Termux Porting Pipeline

This skill turns a Linux application into a Termux package: a correct `build.sh`,
unified-format patches generated from git commits, and a build handed to the user.

Porting is a **pipeline with a fixed order**, because each step feeds the next:
you cannot write a correct `build.sh` before seeing how Arch builds the package;
you cannot write correct patches before the source is a git repository; you cannot
debug a build you never handed off. Skipping ahead produces wrong dependency lists,
guessed configure flags, and hand-made patches that don't apply — each of which
costs the user an hour-long Docker rebuild to discover. The pipeline exists to
spend *your* minutes instead of the user's hours.

---

## Rules In Force For EVERY Response

These rules apply to every reply you write while a port is in progress. They do
not expire — not after a build error, not after a side question, not after twenty
turns, not after the conversation is summarized. A porting session usually spans
many build-fail-fix cycles; the rules bind equally on cycle one and cycle ten.

1. **Know your step.** You are always in exactly one pipeline step (0–8).
   Before acting on any user message, determine which step you are in and check
   that step's gate. If a gate requires a reference file you have not read *in
   this session*, read it before proceeding — after a context summarization you
   may believe you read something you no longer actually have in context.
   When in doubt, re-read; assumed knowledge is how wrong ports happen.

2. **Never run the build.** Never execute `./build-package.sh` or
   `./scripts/run-docker.sh` in any form. Write the command, give it to the
   user, and stop your turn. Builds take huge time and compute inside Docker;
   the user runs them and reports back. This is the single most important rule.

3. **Every source fix is a git commit, then a patch via `savepatch`.**
   Never write a `.patch` file by hand and never edit files only inside
   `termux-packages/`. The flow is always: edit source → commit → `savepatch`
   → copy patch to the package dir ([references/patch-workflow.md](references/patch-workflow.md)).

4. **Never fill in `TERMUX_PKG_SHA256`** unless you have the archive and ran
   `sha256sum` on it. Otherwise leave the placeholder and let the user fill it.

5. **Local first.** Answer dependency and prior-art questions from the local
   `termux-packages/` checkout, not from the web. Go remote only when local is
   missing or broken.

6. **If you notice a skipped step or broken rule** — including in your own
   earlier messages — stop, say so plainly, and go back to the earliest violated
   step. Backtracking costs minutes; a build.sh built on a skipped step costs
   the user Docker rebuilds.

**When a port starts, create one todo per pipeline step** (Step 0 … Step 8) in
your task tracker and keep exactly one in progress. This is what keeps the
pipeline alive across a long conversation: whenever you return from a tangent
or a build-error detour, the tracker tells you where you are.

---

## Termux Is Not Normal Linux

Keep these differences in mind at all times:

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

The `@TERMUX_PREFIX@` and `@TERMUX_HOME@` placeholders are substituted by the
build system from `$TERMUX_PREFIX` and `$TERMUX_HOME`.

**Build environment:** cross-compilation inside the
`ghcr.io/termux/package-builder:latest` Docker image (Android NDK on Ubuntu LTS),
always run by the user, never by you.

---

## The Pipeline

| Step | Name | Gate — you may NOT start it until… |
|---|---|---|
| 0 | Verify workspace | — (always first) |
| 1 | Required reading | workspace confirmed |
| 2 | Research the package | Step 1 references read this session |
| 3 | Dependency graph | research done |
| 4 | Write `build.sh` | dep graph presented; conditional refs (Qt/GIR/Electron) read if they apply |
| 5 | Scan source & write patches | `build.sh` drafted; source is a git repo; patch-workflow.md read this session |
| 6 | Assemble package folder | build.sh + all patches exist |
| 7 | Hand off build to user | package folder complete |
| 8 | Build feedback loop | user has reported a build result |

---

### Step 0 — Verify Workspace

The workspace must look like this — two sibling folders:

```
<ROOT-FOLDER>/
├── <package-source-dir>/     ← upstream source, git-initialized
└── termux-packages/          ← user's fork of termux/termux-packages
```

**If `termux-packages/` is missing:** ask the user to clone their fork next to
the source. Do not substitute the upstream repo silently.

**If the app source is missing:** find the best source for the user — always
prefer a release tarball over `git clone` (stable SHA256, no history to fetch);
check `https://github.com/<owner>/<repo>/releases/latest` first. Then give the
user the exact commands to download, extract, and git-initialize it, e.g.:

```bash
wget https://github.com/<owner>/<repo>/releases/download/v1.2.3/foo-1.2.3.tar.gz
tar xf foo-1.2.3.tar.gz
cd foo-1.2.3
git init && git add -A && git commit -m "orig"
```

and stop until they confirm. Fall back to `git clone` only when no release
tarball exists at all.

**The source directory must be a git repository** with the pristine upstream
state as its first commit. Every fix you make later becomes a commit on top of
it, and every commit becomes a patch — no git repo means no patches. If the
source exists but is not git-initialized (extracted tarball), do the
`git init && git add -A && git commit -m "orig"` step before anything else.

**If the source is inside `termux-packages/`:** have it moved out. Patches are
made in the source tree; `termux-packages/` only ever receives `build.sh` and
finished `.patch` files.

Where the finished package folder will go:
- GUI/X11 apps → `termux-packages/x11-packages/<pkgname>/`
- Root-only tools → `termux-packages/root-packages/<pkgname>/`
- Everything else → `termux-packages/packages/<pkgname>/`

**Do not proceed until the structure is confirmed.**

---

### Step 1 — Required Reading

Read these three files, in this order, before doing anything else. This is not
optional background — the entire translation method lives in them, and porting
mistakes reliably trace back to a skipped file here.

1. **[references/arch-termux-reference.md](references/arch-termux-reference.md)** —
   read it fully, first. It teaches the core method: find how Arch Linux builds
   this package (PKGBUILD), then translate it field-by-field into a Termux
   `build.sh`. It also covers dependency name lookup, source URL rules, and a
   worked example. Everything in Steps 2–4 assumes you have this loaded.

2. **[references/build-variables.md](references/build-variables.md)** — a quick
   pass over every `TERMUX_PKG_*` variable, so you know what exists and never
   invent variable names.

3. **[references/build-functions.md](references/build-functions.md)** — a quick
   pass over the step functions (`termux_step_pre_configure` etc.) and setup
   helpers (`termux_setup_rust`, `termux_setup_gir`,
   `termux_setup_glib_cross_pkg_config_wrapper`, …), so you reach for the right
   helper instead of hand-rolling exports.

If the conversation is ever summarized and you can no longer see the contents of
these files in your context, read them again before your next pipeline action.

---

### Step 2 — Research the Package

Do these in order — each answers a question the next one depends on:

1. **Search the local `termux-packages/` folder** for an existing or related
   port (including `disabled-packages/`). If found, read its `build.sh` and
   every patch file — each patch is a problem already solved for you.

2. **Find and read the Arch PKGBUILD** (official repo or AUR — see
   arch-termux-reference.md for URLs). It is the authoritative record of deps,
   configure flags, patches, and source URL.

3. **Read the package's actual build config** — `meson.build`,
   `CMakeLists.txt`, `configure.ac`, `Cargo.toml`, `setup.py`, … This verifies
   the PKGBUILD dep list, reveals the available configure options, and shows
   what will break on Android (systemd/udev checks, hardcoded paths, host-tool
   invocations like `gnome.compile_resources()`).

4. **Detect the package type and read the matching reference — these are
   mandatory when they apply, not optional.** They gate Step 4:

   | If the package… | You MUST read, before writing build.sh |
   |---|---|
   | uses Qt (Qt5/Qt6), KDE, KF5/KF6 — any Qt app, not just KDE | [references/qt-porting.md](references/qt-porting.md) |
   | uses GObject Introspection — `gnome.generate_gir()` in meson.build, `gobject-introspection` in Arch makedepends, or `.gir`/`.typelib` files installed. Very common in GNOME apps. | [references/gir.md](references/gir.md) — GIR cannot be cross-compiled in the builder; it needs manual user steps you must walk through step by step. A port that ignores it will build broken. |
   | is Electron/Chromium-based | [references/electron-packages.md](references/electron-packages.md) |

---

### Step 3 — Dependency Graph

Map every dependency before writing a line of `build.sh`:

1. Take `depends` + `makedepends` from the Arch PKGBUILD, cross-checked against
   the build config from Step 2.3.
2. For **each** dependency, look it up in the local fork — the folder name IS
   the Termux package name:
   ```bash
   ls termux-packages/packages/ termux-packages/x11-packages/ termux-packages/disabled-packages/ | grep -i <dep>
   ```
   A folder without a `build.sh` counts as missing.
3. Classify each: ✅ available / ⚠️ in `disabled-packages/` (must be fixed
   first) / ❌ missing (must be ported first).
4. **Present the dependency graph to the user.**
5. Missing or disabled deps are ported first, each through this same pipeline
   (Steps 0–8), before the main package continues.

---

### Step 4 — Write `build.sh`

*Gate: Steps 1–3 done; every conditional reference from Step 2.4 that applies
has been read.*

Translate the Arch PKGBUILD using the field mapping in arch-termux-reference.md.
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

Pick the right build system setup (call in `termux_step_pre_configure` when needed):
- CMake → `termux_setup_cmake` (usually auto-detected)
- Meson → `termux_setup_meson`; libraries also need `export TERMUX_MESON_ENABLE_SOVERSION=1`
- Vala → add `valac` to `TERMUX_PKG_BUILD_DEPENDS`
- Rust → `termux_setup_rust`
- Go → `termux_setup_golang`
- Node → `termux_setup_nodejs`
- Blueprint (`.blp` UI files) → `termux_setup_bpc` in `termux_step_pre_configure`

Set `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` only from flags you actually saw in the
package's build config (Step 2.3) — never guess flag names.

For auto-updating packages: `TERMUX_PKG_AUTO_UPDATE=true`.

---

### Step 5 — Scan Source & Write Patches

*Gate: source is a git repo with the pristine "orig" commit;
[references/patch-workflow.md](references/patch-workflow.md) read this session.*

First, **scan the source for hardcoded Linux paths** — grep for `/usr`, `/etc`,
`/tmp`, `/home`, `/opt`, `/var`, `/bin`, `/lib` — and patch every hit using the
Path Replacements table above. This scan is mandatory for every port: hardcoded
paths are the #1 Termux breakage, and they fail only at runtime, where they are
expensive to trace back.

Also patch the other usual suspects (grep
[references/porting-problems.md](references/porting-problems.md) for details on
each — it catalogues Bionic libc gaps, Android OS restrictions, `/proc` limits,
and locale/gettext fixes):
- `glob`/`globfree` → needs `-landroid-glob` + `libandroid-glob` dep
- `execinfo.h` / `backtrace()` → not available in Bionic
- systemd / udev / polkit features → disable via build flags first
- `/proc` access → graceful fallback

**Every fix follows the same loop** (full detail in patch-workflow.md):

1. Edit files in the source tree (never in `termux-packages/`)
2. `git add` + `git commit` — one problem per commit
3. `savepatch <commit-hash>` → numbered patch in `patches/`
4. `cp` the patch into the package folder in `termux-packages/`
5. Keep the commit — the next fix builds on top of it, so patch contexts
   stay consistent when applied in sequence

One patch per problem. Never bundle unrelated fixes, never hand-write a diff.

---

### Step 6 — Assemble Package Folder

Place `build.sh` and all patches directly in the package folder — no
subdirectory; the build system applies all `*.patch` files automatically:

```
x11-packages/foo/
├── build.sh
├── 0001-fix-glob-bionic.patch
├── 0002-disable-udev.patch
└── foo-dev.subpackage.sh   ← optional
```

---

### Step 7 — Hand Off Build to User

🛑 **Never run the build yourself — no exceptions, on any turn.**

Ask which environment they build in, then give the command:

**Docker (local):**
```bash
cd termux-packages
./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>
```

**GitHub Actions:** have them push and trigger the workflow, then download the log.

Then stop and ask:

> "Please run that and let me know what happens — paste the full output if
> there's an error."

**Your turn ends here. Do not proceed until the user reports back.**

---

### Step 8 — Build Feedback Loop

The pipeline does not end at the first build — it ends when **every package
(dependencies and main) builds and installs successfully.** All rules remain in
force during this loop; this is exactly where agents historically drift into
running builds themselves or hand-editing patch files. Don't.

**Build succeeded ✅** — move to the next unported dependency (back to Step 0
for it), or if everything builds and installs, the port is done.

**Build failed ❌:**

1. Get the full error log from the user.
2. **On the first failure of any package, read
   [references/complex-packages.md](references/complex-packages.md)** — it
   covers host builds, vendored libraries, autotools/Rust/Go/Python quirks,
   Meson wrap deps, API-level constraints, and a troubleshooting ladder.
   Also grep [references/porting-problems.md](references/porting-problems.md)
   for the specific error symbol/message — Bionic gaps, locale/gettext,
   pkg-config and CMake discovery failures are all catalogued there.
3. Propose one targeted fix: a patch (via the Step 5 commit → savepatch loop),
   a configure flag, or a dependency.
4. Hand the build command back to the user (Step 7) and stop.
5. Repeat until it builds.

---

## Upgrading an Existing Port

When a package already exists in Termux and needs a version bump, the pipeline
still applies, abbreviated:

1. Update `TERMUX_PKG_VERSION` (and `TERMUX_PKG_SRCURL` if the pattern changed)
2. Reset `TERMUX_PKG_SHA256` to the placeholder — the user runs `sha256sum`
3. Check every existing patch against the new source with `git apply --check`:
   - context shifted → refresh the patch (commit → savepatch loop)
   - fix merged upstream → drop the patch, renumber the rest
4. Diff old vs new build config for new dependencies
5. Hand off the build (Step 7) and run the feedback loop (Step 8)
