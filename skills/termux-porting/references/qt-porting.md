# Qt and KDE porting

Use this reference for Qt5, Qt6, KDE, and Plasma packages, including standalone Qt apps and CMake projects linking Qt or KDE Frameworks (`find_package(Qt6`, `find_package(Qt5`, `kf6-*`, or `kf5-*`).

## Common build settings

Check the package's `CMakeLists.txt` to see which of these settings apply before adding them:

| Setting                                             | Check in `CMakeLists.txt` first                                                                             |
| --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `extra-cmake-modules` in `TERMUX_PKG_BUILD_DEPENDS` | Uses `find_package(ECM`, `include(ECMInstallIcons)`, or `ecm_*` macros                                      |
| `-DCMAKE_SYSTEM_NAME=Linux`                         | Uses `if(CMAKE_SYSTEM_NAME STREQUAL "Linux")` or `if(UNIX AND NOT APPLE)` to gate required desktop features |
| `-DKDE_INSTALL_QMLDIR=lib/qt6/qml`                  | Installs QML files via `KDE_INSTALL_QMLDIR` or `qt_install_qml_files`                                       |
| `-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins`         | Installs Qt plugins via `KDE_INSTALL_QTPLUGINDIR`                                                           |
| `KF6_HOST_TOOLING`                                  | Uses KF6 modules with host code generators (look for `kconfig_compiler_kf6` or `find_package(KF6`)          |

- Set `-DCMAKE_SYSTEM_NAME=Linux` only when upstream would otherwise skip a desktop feature that actually works in Termux, and verify the Android build still compiles cleanly.
- When cross-compiling KF6 packages that invoke host generators (such as `kconfig_compiler_kf6`), add `kf6-kconfig-cross-tools` to `TERMUX_PKG_BUILD_DEPENDS` and pass the cross-tools path only for cross-builds:

```bash
termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/"
	fi
}
```

- For Qt5 and KF5 packages, replace `qt6` with `qt5` in install paths and use `-DKF5_HOST_TOOLING=$TERMUX_PREFIX/opt/kf5/cross/lib/cmake/`.

## Dependencies and metapackages

- Use `kf5-kconfig-cross-tools` for `kconfig_compiler_kf5`, and check `kf6-kdoctools` or `kf5-doctools` when building KDE documentation.
- Put Qt and KDE framework libraries used at runtime in `TERMUX_PKG_DEPENDS`. Keep build-only helpers like `extra-cmake-modules` in `TERMUX_PKG_BUILD_DEPENDS` unless installed files reference them.
- For GLib host generators, use the [GLib pkg-config wrapper](build-functions.md#cross-compilation-helpers). Add `valac` to build dependencies if the package compiles Vala, and check [GIR setup](gir.md#gir-setup-in-buildsh) if it uses introspection.
- For a new KDE application, check whether Termux's `kde-applications` metapackage should include it.

## KDE source URLs

Check `invent.kde.org` for upstream KDE project homepages and `download.kde.org/stable/` for official versioned release archives.

## Disabling hardware and X11 modules

Android lacks desktop hardware daemons (`udev`, `/dev/input`, Wayland compositor drivers). Check `CMakeLists.txt` for `BUILD_KCM_*` or `WITH_*` options and disable only the unsupported modules:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DBUILD_KCM_MOUSE_X11=OFF
-DBUILD_KCM_TOUCHPAD_X11=OFF
-DBUILD_KCM_TOUCHPAD_KWIN_WAYLAND=OFF
"
```

## Edge cases to check

- [ ] QML and Qt plugin install paths point to `lib/qt6/...` (or `lib/qt5/...`), not Linux defaults.
- [ ] `KF6_HOST_TOOLING` (or `KF5_HOST_TOOLING`) is gated behind `[[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]` so on-device builds still work.
- [ ] Qt-specific dependencies used only by a subpackage or plugin live in that subpackage's `TERMUX_SUBPKG_DEPENDS`.
