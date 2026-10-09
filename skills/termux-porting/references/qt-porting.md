# Qt / KDE Porting Reference

This reference applies to **any package that uses Qt** (Qt5 or Qt6), including KDE/Plasma
apps, standalone Qt apps, and any CMake project that links against Qt libraries.
If the package you are porting has `find_package(Qt6` or `find_package(Qt5` or depends
on any `kf6-*` / `kf5-*` framework, read this file.

## Standard Boilerplate — Verify Before Applying

**Do NOT blindly paste this boilerplate.** Before adding any of the three blocks below,
check the package's source code to confirm each option is actually supported:

| What to add                                 | What to verify first                                                                                                                                   |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `extra-cmake-modules` in `BUILD_DEPENDS`    | Search `CMakeLists.txt` for `find_package(ECM` or `include(ECMInstallIcons)` or any `ecm_*` macro call                                                 |
| `-DCMAKE_SYSTEM_NAME=Linux`                 | Check `CMakeLists.txt` for `if(CMAKE_SYSTEM_NAME STREQUAL "Linux")` or `if(UNIX AND NOT APPLE)` — only add if the package gates features on this check |
| `-DKDE_INSTALL_QMLDIR=lib/qt6/qml`          | Search for `install(... DESTINATION ${KDE_INSTALL_QMLDIR}` or `qt_install_qml_files` — only add if the package installs QML files                      |
| `-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins` | Search for `install(... DESTINATION ${KDE_INSTALL_QTPLUGINDIR}` — only add if the package installs Qt plugins                                          |
| `KF6_HOST_TOOLING`                          | Search `CMakeLists.txt` for `kconfig_compiler_kf6` or `find_package(KF6` — only add if the package uses KF6 framework modules that need host tools     |

Once verified, apply only what is actually needed:

```bash
# Only if CMakeLists.txt uses find_package(ECM ...) or ecm_* macros:
TERMUX_PKG_BUILD_DEPENDS="extra-cmake-modules, ..."

# Only if CMakeLists.txt gates features on CMAKE_SYSTEM_NAME being "Linux":
# Only if the package installs QML files (KDE_INSTALL_QMLDIR):
# Only if the package installs Qt plugins (KDE_INSTALL_QTPLUGINDIR):
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_SYSTEM_NAME=Linux
-DKDE_INSTALL_QMLDIR=lib/qt6/qml
-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins
"

# Only if the package uses KF6 host tools (kconfig_compiler_kf6, etc.):
termux_step_pre_configure() {
	if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
		TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/"
	fi
}
```

**Why `-DCMAKE_SYSTEM_NAME=Linux`?** Without it, KDE detects Android via CMake toolchain
and disables most desktop features. This flag makes KDE treat Termux as a normal Linux desktop.

**Why `KF6_HOST_TOOLING`?** KDE needs host-side CMake modules (like `kconfig_compiler_kf6`)
to generate code during the build. This tells CMake where to find those host tools.
Only set during cross-compilation (`TERMUX_ON_DEVICE_BUILD == false`).

**For Qt5 / KF5 packages** replace `qt6` → `qt5` in the install dirs and use
`-DKF5_HOST_TOOLING=$TERMUX_PREFIX/opt/kf5/cross/lib/cmake/` in the pre-configure step.

---

## Additional Build Depends by Feature

| Feature                     | Add to `TERMUX_PKG_BUILD_DEPENDS` |
| --------------------------- | --------------------------------- |
| Uses `kconfig_compiler_kf6` | `kf6-kconfig-cross-tools`         |
| Uses `kconfig_compiler_kf5` | `kf5-kconfig-cross-tools`         |
| Builds documentation        | `kf6-kdoctools` / `kf5-doctools`  |
| Any other KF6 framework     | `kf6-<name>` as needed            |

## Common KDE Dependencies (runtime)

- `extra-cmake-modules` — also a runtime dep for packages that install CMake config files
- `kf6-*` framework libraries as needed

---

## Source URLs

```bash
TERMUX_PKG_HOMEPAGE="https://invent.kde.org/..."  # or https://kde.org/
TERMUX_PKG_SRCURL="https://download.kde.org/stable/..."  # or /unstable/
```

---

## Disabling Hardware/X11 Modules

Large Plasma packages often need hardware modules disabled:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
...
-DBUILD_KCM_MOUSE_X11=OFF
-DBUILD_KCM_TOUCHPAD_X11=OFF
-DBUILD_KCM_TOUCHPAD_KWIN_WAYLAND=OFF
"
```

Check each package for similar `BUILD_KCM_*` or `WITH_*` flags that reference X11/udev/hardware.

---

## GLib-based Packages

For any package depending on GLib:

```bash
TERMUX_PKG_BUILD_DEPENDS="glib-cross, ..."

termux_step_pre_configure() {
    termux_setup_glib_cross_pkg_config_wrapper
}
```

---

## Vala Packages

```bash
TERMUX_PKG_BUILD_DEPENDS="valac, ..."
# Vala packages almost always also need GIR:
termux_step_pre_configure() {
    termux_setup_gir
}
TERMUX_PKG_VERSIONED_GIR=false
```
