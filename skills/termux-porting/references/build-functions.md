# Build functions reference

## Build steps you can override

Defining a step in `build.sh` replaces the builder's implementation. Read
the matching script in `scripts/build/` first. Check the call order and
working directories in `build-package.sh`.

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
| -     | `termux_step_install_service_scripts` | Install termux-services scripts                           |
| -     | `termux_step_install_license`         | Copy license to `share/doc/$TERMUX_PKG_NAME`              |
| 27    | `termux_step_pre_massage`             | Runs before stripping and cleanup                         |
| 29    | `termux_step_post_massage`            | Runs before packaging                                     |
| -     | `termux_step_create_debscripts`       | Create preinst/postinst/prerm/postrm scripts              |

### Choose the smallest override

- Let `termux_step_get_source` fetch and extract [declared sources](build-variables.md#packages-with-multiple-sources).
  Put preparation that each fresh source tree needs in `termux_step_post_get_source`.
  The builder can reuse a cached host build and skip `termux_step_host_build`.
  [Source download](https://github.com/termux/termux-packages/pull/27822#discussion_r2656700197)
  and [cached builds](https://github.com/termux/termux-packages/pull/10898#discussion_r891584639)
- If a ZIP has files at its root and the default extractor expects a
  directory, override only `termux_extract_src_archive`. Unpack the verified
  file in `$TERMUX_PKG_CACHEDIR` into `$TERMUX_PKG_SRCDIR`. See
  [Nerd Fonts](https://github.com/termux/termux-packages/blob/master/packages/ttf-nerd-fonts-symbols/build.sh).
- Use `termux_step_pre_configure` for toolchain setup, wrappers, extra flags
  and options that depend on the build mode. Keep the builder's `CC`, `CXX`
  and `AR`. If a Makefile hardcodes `cc` or overrides the prefix, pass the
  correct values to Make or [patch the Makefile](patch-workflow.md#write-one-fix).
  [Toolchain review](https://github.com/termux/termux-packages/pull/21667#discussion_r1789224371)
- Check which build system the builder selects. It checks Cabal, `configure`,
  CMake and Meson in that order. Use the [CMake switch](build-variables.md#package-build-script-variables-buildsh)
  to select CMake over a competing configure script. To select Meson
  explicitly, call `termux_step_configure_meson` in `termux_step_configure`
  so the builder still supplies the target settings.
  [CMake review](https://github.com/termux/termux-packages/pull/12231#discussion_r985098872)
- Put configuration targets such as `make config.h` in `termux_step_configure`.
  Leave ordinary compilation and installation to the defaults. Check the
  [Make arguments and install target](build-variables.md#make-and-install-options)
  before overriding either step. Use `:` as the body only when a default
  step must be suppressed. [Make review](https://github.com/termux/termux-packages/pull/11901#discussion_r969255676)
  and [empty step](https://github.com/termux/termux-packages/pull/19167#discussion_r1811511177)
- For custom builds, compile in `termux_step_make` and install in
  `termux_step_make_install`. To add a CLI, wrapper or data files alongside
  an existing installation, use `termux_step_post_make_install`. Replacing
  the install step can drop the library and headers.
  [Tree-sitter review](https://github.com/termux/termux-packages/pull/11842#discussion_r964775183)
- Install predictable files such as profile scripts during the build so
  the package manager owns and removes them. Reserve maintainer scripts
  for [work that needs the device](pr-checklist.md#check-the-installed-files).
  [Profile script review](https://github.com/termux/termux-packages/pull/28772#discussion_r2899611307)

### Package manager scripts

Check the [expansion of generated scripts](termux-paths.md#generated-scripts).
For `termux_step_create_debscripts`, check both package formats. The
[Pacman converter](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_create_pacman_install_hook.sh)
turns scripts into functions in `.INSTALL`. It handles upgrades separately
with `preupg` and `postupg` and drops dpkg triggers. For a Pacman transaction
hook, put `*.alpm.hook` and any `*.alpm.script` beside `build.sh` for
`termux_step_install_pacman_hooks` to install.
[Hook review](https://github.com/termux/termux-packages/pull/24341#issuecomment-2806899032)

When packages offer the same command, check `termux_step_create_alternatives`
and existing `*.alternatives` files. List only the tools the package ships.
Globbing a live directory can register files the user added.
[OpenJDK review](https://github.com/termux/termux-packages/pull/20579#discussion_r1645528996)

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

For [Ubuntu host tools](complex-packages.md#host-builds-with-ubuntu-packages-termux_download_ubuntu_packages),
collect the package names in one array. Use `command -v` to check optional
tools, append any missing ones and call `termux_download_ubuntu_packages`
once with `"${ubuntu_packages[@]}"` when cross-compiling. Skip this helper
on the device.
[JNA review](https://github.com/termux/termux-packages/pull/33273#discussion_r4543296005)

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

If a cross-build tries to run an Android `wayland-scanner` on Linux, add
`libwayland-cross-scanner` to the [build dependencies](build-variables.md#dependency-lists)
and call `termux_setup_wayland_cross_pkg_config_wrapper`. The wrapper sets
up `PATH` and pkg-config. Check which scanner the build selects before
adding manual overrides. [Wayland review](https://github.com/termux/termux-packages/pull/24215#issuecomment-2788220859)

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
