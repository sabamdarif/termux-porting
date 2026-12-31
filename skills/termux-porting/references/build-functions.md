# Build functions reference

Use this reference to understand Termux's build lifecycle hooks and setup helpers. Always check the actual scripts in `scripts/build/` and `build-package.sh` inside the local `termux-packages/` checkout for exact current behavior.

## Build steps you can override

Defining one of these functions in `build.sh` replaces the builder's default implementation. Check the exact call order and working directory in `build-package.sh` before overriding a step.

| Order | Function                              | What it does                                                       |
| ----- | ------------------------------------- | ------------------------------------------------------------------ |
| 9     | `termux_step_get_source`              | Download and extract upstream source archives or Git repos         |
| 10    | `termux_step_post_get_source`         | Prepare the extracted source tree (runs on every fresh extraction) |
| 11.1  | `termux_step_host_build`              | Compile host tools when `TERMUX_PKG_HOSTBUILD=true`                |
| 16    | `termux_step_pre_configure`           | Set up toolchains, wrappers, flags, and build-mode options         |
| 18    | `termux_step_configure`               | Run CMake, Meson, Autotools, or custom configuration               |
| 19    | `termux_step_post_configure`          | Run adjustments right after configure finishes                     |
| 20    | `termux_step_make`                    | Compile the package                                                |
| 21    | `termux_step_make_install`            | Install compiled outputs into `$TERMUX_PREFIX`                     |
| 22    | `termux_step_post_make_install`       | Install extra launchers, icons, completions, or data files         |
| -     | `termux_step_install_service_scripts` | Install `termux-services` daemon scripts                           |
| -     | `termux_step_install_license`         | Copy license files into `share/doc/$TERMUX_PKG_NAME`               |
| 27    | `termux_step_pre_massage`             | Adjust staged files before stripping and cleanup                   |
| 29    | `termux_step_post_massage`            | Adjust staged files or permissions right before packaging          |
| -     | `termux_step_create_debscripts`       | Generate `preinst`, `postinst`, `prerm`, and `postrm` scripts      |

### Choose the smallest override

Override only the narrowest hook needed so you do not accidentally lose the builder's cross-compilation flags or safety checks:

