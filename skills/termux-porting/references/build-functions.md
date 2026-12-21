# Build functions reference

## Build steps you can override

Define these functions in `build.sh` to override the default build steps. The
table lists them in execution order.

| Order | Function                              | Description                                               |
| ----- | ------------------------------------- | --------------------------------------------------------- |
| 9     | `termux_step_get_source`              | Download and extract source code                          |
| 10    | `termux_step_post_get_source`         | Runs after source extraction                              |
| 11.1  | `termux_step_host_build`              | Build tools for the host (if `TERMUX_PKG_HOSTBUILD=true`) |
| 16    | `termux_step_pre_configure`           | Runs before configuration                                 |
| 18    | `termux_step_configure`               | Configure sources with CMake, Meson or Autotools          |
| 19    | `termux_step_post_configure`          | Runs after configuration                                  |
| 20    | `termux_step_make`                    | Compile source code                                       |
| 21    | `termux_step_make_install`            | Install built files                                       |
| 22    | `termux_step_post_make_install`       | Runs after installation                                   |
| 27    | `termux_step_pre_massage`             | Runs before stripping and cleanup                         |
| 29    | `termux_step_post_massage`            | Runs before packaging                                     |
| -     | `termux_step_create_debscripts`       | Create preinst/postinst/prerm/postrm scripts              |
| -     | `termux_step_install_license`         | Copy license to `share/doc/$TERMUX_PKG_NAME`              |
| -     | `termux_step_install_service_scripts` | Install termux-services scripts                           |

Use `termux_step_pre_configure` for changes that must happen before configuration.

- Add compiler or linker flags only if the package needs them
- Call setup functions (for example, pkg-config wrappers)
- Set `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` depending on `$TERMUX_ON_DEVICE_BUILD`

### File permissions after installation

The cleanup step removes group and other permissions. If a service needs
access to specific files, check the final package permissions. Apply only
the required changes in `termux_step_post_massage`. Changes made in
`termux_step_post_make_install` can be lost during cleanup.
[CUPS review](https://github.com/termux/termux-packages/pull/29123#pullrequestreview-4024505517)

### Update a package automatically

Check the [standard update methods](updating.md#automatic-updates) first.
If they cannot find the right release, define `termux_pkg_auto_update` in
`build.sh`. Usually it goes right after the variable declarations.
[Example review](https://github.com/termux/termux-packages/pull/32299#discussion_r4206747988)

## Utility functions

### Essential

| Function                          | Description                                          |
| --------------------------------- | ---------------------------------------------------- |
| `termux_error_exit`               | Stop the build and print an error message            |
| `termux_download`                 | Download any file                                    |
| `termux_download_ubuntu_packages` | Download Ubuntu packages to the host build directory |

### Build system setup

If an app works with several JavaScript runtimes, check which ones support
all its target architectures. Prefer Node.js when it keeps 32-bit support.
Use Bun or Deno when the app needs it.
[Runtime discussion](https://github.com/termux/termux-packages/pull/31472#pullrequestreview-5113239650)

| Function                      | When to use                                                                             |
| ----------------------------- | --------------------------------------------------------------------------------------- |
| `termux_step_configure_cmake` | Configure a CMake project for the target.                                               |
| `termux_setup_cmake`          | CMake (usually auto-detected)                                                           |
| `termux_setup_meson`          | Meson (usually auto-detected)                                                           |
| `termux_setup_ninja`          | Ninja                                                                                   |
| `termux_setup_rust`           | Cargo/Rust                                                                              |
| `termux_setup_golang`         | Go                                                                                      |
| `termux_setup_nodejs`         | Node.js                                                                                 |
| `termux_setup_python_pip`     | pip                                                                                     |
| `termux_setup_gn`             | GN build system                                                                         |
| `termux_setup_xmake`          | XMake                                                                                   |
| `termux_setup_cabal`          | Haskell Cabal                                                                           |
| `termux_setup_ghc`            | Haskell cross-compiler                                                                  |
| `termux_setup_dotnet`         | .NET cross-compiler                                                                     |
| `termux_setup_flang`          | Fortran cross-compiler                                                                  |
| `termux_setup_swift`          | Swift cross-compiler                                                                    |
| `termux_setup_zig`            | Zig cross-compiler                                                                      |
| `termux_setup_ldc`            | D cross-compiler                                                                        |
| `termux_setup_crystal`        | Crystal                                                                                 |
| `termux_setup_bpc`            | Blueprint compiler (`blueprint-compiler`), for GNOME/GTK packages using `.blp` UI files |
| `termux_setup_capnp`          | Cap'n Proto                                                                             |
| `termux_setup_treesitter`     | tree-sitter                                                                             |
| `termux_setup_electron`       | Set up [Electron apps](electron-packages.md)                                            |

### Cross-compilation helpers

| Function                                        | When to use                                                                                                              |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `termux_setup_pkg_config_wrapper`               | Add a directory to the start of `$PKG_CONFIG_LIBDIR`                                                                     |
| `termux_setup_glib_cross_pkg_config_wrapper`    | Configure pkg-config for GLib cross-compilation. Also add `glib-cross` to `TERMUX_PKG_BUILD_DEPENDS`                     |
| `termux_setup_wayland_cross_pkg_config_wrapper` | Configure pkg-config for Wayland cross-compilation                                                                       |
| `termux_setup_gir`                              | Set up GObject Introspection for cross-compilation. See [gir.md](gir.md) before setting `TERMUX_PKG_VERSIONED_GIR=false` |
| `termux_setup_proot`                            | Run Android binaries in a minimal container                                                                              |
| `termux_setup_no_integrated_as`                 | Use the GNU Binutils assembler `as`                                                                                      |

Look for these calls in the upstream build files to find out if the build
runs GLib tools on the host.

| Build system function          | Host tool it runs        |
| ------------------------------ | ------------------------ |
| `gnome.compile_resources(...)` | `glib-compile-resources` |
| `gnome.compile_schemas(...)`   | `glib-compile-schemas`   |
| `gnome.mkenums(...)`           | `glib-mkenums`           |
| `gnome.genmarshal(...)`        | `glib-genmarshal`        |

Call the matching wrapper in `termux_step_pre_configure`. If the recipe
already defines this function, add the call to the existing function.

### KDE / KF6

See [Qt host tools](qt-porting.md#common-build-settings) for the KF5 and
KF6 dependencies and CMake arguments.

### Meson libraries

Use this [setting](build-variables.md#package-build-script-variables-buildsh)
when a Meson library needs a version suffix. For example, it can prevent a
[name clash with an Android library](porting-problems.md#when-android-loads-the-wrong-library).

```bash
termux_step_pre_configure() {
	export TERMUX_MESON_ENABLE_SOVERSION=1
}
```
