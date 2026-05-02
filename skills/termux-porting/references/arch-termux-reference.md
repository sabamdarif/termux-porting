# Arch Linux ↔ Termux Reference

## Why This Reference Matters — Read It First

This is not optional background reading. The single most effective thing you can do
before writing any `build.sh` is to read the Arch PKGBUILD and any existing Termux
port of a related package. Skipping this step produces worse ports, missed deps,
wrong configure flags, and patches that already exist upstream.

**The Arch PKGBUILD is the canonical upstream build recipe.** Termux's package system
was deliberately modelled on Arch's. A PKGBUILD translates almost line-for-line into
a `build.sh` — the mapping is mechanical, not creative. If you don't read it first,
you are guessing at information that is sitting there for free.

**An existing Termux port of a related package already solved most of your problems.**
Every patch file in that package is a problem you don't have to discover the hard way.
Read every single one before you write a single line of your own patch.

---

## Step 1A — Check Termux First (When a Related Package Exists)

If the user says "this is based on X" or "X is already in Termux" — look up X
**before doing anything else**.

Check all three subdirs:
```
https://github.com/termux/termux-packages/tree/master/packages/<pkgname>/
https://github.com/termux/termux-packages/tree/master/x11-packages/<pkgname>/
https://github.com/termux/termux-packages/tree/master/root-packages/<pkgname>/
```

**What to extract from the existing Termux package — do not skip any of these:**

| What to read | What to learn from it |
|---|---|
| `build.sh` header variables | Deps, configure flags, version, source URL pattern |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` | Which features were explicitly disabled and why |
| `termux_step_pre_configure` | Cross pkg-config setup, GIR setup, sysroot tweaks |
| `termux_step_post_get_source` | Submodule handling, version patches, SHA fixups |
| Every `.patch` file | Read the diff — understand what it fixes. This is your patch library. |
| `*.subpackage.sh` files | How optional content is split out |

**The new package will need almost the same patches.** A plugin, fork, or sibling
of a package already in Termux shares the same Bionic gaps, the same missing
syscalls, the same udev/systemd problems. Copy applicable patches directly; adapt
the ones that need adjusting.

---

## Step 1B — Check Arch Linux (Always — Even When Termux Exists)

The Arch PKGBUILD fills gaps that the Termux port may have hidden by disabling
features. It shows you the full upstream build as it is on a real Linux desktop.

**Where to find the package:**

| Source | URL |
|---|---|
| Official packages | `https://archlinux.org/packages/<pkgname>/` |
| AUR (community) | `https://aur.archlinux.org/packages/<pkgname>/` |
| Source + patches (GitLab) | `https://gitlab.archlinux.org/archlinux/packaging/packages/<pkgname>/` |

Always check the GitLab source — it has the actual `PKGBUILD` file plus any
`.patch` files that Arch ships. Sometimes Arch already patches something you
were about to patch yourself.

**When Arch doesn't have the package:**
Check the AUR. If it's not there either, look at Debian/Ubuntu `debian/` control
files as a fallback — they list deps and configure flags too.

---

## PKGBUILD → `build.sh` Field Mapping

Every field in an Arch PKGBUILD has a direct Termux equivalent. This mapping is
mechanical — translate it directly:

