# Build Variables Reference

## Package Build Script Variables (`build.sh`)

Defaults verified against `scripts/build/termux_step_setup_variables.sh` in
termux-packages.

| Variable                                    | Default                 | Description                                                                                                                                                                                                                            |
| ------------------------------------------- | ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_HOMEPAGE`                       | `""`                    | Home page URL: the project website if it has one, else the git repo URL                                                                                                                                                                |
| `TERMUX_PKG_DESCRIPTION`                    | `FIXME:Add description` | Short, one-line description                                                                                                                                                                                                            |
| `TERMUX_PKG_LICENSE`                        | (required)              | SPDX license identifier                                                                                                                                                                                                                |
| `TERMUX_PKG_LICENSE_FILE`                   | unset                   | License file path relative to the source root. When unset the build auto-detects `LICENSE`, `LICENSE.md`, `COPYING`, and case/extension variants, so never set `TERMUX_PKG_LICENSE_FILE` to standard names like `LICENSE` or `LICENSE.md`. Set only for unusual names or non-root locations |
| `TERMUX_PKG_MAINTAINER`                     | none                    | Package maintainer. Always `@termux` unless the user says otherwise                                                                                                                                                                    |
| `TERMUX_PKG_API_LEVEL`                      | `24`                    | Android API level (`21` on the android-5 branch)                                                                                                                                                                                       |
| `TERMUX_PKG_VERSION`                        | (required)              | Package version. Use a Bash array for multi-source packages (see below)                                                                                                                                                                |
| `TERMUX_PKG_REVISION`                       | `0`                     | Add or increment only on rebuilds without a version change; delete the line on every version bump                                                                                                                                      |
| `TERMUX_PKG_SKIP_SRC_EXTRACT`               | `false`                 | Skip source download/extraction                                                                                                                                                                                                        |
| `TERMUX_PKG_SRCURL`                         | (required)              | Archive URL or `git+https://....git`. Quote the URL. Use a Bash array for multi-source packages (see below)                                                                                                                            |
| `TERMUX_PKG_SHA256`                         | (required)              | SHA-256 of source archive; `SKIP_CHECKSUM` to disable. Use a Bash array for multi-source packages (see below)                                                                                                                          |
| `TERMUX_PKG_GIT_BRANCH`                     | `v$TERMUX_PKG_VERSION`  | Git branch or tag to clone                                                                                                                                                                                                             |
| `TERMUX_PKG_METAPACKAGE`                    | `false`                 | Package ships no files, only dependencies                                                                                                                                                                                              |
| `TERMUX_PKG_DEPENDS`                        | `""`                    | Comma-separated runtime deps                                                                                                                                                                                                           |
| `TERMUX_PKG_BUILD_DEPENDS`                  | `""`                    | Comma-separated build-time-only deps                                                                                                                                                                                                   |
| `TERMUX_PKG_PRE_DEPENDS`                    | `""`                    | Like `TERMUX_PKG_DEPENDS` but dpkg configures them first                                                                                                                                                                               |
| `TERMUX_PKG_BREAKS`                         | `""`                    | Incompatible packages                                                                                                                                                                                                                  |
| `TERMUX_PKG_CONFLICTS`                      | `""`                    | Packages with file collisions                                                                                                                                                                                                          |
| `TERMUX_PKG_REPLACES`                       | `""`                    | Replaced packages                                                                                                                                                                                                                      |
| `TERMUX_PKG_PROVIDES`                       | `""`                    | Virtual packages provided                                                                                                                                                                                                              |
| `TERMUX_PKG_RECOMMENDS`                     | `""`                    | Non-absolute deps installed by default                                                                                                                                                                                                 |
| `TERMUX_PKG_SUGGESTS`                       | `""`                    | Optional enhancement packages                                                                                                                                                                                                          |
| `TERMUX_PKG_GROUPS`                         | `""`                    | Pacman package groups                                                                                                                                                                                                                  |
| `TERMUX_PKG_ESSENTIAL`                      | `false`                 | Cannot be removed normally                                                                                                                                                                                                             |
| `TERMUX_PKG_NO_STATICSPLIT`                 | `false`                 | Skip splitting static libs into a `-static` subpackage                                                                                                                                                                                 |
| `TERMUX_PKG_STATICSPLIT_EXTRA_PATTERNS`     | `""`                    | Extra file patterns for the static subpackage                                                                                                                                                                                          |
| `TERMUX_PKG_BUILD_IN_SRC`                   | `false`                 | Build in source dir                                                                                                                                                                                                                    |
| `TERMUX_PKG_HAS_DEBUG`                      | `true`                  | Debug builds supported                                                                                                                                                                                                                 |
| `TERMUX_PKG_PLATFORM_INDEPENDENT`           | `false`                 | Platform independent package                                                                                                                                                                                                           |
| `TERMUX_PKG_EXCLUDED_ARCHES`                | `""`                    | Comma-separated excluded CPU arches                                                                                                                                                                                                    |
| `TERMUX_PKG_HOSTBUILD`                      | `false`                 | Host build required                                                                                                                                                                                                                    |
| `TERMUX_PKG_FORCE_CMAKE`                    | `false`                 | Prefer CMake over Autotools                                                                                                                                                                                                            |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`           | `""`                    | Extra configure/cmake/meson args                                                                                                                                                                                                       |
| `TERMUX_PKG_EXTRA_HOSTBUILD_CONFIGURE_ARGS` | `""`                    | Extra configure args for the host build only                                                                                                                                                                                           |
| `TERMUX_PKG_EXTRA_MAKE_ARGS`                | `""`                    | Extra args passed to `make`                                                                                                                                                                                                            |
| `TERMUX_PKG_MAKE_INSTALL_TARGET`            | `install`               | Override install target for `make`                                                                                                                                                                                                     |
| `TERMUX_PKG_RM_AFTER_INSTALL`               | `""`                    | Files to remove after install                                                                                                                                                                                                          |
| `TERMUX_PKG_CONFFILES`                      | `""`                    | Config files not overwritten on update                                                                                                                                                                                                 |
| `TERMUX_PKG_SERVICE_SCRIPT`                 | `()`                    | Daemon scripts array for termux-services: `("name" 'script')`                                                                                                                                                                          |
| `TERMUX_PKG_NO_STRIP`                       | `false`                 | Disable binary stripping                                                                                                                                                                                                               |
| `TERMUX_PKG_NO_SHEBANG_FIX`                 | `false`                 | Skip shebang fix                                                                                                                                                                                                                       |
| `TERMUX_PKG_NO_SHEBANG_FIX_FILES`           | `""`                    | Files excluded from the shebang fix                                                                                                                                                                                                    |
| `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED`  | `false`                 | Set `true` only if the build modifies or removes files not owned by the package during the build (which corrupts on-device Termux installations). Do not set merely because a package is cross-compiled or heavy                                  |
| `TERMUX_PKG_NO_ELF_CLEANER`                 | `false`                 | Skip termux-elf-cleaner on built binaries                                                                                                                                                                                              |
| `TERMUX_PKG_NO_REPLACE_GUESS_SCRIPTS`       | `false`                 | Do not replace `config.guess`/`config.sub` in the source                                                                                                                                                                               |
| `TERMUX_PKG_BUILD_MULTILIB`                 | `false`                 | Also build 32-bit libs for 64-bit targets                                                                                                                                                                                              |
| `TERMUX_PKG_MESON_NATIVE`                   | `false`                 | Meson: use the native file instead of the cross file                                                                                                                                                                                   |
| `TERMUX_PKG_CMAKE_CROSSCOMPILING`           | `true`                  | Value passed to `CMAKE_CROSSCOMPILING`                                                                                                                                                                                                 |
| `TERMUX_PKG_SETUP_PYTHON`                   | `false`                 | Install python into the build environment                                                                                                                                                                                              |
| `TERMUX_PKG_EXTRA_UNDEF_SYMBOLS_TO_CHECK`   | `""`                    | Extra undefined symbols to check in the massage step                                                                                                                                                                                   |
| `TERMUX_PKG_UNDEF_SYMBOLS_FILES`            | `""`                    | Files whose undefined symbols are tolerated, or `error` to fail on any                                                                                                                                                                 |
| `TERMUX_PKG_NO_OPENMP_CHECK`                | `false`                 | Skip the accidental-OpenMP-linkage check                                                                                                                                                                                               |
| `TERMUX_PKG_DISABLE_GIR`                    | `false`                 | Disable GIR handling in `termux_setup_gir`                                                                                                                                                                                             |
| `TERMUX_PKG_VERSIONED_GIR`                  | `true`                  | GIR XML files live in `<pkg>/gir/<version>/`; set `false` for `<pkg>/gir/`                                                                                                                                                             |
| `TERMUX_PKG_PYTHON_RUNTIME_DEPS`            | `""`                    | Comma-separated pip packages installed at runtime. The build system generates a postinst script that runs `pip install` for these. Use for Python apps that import pip-installable libraries not packaged as Termux debs               |
| `TERMUX_PKG_PYTHON_COMMON_BUILD_DEPS`       | `""`                    | pip packages needed at both build and runtime                                                                                                                                                                                          |
| `TERMUX_PKG_PYTHON_TARGET_DEPS`             | `""`                    | pip modules installed via target pip3 at build time                                                                                                                                                                                    |
| `TERMUX_PKG_PYTHON_CROSS_BUILD_DEPS`        | `""`                    | pip modules installed via build-pip at build time                                                                                                                                                                                      |

## Auto-Update Variables

How the updater consumes these, and how to fix a failed auto-update, is covered
by [updating.md](updating.md).

| Variable                           | Default              | Description                                                                                                          |
| ---------------------------------- | -------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_AUTO_UPDATE`           | unset                | The updater matches the literal `=true` line in `build.sh`; unset means no auto-update. `=false` opts out explicitly |
| `TERMUX_PKG_UPDATE_METHOD`         | detected from SRCURL | `github`, `gitlab`, or `repology`                                                                                    |
| `TERMUX_PKG_UPDATE_TAG_TYPE`       | inferred from URL    | `latest-release-tag`, `latest-regex`, or `newest-tag`                                                                |
| `TERMUX_PKG_UPDATE_VERSION_REGEXP` | unset                | Regex filtering which tags count                                                                                     |

