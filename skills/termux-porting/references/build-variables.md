# Build variables reference

Use this reference to look up Termux `build.sh` variables, defaults, and conventions. Always check `scripts/build/termux_step_setup_variables.sh` (or the relevant helper script) in the user's local `termux-packages/` checkout when you need the exact current default.

## Package metadata

| Variable                  | Default                 | Purpose                                                                                                                                                     |
| ------------------------- | ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_HOMEPAGE`     | `""`                    | Current project website or repository URL. Prefer HTTPS and check redirects.                                                                                |
| `TERMUX_PKG_DESCRIPTION`  | `FIXME:Add description` | One-line summary of what the package does. Start with a capital letter and keep it under 100 characters.                                                    |
| `TERMUX_PKG_LICENSE`      | required                | Comma-separated license names accepted by `scripts/lint-packages.sh`, such as `BSD 3-Clause`.                                                               |
| `TERMUX_PKG_LICENSE_FILE` | `""`                    | Comma-separated paths relative to the source root. Set only if automatic license detection in `scripts/build/termux_step_install_license.sh` misses a file. |
| `TERMUX_PKG_MAINTAINER`   | `default`               | Preserve the existing maintainer on edits. Use `@termux` for new ports, or a GitHub handle if the user takes ownership.                                     |
| `TERMUX_PKG_API_LEVEL`    | `24`                    | Target Android API level (`21` on the `android-5` branch).                                                                                                  |
| `TERMUX_PKG_VERSION`      | required                | Package version starting with a digit. See [Versions and source URLs](#versions-and-source-urls).                                                           |
| `TERMUX_PKG_REVISION`     | `0`                     | Omit on initial ports and version bumps. Add or increment for [same-version rebuilds](updating.md#rebuild-the-same-version).                                |

## Source and Git variables

| Variable                       | Default                     | Purpose                                                                                                                                          |
| ------------------------------ | --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `TERMUX_PKG_SKIP_SRC_EXTRACT`  | `false`                     | Skip source download and extraction (used for metapackages or script-only packages).                                                             |
| `TERMUX_PKG_SRCURL`            | required for downloads      | Quoted source URL or Bash array of URLs. Use `${TERMUX_PKG_VERSION}` for releases, and pin Git sources to a tag or commit.                       |
| `TERMUX_PKG_SHA256`            | required for archives       | SHA-256 hash (or matching array) of each archive. Git sources can also use a tree hash. See [The SHA-256 placeholder](#the-sha-256-placeholder). |
| `TERMUX_PKG_GIT_BRANCH`        | `v${TERMUX_PKG_VERSION#*:}` | Git tag or branch to clone. The default strips any leading epoch.                                                                                |
| `TERMUX_PKG_GIT_COMMIT`        | `""`                        | Specific Git commit to check out after cloning. Include the commit date in `TERMUX_PKG_VERSION`.                                                 |
| `TERMUX_PKG_GIT_COMMIT_DATE`   | version without epoch       | Expected commit date when `TERMUX_PKG_GIT_COMMIT` is set.                                                                                        |
| `TERMUX_PKG_GIT_VERSION_CHECK` | `true`                      | Verify the checked-out commit's date matches `TERMUX_PKG_GIT_COMMIT_DATE`.                                                                       |
| `TERMUX_PKG_GIT_SHA256_CHECK`  | `true`                      | Verify the Git tree hash when `TERMUX_PKG_SHA256` is provided.                                                                                   |

## Dependency and relationship variables

| Variable                   | Default | Purpose                                                                                |
| -------------------------- | ------- | -------------------------------------------------------------------------------------- |
| `TERMUX_PKG_DEPENDS`       | `""`    | Comma-separated runtime dependencies (also installed during build).                    |
| `TERMUX_PKG_BUILD_DEPENDS` | `""`    | Comma-separated build-time-only dependencies (headers, static libraries, cross tools). |
| `TERMUX_PKG_PRE_DEPENDS`   | `""`    | Packages that dpkg must configure before configuring this package.                     |
| `TERMUX_PKG_BREAKS`        | `""`    | Incompatible packages or versions.                                                     |
| `TERMUX_PKG_CONFLICTS`     | `""`    | Packages that cannot be installed alongside this one due to file collisions.           |
| `TERMUX_PKG_REPLACES`      | `""`    | Packages whose files this package takes over.                                          |
| `TERMUX_PKG_PROVIDES`      | `""`    | Virtual package names this package provides.                                           |
| `TERMUX_PKG_RECOMMENDS`    | `""`    | Optional dependencies that install by default.                                         |
| `TERMUX_PKG_SUGGESTS`      | `""`    | Optional packages that do not install by default.                                      |
| `TERMUX_PKG_GROUPS`        | `""`    | Pacman package groups.                                                                 |
| `TERMUX_PKG_ESSENTIAL`     | `false` | Marks a core package that cannot be removed normally.                                  |
| `TERMUX_PKG_METAPACKAGE`   | `false` | Package contains only dependencies and metadata, no files.                             |

## Build system and architecture variables

| Variable                                    | Default   | Purpose                                                                                                                                                           |
| ------------------------------------------- | --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_BUILD_IN_SRC`                   | `false`   | Build inside `$TERMUX_PKG_SRCDIR`. Keep `false` unless the build system fails in a separate build directory (especially with CMake or Ninja).                     |
| `TERMUX_PKG_HOSTBUILD`                      | `false`   | Run `termux_step_host_build` to build tools for the Linux build host.                                                                                             |
| `TERMUX_PKG_FORCE_CMAKE`                    | `false`   | Force CMake when a project also ships a `configure` script.                                                                                                       |
| `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`           | `""`      | Extra flags passed to `configure`, CMake, or Meson.                                                                                                               |
| `TERMUX_PKG_EXTRA_HOSTBUILD_CONFIGURE_ARGS` | `""`      | Extra configure flags for the host build only.                                                                                                                    |
| `TERMUX_PKG_EXTRA_MAKE_ARGS`                | `""`      | Extra arguments passed to `make` during both build and install.                                                                                                   |
| `TERMUX_PKG_MAKE_INSTALL_TARGET`            | `install` | Custom Make target for installation.                                                                                                                              |
| `TERMUX_PKG_CMAKE_CROSSCOMPILING`           | `true`    | Value passed to `CMAKE_CROSSCOMPILING`.                                                                                                                           |
| `TERMUX_PKG_MESON_NATIVE`                   | `false`   | Use Meson's native file.                                                                                                                                          |
| `TERMUX_MESON_ENABLE_SOVERSION`             | unset     | Set to `1` when a Meson shared library needs a version suffix. See [Meson libraries](build-functions.md#meson-libraries).                                         |
| `TERMUX_PKG_HAS_DEBUG`                      | `true`    | Whether debug builds are supported.                                                                                                                               |
| `TERMUX_PKG_PLATFORM_INDEPENDENT`           | `false`   | Set `true` only when the installed files are identical on all architectures.                                                                                      |
| `TERMUX_PKG_EXCLUDED_ARCHES`                | `""`      | Comma-separated architectures to skip (for example `i686`).                                                                                                       |
| `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED`  | `false`   | Set `true` only if building on a device could modify or damage files owned by other packages. Build size or normal cross-compilation alone is not a valid reason. |
| `TERMUX_PKG_BUILD_MULTILIB`                 | `false`   | Also build 32-bit libraries for 64-bit targets.                                                                                                                   |

## Packaging, cleanup, and check variables

| Variable                                  | Default | Purpose                                                                                         |
| ----------------------------------------- | ------- | ----------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_RM_AFTER_INSTALL`             | `""`    | Space- or newline-separated paths relative to the staged prefix to delete before packaging.     |
| `TERMUX_PKG_CONFFILES`                    | `""`    | Config files preserved across upgrades instead of being overwritten silently.                   |
| `TERMUX_PKG_SERVICE_SCRIPT`               | `()`    | Array of `termux-services` daemon definitions, such as `("name" 'script')`.                     |
| `TERMUX_PKG_NO_STATICSPLIT`               | `false` | Keep `.a` static libraries in the main package instead of splitting out a `-static` subpackage. |
| `TERMUX_PKG_STATICSPLIT_EXTRA_PATTERNS`   | `""`    | Extra file patterns to move into the `-static` subpackage.                                      |
| `TERMUX_PKG_NO_STRIP`                     | `false` | Skip binary stripping.                                                                          |
| `TERMUX_PKG_NO_SHEBANG_FIX`               | `false` | Skip rewriting script shebangs to `$TERMUX_PREFIX`.                                             |
| `TERMUX_PKG_NO_SHEBANG_FIX_FILES`         | `""`    | Specific files excluded from shebang rewriting.                                                 |
| `TERMUX_PKG_NO_ELF_CLEANER`               | `false` | Skip running `termux-elf-cleaner` on built ELF binaries.                                        |
| `TERMUX_PKG_NO_REPLACE_GUESS_SCRIPTS`     | `false` | Keep upstream's `config.guess` and `config.sub` instead of replacing them.                      |
| `TERMUX_PKG_EXTRA_UNDEF_SYMBOLS_TO_CHECK` | `""`    | Extra undefined symbols to check during the massage step.                                       |
| `TERMUX_PKG_UNDEF_SYMBOLS_FILES`          | `""`    | Files allowed to contain undefined symbols. Set to `error` to fail on any undefined symbol.     |
| `TERMUX_PKG_NO_OPENMP_CHECK`              | `false` | Skip checking for accidental OpenMP linking.                                                    |

## Language and framework variables

| Variable                              | Default                        | Purpose                                                                                                                                                |
| ------------------------------------- | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `TERMUX_ELECTRON_MAJOR`               | See `termux_setup_electron.sh` | Major Electron version to use for an [Electron app](electron-packages.md).                                                                             |
| `TERMUX_PKG_DISABLE_GIR`              | `false`                        | Disable GIR handling inside `termux_setup_gir`.                                                                                                        |
| `TERMUX_PKG_VERSIONED_GIR`            | `true`                         | Look for GIR XML files under `<pkg>/gir/<version>/`. Set `false` to use `<pkg>/gir/`.                                                                  |
| `TERMUX_PKG_SETUP_PYTHON`             | `false`                        | Install Python into the build environment.                                                                                                             |
| `TERMUX_PKG_PYTHON_RUNTIME_DEPS`      | `""`                           | Comma-separated pip packages to install on the device. Falls back to `TERMUX_PKG_PYTHON_TARGET_DEPS` when empty. Set `false` to disable that fallback. |
| `TERMUX_PKG_PYTHON_COMMON_BUILD_DEPS` | `""`                           | Pip build requirements installed in both cross-builds and on-device builds.                                                                            |
| `TERMUX_PKG_PYTHON_TARGET_DEPS`       | `""`                           | Pip build requirements for on-device builds, and default runtime pip list.                                                                             |
| `TERMUX_PKG_PYTHON_CROSS_BUILD_DEPS`  | `""`                           | Host-side pip requirements installed with `build-pip` during cross-compilation.                                                                        |

## Licenses

Read the actual license files in the selected release, including any vendored or copied code.

- Use one comma-separated string in `TERMUX_PKG_LICENSE`, such as `"Apache-2.0, LGPL-2.1-or-later"`.
- Use `custom` for licenses not recognized by `scripts/lint-packages.sh`, and make sure the license text gets installed.
- If a patch copies code under a different license, add that license to `TERMUX_PKG_LICENSE` and ship any required copyright notice.
- Omit `TERMUX_PKG_LICENSE_FILE` when automatic detection already catches every required file. Setting it replaces automatic detection completely, so list **all** required files when you set it (for example, `"COPYING, COPYING.MPL, COPYING.Unicode"`).

## Versions and source URLs

Prefer stable releases over Git snapshots.

- `TERMUX_PKG_VERSION` must start with a digit, followed by digits, letters, dots, plus signs, or hyphens.
- Reserve `:` for an epoch (for example `1:2.0`) and never include the epoch in `TERMUX_PKG_SRCURL`.
- For Git snapshots, include the commit date as `YYYY.MM.DD` or `YYYYMMDD`, and pin the source with `TERMUX_PKG_GIT_COMMIT` plus a branch containing that commit (or put the commit hash directly in an archive URL). Custom helper variables like `_COMMIT` do nothing unless `build.sh` explicitly references them.
- For required prereleases, `dpkg` sorts `2.0~rc1` before `2.0` (verify with `dpkg --compare-versions '2.0~rc1' lt '2.0'`). Also check Pacman sorting with `vercmp`, because Pacman can sort the same prerelease string after the stable version. Flag any upgrade ordering problem.
- Derive upstream tag spellings inside the quoted URL using Bash parameter expansion, such as `${TERMUX_PKG_VERSION%.*}` (turns `1.2.3` into `1.2`) or `${TERMUX_PKG_VERSION/\~/-}` (turns `2.0~rc1` into `2.0-rc1`). Avoid defining extra global variables for one-off substitutions, and verify both the final URL and [automatic updates](updating.md#automatic-updates).

## Dependency lists

Place dependency and package relationship variables right below `TERMUX_PKG_SHA256`. Check the main package and each [subpackage](#subpackage-variables) separately.

- **`TERMUX_PKG_DEPENDS`.** Linked shared libraries and required runtime commands. The builder installs these before compiling, so do not duplicate them in `TERMUX_PKG_BUILD_DEPENDS`.
- **`TERMUX_PKG_BUILD_DEPENDS`.** Build-only headers, `-static` archives, and cross-tools. If your package installs public headers that `#include` another library's headers, downstream users need that library too. Adding a regular Android executable here does not make it runnable on a Linux build host; use a host build or a [cross-compilation helper](build-functions.md#cross-compilation-helpers) instead.
- Add minimum version constraints only when the package needs a specific feature or bug fix. Recheck all lists after disabling features or switching between bundled and system libraries.

## Configure options

Verify every flag in `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` against the selected release and the builder's default configure helper in `scripts/build/configure/`. Skip flags the builder already passes (such as `--prefix` and `--host`). Put multiple flags on separate lines, one option per line, for readability.

## Make and install options

- Use `TERMUX_PKG_EXTRA_MAKE_ARGS` for Make variables such as `PREFIX=$TERMUX_PREFIX`. The default build steps pass these arguments to both compile and install steps.
- Use `TERMUX_PKG_MAKE_INSTALL_TARGET` only when the install target is not `install`. Check how the Makefile handles `PREFIX` versus `DESTDIR` before overriding paths.
- Use `TERMUX_PKG_RM_AFTER_INSTALL` to drop unwanted outputs such as debug files or tests. Paths are relative to the staged prefix. Never delete files directly from the live `$TERMUX_PREFIX` during compilation because that can break on-device builds.

## Auto-update variables

| Variable                           | Default           | Purpose                                                                                                                     |
| ---------------------------------- | ----------------- | --------------------------------------------------------------------------------------------------------------------------- |
| `TERMUX_PKG_AUTO_UPDATE`           | unset             | Set `true` when [automatic updates](updating.md#automatic-updates) work reliably, or `false` with a comment explaining why. |
| `TERMUX_PKG_UPDATE_METHOD`         | inferred from URL | `github`, `gitlab`, or `repology`.                                                                                          |
| `TERMUX_PKG_UPDATE_TAG_TYPE`       | inferred from URL | `latest-release-tag`, `latest-regex`, or `newest-tag`.                                                                      |
| `TERMUX_PKG_UPDATE_VERSION_REGEXP` | unset             | Regular expression that selects valid release tags.                                                                         |

## The SHA-256 placeholder

In a draft recipe created before downloading the archive, use this exact placeholder:

```bash
TERMUX_PKG_SHA256="Please Run sha256sum source.tar.gz and paste the value here"
```

Replace it with the real `sha256sum` output before building. Never guess a hash and never set `SKIP_CHECKSUM` to hide a mismatch.

For `git+` sources, the builder can verify a source tree checksum. Check [termux_git_clone_src.sh](https://github.com/termux/termux-packages/blob/master/scripts/build/get_source/termux_git_clone_src.sh) in the local checkout for the exact formula. On a clean checkout with the same submodules (before adding patches or extra files), the tree hash is computed with:

```sh
find . -type f ! -path '*/.git/*' -print0 | xargs -0 sha256sum |
  LC_ALL=C sort | sha256sum | cut -d' ' -f1
```

## Packages with multiple sources

Use parallel Bash arrays for `TERMUX_PKG_SRCURL`, `TERMUX_PKG_SHA256`, and optionally `TERMUX_PKG_VERSION`. Index `[0]` is the primary source, `[1]` is the second source, and so on.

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

- Termux uses `TERMUX_PKG_VERSION[0]` as the package's `.deb` version.
- For tar archives, the builder strips the top-level directory of archive `[0]`, while keeping the top-level directory of archives `[1]` and later. Check the extracted folder names before referencing them in hooks.

## Architecture conditions

- Set `TERMUX_PKG_PLATFORM_INDEPENDENT=true` only when every installed file works identically on all architectures. Inspect the staged files with `file` to make sure there are no ELF binaries, compiled native extensions, static archives, or target-specific metadata (Python packages can contain native extensions). If only one subpackage is architecture-independent, set `TERMUX_SUBPKG_PLATFORM_INDEPENDENT=true` there instead.
- Add a short comment near `TERMUX_PKG_EXCLUDED_ARCHES` explaining why each architecture is excluded.
- Fix ordinary on-device build issues rather than setting `TERMUX_PKG_ON_DEVICE_BUILD_NOT_SUPPORTED=true`.
- Test `$TERMUX_ARCH_BITS` when only pointer width matters (for example, `[[ "$TERMUX_ARCH_BITS" == "32" ]]` matches both `arm` and `i686`).
- Test `$TERMUX_ARCH` when the exact CPU architecture matters (such as NEON flags, x86 SIMD, or per-arch URLs).

## Environment and configuration variables

| Variable                    | Default                    | Purpose                                                      |
| --------------------------- | -------------------------- | ------------------------------------------------------------ |
| `TERMUX_TOPDIR`             | `$HOME/.termux-build`      | Base directory for build working trees                       |
| `TERMUX_PKG_MAKE_PROCESSES` | `nproc`                    | Parallel build job count                                     |
| `TERMUX_ARCH`               | `aarch64`                  | Target CPU architecture (`aarch64`, `arm`, `i686`, `x86_64`) |
| `TERMUX_ARCH_BITS`          | derived from arch          | `32` (`arm`, `i686`) or `64` (`aarch64`, `x86_64`)           |
| `TERMUX_CONTINUE_BUILD`     | `false`                    | Skip extract and configure, resume at `make`                 |
| `TERMUX_DEBUG_BUILD`        | `false`                    | Build without stripping or optimization                      |
| `TERMUX_INSTALL_DEPS`       | `false`                    | Download prebuilt dependencies from Termux repos             |
| `TERMUX_QUIET_BUILD`        | `false`                    | Reduce build log verbosity                                   |
| `TERMUX_SKIP_DEPCHECK`      | `false`                    | Skip checking dependency build order                         |
| `TERMUX_OUTPUT_DIR`         | `$TERMUX_SCRIPTDIR/output` | Output directory for `.deb` or `.pkg.tar.xz` files           |

## App configuration variables

Defined in `scripts/properties.sh` in `termux-packages/`:

| Variable                  | Purpose                                                |
| ------------------------- | ------------------------------------------------------ |
| `TERMUX_APP_PACKAGE_NAME` | Android app ID (default: `com.termux`)                 |
| `TERMUX_APP_DATA_DIR`     | App private data directory                             |
| `TERMUX_PROJECT_DIR`      | Project root directory                                 |
| `TERMUX_PREFIX`           | Target prefix path (`/data/data/com.termux/files/usr`) |
| `TERMUX_HOME`             | Target home directory path                             |
| `TERMUX_ROOTFS`           | Target root filesystem path                            |

## Reserved internal variables

The builder sets these variables automatically. Read them in hooks, but do not overwrite them globally. If a helper needs a different `TERMUX_PKG_SRCDIR` for a nested subproject, isolate that change in a [subshell](electron-packages.md#cmake-or-cmake-js-native-addons).

| Variable                   | Purpose                                                                     |
| -------------------------- | --------------------------------------------------------------------------- |
| `TERMUX_ON_DEVICE_BUILD`   | `true` on device, `false` in Docker cross-builds. Test it, never assign it. |
| `TERMUX_HOST_PLATFORM`     | Target triple, such as `aarch64-linux-android`                              |
| `TERMUX_PKG_HOSTBUILD_DIR` | Working directory for host-compiled tools                                   |
| `TERMUX_PKG_BUILDDIR`      | Working directory for target compilation                                    |
| `TERMUX_PKG_BUILDER_DIR`   | Directory containing `build.sh` and patches                                 |
| `TERMUX_PKG_SRCDIR`        | Extracted upstream source directory                                         |
| `TERMUX_PKG_CACHEDIR`      | Downloaded source archive cache directory                                   |
| `TERMUX_PKG_MASSAGEDIR`    | Staged files extracted from `$TERMUX_PREFIX` before packaging               |
| `TERMUX_PKG_TMPDIR`        | Package-specific temporary directory                                        |
| `TERMUX_COMMON_CACHEDIR`   | Shared cache for downloaded build tools                                     |
| `TERMUX_PACKAGE_FORMAT`    | `debian` (default) or `pacman`                                              |
| `TERMUX_PYTHON_VERSION`    | Current Python version in `termux-packages/`                                |
| `TERMUX_PYTHON_HOME`       | Target Python library path (`$TERMUX_PREFIX/lib/python<X.Y>`)               |

## Subpackage variables

When one upstream source produces several independently useful tools or libraries, you can split them into `{name}.subpackage.sh` files next to `build.sh`. Keep a parent package that installs everything only if that matches how users expect to install the suite.

| Variable                             | Default        | Purpose                                                                                      |
| ------------------------------------ | -------------- | -------------------------------------------------------------------------------------------- |
| `TERMUX_SUBPKG_DESCRIPTION`          | required       | Short one-line description                                                                   |
| `TERMUX_SUBPKG_INCLUDE`              | required       | Space- or newline-separated paths (relative to `$TERMUX_PREFIX`) to move into the subpackage |
| `TERMUX_SUBPKG_DEPEND_ON_PARENT`     | unset          | `deps` (inherit parent deps) or `unversioned`                                                |
| `TERMUX_SUBPKG_DEPENDS`              | `""`           | Additional runtime dependencies for this subpackage                                          |
| `TERMUX_SUBPKG_EXCLUDED_ARCHES`      | `""`           | Architectures to skip for this subpackage                                                    |
| `TERMUX_SUBPKG_PLATFORM_INDEPENDENT` | parent setting | Override architecture independence for this subpackage                                       |
