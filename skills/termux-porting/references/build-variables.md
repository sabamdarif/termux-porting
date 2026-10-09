# Build Variables Reference

## Package Build Script Variables (`build.sh`)

| Order | Variable                                   | Required    | Description                                                                                                                                                                                                                                                  |
| ----- | ------------------------------------------ | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1     | `TERMUX_PKG_HOMEPAGE`                      | yes         | Home page URL                                                                                                                                                                                                                                                |
| 2     | `TERMUX_PKG_DESCRIPTION`                   | yes         | Short, one-line description                                                                                                                                                                                                                                  |
| 3     | `TERMUX_PKG_LICENSE`                       | yes         | SPDX license identifier                                                                                                                                                                                                                                      |
| 4     | `TERMUX_PKG_LICENSE_FILE`                  | no          | Name of license file if not found automatically                                                                                                                                                                                                              |
| 5     | `TERMUX_PKG_MAINTAINER`                    | yes         | Package maintainer (use `@termux` for official)                                                                                                                                                                                                              |
| 6     | `TERMUX_PKG_API_LEVEL`                     | no          | Android API level (default: 24 on master, 21 on android-5)                                                                                                                                                                                                   |
| 7     | `TERMUX_PKG_VERSION`                       | yes         | Package version. Use a Bash array for multi-source packages (see below)                                                                                                                                                                                      |
| 8     | `TERMUX_PKG_REVISION`                      | no          | Bump on rebuilds without version change                                                                                                                                                                                                                      |
| 9     | `TERMUX_PKG_SKIP_SRC_EXTRACT`              | no          | Skip source download/extraction (default: false)                                                                                                                                                                                                             |
| 10    | `TERMUX_PKG_SRCURL`                        | conditional | Archive URL or `git+https://....git`. Use a Bash array for multi-source packages (see below)                                                                                                                                                                 |
| 11    | `TERMUX_PKG_SHA256`                        | conditional | SHA-256 of source archive; `SKIP_CHECKSUM` to disable. Use a Bash array for multi-source packages (see below)                                                                                                                                                |
| 12    | `TERMUX_PKG_GIT_BRANCH`                    | no          | Git branch (default: `v$TERMUX_PKG_VERSION`)                                                                                                                                                                                                                 |
| 13    | `TERMUX_PKG_METAPACKAGE`                   | no          | Metapackage (default: false)                                                                                                                                                                                                                                 |
| 14    | `TERMUX_PKG_DEPENDS`                       | no          | Comma-separated runtime deps                                                                                                                                                                                                                                 |
| 15    | `TERMUX_PKG_BUILD_DEPENDS`                 | no          | Comma-separated build-time-only deps                                                                                                                                                                                                                         |
| 16    | `TERMUX_PKG_BREAKS`                        | no          | Incompatible packages                                                                                                                                                                                                                                        |
| 17    | `TERMUX_PKG_CONFLICTS`                     | no          | Packages with file collisions                                                                                                                                                                                                                                |
| 18    | `TERMUX_PKG_REPLACES`                      | no          | Replaced packages                                                                                                                                                                                                                                            |
| 19    | `TERMUX_PKG_PROVIDES`                      | no          | Virtual packages provided                                                                                                                                                                                                                                    |
| 20    | `TERMUX_PKG_RECOMMENDS`                    | no          | Non-absolute deps installed by default                                                                                                                                                                                                                       |
| 21    | `TERMUX_PKG_SUGGESTS`                      | no          | Optional enhancement packages                                                                                                                                                                                                                                |
| 22    | `TERMUX_PKG_ESSENTIAL`                     | no          | Cannot be removed normally (default: false)                                                                                                                                                                                                                  |
| 23    | `TERMUX_PKG_NO_STATICSPLIT`                | no          | Skip splitting static libs (default: false)                                                                                                                                                                                                                  |
| 26    | `TERMUX_PKG_BUILD_IN_SRC`                  | no          | Build in source dir (default: false)                                                                                                                                                                                                                         |
| 27    | `TERMUX_PKG_HAS_DEBUG`                     | no          | Debug builds supported (default: true)                                                                                                                                                                                                                       |
| 28    | `TERMUX_PKG_PLATFORM_INDEPENDENT`          | no          | Platform independent package (default: false)                                                                                                                                                                                                                |
| 29    | `TERMUX_PKG_EXCLUDED_ARCHES`               | no          | Comma-separated excluded CPU arches                                                                                                                                                                                                                          |
| 30    | `TERMUX_PKG_HOSTBUILD`                     | no          | Host build required (default: false)                                                                                                                                                                                                                         |
| 31    | `TERMUX_PKG_FORCE_CMAKE`                   | no          | Prefer CMake over Autotools (default: false)                                                                                                                                                                                                                 |
| 32    | `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`          | no          | Extra configure/cmake/meson args                                                                                                                                                                                                                             |
| 34    | `TERMUX_PKG_EXTRA_MAKE_ARGS`               | no          | Extra args passed to `make`                                                                                                                                                                                                                                  |
| 35    | `TERMUX_PKG_MAKE_INSTALL_TARGET`           | no          | Override install target for `make`                                                                                                                                                                                                                           |
| 36    | `TERMUX_PKG_RM_AFTER_INSTALL`              | no          | Files to remove after install                                                                                                                                                                                                                                |
| 37    | `TERMUX_PKG_CONFFILES`                     | no          | Config files not overwritten on update                                                                                                                                                                                                                       |
| 38    | `TERMUX_PKG_SERVICE_SCRIPT`                | no          | Daemon scripts array for termux-services                                                                                                                                                                                                                     |
| 40    | `TERMUX_PKG_NO_STRIP`                      | no          | Disable binary stripping (default: false)                                                                                                                                                                                                                    |
| 41    | `TERMUX_PKG_NO_SHEBANG_FIX`                | no          | Skip shebang fix (default: false)                                                                                                                                                                                                                            |
| 44    | `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED` | no          | Cannot build on-device (default: false)                                                                                                                                                                                                                      |
| —     | `TERMUX_PKG_AUTO_UPDATE`                   | no          | Enable auto-update via repology/GitHub                                                                                                                                                                                                                       |
| —     | `TERMUX_PKG_PYTHON_RUNTIME_DEPS`           | no          | Comma-separated Python pip packages installed at runtime (e.g. `scour, pillow`). The build system auto-generates a postinst script that runs `pip install` for these. Use for Python apps that import pip-installable libraries not packaged as Termux debs. |
| —     | `TERMUX_PKG_PYTHON_COMMON_DEPS`            | no          | Python pip packages needed at both build and runtime                                                                                                                                                                                                         |
| —     | `TERMUX_PKG_PYTHON_BUILD_DEPS`             | no          | Python pip packages needed only at build time                                                                                                                                                                                                                |