## The SHA256 Placeholder

Until the source archive is in hand and you have run `sha256sum` on it, leave:

```bash
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
```

Never invent a hash. `SKIP_CHECKSUM` disables the check and is for `git+`
sources, where the tag pins the content.

## Multi-Source Packages

When a package needs to download two or more source archives, use Bash arrays for
`TERMUX_PKG_VERSION`, `TERMUX_PKG_SRCURL`, and `TERMUX_PKG_SHA256`. Indices must
line up across all three arrays, index `[0]` is the primary source, `[1]` is the
second, and so on.

```bash
TERMUX_PKG_VERSION=(
  "1st-source-version"
  "2nd-source-version"
)
TERMUX_PKG_SRCURL=(
  "https://github.com/owner/repo/archive/refs/tags/${TERMUX_PKG_VERSION[0]}.tar.gz"
  "https://github.com/owner/repo2/archive/refs/tags/${TERMUX_PKG_VERSION[1]}.tar.gz"
)
TERMUX_PKG_SHA256=(
  "sha256sum-of-1st-tarball"
  "sha256sum-of-2nd-tarball"
)
```

- `TERMUX_PKG_VERSION[0]` is treated as the package's canonical version everywhere
  else (e.g. the `.deb` version field).
- Each URL is downloaded and extracted in order into separate subdirectories under
  `$TERMUX_PKG_SRCDIR`.

