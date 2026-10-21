# Arch Linux ↔ Termux Reference

Termux's package system is modelled on Arch. A PKGBUILD translates almost line-for-line
into `build.sh`. Read it, and any existing Termux port of a related package, before
writing anything. Every patch in a related port is a problem you skip.

## Step 1A, Check Termux First (if a related package exists)

User says "based on X" / "X is in Termux" → look up X first. Check all three:

```
github.com/termux/termux-packages/tree/master/{packages,x11-packages,root-packages}/<pkg>/
```

Read and reuse:

| Read                              | For                                                      |
| --------------------------------- | -------------------------------------------------------- |
| `build.sh` header                 | deps, flags, version, source URL pattern                 |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` | which features were disabled                             |
| `termux_step_pre_configure`       | cross pkg-config, GIR, sysroot tweaks                    |
| `termux_step_post_get_source`     | submodules, version/SHA fixups                           |
| every `.patch`                    | your patch library, a fork/sibling needs almost the same |
| `*.subpackage.sh`                 | how optional content is split                            |

## Step 1B, Check Arch (always, even if Termux port exists)

| Source           | URL                                                        |
| ---------------- | ---------------------------------------------------------- |
| Official         | `archlinux.org/packages/<pkg>/`                            |
| AUR              | `aur.archlinux.org/packages/<pkg>/`                        |
| Source + patches | `gitlab.archlinux.org/archlinux/packaging/packages/<pkg>/` |

**Don't fetch Arch pages with a web-fetch tool**, Arch's sites run a bot-check that blocks
AI tools, so the fetch returns a challenge page, not the PKGBUILD. Download with curl/wget
into the workspace root instead (next to the source folder, keeping it on disk means free
re-reads in every later step):

```bash
# official repos (raw file from the packaging GitLab):
curl -fLo PKGBUILD-<pkg> "https://gitlab.archlinux.org/archlinux/packaging/packages/<pkg>/-/raw/main/PKGBUILD"
# AUR:
curl -fLo PKGBUILD-<pkg> "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=<pkg>"
```

Then read the downloaded file. Download any `.patch` Arch ships the same way (same raw-URL
pattern, may already fix what you were about to). Not in Arch → try AUR → fall back to
Debian/Ubuntu `debian/`.

## PKGBUILD → `build.sh` Field Mapping

| PKGBUILD                          | Termux                                                | Notes                                                                           |
| --------------------------------- | ----------------------------------------------------- | ------------------------------------------------------------------------------- |
| `url`                             | `TERMUX_PKG_HOMEPAGE`                                 | copy                                                                            |
| `pkgdesc`                         | `TERMUX_PKG_DESCRIPTION`                              | copy                                                                            |
| `license`                         | `TERMUX_PKG_LICENSE`                                  | SPDX id; `TERMUX_PKG_LICENSE_FILE` auto-detects `LICENSE` and `LICENSE.md`, never set it to standard names |
| `pkgver`                          | `TERMUX_PKG_VERSION`                                  | copy                                                                            |
| `pkgrel`                          | `TERMUX_PKG_REVISION`                                 | only if > 1                                                                     |
| `source=()`                       | `TERMUX_PKG_SRCURL`                                   | adapt URL; quote the URL; prefer release tarball over git (see below)          |
| `sha256sums=()`                   | `TERMUX_PKG_SHA256`                                   | placeholder if no archive                                                       |
| `depends=()`                      | `TERMUX_PKG_DEPENDS`                                  | map names                                                                       |
| `makedepends=()`                  | `TERMUX_PKG_BUILD_DEPENDS`                            | map names; split GIR deps                                                       |
| `optdepends=()`                   | `TERMUX_PKG_RECOMMENDS`                               | non-critical extras                                                             |
| `-D` flags in `build()`           | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`                     | drop doc/test; add Android disables                                             |
| `.patch` in `prepare()`           | patch files in package dir                            | reuse/adapt                                                                     |
| `git submodule` in `prepare()`    | `termux_step_post_get_source` + `git+https://` srcurl |                                                                                 |
| `conflicts`/`replaces`/`provides` | `TERMUX_PKG_CONFLICTS`/`_REPLACES`/`_PROVIDES`        | copy                                                                            |

## Package Name Mapping

Don't guess Termux names, the folder name IS the name. For each dep:

```bash
ls termux-packages/{packages,x11-packages,disabled-packages}/ | grep -i <arch-name>
```

Try variations (`glib2`→`glib`). Then verify the folder has a `build.sh`.

Result → action:

