# Build Functions Reference

## Overridable Build Steps (in execution order)

These can be defined in `build.sh` to customize behavior:

| Order | Function                              | Description                                        |
| ----- | ------------------------------------- | -------------------------------------------------- |
| 9     | `termux_step_get_source`              | Download and extract source code                   |
| 10    | `termux_step_post_get_source`         | Hook after source extraction                       |
| 11.1  | `termux_step_host_build`              | Native host build (if `TERMUX_PKG_HOSTBUILD=true`) |
| 16    | `termux_step_pre_configure`           | **Most common override**, runs before configure    |
| 18    | `termux_step_configure`               | Configure sources (cmake/meson/autotools)          |
| 19    | `termux_step_post_configure`          | Hook after configure                               |
| 20    | `termux_step_make`                    | Compile source code                                |
| 21    | `termux_step_make_install`            | Install artifacts                                  |
| 22    | `termux_step_post_make_install`       | Hook after install                                 |
| 27    | `termux_step_pre_massage`             | Hook before stripping/cleanup                      |
| 29    | `termux_step_post_massage`            | Final hook before packaging                        |
| -     | `termux_step_create_debscripts`       | Create preinst/postinst/prerm/postrm scripts       |
| -     | `termux_step_install_license`         | Copy license to `share/doc/$TERMUX_PKG_NAME`       |
| -     | `termux_step_install_service_scripts` | Install termux-services scripts                    |

**Most commonly used override:** `termux_step_pre_configure`, use it to:

- Set extra `LDFLAGS`, `CFLAGS`, `CXXFLAGS`
- Call setup functions (meson soversion, pkg-config wrappers, etc.)
- Set conditional `TERMUX_PKG_EXTRA_CONFIGURE_ARGS` based on `$TERMUX_ON_DEVICE_BUILD`

## Utility Functions (non-overridable)

### Essential

| Function                          | Description                               |
| --------------------------------- | ----------------------------------------- |
| `termux_error_exit`               | Stop build and print error message        |
| `termux_download`                 | Download any file                         |
| `termux_download_ubuntu_packages` | Download Ubuntu packages to hostbuild dir |

### Build System Setup

| Function                  | When to Use                                                                             |
| ------------------------- | --------------------------------------------------------------------------------------- |
| `termux_setup_cmake`      | CMake (usually auto-detected)                                                           |
| `termux_setup_meson`      | Meson (usually auto-detected)                                                           |
| `termux_setup_ninja`      | Ninja                                                                                   |
| `termux_setup_rust`       | Cargo/Rust                                                                              |
| `termux_setup_golang`     | Go                                                                                      |
| `termux_setup_nodejs`     | Node.js                                                                                 |
| `termux_setup_python_pip` | pip                                                                                     |
| `termux_setup_gn`         | GN build system                                                                         |
| `termux_setup_xmake`      | XMake                                                                                   |
| `termux_setup_cabal`      | Haskell Cabal                                                                           |
| `termux_setup_ghc`        | Haskell cross-compiler                                                                  |
| `termux_setup_dotnet`     | .NET cross-compiler                                                                     |
| `termux_setup_flang`      | Fortran cross-compiler                                                                  |
| `termux_setup_swift`      | Swift cross-compiler                                                                    |
| `termux_setup_zig`        | Zig cross-compiler                                                                      |
| `termux_setup_ldc`        | D cross-compiler                                                                        |
| `termux_setup_crystal`    | Crystal                                                                                 |
| `termux_setup_bpc`        | Blueprint compiler (`blueprint-compiler`), for GNOME/GTK packages using `.blp` UI files |
| `termux_setup_capnp`      | Cap'n Proto                                                                             |
| `termux_setup_treesitter` | tree-sitter                                                                             |
| `termux_setup_electron`   | Electron apps; details in [electron-packages.md](electron-packages.md)                  |

### Cross-Compilation Helpers

| Function                                        | When to Use                                                                            |
| ----------------------------------------------- | -------------------------------------------------------------------------------------- |
| `termux_setup_pkg_config_wrapper`               | Prepend a dir to `$PKG_CONFIG_LIBDIR`                                                  |
| `termux_setup_glib_cross_pkg_config_wrapper`    | GLib cross-compilation pkg-config; also add `glib-cross` to `TERMUX_PKG_BUILD_DEPENDS` |
| `termux_setup_wayland_cross_pkg_config_wrapper` | Wayland cross-compilation pkg-config                                                   |
| `termux_setup_gir`                              | GObject Introspection cross-compile; also set `TERMUX_PKG_VERSIONED_GIR=false`         |
| `termux_setup_proot`                            | Run Android binaries in minimal container                                              |
| `termux_setup_no_integrated_as`                 | Use GNU Binutils `as` instead of integrated assembler                                  |

**When do you need `termux_setup_glib_cross_pkg_config_wrapper` + `glib-cross`?**
Whenever the build system executes a GLib host utility to generate code or bundle resources.
Look for any of the following in `meson.build`, `CMakeLists.txt`, `Makefile`, or `configure.ac`:

| If you see this…               | It runs this host tool   |
| ------------------------------ | ------------------------ |
| `gnome.compile_resources(...)` | `glib-compile-resources` |
| `gnome.compile_schemas(...)`   | `glib-compile-schemas`   |
| `gnome.mkenums(...)`           | `glib-mkenums`           |
| `gnome.genmarshal(...)`        | `glib-genmarshal`        |

Any of the above → add `glib-cross` to `TERMUX_PKG_BUILD_DEPENDS` and call
`termux_setup_glib_cross_pkg_config_wrapper` in `termux_step_pre_configure`.

### KDE / KF6

```bash
# For packages using kconfig_compiler_kf6:
TERMUX_PKG_BUILD_DEPENDS+=" kf6-kconfig-cross-tools"

termux_step_pre_configure() {
    if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
        TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/"
    fi
}
```

For KF5: use `kf5-kconfig-cross-tools` and `-DKF5_HOST_TOOLING=...`

### Meson Libraries

Always add this for Meson-based libraries:

```bash
termux_step_pre_configure() {
    export TERMUX_MESON_ENABLE_SOVERSION=1
}
```