## Environment/Config Variables

| Variable                    | Default                    | Description                                             |
| --------------------------- | -------------------------- | ------------------------------------------------------- |
| `TERMUX_TOPDIR`             | `$HOME/.termux-build`      | Base dir for build environment                          |
| `TERMUX_PKG_MAKE_PROCESSES` | `nproc`                    | Number of `make` jobs                                   |
| `TERMUX_ARCH`               | `aarch64`                  | Target CPU arch                                         |
| `TERMUX_ARCH_BITS`          | from arch                  | Target width `32` (arm, i686) or `64` (aarch64, x86_64) |
| `TERMUX_CONTINUE_BUILD`     | `false`                    | Skip extraction/configure, go straight to make          |
| `TERMUX_DEBUG_BUILD`        | `false`                    | Debug build, no strip, no optimization                  |
| `TERMUX_INSTALL_DEPS`       | `false`                    | Install deps from repos instead of building             |
| `TERMUX_QUIET_BUILD`        | `false`                    | Reduce `make` output                                    |
| `TERMUX_SKIP_DEPCHECK`      | `false`                    | Skip dependency checks                                  |
| `TERMUX_OUTPUT_DIR`         | `$TERMUX_SCRIPTDIR/output` | Output dir for `.deb`/`.pkg.tar.xz` files               |

