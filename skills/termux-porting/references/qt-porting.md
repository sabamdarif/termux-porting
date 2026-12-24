# Qt and KDE porting

Use this reference for packages that use Qt5 or Qt6, including KDE and Plasma
apps, standalone Qt apps and CMake projects that link against Qt libraries.
Check the source for `find_package(Qt6` or `find_package(Qt5` and the dependencies
for `kf6-*` or `kf5-*` frameworks.

## Common build settings

Check the package's source code to see which of these settings it needs.

| What to add                                         | What to verify first                                                                                                                        |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `extra-cmake-modules` in `TERMUX_PKG_BUILD_DEPENDS` | Check whether `CMakeLists.txt` uses `find_package(ECM`, `include(ECMInstallIcons)` or an `ecm_*` macro.                                     |
| `-DCMAKE_SYSTEM_NAME=Linux`                         | Check whether `if(CMAKE_SYSTEM_NAME STREQUAL "Linux")` or `if(UNIX AND NOT APPLE)` controls features the package needs.                     |
| `-DKDE_INSTALL_QMLDIR=lib/qt6/qml`                  | Check whether the package installs QML files using `install(... DESTINATION ${KDE_INSTALL_QMLDIR}` or `qt_install_qml_files`.               |
| `-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins`         | Check whether the package installs Qt plugins using `install(... DESTINATION ${KDE_INSTALL_QTPLUGINDIR}`.                                   |
| `KF6_HOST_TOOLING`                                  | Check whether the package uses KF6 modules that need host tools. Look for `kconfig_compiler_kf6` or `find_package(KF6` in `CMakeLists.txt`. |

Only set `-DCMAKE_SYSTEM_NAME=Linux` if the project would otherwise skip
a required desktop feature that works on Termux. Check that it still
builds for Android.

For example, if the build runs `kconfig_compiler_kf6`, add
`kf6-kconfig-cross-tools` to the
[build dependencies](build-variables.md#package-build-script-variables-buildsh).
Tell CMake where to find it when cross-compiling.

```bash
termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/"
	fi
}
```

For Qt5 and KF5 packages, replace `qt6` with `qt5` in the install directories and use
`-DKF5_HOST_TOOLING=$TERMUX_PREFIX/opt/kf5/cross/lib/cmake/` in the pre-configure step.

## Other dependencies

- Use `kf5-kconfig-cross-tools` for `kconfig_compiler_kf5`. Check for
  `kf6-kdoctools` or `kf5-doctools` when building documentation.
- Put framework libraries used by the installed app in its runtime
  dependencies. Keep tools such as `extra-cmake-modules` in the build list
  unless installed files also need them.
- For GLib host tools, use the [GLib wrapper](build-functions.md#cross-compilation-helpers).
  If the package compiles Vala, check whether it needs `valac` at build time.
  Follow the [GIR setup](gir.md#gir-setup-in-buildsh) if it uses introspection.
- For a new KDE app, check whether `kde-applications` should depend on it.
  Follow the existing metapackage structure.
  [KPatience review](https://github.com/termux/termux-packages/pull/30055#issuecomment-4670476724)

## Source URLs

Check `invent.kde.org` for the project homepage and
`download.kde.org/stable/` for versioned release archives.

## Disabling hardware and X11 modules

This example disables hardware modules for a Plasma build.

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DBUILD_KCM_MOUSE_X11=OFF
-DBUILD_KCM_TOUCHPAD_X11=OFF
-DBUILD_KCM_TOUCHPAD_KWIN_WAYLAND=OFF
"
```

Check each package for `BUILD_KCM_*` or `WITH_*` flags related to X11, udev
or hardware.