| Arch PKGBUILD field | Termux `build.sh` variable | Notes |
|---|---|---|
| `url` | `TERMUX_PKG_HOMEPAGE` | Direct copy |
| `pkgdesc` | `TERMUX_PKG_DESCRIPTION` | Direct copy |
| `license` | `TERMUX_PKG_LICENSE` | Use SPDX identifier (`GPL-2.0`, `MIT`, etc.) |
| `pkgver` | `TERMUX_PKG_VERSION` | Direct copy |
| `pkgrel` | `TERMUX_PKG_REVISION` | Only include if > 1; omit for revision 1 |
| `source=()` | `TERMUX_PKG_SRCURL` | Adapt URL; handle `::` aliases. **If Arch uses a git/VCS source but a release tarball exists, always use the tarball instead** (see rule below) |
| `sha256sums=()` | `TERMUX_PKG_SHA256` | Use placeholder if archive not in hand |
| `depends=()` | `TERMUX_PKG_DEPENDS` | Map names (see table below) |
| `makedepends=()` | `TERMUX_PKG_BUILD_DEPENDS` | Map names; split GIR deps (see below) |
| `optdepends=()` | `TERMUX_PKG_RECOMMENDS` | Optional; use for non-critical extras |
| `-D` flags in `build()` | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` | Drop doc/test flags; add Android-specific disables |
| `.patch` in `prepare()` | Patch files in package dir | Reuse or adapt directly |
| `git submodule` in `prepare()` | `termux_step_post_get_source` + `git+https://` srcurl | |
| `conflicts=()` | `TERMUX_PKG_CONFLICTS` | Direct copy |
| `replaces=()` | `TERMUX_PKG_REPLACES` | Direct copy |
| `provides=()` | `TERMUX_PKG_PROVIDES` | Direct copy |

---

## Package Name Mapping

**Do not guess Termux package names. Look them up directly in the user's local `termux-packages/` folder.**

The workspace structure is always:
```
<ROOT-FOLDER>/
├── <package-source-dir>/
└── termux-packages/
    ├── packages/
    ├── x11-packages/
    ├── root-packages/
    └── disabled-packages/
```

For every dependency you find in the Arch PKGBUILD, do this:

```bash
# From the ROOT-FOLDER:
ls termux-packages/packages/ | grep <arch-pkg-name>
ls termux-packages/x11-packages/ | grep <arch-pkg-name>
ls termux-packages/disabled-packages/ | grep <arch-pkg-name>
```

The folder name IS the Termux package name. No translation table needed —
the filesystem is the source of truth.

**After finding a folder, always verify it contains a `build.sh`:**
```bash
ls termux-packages/packages/<pkgname>/
# or x11-packages/, root-packages/ as appropriate
```
A folder with no `build.sh` is a leftover/placeholder — treat it the same as
"not found anywhere" and port the dependency from scratch.

### What each result means

**Found in `packages/` or `x11-packages/` or `root-packages/` AND folder contains `build.sh`:**
→ Use the folder name as the dependency. Done.

**Found in `packages/` or `x11-packages/` or `root-packages/` but folder is empty or has no `build.sh`:**
→ Leftover folder — the package is not actually available in Termux.
Treat this identically to "not found anywhere": port the dependency from scratch
following the same workflow (Steps 0–8) before continuing.

**Found in `disabled-packages/`:**
→ This package exists but was disabled — usually because it had unresolved build
issues at the time it was disabled. You must:
1. Move it to the appropriate active folder:
   ```bash
   mv termux-packages/disabled-packages/<pkgname> termux-packages/x11-packages/<pkgname>
   # or packages/ if it's not a GUI/X11 package
   ```
2. Attempt to build it: tell the user to run
   `cd termux-packages && ./scripts/run-docker.sh ./build-package.sh -I -a aarch64 <pkgname>`
   and wait for the result. **Never run this yourself.**
3. If it fails — fix the issues before continuing with the main package port.
   The disabled-packages folder is a sign that real problems exist; treat them
   as a sub-porting task that must be completed first.
4. Once it builds and installs successfully, use it as a dependency normally.

**Not found anywhere in `termux-packages/`:**
→ The dependency does not exist in Termux yet. You must port it first:
1. Check Arch for its PKGBUILD
2. Port it following the same workflow (Steps 0–8) as the main package
3. Only after it builds and installs successfully can you add it as a dependency
   and continue with the main package

**Not sure which folder to move a disabled package to:**
- If it depends on X11/Wayland/GTK/Qt → `x11-packages/`
- If it requires root → `root-packages/`
- Everything else → `packages/`

### When the Arch name doesn't match any folder