## Architecture Conditionals, Prefer `TERMUX_ARCH_BITS`

When a `build.sh` branch depends only on 32- vs 64-bit, not the exact CPU, test
`TERMUX_ARCH_BITS`, not a list of arches. The four arches collapse to two widths
(`arm`/`i686` is `32`, `aarch64`/`x86_64` is `64`), and the width is what such
logic actually cares about.

Why it's the better form:

- **Can't drop an arch.** An `||` chain is one forgotten clause from silently
  breaking an arch (e.g. omitting `i686`); `== 32` covers both 32-bit arches by
  construction.
- **Reads as intent** (`32` says "32-bit"), and it's the majority idiom in the tree.

```bash
# instead of
if [ "$TERMUX_ARCH" = "arm" ] || [ "$TERMUX_ARCH" = "i686" ]; then …       # 32-bit
if [ "$TERMUX_ARCH" = "aarch64" ] || [ "$TERMUX_ARCH" = "x86_64" ]; then … # 64-bit
# write
if [[ "$TERMUX_ARCH_BITS" == "32" ]]; then …
if [[ "$TERMUX_ARCH_BITS" == "64" ]]; then …
```

Keep testing `TERMUX_ARCH` directly only when the exact CPU matters (ARM NEON
`-mfpu`, x86 SIMD, per-arch URLs/patches, `TERMUX_PKG_EXCLUDED_ARCHES`), there
`arm` and `i686` need different handling despite sharing a width.

## App Config Variables (`properties.sh`)

| Variable                  | Description                              |
| ------------------------- | ---------------------------------------- |
| `TERMUX_APP_PACKAGE_NAME` | App package name (default: `com.termux`) |
| `TERMUX_APP_DATA_DIR`     | App data directory                       |
| `TERMUX_PROJECT_DIR`      | Project root directory                   |
| `TERMUX_PREFIX`           | Prefix path inside the build environment |
| `TERMUX_HOME`             | Home directory path                      |
| `TERMUX_ROOTFS`           | Root filesystem path                     |

## Reserved Internal Variables (do not modify)

| Variable                 | Description                                          |
| ------------------------ | ---------------------------------------------------- |
| `TERMUX_ON_DEVICE_BUILD` | Set when building on device                          |
| `TERMUX_HOST_PLATFORM`   | Host platform, e.g. `aarch64-linux-android`          |
| `TERMUX_PKG_BUILDDIR`    | Package build directory path                         |
| `TERMUX_PKG_BUILDER_DIR` | Directory containing `build.sh`                      |
| `TERMUX_PKG_SRCDIR`      | Source directory of current package                  |
| `TERMUX_PKG_CACHEDIR`    | Source cache directory                               |
| `TERMUX_PKG_MASSAGEDIR`  | Extracted package content from prefix                |
| `TERMUX_PKG_TMPDIR`      | Temporary directory for current package              |
| `TERMUX_COMMON_CACHEDIR` | Global build tools cache                             |
| `TERMUX_PACKAGE_FORMAT`  | `debian` (default) or `pacman`                       |
| `TERMUX_PYTHON_VERSION`  | Latest python version in the tree                    |
| `TERMUX_PYTHON_HOME`     | Target python library dir, `$PREFIX/lib/python<X.Y>` |

## Subpackage Variables (`{name}.subpackage.sh`)

| Variable                             | Default    | Description                              |
| ------------------------------------ | ---------- | ---------------------------------------- |
| `TERMUX_SUBPKG_DESCRIPTION`          | (required) | Short description                        |
| `TERMUX_SUBPKG_INCLUDE`              | (required) | Space/newline-separated files to include |
| `TERMUX_SUBPKG_DEPEND_ON_PARENT`     | unset      | `deps` or `unversioned`                  |
| `TERMUX_SUBPKG_DEPENDS`              | `""`       | Additional deps                          |
| `TERMUX_SUBPKG_EXCLUDED_ARCHES`      | `""`       | Excluded architectures                   |
| `TERMUX_SUBPKG_PLATFORM_INDEPENDENT` | `false`    | Platform independent                     |