- **In active folder with `build.sh`** → use folder name. Done.
- **Folder empty / no `build.sh`, or not found anywhere** → port it first (Steps 0-8), then continue.
- **In `disabled-packages/`** → move to active folder (`x11-packages/` if X11/Wayland/GTK/Qt,
  `root-packages/` if root, else `packages/`), have the user build it, fix failures first, then use it.

## Features to Always Disable

Even if Arch doesn't:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Ddocs=false          # or -Ddocumentation / -Dgtk_doc
-Dtests=false         # or -Drequire_all_tests
-Dexamples=false
-Dinstalled_tests=false
-Dintrospection=false # only if GIR handled separately via termux_setup_gir
"
```

## Arch `build()` / `prepare()` Flags

Keep: `-Dfoo=enabled/disabled`, `-Dfoo=system`, explicit disables.

Drop/override:

| Arch flag                                               | Action                            |
| ------------------------------------------------------- | --------------------------------- |
| `-Dgtk_doc`, `-Drequire_all_tests`, `-Dinstalled_tests` | drop                              |
| `-Dintrospection=true`                                  | handle GIR via `termux_setup_gir` |
| `-Dvapi=true`                                           | keep only if Vala already a dep   |
| `-Dman=true`                                            | keep only if it doesn't break     |
| `-Dsystemd`, `-Dudev`, `-Dpolkit`                       | → `false`                         |

`prepare()` patches: keep if it also affects Bionic/Android; adapt distro path fixes to
`$TERMUX_PREFIX`; skip if fixed upstream.

## Prefer Release Tarball Over Git

If PKGBUILD uses `git+`/VCS source, check `github.com/<owner>/<repo>/releases/latest` first.

```bash
TERMUX_PKG_VERSION="1.2.3"
TERMUX_PKG_SRCURL="https://github.com/<owner>/<repo>/releases/download/v${TERMUX_PKG_VERSION}/<repo>-${TERMUX_PKG_VERSION}.tar.gz"
TERMUX_PKG_SHA256="Please Run sha256sum <archive>.tar.gz and paste the value here"
```

Tarballs = stable SHA256, no history fetch. Fall back to git only if no tarball exists or
submodules aren't bundled. Always quote `TERMUX_PKG_SRCURL`.

Submodules (`prepare()` runs `git submodule update`):

```bash
TERMUX_PKG_SRCURL="git+https://github.com/upstream/foo"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
termux_step_post_get_source() {
    git submodule update --init --recursive
}
```

## Worked Example, `gedit`

PKGBUILD (simplified):

```bash
pkgname=gedit
pkgver=50.0
url="https://gedit-technology.github.io/apps/gedit/"
license=('GPL-2.0-or-later')
depends=(glib2 gtk3 cairo pango libpeas gsettings-desktop-schemas gspell
         libgedit-amtk libgedit-gfls libgedit-gtksourceview libgedit-tepl)
makedepends=(gobject-introspection git meson)
source=("git+https://gitlab.gnome.org/World/gedit/gedit#tag=$pkgver")
build() { meson setup --prefix=/usr -Dgtk_doc=false -Drequire_all_tests=false; }
```

Termux `build.sh`:

```bash
TERMUX_PKG_HOMEPAGE=https://gedit-technology.github.io/apps/gedit/
TERMUX_PKG_LICENSE="GPL-2.0"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="50.0"
TERMUX_PKG_SRCURL="git+https://gitlab.gnome.org/World/gedit/gedit"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
TERMUX_PKG_AUTO_UPDATE=true
TERMUX_PKG_DEPENDS="gdk-pixbuf, glib, gobject-introspection, gsettings-desktop-schemas, gspell, gtk3, libcairo, libgedit-amtk, libgedit-gfls, libgedit-gtksourceview, libgedit-tepl, libpeas, pango"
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

Changes: `glib2`→`glib`, `cairo`→`libcairo` (Termux names); `gobject-introspection` makedep
→ `g-ir-scanner` (host) while it stays a runtime dep; `glib-cross` added for the pkg-config
wrapper; `git`/`meson` dropped (always in builder); GIR vars added → see `references/gir.md`.

## Subdir

X11/GUI (depends on libx11/gtk3/mesa/etc.) → `x11-packages/`; needs root → `root-packages/`;
else → `packages/`.

## Checklist Before `build.sh`

- [ ] Download (curl/wget, not web-fetch, bot-check) + read Arch PKGBUILD (or AUR) + every patch in its GitLab source
- [ ] Read related Termux port's `build.sh` + every `.patch`
- [ ] Look up every dep in `{packages,x11-packages,disabled-packages}/`; port missing/disabled first
- [ ] Disable: docs, tests, systemd, udev, polkit
- [ ] GIR needed? → `references/gir.md`, Qt/KDE? → `references/qt-porting.md`
- [ ] Subdir chosen
