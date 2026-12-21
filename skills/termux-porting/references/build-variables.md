# Build variables reference

## Package build script variables (`build.sh`)

Look up defaults in `scripts/build/termux_step_setup_variables.sh` or the
build helper that defines the setting.

| Variable                                    | Default                        | Description                                                                                                                                                                                                                     |
| ------------------------------------------- | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_HOMEPAGE`                       | `""`                           | Project website URL, or the Git repository URL if the project has no website                                                                                                                                                    |
| `TERMUX_PKG_DESCRIPTION`                    | `FIXME:Add description`        | Short, one-line description                                                                                                                                                                                                     |
| `TERMUX_PKG_LICENSE`                        | required                       | Use the names accepted by `scripts/lint-packages.sh`, such as `BSD 3-Clause`. Separate multiple licenses with commas.                                                                                                           |
| `TERMUX_PKG_LICENSE_FILE`                   | `""`                           | Use comma-separated paths relative to the source root if automatic detection misses a license. Check `scripts/build/termux_step_install_license.sh` first.                                                                      |
| `TERMUX_PKG_MAINTAINER`                     | `default`                      | Set this explicitly. Use `@termux` for a new port unless the user requests another maintainer.                                                                                                                                  |
| `TERMUX_PKG_API_LEVEL`                      | `24`                           | Android API level (`21` on the android-5 branch)                                                                                                                                                                                |
| `TERMUX_PKG_VERSION`                        | required                       | Start with a digit. Use letters, digits, dots, plus signs and hyphens. Keep the colon for an epoch. For a Git snapshot include the commit date as `YYYY.MM.DD` or `YYYYMMDD`.                                                   |
| `TERMUX_PKG_REVISION`                       | `0`                            | Add or increase for a rebuild of the same version. Remove the line when changing to a new upstream version.                                                                                                                     |
| `TERMUX_PKG_SKIP_SRC_EXTRACT`               | `false`                        | Skip source download and extraction                                                                                                                                                                                             |
| `TERMUX_PKG_SRCURL`                         | required for downloads         | Quote the URL. Use the version variable in a release URL. Pin Git sources to a tag or commit. Avoid moving branches.                                                                                                            |
| `TERMUX_PKG_SHA256`                         | required for archives          | Calculate the SHA-256 of each archive. Git sources can use a tree checksum. See below.                                                                                                                                          |
| `TERMUX_PKG_GIT_BRANCH`                     | `v$TERMUX_PKG_VERSION`         | Git branch or tag to clone                                                                                                                                                                                                      |
| `TERMUX_PKG_GIT_COMMIT`                     | `""`                           | Check out this commit after cloning. Use the date in the package version.                                                                                                                                                       |
| `TERMUX_PKG_GIT_COMMIT_DATE`                | version without epoch          | Expected commit date when a commit is set.                                                                                                                                                                                      |
| `TERMUX_PKG_GIT_VERSION_CHECK`              | `true`                         | Check the selected commit's date.                                                                                                                                                                                               |
| `TERMUX_PKG_GIT_SHA256_CHECK`               | `true`                         | Check the Git tree if a checksum is supplied.                                                                                                                                                                                   |
| `TERMUX_PKG_METAPACKAGE`                    | `false`                        | Package contains dependencies only                                                                                                                                                                                              |
| `TERMUX_PKG_DEPENDS`                        | `""`                           | Comma-separated runtime dependencies                                                                                                                                                                                            |
| `TERMUX_PKG_BUILD_DEPENDS`                  | `""`                           | Comma-separated build-time-only dependencies                                                                                                                                                                                    |
| `TERMUX_PKG_PRE_DEPENDS`                    | `""`                           | Dependencies that dpkg configures before the main package                                                                                                                                                                       |
| `TERMUX_PKG_BREAKS`                         | `""`                           | Incompatible packages                                                                                                                                                                                                           |
| `TERMUX_PKG_CONFLICTS`                      | `""`                           | Packages with file collisions                                                                                                                                                                                                   |
| `TERMUX_PKG_REPLACES`                       | `""`                           | Replaced packages                                                                                                                                                                                                               |
| `TERMUX_PKG_PROVIDES`                       | `""`                           | Virtual packages provided                                                                                                                                                                                                       |
| `TERMUX_PKG_RECOMMENDS`                     | `""`                           | Optional dependencies installed by default                                                                                                                                                                                      |
| `TERMUX_PKG_SUGGESTS`                       | `""`                           | Optional packages                                                                                                                                                                                                               |
| `TERMUX_PKG_GROUPS`                         | `""`                           | Pacman package groups                                                                                                                                                                                                           |
| `TERMUX_PKG_ESSENTIAL`                      | `false`                        | Cannot be removed normally                                                                                                                                                                                                      |
| `TERMUX_PKG_NO_STATICSPLIT`                 | `false`                        | Skip splitting static libraries into a `-static` subpackage                                                                                                                                                                     |
| `TERMUX_PKG_STATICSPLIT_EXTRA_PATTERNS`     | `""`                           | Extra file patterns for the static subpackage                                                                                                                                                                                   |
| `TERMUX_PKG_BUILD_IN_SRC`                   | `false`                        | Build in source directory                                                                                                                                                                                                       |
| `TERMUX_PKG_HAS_DEBUG`                      | `true`                         | Debug builds supported                                                                                                                                                                                                          |
| `TERMUX_PKG_PLATFORM_INDEPENDENT`           | `false`                        | Package independent of CPU architecture                                                                                                                                                                                         |
| `TERMUX_ELECTRON_MAJOR`                     | See `termux_setup_electron.sh` | Electron major version to use for the app.                                                                                                                                                                                      |
| `TERMUX_PKG_EXCLUDED_ARCHES`                | `""`                           | Comma-separated excluded CPU architectures                                                                                                                                                                                      |
| `TERMUX_PKG_HOSTBUILD`                      | `false`                        | Host build required                                                                                                                                                                                                             |
| `TERMUX_PKG_FORCE_CMAKE`                    | `false`                        | Prefer CMake over Autotools                                                                                                                                                                                                     |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`           | `""`                           | Extra arguments for configure, CMake or Meson                                                                                                                                                                                   |
| `TERMUX_PKG_EXTRA_HOSTBUILD_CONFIGURE_ARGS` | `""`                           | Extra configure arguments for the host build only                                                                                                                                                                               |
| `TERMUX_PKG_EXTRA_MAKE_ARGS`                | `""`                           | Extra arguments passed to `make`                                                                                                                                                                                                |
| `TERMUX_PKG_MAKE_INSTALL_TARGET`            | `install`                      | Override install target for `make`                                                                                                                                                                                              |
| `TERMUX_PKG_RM_AFTER_INSTALL`               | `""`                           | Files to remove after install                                                                                                                                                                                                   |
| `TERMUX_PKG_CONFFILES`                      | `""`                           | Configuration files preserved on update                                                                                                                                                                                         |
| `TERMUX_PKG_SERVICE_SCRIPT`                 | `()`                           | Array of daemon scripts for termux-services, for example `("name" 'script')`                                                                                                                                                    |
| `TERMUX_PKG_NO_STRIP`                       | `false`                        | Disable binary stripping                                                                                                                                                                                                        |
| `TERMUX_PKG_NO_SHEBANG_FIX`                 | `false`                        | Skip shebang fix                                                                                                                                                                                                                |
| `TERMUX_PKG_NO_SHEBANG_FIX_FILES`           | `""`                           | Files excluded from the shebang fix                                                                                                                                                                                             |
| `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED`  | `false`                        | Set `true` if the build modifies or removes files owned by other packages and can damage an on-device Termux installation. Build size or usual cross-compilation alone is insufficient reason.                                  |
| `TERMUX_PKG_NO_ELF_CLEANER`                 | `false`                        | Skip termux-elf-cleaner on built binaries                                                                                                                                                                                       |
| `TERMUX_PKG_NO_REPLACE_GUESS_SCRIPTS`       | `false`                        | Do not replace `config.guess`/`config.sub` in the source                                                                                                                                                                        |
| `TERMUX_PKG_BUILD_MULTILIB`                 | `false`                        | Also build 32-bit libraries for 64-bit targets                                                                                                                                                                                  |
| `TERMUX_MESON_ENABLE_SOVERSION`             | unset                          | Set to `1` when a Meson library needs a version suffix. See the [Meson example](build-functions.md#meson-libraries).                                                                                                            |
| `TERMUX_PKG_MESON_NATIVE`                   | `false`                        | Use Meson's native file                                                                                                                                                                                                         |
| `TERMUX_PKG_CMAKE_CROSSCOMPILING`           | `true`                         | Value passed to `CMAKE_CROSSCOMPILING`                                                                                                                                                                                          |
| `TERMUX_PKG_SETUP_PYTHON`                   | `false`                        | Install Python into the build environment                                                                                                                                                                                       |
| `TERMUX_PKG_EXTRA_UNDEF_SYMBOLS_TO_CHECK`   | `""`                           | Extra undefined symbols to check in the massage step                                                                                                                                                                            |
| `TERMUX_PKG_UNDEF_SYMBOLS_FILES`            | `""`                           | Files allowed to have undefined symbols. Use `error` to fail on any undefined symbol.                                                                                                                                           |
| `TERMUX_PKG_NO_OPENMP_CHECK`                | `false`                        | Skip the check for unintended OpenMP linking                                                                                                                                                                                    |
| `TERMUX_PKG_DISABLE_GIR`                    | `false`                        | Disable GIR handling in `termux_setup_gir`                                                                                                                                                                                      |
| `TERMUX_PKG_VERSIONED_GIR`                  | `true`                         | GIR XML files use `<pkg>/gir/<version>/`. Set `false` for `<pkg>/gir/`.                                                                                                                                                         |
| `TERMUX_PKG_PYTHON_RUNTIME_DEPS`            | `""`                           | Comma-separated pip packages installed at runtime. The build system generates a postinst script that runs `pip install` for these. Use for Python apps that import libraries available via pip and missing from Termux packages |
| `TERMUX_PKG_PYTHON_COMMON_BUILD_DEPS`       | `""`                           | pip packages needed at both build and runtime                                                                                                                                                                                   |
| `TERMUX_PKG_PYTHON_TARGET_DEPS`             | `""`                           | pip modules installed via target pip3 at build time                                                                                                                                                                             |
| `TERMUX_PKG_PYTHON_CROSS_BUILD_DEPS`        | `""`                           | pip modules installed via build-pip at build time                                                                                                                                                                               |

## Auto-update variables

| Variable                           | Default                  | Description                                                                                      |
| ---------------------------------- | ------------------------ | ------------------------------------------------------------------------------------------------ |
| `TERMUX_PKG_AUTO_UPDATE`           | unset                    | See [when to enable updates](updating.md#automatic-updates) or explain why the package opts out. |
| `TERMUX_PKG_UPDATE_METHOD`         | detected from source URL | `github`, `gitlab`, or `repology`                                                                |
| `TERMUX_PKG_UPDATE_TAG_TYPE`       | inferred from URL        | `latest-release-tag`, `latest-regex`, or `newest-tag`                                            |
| `TERMUX_PKG_UPDATE_VERSION_REGEXP` | unset                    | Regular expression that selects tags                                                             |

## The SHA-256 placeholder

Use this placeholder until you download the source archive and calculate its
checksum with `sha256sum`.

```bash
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
```

Replace the placeholder before the build. Never use `SKIP_CHECKSUM` to
work around a mismatch. Check the version, URL and file you downloaded.

For `git+`, the builder can check the source tree when you supply a hash.
Use the [Git source helper](https://github.com/termux/termux-packages/blob/master/scripts/build/get_source/termux_git_clone_src.sh)
in the current checkout as the source of truth. Run its calculation in a
clean checkout with the same submodules, before adding files or patches.

```sh
find . -type f ! -path '*/.git/*' -print0 | xargs -0 sha256sum |
  LC_ALL=C sort | sha256sum | cut -d' ' -f1
```

## Packages with multiple sources

Use matching Bash arrays for source URLs and checksums. If the archives have
different versions, you can also use an array for the versions. Use the
same index for the version, URL and checksum of each source. Index `[0]` is the
primary source, `[1]` is the second source, and so on.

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

- The build system uses `TERMUX_PKG_VERSION[0]` as the version of the package,
  including the `.deb` version field.
- For tar archives, the builder strips the first directory from the first
  archive. It keeps the top directory of later archives. Check the layout
  before referring to the files.

## Environment and configuration variables

| Variable                    | Default                    | Description                                             |
| --------------------------- | -------------------------- | ------------------------------------------------------- |
| `TERMUX_TOPDIR`             | `$HOME/.termux-build`      | Base directory for the build environment                |
| `TERMUX_PKG_MAKE_PROCESSES` | `nproc`                    | Number of `make` jobs                                   |
| `TERMUX_ARCH`               | `aarch64`                  | Target CPU architecture                                 |
| `TERMUX_ARCH_BITS`          | from architecture          | Target width `32` (arm, i686) or `64` (aarch64, x86_64) |
| `TERMUX_CONTINUE_BUILD`     | `false`                    | Skip extraction and configuration. Resume at make.      |
| `TERMUX_DEBUG_BUILD`        | `false`                    | Debug build without stripping or optimization           |
| `TERMUX_INSTALL_DEPS`       | `false`                    | Install dependencies from repositories                  |
| `TERMUX_QUIET_BUILD`        | `false`                    | Reduce `make` output                                    |
| `TERMUX_SKIP_DEPCHECK`      | `false`                    | Skip dependency checks                                  |
| `TERMUX_OUTPUT_DIR`         | `$TERMUX_SCRIPTDIR/output` | Output directory for `.deb`/`.pkg.tar.xz` files         |

## Architecture conditions

Use `TERMUX_ARCH_BITS` when only the width matters. For example,
`[[ "$TERMUX_ARCH_BITS" == "32" ]]` covers both arm and i686.

Use `TERMUX_ARCH` when the exact CPU matters. Examples include ARM NEON
`-mfpu`, x86 SIMD, architecture-specific URLs and patches, and
`TERMUX_PKG_EXCLUDED_ARCHES`.

## App configuration variables (`properties.sh`)

| Variable                  | Description                              |
| ------------------------- | ---------------------------------------- |
| `TERMUX_APP_PACKAGE_NAME` | App package name (default: `com.termux`) |
| `TERMUX_APP_DATA_DIR`     | App data directory                       |
| `TERMUX_PROJECT_DIR`      | Project root directory                   |
| `TERMUX_PREFIX`           | Prefix path inside the build environment |
| `TERMUX_HOME`             | Home directory path                      |
| `TERMUX_ROOTFS`           | Root filesystem path                     |

## Reserved internal variables

The builder sets these variables. Keep them unchanged for the main build.
If a helper needs a different source directory for a nested project,
limit the change to a [subshell](electron-packages.md#cmake-or-cmake-js-native-addons).

| Variable                   | Description                                                       |
| -------------------------- | ----------------------------------------------------------------- |
| `TERMUX_ON_DEVICE_BUILD`   | Set when building on device                                       |
| `TERMUX_HOST_PLATFORM`     | Host platform, e.g. `aarch64-linux-android`                       |
| `TERMUX_PKG_HOSTBUILD_DIR` | Directory for tools built for the host                            |
| `TERMUX_PKG_BUILDDIR`      | Package build directory path                                      |
| `TERMUX_PKG_BUILDER_DIR`   | Directory containing `build.sh`                                   |
| `TERMUX_PKG_SRCDIR`        | Source directory of current package                               |
| `TERMUX_PKG_CACHEDIR`      | Source cache directory                                            |
| `TERMUX_PKG_MASSAGEDIR`    | Extracted package content from prefix                             |
| `TERMUX_PKG_TMPDIR`        | Temporary directory for current package                           |
| `TERMUX_COMMON_CACHEDIR`   | Shared build tools cache                                          |
| `TERMUX_PACKAGE_FORMAT`    | `debian` (default) or `pacman`                                    |
| `TERMUX_PYTHON_VERSION`    | Latest Python version in the package tree                         |
| `TERMUX_PYTHON_HOME`       | Target Python library directory, `$TERMUX_PREFIX/lib/python<X.Y>` |

## Subpackage variables (`{name}.subpackage.sh`)

| Variable                             | Default    | Description                              |
| ------------------------------------ | ---------- | ---------------------------------------- |
| `TERMUX_SUBPKG_DESCRIPTION`          | (required) | Short description                        |
| `TERMUX_SUBPKG_INCLUDE`              | (required) | Space/newline-separated files to include |
| `TERMUX_SUBPKG_DEPEND_ON_PARENT`     | unset      | `deps` or `unversioned`                  |
| `TERMUX_SUBPKG_DEPENDS`              | `""`       | Additional dependencies                  |
| `TERMUX_SUBPKG_EXCLUDED_ARCHES`      | `""`       | Excluded architectures                   |
| `TERMUX_SUBPKG_PLATFORM_INDEPENDENT` | `false`    | Platform independent                     |
