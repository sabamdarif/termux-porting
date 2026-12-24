# Arch Linux to Termux reference

## Compare related packages

Start with the local Termux recipes from [Step 2](../SKILL.md#step-2-check-how-the-package-builds).
Use distribution recipes to find options and dependencies, then check them
against the selected upstream release.

Check the source URL and tag before borrowing a patch or update rule.
Distributions can package different forks under the same name. Compare
the files installed by the distribution's `package()` functions with
the [planned Termux outputs](pr-checklist.md#check-the-installed-files).
[Source identity](https://github.com/termux/termux-packages/pull/26949#discussion_r2445751112)

| Read                              | For                                                   |
| --------------------------------- | ----------------------------------------------------- |
| `build.sh` header                 | Dependencies, flags, version and source URL           |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` | Features disabled during configuration                |
| `termux_step_pre_configure`       | Cross-compilation pkg-config, GIR and sysroot changes |
| `termux_step_post_get_source`     | Submodules and fixes to versions or checksums         |
| every `.patch`                    | Fixes that may apply to a fork or related package     |
| `*.subpackage.sh`                 | How optional files are split into subpackages         |

## Find a distribution recipe

| Source           | URL                                                        |
| ---------------- | ---------------------------------------------------------- |
| Official         | `archlinux.org/packages/<pkg>/`                            |
| AUR              | `aur.archlinux.org/packages/<pkg>/`                        |
| Source + patches | `gitlab.archlinux.org/archlinux/packaging/packages/<pkg>/` |

Read PKGBUILDs and their patches as plain text. Never run, source or
evaluate a PKGBUILD. Check the source URL, tag, dependencies, build
options and proposed fixes against the upstream release before using
them in `build.sh`. Never copy shell commands from a PKGBUILD into the recipe.

From the workspace root, try the official recipe first. Replace `foo`
with the Arch package base name.

```sh
pkg=foo
curl -fLo "PKGBUILD-$pkg" "https://gitlab.archlinux.org/archlinux/packaging/packages/$pkg/-/raw/main/PKGBUILD"
```

If Arch has no official recipe, check the AUR. Replace `foo` with the
AUR package base name.

```sh
pkg=foo
curl -fLo "PKGBUILD-$pkg" "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=$pkg"
```

Check that the file contains a recipe. Read it and any patches it uses.
If neither source has a recipe, check the `debian/` directory in Debian
or Ubuntu's source package.

## PKGBUILD fields in `build.sh`

| PKGBUILD                            | Termux                                                                             | Notes                                                                                                 |
| ----------------------------------- | ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `url`                               | `TERMUX_PKG_HOMEPAGE`                                                              | Verify the current project website.                                                                   |
| `pkgdesc`                           | `TERMUX_PKG_DESCRIPTION`                                                           | Describe the components included in Termux.                                                           |
| `license`                           | `TERMUX_PKG_LICENSE`                                                               | Check the [accepted license names](build-variables.md#package-build-script-variables-buildsh).        |
| `pkgver`                            | `TERMUX_PKG_VERSION`                                                               | Check the Termux version format first.                                                                |
| `pkgrel`                            | Ignore                                                                             | Termux counts its own [rebuilds](updating.md#rebuild-the-same-version).                               |
| `source=()`                         | `TERMUX_PKG_SRCURL`                                                                | Adapt and quote the URL. Prefer a release archive if available.                                       |
| `sha256sums=()`                     | `TERMUX_PKG_SHA256`                                                                | Calculate each checksum using the [archive instructions](build-variables.md#the-sha-256-placeholder). |
| `depends=()`                        | `TERMUX_PKG_DEPENDS`                                                               | map names                                                                                             |
| `makedepends=()`                    | `TERMUX_PKG_BUILD_DEPENDS`                                                         | Map names and separate GIR build dependencies                                                         |
| `optdepends=()`                     | `TERMUX_PKG_SUGGESTS` or `TERMUX_PKG_RECOMMENDS`                                   | Use recommendations only for packages that should install by default.                                 |
| `-D` flags in `build()`             | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`                                                  | Check which options the selected version supports                                                     |
| `.patch` in `prepare()`             | Source fix                                                                         | Check whether it applies to Android and [generate a Termux patch](patch-workflow.md).                 |
| `git submodule` in `prepare()`      | `git+https://` source                                                              | Termux fetches submodules automatically.                                                              |
| `conflicts`, `replaces`, `provides` | See [package variables](build-variables.md#package-build-script-variables-buildsh) | Check which conflicts or alternate names apply in Termux.                                             |

## Package names

Search the fork for the package, its subpackages and any alternate names.
For example, Arch's `glib2` is `glib` in Termux.

```sh
cd termux-packages
git ls-files '*/glib/build.sh' '*/*.subpackage.sh' | grep -i glib
```

Check `TERMUX_PKG_PROVIDES` too. Follow the
[dependency checks](pr-checklist.md#check-the-recipe) when mapping names.

## Arch `build()` and `prepare()` options

Check the option names in the selected release. Keep useful documentation
when you can build it. Disable introspection only if it is unused or handled
separately. These Meson options are examples.

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Ddocs=false
-Dtests=false
-Dexamples=false
-Dinstalled_tests=false
-Dintrospection=false
"
```

Check whether options like `-Dfoo=system` use an available Termux library.

| Arch flag                                               | Action                             |
| ------------------------------------------------------- | ---------------------------------- |
| `-Dgtk_doc`, `-Drequire_all_tests`, `-Dinstalled_tests` | Disable when unnecessary           |
| `-Dintrospection=true`                                  | Handle GIR with `termux_setup_gir` |
| `-Dvapi=true`                                           | Keep if the package needs Vala     |
| `-Dman=true`                                            | Keep if supported                  |
| `-Dsystemd`, `-Dudev`, `-Dpolkit`                       | Disable if unsupported on Android  |

For path changes, use [patch placeholders](termux-paths.md#placeholders-in-patch-files)
in source patches and shell variables in `build.sh`.

## Release archives and Git sources

If the PKGBUILD uses a Git or other VCS source, check `github.com/<owner>/<repo>/releases/latest` first.

```bash
TERMUX_PKG_VERSION="1.2.3"
TERMUX_PKG_SRCURL="https://github.com/<owner>/<repo>/releases/download/v${TERMUX_PKG_VERSION}/<repo>-${TERMUX_PKG_VERSION}.tar.gz"
# Add the checksum after downloading this archive.
```

Use Git if the archive is missing required [submodules](complex-packages.md#git-submodules)
or if upstream has no release archive.

For a Git tag without a leading `v`, set the tag explicitly.

```bash
TERMUX_PKG_SRCURL="git+https://github.com/upstream/foo"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
```

## Example: `gedit`

Here is a shorter version of the Arch recipe.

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

The Termux recipe can look like this.

```bash
TERMUX_PKG_HOMEPAGE="https://gedit-technology.github.io/apps/gedit/"
TERMUX_PKG_DESCRIPTION="Text editor for GNOME"
TERMUX_PKG_LICENSE="GPL-2.0-or-later"
TERMUX_PKG_MAINTAINER="@termux"
TERMUX_PKG_VERSION="50.0"
TERMUX_PKG_SRCURL="git+https://gitlab.gnome.org/World/gedit/gedit"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
TERMUX_PKG_AUTO_UPDATE=true
TERMUX_PKG_DEPENDS="gdk-pixbuf, glib, gobject-introspection, gsettings-desktop-schemas, gspell, gtk3, libcairo, libgedit-amtk, libgedit-gfls, libgedit-gtksourceview, libgedit-tepl, libpeas, pango"
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"
TERMUX_PKG_VERSIONED_GIR=false
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Dgtk_doc=false
-Drequire_all_tests=false
"
termux_step_pre_configure() {
	termux_setup_gir
	termux_setup_glib_cross_pkg_config_wrapper
}
```

In Termux, `glib2` is `glib` and `cairo` is `libcairo`. The build uses host
`g-ir-scanner` and keeps `gobject-introspection` as a runtime dependency.
`glib-cross` provides the cross-compilation pkg-config wrapper. Git and Meson
are available in the build environment. See [gir.md](gir.md) for GIR settings.