Try variations: Arch uses `glib2`, Termux may have `glib`. Arch uses `libjpeg-turbo`,
Termux has the same. Search broadly:

```bash
ls termux-packages/packages/ termux-packages/x11-packages/ | grep -i <partial-name>
```

If still not found — the package genuinely doesn't exist in Termux and must be ported first.

### Features to always disable in `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`

Even if the Arch PKGBUILD doesn't disable these, Termux always must:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Ddocs=false          # or -Ddocumentation=false / -Dgtk_doc=false
-Dtests=false         # or -Drequire_all_tests=false
-Dexamples=false      # if present
-Dinstalled_tests=false
-Dintrospection=false # only if GIR is being handled separately via termux_setup_gir
"
```

---

## What to Look for in the Arch PKGBUILD's `build()` and `prepare()`

### `-D` flags worth keeping

These Arch configure flags translate directly — keep them unless you have a reason
to change them:
- `-Dfoo=enabled` / `-Dfoo=disabled` — feature toggles
- `-Dfoo=system` — use system library instead of vendored
- `-Dfoo=false` — explicit feature disable (keep; Termux usually needs even more)

### `-D` flags to drop or override

| Arch flag | Why to drop/override in Termux |
|---|---|
| `-Dgtk_doc=true` | Drop — no docs |
| `-Drequire_all_tests=true` | Drop — no test runner during cross-build |
| `-Dinstalled_tests=true` | Drop |
| `-Dintrospection=true` | Override — handle GIR separately via `termux_setup_gir` |
| `-Dvapi=true` | Keep only if Vala is already in deps; otherwise drop |
| `-Dman=true` | Optional — keep only if manpage install doesn't break |
| `-Dsystemd=true` | Override to `false` |
| `-Dudev=true` | Override to `false` |
| `-Dpolkit=true` | Override to `false` |

### `prepare()` patches

Download and read every patch listed in `prepare()`. Ask:
1. Does this patch fix something that also affects Android / Bionic? If so, keep it.
2. Is this a distro-specific path fix? Adapt it for `$TERMUX_PREFIX`.
3. Is this already fixed upstream? Then skip it.

### Arch uses a git/VCS source — always prefer a release tarball

If the Arch PKGBUILD has a `git+` or VCS source (e.g. `source=("git+https://...")`),
**check for a release tarball before using the git URL.**

For GitHub projects, look at:
```
https://github.com/<owner>/<repo>/releases/latest
```
Download the `.tar.gz` or `.tar.xz` source archive from the Assets section (not the
auto-generated "Source code" zip — use the explicit release asset if one exists, otherwise
the auto-generated tarball is fine).

Use the tarball URL in `build.sh`:
```bash
TERMUX_PKG_VERSION="1.2.3"
TERMUX_PKG_SRCURL="https://github.com/<owner>/<repo>/releases/download/v${TERMUX_PKG_VERSION}/<repo>-${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="Please Run sha256sum <archive>.tar.gz and paste the value here"
```

**Why:** tarballs are faster to fetch, have a stable SHA256, and avoid needing
`git` + full history in the builder. Only fall back to a git URL when:
- No release tarball exists at all (rolling/nightly-only projects)
- The package genuinely requires submodules that aren't bundled in the tarball

### `source=()` git submodules

If `prepare()` runs `git submodule update --init`, set:
```bash
TERMUX_PKG_SRCURL="git+https://github.com/upstream/foo"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"

termux_step_post_get_source() {
    git submodule update --init --recursive
    # or selectively:
    git submodule update --init -- third_party/libfoo
}
```

---

## Full Translation Example — `gedit`

Arch PKGBUILD (simplified):
```bash
pkgname=gedit
pkgver=50.0
url="https://gedit-technology.github.io/apps/gedit/"
license=('GPL-2.0-or-later')
depends=(glib2 gtk3 cairo pango libpeas gsettings-desktop-schemas gspell
         libgedit-amtk libgedit-gfls libgedit-gtksourceview libgedit-tepl)