## Environment/Config Variables

## Multi-Source Packages

When a package needs to download two or more source archives, use Bash arrays for
`TERMUX_PKG_VERSION`, `TERMUX_PKG_SRCURL`, and `TERMUX_PKG_SHA256`. Indices must
line up across all three arrays — index `[0]` is the primary source, `[1]` is the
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
- Leave SHA256 values as the placeholder
  `"Please Run sha256sum <archive>.tar.gz and paste the value here"` until the
  archives are in hand.

| Variable                    | Description                                                     |
| --------------------------- | --------------------------------------------------------------- |
| `TERMUX_TOPDIR`             | Base dir for build environment (default: `$HOME/.termux-build`) |
| `TERMUX_PKG_MAKE_PROCESSES` | Number of `make` jobs (default: `nproc`)                        |
| `TERMUX_ARCH`               | Target CPU arch (default: `aarch64`)                            |
| `TERMUX_ARCH_BITS`          | Target width `32` (arm, i686) or `64` (aarch64, x86_64)         |
| `TERMUX_CONTINUE_BUILD`     | Skip extraction/configure, go straight to make                  |
| `TERMUX_DEBUG_BUILD`        | Debug build — no strip, no optimization                         |
| `TERMUX_INSTALL_DEPS`       | Install deps from repos instead of building                     |
| `TERMUX_QUIET_BUILD`        | Reduce `make` output                                            |
| `TERMUX_SKIP_DEPCHECK`      | Skip dependency checks                                          |
| `TERMUX_OUTPUT_DIR`         | Output dir for `.deb`/`.pkg.tar.xz` files                       |

## Architecture Conditionals — Prefer `TERMUX_ARCH_BITS`

When a `build.sh` branch depends only on 32- vs 64-bit — not the exact CPU — test
`TERMUX_ARCH_BITS`, not a list of arches. The four arches collapse to two widths
(`arm`/`i686` → `32`, `aarch64`/`x86_64` → `64`), and the width is what such logic
actually cares about.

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
`-mfpu`, x86 SIMD, per-arch URLs/patches, `TERMUX_PKG_EXCLUDED_ARCHES`) — there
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

| Variable                 | Description                                 |
| ------------------------ | ------------------------------------------- |
| `TERMUX_ON_DEVICE_BUILD` | Set when building on device                 |
| `TERMUX_HOST_PLATFORM`   | Host platform, e.g. `aarch64-linux-android` |
| `TERMUX_PKG_BUILDDIR`    | Package build directory path                |
| `TERMUX_PKG_BUILDER_DIR` | Directory containing `build.sh`             |
| `TERMUX_PKG_SRCDIR`      | Source directory of current package         |
| `TERMUX_PKG_CACHEDIR`    | Source cache directory                      |
| `TERMUX_PKG_MASSAGEDIR`  | Extracted package content from prefix       |
| `TERMUX_PKG_TMPDIR`      | Temporary directory for current package     |
| `TERMUX_COMMON_CACHEDIR` | Global build tools cache                    |
| `TERMUX_PACKAGE_FORMAT`  | `debian` (default) or `pacman`              |

## Subpackage Variables (`{name}.subpackage.sh`)

| Variable                             | Required | Description                              |
| ------------------------------------ | -------- | ---------------------------------------- |
| `TERMUX_SUBPKG_DESCRIPTION`          | yes      | Short description                        |
| `TERMUX_SUBPKG_INCLUDE`              | yes      | Space/newline-separated files to include |
| `TERMUX_SUBPKG_DEPEND_ON_PARENT`     | no       | `deps` or `unversioned`                  |
| `TERMUX_SUBPKG_DEPENDS`              | no       | Additional deps                          |
| `TERMUX_SUBPKG_EXCLUDED_ARCHES`      | no       | Excluded architectures                   |
| `TERMUX_SUBPKG_PLATFORM_INDEPENDENT` | no       | Platform independent (default: false)    |
