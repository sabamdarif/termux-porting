---
name: termux-porting
description: >
  Port and patch Linux apps to run under Termux on Android with minimal code changes.
  Use whenever the user wants to: port a Linux app to Termux, patch a package to build
  under Android/NDK, write or fix a Termux build.sh, debug cross-compile errors (Exec
  format error, MIME cache, undefined symbols), create .patch files, handle Termux paths,
  port KDE/Qt, GObject-Introspection, GNOME/GTK, or Electron apps, upgrade an existing
  port, or write termux_step_* / TERMUX_PKG_* code. Trigger on any mention of Termux
  packaging, build.sh, termux_step_, TERMUX_PKG_, NDK cross-compilation, package-builder
  Docker image, or porting Linux software to Android/Termux.
---

# Termux Porting Pipeline

Turn a Linux app into a Termux package: a correct `build.sh`, git-commit-based patches,
and a build handed to the user. Fixed-order pipeline — each step feeds the next. Skipping
ahead gives wrong deps, guessed flags, or patches that don't apply, each costing the user
an hour-long rebuild.

## Rules — Every Response, Never Expire

Bind on every reply while a port runs — through build errors, side questions, long
threads, and context summaries.

1. **Know your step.** You're always in one step (0–8). Check its gate before acting. If a
   gate needs a reference you haven't read _this session_, read it now. After a summary you
   may only think you read it — re-read when unsure.
2. **Never run the build.** Never execute `./build-package.sh` or `./scripts/run-docker.sh`.
   Write the command, give it to the user, stop your turn. Most important rule.
3. **Fixes = git commit → `savepatch`.** Never hand-write a `.patch`; never edit only inside
   `termux-packages/`. Flow: edit source → commit → `savepatch` → copy patch to package dir.
   Creating **or updating** any patch, always follow
   [references/patch-workflow.md](references/patch-workflow.md) — in particular: never a
   comment inside a patch hunk; all explanation goes in the patch description (commit body).
4. **No `TERMUX_PKG_SHA256`** unless you ran `sha256sum` on the archive. Else leave the placeholder.
5. **Local first.** Answer dep/prior-art questions from the local `termux-packages/` checkout;
   go remote only when local is missing.
6. **Caught a skipped step?** — even in your own earlier reply — say so, go back to the earliest
   violated step.

At port start, make one todo per step (0–8), one in progress. It's what holds your place
across long threads.

## Termux ≠ Linux

| Linux                  | Termux                                              |
| ---------------------- | --------------------------------------------------- |
| `/`                    | `$PREFIX` = `/data/data/com.termux/files/usr`       |
| `/usr/bin`, `/usr/lib` | `$PREFIX/bin`, `$PREFIX/lib`                        |
| `/home/user`           | `$TERMUX_HOME` = `/data/data/com.termux/files/home` |
| glibc                  | Bionic — many GNU extensions missing                |

**Patch every hardcoded path** in source:

| Linux                          | Termux                           |
| ------------------------------ | -------------------------------- |
| `/usr/`                        | `@TERMUX_PREFIX@/`               |
| `/etc`, `/tmp`, `/opt`, `/bin` | `@TERMUX_PREFIX@/…`              |
| `/lib`, `/lib64`               | `@TERMUX_PREFIX@/lib` (no lib64) |
| `/home`                        | `@TERMUX_HOME@`                  |

`@TERMUX_PREFIX@` / `@TERMUX_HOME@` are substituted by the build system.
Builds cross-compile in `ghcr.io/termux/package-builder:latest` — the user runs it, never you.

## Pipeline

| Step | Name                    | Gate                                                                      |
| ---- | ----------------------- | ------------------------------------------------------------------------- |
| 0    | Verify workspace        | first                                                                     |
| 1    | Required reading        | workspace confirmed                                                       |
| 2    | Research package        | Step 1 refs read this session                                             |
| 3    | Dependency graph        | research done                                                             |
| 4    | Write `build.sh`        | dep graph shown; Qt/GIR/Electron ref read if it applies                   |
| 5    | Scan source & patch     | build.sh drafted; source is git repo; patch-workflow.md read this session |
| 6    | Assemble package folder | build.sh + patches exist                                                  |
| 7    | Hand off build          | folder complete                                                           |
| 8    | Build feedback loop     | user reported a result                                                    |

### Step 0 — Verify Workspace

Two sibling folders:

```
<root>/
├── <package-source>/     ← upstream source, git-initialized
└── termux-packages/      ← user's fork
```

- `termux-packages/` missing → ask user to clone their fork.
- Source missing → find best source (prefer release tarball over `git clone`; check
  `github.com/<owner>/<repo>/releases/latest`), give exact download/extract commands, stop.
- Source not git → inside the source folder:
  ```bash
  git init
  mkdir -p patches && echo "patches/" >> .gitignore
  git add -A && git commit -m orig
  ```
  The `patches/` ignore is not optional: `savepatch` writes generated patches there, and
  without it a later `git add -A` sweeps old patches into a fix commit — and into the next
  patch. (Source already a git repo → still add the ignore.) Every later fix is a commit on
  this; no repo = no patches.
- Source inside `termux-packages/` → move it out.

Package folder destination: GUI/X11 → `x11-packages/<pkg>/`; root tools → `root-packages/<pkg>/`;
else → `packages/<pkg>/`.

Don't proceed until confirmed.

### Step 1 — Required Reading

Read in order, before anything else — the whole translation method lives here:

1. [references/arch-termux-reference.md](references/arch-termux-reference.md) — full read.
   Arch PKGBUILD → Termux build.sh translation, dep lookup, source URL rules, worked example.
