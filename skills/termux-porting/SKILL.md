---
name: termux-porting
description: >
  Porting or patching Linux apps to run under Termux on Android,
  updating a termux package to its latest version, fixing a failed
  auto-update, or fixing any existing issue in any package in termux-packages.
---

# Termux Porting

Turn a Linux app into a Termux package, or update and fix an existing one: a
correct `build.sh`, git-commit-based patches, and a build handed to the user.
Two flows below, Flow A for new ports, Flow B for updates and fixes.

## Rules, Every Response, Never Expire

Bind on every reply while a task runs, through build errors, side questions, long
threads, and context summaries.

1. **Know your step.** In Flow A you're always in one step (0-8). Check its gate
   before acting. If a gate needs a reference you haven't read _this session_,
   read it now. After a summary you may only think you read it, re-read when unsure.
2. **Never run the build.** Never execute `./build-package.sh` or
   `./scripts/run-docker.sh`. Write the command, give it to the user, stop your
   turn. Most important rule.
3. **Fixes = git commit → `savepatch`.** Never hand-write a `.patch`; never edit
   only inside `termux-packages/`. Creating or updating any patch always follows
   [references/patch-workflow.md](references/patch-workflow.md).
4. **No `TERMUX_PKG_SHA256`** unless you ran `sha256sum` on the archive. The
   placeholder convention is in
   [references/build-variables.md](references/build-variables.md).
5. **Local first.** Answer dep/prior-art questions from the local
   `termux-packages/` checkout; go remote only when local is missing.
6. **Caught a skipped step?**, even in your own earlier reply, say so, go back to
   the earliest violated step.

At task start, make one todo per step (Flow A: 0-8), one in progress. It's what
holds your place across long threads.

## Termux ≠ Linux

Termux has no FHS: everything lives under the app-private prefix
`/data/data/com.termux/files/usr`, and the libc is Bionic, not glibc, so many GNU
extensions are missing. Every hardcoded path in upstream source must be patched.
The full Linux-to-Termux path mapping, the `@TERMUX_PREFIX@` placeholder list,
and the `.diff` exception are in
[references/termux-paths.md](references/termux-paths.md).

## termux-builder

Packages cross-compile in the Docker image `ghcr.io/termux/package-builder`. The
user runs it via `./scripts/run-docker.sh` and `./build-package.sh`, never you
(Rule 2). A package is a folder with a `build.sh`: its variables are listed in
[references/build-variables.md](references/build-variables.md), its overridable
step functions and `termux_setup_*` helpers in
[references/build-functions.md](references/build-functions.md).

## References

| Reference                                                                  | Read when                                                          |
| -------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| [references/termux-paths.md](references/termux-paths.md)                   | Patching hardcoded paths; choosing `.patch` vs `.diff`             |
| [references/arch-termux-reference.md](references/arch-termux-reference.md) | Starting any new port; PKGBUILD → build.sh translation             |
| [references/build-variables.md](references/build-variables.md)             | Writing or editing any `build.sh`                                  |
| [references/build-functions.md](references/build-functions.md)             | Need step functions or `termux_setup_*` helpers                    |
| [references/patch-workflow.md](references/patch-workflow.md)               | Creating or updating any patch                                     |
| [references/updating.md](references/updating.md)                           | Version bump, failed auto-update, revbump, fix without bump        |
| [references/porting-problems.md](references/porting-problems.md)           | Build or runtime error not yet diagnosed                           |
| [references/complex-packages.md](references/complex-packages.md)           | First build failure; host builds, vendored libs, wraps, API levels |
| [references/qt-porting.md](references/qt-porting.md)                       | Qt/KDE package                                                     |
| [references/gir.md](references/gir.md)                                     | GIR/gobject-introspection package                                  |
| [references/electron-packages.md](references/electron-packages.md)         | Electron/Chromium package                                          |

## Flow A, Port a New Package

Fixed-order pipeline, each step feeds the next. Skipping ahead gives wrong deps,
guessed flags, or patches that don't apply, each costing the user an hour-long
rebuild.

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

### Step 0, Verify Workspace

Two sibling folders:

```
<root>/
├── <package-source>/     ← upstream source, git-initialized
└── termux-packages/      ← user's fork
```

- `termux-packages/` missing → ask user to clone their fork.
- Source missing → find best source (prefer release tarball over `git clone`;
  check `github.com/<owner>/<repo>/releases/latest`), give exact download/extract
  commands, stop.
- Source not git → inside the source folder:
  ```bash
  git init
  mkdir -p patches && echo "patches/" >> .gitignore
  git add -A && git commit -m orig
  ```
  The `patches/` ignore is not optional: `savepatch` writes generated patches
  there, and without it a later `git add -A` sweeps old patches into a fix
  commit, and into the next patch. (Source already a git repo → still add the
  ignore.) Every later fix is a commit on this; no repo = no patches.
- Source inside `termux-packages/` → move it out.

Package folder destination: GUI/X11 → `x11-packages/<pkg>/`; root tools →
`root-packages/<pkg>/`; else → `packages/<pkg>/`.

Don't proceed until confirmed.

### Step 1, Required Reading

Read in order, before anything else, the whole translation method lives here:

1. [references/arch-termux-reference.md](references/arch-termux-reference.md),
   full read. Arch PKGBUILD → Termux build.sh translation, dep lookup, source URL
   rules, worked example.
2. [references/build-variables.md](references/build-variables.md), every
   `TERMUX_PKG_*` and its default, so you never invent one.
3. [references/build-functions.md](references/build-functions.md), step functions
   and setup helpers (`termux_setup_rust`, `termux_setup_gir`, …).