- **Source extraction.** Let `termux_step_get_source` fetch and verify [declared sources](build-variables.md#packages-with-multiple-sources). Put per-source preparation in `termux_step_post_get_source`. Avoid putting source edits inside `termux_step_host_build`, because the builder can reuse a cached host build and skip that step.
- **Flat ZIP archives.** If a `.zip` file has files directly at its root instead of a single subfolder, override only `termux_extract_src_archive` and unpack the verified archive from `$TERMUX_PKG_CACHEDIR` into `$TERMUX_PKG_SRCDIR`.
- **Toolchain and flags.** Put wrappers, extra flags, and on-device vs. cross-build branches in `termux_step_pre_configure`. Keep the builder's `CC`, `CXX`, and `AR`. If a Makefile hardcodes `cc` or overrides `PREFIX`, pass the right variables via `TERMUX_PKG_EXTRA_MAKE_ARGS` or [patch the Makefile](patch-workflow.md#write-one-fix).
- **Selecting the build system.** The default `termux_step_configure` auto-detects Cabal, `configure`, CMake, and Meson in that order. Set `TERMUX_PKG_FORCE_CMAKE=true` to pick CMake over a competing `configure` script. To force Meson explicitly while keeping Termux's cross-file settings, call `termux_step_configure_meson` inside `termux_step_configure`.
- **Minimal configure/make overrides.** Put small pre-build targets (like `make config.h`) in `termux_step_configure`. Check [`TERMUX_PKG_EXTRA_MAKE_ARGS` and `TERMUX_PKG_MAKE_INSTALL_TARGET`](build-variables.md#make-and-install-options) before replacing `termux_step_make` or `termux_step_make_install`. Use an empty body `:` only when a default step must be skipped completely.
- **Adding extra files.** Use `termux_step_post_make_install` to add wrappers, completions, or desktop files alongside the default install. Overriding `termux_step_make_install` replaces the default install and can silently drop libraries or headers.
- **Static files vs. maintainer scripts.** Install predictable files (such as profile scripts) during the build so dpkg and Pacman own and remove them cleanly. Reserve maintainer scripts for [work that must run on the device](pr-checklist.md#check-the-installed-files).

### Package manager scripts

Check [variable quoting in generated scripts](termux-paths.md#generated-scripts) when writing `termux_step_create_debscripts`.

- Termux supports both `.deb` and Pacman packages. The [Pacman converter](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_create_pacman_install_hook.sh) translates debscripts into `.INSTALL` functions, handles upgrades via `preupg` and `postupg`, and drops dpkg triggers.
- If a package needs a Pacman transaction hook, place `*.alpm.hook` and any `*.alpm.script` directly next to `build.sh` so `termux_step_install_pacman_hooks` installs them.
- When multiple packages provide the same command name, inspect `termux_step_create_alternatives` and existing `*.alternatives` files in the checkout. Build the command and man-page list from staged files and reuse the exact same list for removal, because scanning live directories in `prerm` can accidentally pick up user-created files.

### File permissions after installation

The builder's massage step strips group and other permission bits by default. If a daemon or service needs specific permissions on installed files, apply those `chmod` changes in `termux_step_post_massage` rather than `termux_step_post_make_install`, where cleanup would overwrite them.

### Custom auto-update function

Try the [standard auto-update variables](updating.md#automatic-updates) first. If none of the built-in methods can detect the right upstream release, define `termux_pkg_auto_update()` in `build.sh` (typically right after the top variable declarations).

## Utility functions

### Essential helpers

| Function                          | What it does                                                                   |
| --------------------------------- | ------------------------------------------------------------------------------ |
| `termux_error_exit`               | Print an error message and stop the build immediately                          |
| `termux_download`                 | Download a file with checksum verification                                     |
| `termux_download_ubuntu_packages` | Download and extract Ubuntu host `.deb` packages into the host build directory |

When using [`termux_download_ubuntu_packages`](complex-packages.md#host-builds-with-ubuntu-packages), gather the needed package names in a single array, check optional tools with `command -v`, and call `termux_download_ubuntu_packages "${ubuntu_packages[@]}"` once during cross-compilation. Skip this helper during on-device builds.

### Build system setup

When a JavaScript app supports multiple runtimes, check architecture support first. Prefer Node.js when it keeps 32-bit (`arm`) support working; use Bun or Deno only when the app requires them.

| Function                      | Toolchain or build system                                                   |
| ----------------------------- | --------------------------------------------------------------------------- |
| `termux_step_configure_cmake` | Run CMake configuration with Termux Android target settings                 |
| `termux_setup_cmake`          | CMake (usually auto-detected)                                               |
| `termux_setup_meson`          | Meson (usually auto-detected)                                               |
| `termux_setup_ninja`          | Ninja                                                                       |
| `termux_setup_rust`           | Cargo and Rust cross-compiler                                               |
| `termux_setup_golang`         | Go toolchain                                                                |
| `termux_setup_nodejs`         | Node.js and npm                                                             |
| `termux_setup_python_pip`     | Python pip for cross-builds and on-device builds                            |
| `termux_setup_gn`             | GN build system                                                             |
| `termux_setup_xmake`          | XMake                                                                       |
| `termux_setup_cabal`          | Haskell Cabal                                                               |
| `termux_setup_ghc`            | Haskell GHC cross-compiler                                                  |
| `termux_setup_dotnet`         | .NET cross-compiler                                                         |
| `termux_setup_flang`          | Fortran cross-compiler                                                      |
| `termux_setup_swift`          | Swift cross-compiler                                                        |
| `termux_setup_zig`            | Zig cross-compiler                                                          |
| `termux_setup_ldc`            | D cross-compiler                                                            |
| `termux_setup_crystal`        | Crystal                                                                     |
| `termux_setup_bpc`            | Blueprint compiler (`blueprint-compiler`) for GNOME/GTK `.blp` UI files     |
| `termux_setup_capnp`          | Cap'n Proto                                                                 |
| `termux_setup_treesitter`     | tree-sitter                                                                 |
| `termux_setup_electron`       | [Electron app setup](electron-packages.md#the-termux_setup_electron-helper) |

### Cross-compilation helpers

| Function                                        | When it helps                                                                                                             |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `termux_setup_pkg_config_wrapper`               | Prepend a custom directory to `$PKG_CONFIG_LIBDIR`                                                                        |
| `termux_setup_glib_cross_pkg_config_wrapper`    | Point pkg-config at host GLib code generators (also add `glib-cross` to `TERMUX_PKG_BUILD_DEPENDS`)                       |
| `termux_setup_wayland_cross_pkg_config_wrapper` | Point pkg-config and `PATH` at host `wayland-scanner` (also add `libwayland-cross-scanner` to `TERMUX_PKG_BUILD_DEPENDS`) |
| `termux_setup_gir`                              | Set up GObject Introspection for cross-compilation (see [gir.md](gir.md) before changing `TERMUX_PKG_VERSIONED_GIR`)      |
| `termux_setup_proot`                            | Run Android binaries inside a minimal container                                                                           |
| `termux_setup_no_integrated_as`                 | Switch from Clang's integrated assembler to GNU Binutils `as`                                                             |

Call these wrappers inside `termux_step_pre_configure()` (if the recipe already defines that function, add the call to it).

In Meson projects, these calls indicate that the build runs GLib host generators and needs `termux_setup_glib_cross_pkg_config_wrapper`:

| Meson call                     | Host tool run during build |
| ------------------------------ | -------------------------- |
| `gnome.compile_resources(...)` | `glib-compile-resources`   |
| `gnome.compile_schemas(...)`   | `glib-compile-schemas`     |
| `gnome.mkenums(...)`           | `glib-mkenums`             |
| `gnome.genmarshal(...)`        | `glib-genmarshal`          |

If a cross-build tries to execute an Android `wayland-scanner` binary on the Linux host, add `libwayland-cross-scanner` to `TERMUX_PKG_BUILD_DEPENDS` and call `termux_setup_wayland_cross_pkg_config_wrapper`. Verify which scanner the build picks before adding manual path overrides.

### KDE and KF6

See [Qt and KDE common build settings](qt-porting.md#common-build-settings) for KF5/KF6 host tooling paths and CMake arguments.

### Meson libraries

Set `TERMUX_MESON_ENABLE_SOVERSION=1` when a Meson shared library needs a versioned SONAME (for example, to avoid a [name clash with an Android system library](porting-problems.md#when-android-loads-the-wrong-library)):

```bash
termux_step_pre_configure() {
	export TERMUX_MESON_ENABLE_SOVERSION=1
}
```

If turning this on changes an existing library's SONAME, [rebuild its reverse dependencies](updating.md#rebuild-reverse-dependencies).
