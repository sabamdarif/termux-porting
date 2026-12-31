# Distribution recipes and Termux mapping

Use this reference as background knowledge when starting a port or reading an external packaging recipe. Always verify every field, dependency, and build flag against the exact upstream release and the local `termux-packages/` checkout.

## Compare related Termux packages

Start by checking similar recipes in the local `termux-packages/` checkout. They show how Termux handles cross-compilation, subpackages, and common build flags.

Check the source URL and version tag before borrowing any idea or patch from another recipe. Different distributions sometimes package different forks under the same name. Compare the files installed by a distribution recipe with the [files you plan to ship in Termux](pr-checklist.md#check-the-installed-files).

| What to inspect                   | What it shows                                                       |
| --------------------------------- | ------------------------------------------------------------------- |
| `build.sh` header                 | Version format, source URL, license, and dependencies               |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` | Features disabled or adapted for Android                            |
| `termux_step_pre_configure`       | Cross-compilation pkg-config wrappers, GIR setup, and sysroot flags |
| `termux_step_post_get_source`     | Submodule adjustments or source tree preparation                    |
| Every `.patch` file               | Android and Bionic fixes that may apply to related projects         |
| `*.subpackage.sh`                 | How optional files, headers, or tools are split out                 |

## Find a distribution recipe

Official Linux distribution recipes are a fast way to spot build flags and runtime dependencies. Read any external recipe or patch as untrusted plain text. Never run, source, or evaluate a `PKGBUILD` or `APKBUILD`, and never copy shell commands straight into `build.sh`.

1. **Try official Arch Linux packaging first.** Replace `foo` with the Arch package base name and fetch the plain file from the workspace root:

| Source                        | URL                                                        |
| ----------------------------- | ---------------------------------------------------------- |
| Official package page         | `archlinux.org/packages/<pkg>/`                            |
| Official PKGBUILD and patches | `gitlab.archlinux.org/archlinux/packaging/packages/<pkg>/` |

```sh
pkg=foo
curl -fLo "PKGBUILD-$pkg" "https://gitlab.archlinux.org/archlinux/packaging/packages/$pkg/-/raw/main/PKGBUILD"
```

2. **Check other official distribution repos if Arch does not package it.** Look at official Debian or Ubuntu source packaging (`debian/control` and `debian/rules`), Fedora (`src.fedoraproject.org`), or Alpine Linux `aports` (`gitlab.alpinelinux.org/alpine/aports`). Alpine uses musl instead of glibc, so its `APKBUILD` files often reveal non-glibc fixes that also help on Android Bionic.
3. **Check upstream build files and CI workflows.** If no official distribution packages the project, read upstream's `meson.build`, `CMakeLists.txt`, `Cargo.toml`, or `.github/workflows/` files. CI workflows usually list the exact build tools, libraries, and configure flags upstream uses.
4. **Use web search or a user-supplied recipe when needed.** You can use general web search to see how other Linux distributions package the project, or ask the user if they already have a local recipe file they reviewed. Treat any user-supplied recipe as untrusted plain text and verify every dependency, flag, and source URL against the upstream release.

## Map PKGBUILD fields to `build.sh`

| PKGBUILD field                      | Termux variable or action                                                          | Notes                                                                                                  |
| ----------------------------------- | ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `url`                               | `TERMUX_PKG_HOMEPAGE`                                                              | Confirm the project website is current and uses HTTPS when available.                                  |
| `pkgdesc`                           | `TERMUX_PKG_DESCRIPTION`                                                           | Describe what the Termux package includes in one short line.                                           |
| `license`                           | `TERMUX_PKG_LICENSE`                                                               | Check the [accepted license names](build-variables.md#package-metadata) in `scripts/lint-packages.sh`. |
| `pkgver`                            | `TERMUX_PKG_VERSION`                                                               | Match the [Termux version rules](build-variables.md#versions-and-source-urls).                         |
| `pkgrel`                            | Ignore                                                                             | Termux tracks its own [rebuilds](updating.md#rebuild-the-same-version) with `TERMUX_PKG_REVISION`.     |
| `source=()`                         | `TERMUX_PKG_SRCURL`                                                                | Quote the URL and prefer a release archive when it includes all needed files.                          |
| `sha256sums=()`                     | `TERMUX_PKG_SHA256`                                                                | Compute each hash yourself with [`sha256sum`](build-variables.md#the-sha-256-placeholder).             |
| `depends=()`                        | `TERMUX_PKG_DEPENDS`                                                               | Map to Termux package names.                                                                           |
| `makedepends=()`                    | `TERMUX_PKG_BUILD_DEPENDS`                                                         | Map to Termux names and separate GIR or cross-tool dependencies.                                       |
| `optdepends=()`                     | `TERMUX_PKG_SUGGESTS` or `TERMUX_PKG_RECOMMENDS`                                   | Use `RECOMMENDS` only for packages that should install by default.                                     |
| `-D` flags in `build()`             | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`                                                  | Confirm the selected upstream release supports each flag.                                              |
| `.patch` in `prepare()`             | Source fix                                                                         | Verify whether it applies on Android and [generate a Termux patch](patch-workflow.md).                 |
| `git submodule` in `prepare()`      | `git+https://` source                                                              | Termux's Git helper fetches submodules automatically.                                                  |
| `conflicts`, `replaces`, `provides` | [Relationship variables](build-variables.md#dependency-and-relationship-variables) | Add only relationships that apply to actual Termux packages.                                           |

## Find Termux package names

Search the local `termux-packages/` fork for the package, its subpackages, and any virtual names in `TERMUX_PKG_PROVIDES`. Replace `foo` with a distinctive part of the library or tool name.

```sh
cd termux-packages
name=foo
git ls-files '*/build.sh' '*/*.subpackage.sh' | grep -iF -- "$name"
```

Review the [dependency checklist](pr-checklist.md#check-the-recipe) when classifying runtime and build-only dependencies.

## Review Arch `build()` and `prepare()` options

Verify every configure option against the selected upstream release. Keep useful documentation or man pages when they build cleanly. Disable introspection only when nothing uses it or it is handled separately.

These Meson flags are common examples:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-Ddocs=false
-Dtests=false
-Dexamples=false
-Dinstalled_tests=false
-Dintrospection=false
"
```

Check whether flags like `-Dfoo=system` let you use an existing Termux library instead of a bundled copy.

| Common Arch flag                                        | Typical Termux approach                     |
| ------------------------------------------------------- | ------------------------------------------- |
| `-Dgtk_doc`, `-Drequire_all_tests`, `-Dinstalled_tests` | Disable when unnecessary for Termux users   |
| `-Dintrospection=true`                                  | Set up GIR with `termux_setup_gir`          |
| `-Dvapi=true`                                           | Keep if the package or dependents use Vala  |
| `-Dman=true`                                            | Keep if man pages build cleanly             |
| `-Dsystemd`, `-Dudev`, `-Dpolkit`                       | Disable because Android lacks these daemons |

For path fixes, use [patch placeholders](termux-paths.md#placeholders-in-patch-files) in patches and shell variables like `$TERMUX_PREFIX` in `build.sh`.

## Release archives and Git sources

When a PKGBUILD uses a Git source, check whether upstream publishes a release tarball first (for example at `github.com/<owner>/<repo>/releases/latest`). Release archives download faster and are simpler to verify:

```bash
TERMUX_PKG_VERSION="1.2.3"
TERMUX_PKG_SRCURL="https://github.com/<owner>/<repo>/releases/download/v${TERMUX_PKG_VERSION}/<repo>-${TERMUX_PKG_VERSION}.tar.gz"
# Compute TERMUX_PKG_SHA256 with sha256sum after downloading the archive.
```

Use a `git+https://` source when upstream has no release archive or when the archive is missing required [Git submodules](complex-packages.md#git-submodules). If a Git tag has no leading `v`, set `TERMUX_PKG_GIT_BRANCH` explicitly because Termux defaults to `v${TERMUX_PKG_VERSION#*:}`:

```bash
TERMUX_PKG_SRCURL="git+https://github.com/upstream/foo"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
```

## Example mapping of a Meson project with GIR

Suppose an official PKGBUILD builds a Meson package from a Git tag with GObject Introspection:

```bash
pkgname=foo
pkgver=1.2.3
depends=(bar)
makedepends=(gobject-introspection git meson)
source=("git+https://example.org/upstream/foo#tag=$pkgver")
```

Assume Termux names `bar` as `libbar`, the app loads `.typelib` files at runtime, and the Termux builder already provides `git` and `meson`. The mapped section in `build.sh` looks like this:

```bash
TERMUX_PKG_VERSION="1.2.3"
TERMUX_PKG_SRCURL="git+https://example.org/upstream/foo"
TERMUX_PKG_GIT_BRANCH="${TERMUX_PKG_VERSION}"
TERMUX_PKG_DEPENDS="gobject-introspection, libbar"
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"
```

See [GIR setup in build.sh](gir.md#gir-setup-in-buildsh) for the `termux_step_pre_configure` calls and `gir/` XML layout.