If summarized and no longer in context, re-read before your next action.

### Step 2, Research

In order:

1. Search local `termux-packages/` (incl. `disabled-packages/`) for an
   existing/related port. Found → read its build.sh + every patch; each is a
   solved problem.
2. Read the Arch PKGBUILD (official or AUR), authoritative deps, flags, patches,
   URL. Arch's bot-check blocks AI fetch tools: download it with curl/wget into
   the workspace root, then read the local file (URLs + commands in
   arch-termux-reference.md, Step 1B).
3. Read the package's build config (`meson.build`, `CMakeLists.txt`,
   `configure.ac`, `Cargo.toml`, `setup.py`), verifies deps, reveals flags,
   shows what breaks on Android.
4. **Detect type, read the matching ref, mandatory, gates Step 4:**

   | If package…                                                                                                               | Read before build.sh                                                                     |
   | ------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
   | uses Qt/KDE/KF5/KF6 (any Qt app)                                                                                          | [references/qt-porting.md](references/qt-porting.md)                                     |
   | uses GIR, `gnome.generate_gir()`, `gobject-introspection` in makedepends, or `.gir`/`.typelib` installs (common in GNOME) | [references/gir.md](references/gir.md), GIR can't cross-compile; needs manual user steps |
   | Electron/Chromium                                                                                                         | [references/electron-packages.md](references/electron-packages.md)                       |

### Step 3, Dependency Graph

1. `depends` + `makedepends` from PKGBUILD, cross-checked against Step 2.3 config.
2. Look up each in the fork (folder name = package name):
   ```bash
   ls termux-packages/{packages,x11-packages,disabled-packages}/ | grep -i <dep>
   ```
   Folder without `build.sh` = missing.
3. Classify: ✅ available / ⚠️ disabled (fix first) / ❌ missing (port first).
4. Present the graph to the user.
5. Port missing/disabled deps first, each through this same pipeline.

### Step 4, Write `build.sh`

_Gate: Steps 1-3 done; applicable Qt/GIR/Electron ref read._

Don't write it yet from memory: translate the PKGBUILD field by field per
arch-termux-reference.md, then assemble. Minimum config:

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

- `TERMUX_PKG_HOMEPAGE`: the project website if it has one, else the git repo URL.
- `TERMUX_PKG_LICENSE`: SPDX id of the source license. Never set
  `TERMUX_PKG_LICENSE_FILE` to standard files like `LICENSE` or `LICENSE.md`,
  auto-detection already finds them (see build-variables.md).
- `TERMUX_PKG_MAINTAINER`: always `@termux` unless the user says otherwise.
- `TERMUX_PKG_SRCURL`: quote the URL (`TERMUX_PKG_SRCURL="..."`).
- Defaults and the full variable list: build-variables.md. Step functions and
  build-system setup helpers (`termux_setup_cmake`, `termux_setup_rust`, …):
  build-functions.md.
- `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` only from flags seen in Step 2.3, never guess.
- `TERMUX_PKG_AUTO_UPDATE=true` when releases are detectable (see updating.md).
- Never set `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true` unless the build
  modifies or removes files not owned by the package (see build-variables.md).

### Step 5, Scan Source & Patch

_Gate: source is git repo with `orig` commit; patch-workflow.md read this session._

Grep source for `/usr /etc /tmp /home /opt /var /bin /lib`, patch each per
[references/termux-paths.md](references/termux-paths.md). Mandatory, hardcoded
paths are the most common breakage and fail only at runtime.

For anything beyond paths, grep
[references/porting-problems.md](references/porting-problems.md) for the symbol
or error. Each fix is one commit and one patch, per
[references/patch-workflow.md](references/patch-workflow.md).

### Step 6, Assemble Package Folder

`build.sh` + all `*.patch` directly in the folder (build system auto-applies
them):

```
x11-packages/foo/
├── build.sh
├── 0001-fix-glob-bionic.patch
└── foo-dev.subpackage.sh   ← optional
```

### Step 7, Hand Off Build

🛑 Never run it yourself. Ask the environment, give the command:

```bash
cd termux-packages
./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>
```

GitHub Actions → user pushes, triggers workflow, downloads log. Then:

> "Run that and paste the full output if it errors."

Turn ends. Don't proceed until they report back.

### Step 8, Build Feedback Loop

Ends only when every package (deps + main) builds and installs. Rules 2 & 3 still
bind here.

- **✅** → next unported dep (Step 0 for it), or done if all build.
- **❌:** get full log → on first failure of any package read
  [references/complex-packages.md](references/complex-packages.md) (host builds,
  vendored libs, autotools/Rust/Go/Python quirks, Meson wraps, API levels) and
  grep porting-problems.md for the error → propose one targeted fix (patch via
  Step 5, flag, or dep) → hand off (Step 7) → repeat.

## Flow B, Update or Fix an Existing Package

The full process for each scenario lives in
[references/updating.md](references/updating.md):

- **Bump a version:** new `TERMUX_PKG_VERSION` + `TERMUX_PKG_SHA256`, delete the
  `TERMUX_PKG_REVISION` line, refresh patches.
- **Fix a failed auto-update:** the bot's `Auto update failing for <pkg>` issue
  blocks the package until a manual update PR lands.
- **Update a package you did not port:** read its build.sh and every patch first.
- **Fix without a version bump:** add or increment `TERMUX_PKG_REVISION`, never
  touch the version.

Patch refresh during any bump follows
[references/patch-workflow.md](references/patch-workflow.md).