makedepends=(gobject-introspection git meson)
source=("git+https://gitlab.gnome.org/World/gedit/gedit#tag=$pkgver")
build() {
    meson setup --prefix=/usr --buildtype=plain \
        -Dgtk_doc=false \
        -Drequire_all_tests=false
    meson compile
}
```

Translated Termux `build.sh`:
```bash
TERMUX_PKG_HOMEPAGE=https://gedit-technology.github.io/apps/gedit/
TERMUX_PKG_DESCRIPTION="GNOME Text Editor"
TERMUX_PKG_LICENSE="GPL-2.0"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="50.0"

TERMUX_PKG_SRCURL="git+https://gitlab.gnome.org/World/gedit/gedit"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
TERMUX_PKG_AUTO_UPDATE=true

# glib2→glib, cairo→libcairo; gobject-introspection splits into runtime dep
TERMUX_PKG_DEPENDS="gdk-pixbuf, glib, gobject-introspection, gsettings-desktop-schemas, gspell, gtk3, libcairo, libgedit-amtk, libgedit-gfls, libgedit-gtksourceview, libgedit-tepl, libpeas, pango"

# gobject-introspection makedep → g-ir-scanner + glib-cross
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"

TERMUX_PKG_VERSIONED_GIR=false
TERMUX_PKG_DISABLE_GIR=false

TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Dgtk_doc=false
-Drequire_all_tests=false
"

termux_step_pre_configure() {
    termux_setup_gir
    termux_setup_glib_cross_pkg_config_wrapper
}
```

**What changed and why:**
- `glib2` → `glib` (Termux naming)
- `cairo` → `libcairo` (Termux naming)
- `gobject-introspection` makedep → `g-ir-scanner` (build) because the scanner runs
  on the host; `gobject-introspection` stays as a runtime dep
- `glib-cross` added to `BUILD_DEPENDS` because `termux_setup_glib_cross_pkg_config_wrapper`
  requires it
- `git` and `meson` removed from `BUILD_DEPENDS` (always available in the builder)
- `TERMUX_PKG_VERSIONED_GIR=false` + `TERMUX_PKG_DISABLE_GIR=false` added because
  gedit uses GObject introspection → see `references/gir.md` for the full GIR workflow

---

## Deciding Which Subdir the Package Goes In

| Package type | Subdir |
|---|---|
| Desktop/GUI app using X11 | `x11-packages/` |
| Tool that requires root | `root-packages/` |
| Everything else | `packages/` |

When in doubt, check where Arch installs it and what it depends on. If it depends
on `libx11`, `gtk3`, `mesa`, or any other X11/Wayland library — it's `x11-packages/`.

---

## Using Arch to Find Missing Deps

If the build fails with `Could NOT find Foo` or `dependency 'foo' not found`, check
the Arch PKGBUILD's `depends` and `makedepends` — the library is almost certainly
listed there under a recognisable name. Cross-reference with the Termux package list
to find the Termux name.

If the Arch package has it in `optdepends`, it's optional — add it only if the
feature it enables is needed and available on Android.

---

## Quick Checklist Before Writing `build.sh`

- [ ] Read the Arch PKGBUILD (or AUR if not in official)
- [ ] Read every patch in Arch's GitLab source
- [ ] Read the existing Termux port's `build.sh` if one exists for a related package
- [ ] Read every `.patch` file in the existing Termux port
- [ ] For every dependency: look it up in `termux-packages/packages/`, `x11-packages/`, `disabled-packages/`
- [ ] For any dep found in `disabled-packages/`: move it to the right active folder and fix + build it first
- [ ] For any dep not found anywhere: port it first before continuing
- [ ] Identify features to disable: docs, tests, systemd, udev, polkit
- [ ] Check if GIR is needed (→ `references/gir.md`)
- [ ] Check if Qt/KDE flags are needed (→ `references/qt-porting.md`, verify source first)
- [ ] Decide subdir: `packages/`, `x11-packages/`, or `root-packages/`