2. [references/build-variables.md](references/build-variables.md) — every `TERMUX_PKG_*`, so
   you never invent one.
3. [references/build-functions.md](references/build-functions.md) — step functions and setup
   helpers (`termux_setup_rust`, `termux_setup_gir`, …).

If summarized and no longer in context, re-read before your next action.

### Step 2 — Research

In order:

1. Search local `termux-packages/` (incl. `disabled-packages/`) for an existing/related port.
   Found → read its build.sh + every patch; each is a solved problem.
2. Read the Arch PKGBUILD (official or AUR) — authoritative deps, flags, patches, URL.
   Arch's bot-check blocks AI fetch tools: download it with curl/wget into the workspace
   root, then read the local file (URLs + commands in arch-termux-reference.md, Step 1B).
3. Read the package's build config (`meson.build`, `CMakeLists.txt`, `configure.ac`,
   `Cargo.toml`, `setup.py`) — verifies deps, reveals flags, shows what breaks on Android.
4. **Detect type, read the matching ref — mandatory, gates Step 4:**

   | If package…                                                                                                                | Read before build.sh                                                                      |
   | -------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
   | uses Qt/KDE/KF5/KF6 (any Qt app)                                                                                           | [references/qt-porting.md](references/qt-porting.md)                                      |
   | uses GIR — `gnome.generate_gir()`, `gobject-introspection` in makedepends, or `.gir`/`.typelib` installs (common in GNOME) | [references/gir.md](references/gir.md) — GIR can't cross-compile; needs manual user steps |
   | Electron/Chromium                                                                                                          | [references/electron-packages.md](references/electron-packages.md)                        |

### Step 3 — Dependency Graph

1. `depends` + `makedepends` from PKGBUILD, cross-checked against Step 2.3 config.
2. Look up each in the fork (folder name = package name):
   ```bash
   ls termux-packages/{packages,x11-packages,disabled-packages}/ | grep -i <dep>
   ```
   Folder without `build.sh` = missing.
3. Classify: ✅ available / ⚠️ disabled (fix first) / ❌ missing (port first).
4. Present the graph to the user.
5. Port missing/disabled deps first, each through this same pipeline.

### Step 4 — Write `build.sh`

_Gate: Steps 1–3 done; applicable Qt/GIR/Electron ref read._

Translate the PKGBUILD via arch-termux-reference.md. Minimum:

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

Build-system setup (in `termux_step_pre_configure` when needed):
CMake → `termux_setup_cmake` · Meson → `termux_setup_meson` (+ libs: `export TERMUX_MESON_ENABLE_SOVERSION=1`) ·
Vala → add `valac` to build deps · Rust → `termux_setup_rust` · Go → `termux_setup_golang` ·
Node → `termux_setup_nodejs` · Blueprint `.blp` → `termux_setup_bpc` in `termux_step_pre_configure`.

`TERMUX_PKG_EXTRA_CONFIGURE_ARGS` only from flags seen in Step 2.3 — never guess.
Auto-update: `TERMUX_PKG_AUTO_UPDATE=true`.

### Step 5 — Scan Source & Patch

_Gate: source is git repo with `orig` commit; patch-workflow.md read this session._

Grep source for `/usr /etc /tmp /home /opt /var /bin /lib`, patch each per the path table.
Mandatory — hardcoded paths are the #1 breakage and fail only at runtime.

Other usual suspects (details: grep [references/porting-problems.md](references/porting-problems.md)):

- `glob`/`globfree` → `-landroid-glob` + `libandroid-glob` dep
- `execinfo.h`/`backtrace()` → absent in Bionic
- systemd/udev/polkit → disable via flags
- `/proc` access → graceful fallback

Each fix (full detail in patch-workflow.md): edit source → `git commit` (one problem each) →
`savepatch <hash>` → `cp` patch into package folder. Keep the commit so later patches stack.
Never bundle fixes; never hand-write a diff.

### Step 6 — Assemble Package Folder

`build.sh` + all `*.patch` directly in the folder (build system auto-applies them):

```
x11-packages/foo/
├── build.sh
├── 0001-fix-glob-bionic.patch
└── foo-dev.subpackage.sh   ← optional
```

### Step 7 — Hand Off Build

🛑 Never run it yourself. Ask the environment, give the command:

```bash
cd termux-packages
./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>
```

GitHub Actions → user pushes, triggers workflow, downloads log. Then:

> "Run that and paste the full output if it errors."

Turn ends. Don't proceed until they report back.

### Step 8 — Build Feedback Loop

Ends only when every package (deps + main) builds and installs. Rules 2 & 3 still bind here.

- **✅** → next unported dep (Step 0 for it), or done if all build.
- **❌:** get full log → on first failure of any package read
  [references/complex-packages.md](references/complex-packages.md) (host builds, vendored libs,
  autotools/Rust/Go/Python quirks, Meson wraps, API levels) and grep porting-problems.md for
  the error → propose one targeted fix (patch via Step 5, flag, or dep) → hand off (Step 7) → repeat.

## Upgrading an Existing Port

Same pipeline, abbreviated:

1. Bump `TERMUX_PKG_VERSION` (+ `TERMUX_PKG_SRCURL` if pattern changed).
2. Reset `TERMUX_PKG_SHA256` to placeholder.
3. `git apply --check` each patch: context shifted → refresh (commit → savepatch, per
   [references/patch-workflow.md](references/patch-workflow.md)); merged upstream
   → drop, renumber rest.
4. Diff old vs new config for new deps.
5. Hand off (Step 7), run feedback loop (Step 8).
