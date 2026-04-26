# KDE / Qt Porting Reference

## Standard CMake Configure Args for KDE

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_SYSTEM_NAME=Linux
-DKDE_INSTALL_QMLDIR=lib/qt6/qml
-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins
"
# For Qt5 packages use qt5 instead of qt6
```

**Why `-DCMAKE_SYSTEM_NAME=Linux`?** KDE detects Android and disables desktop features. This
makes KDE treat Termux as a normal Linux desktop system.

## KF6 Cross-Compilation Host Tools

Required for any package that uses `kconfig_compiler_kf6`:

```bash
TERMUX_PKG_BUILD_DEPENDS="extra-cmake-modules, kf6-kconfig-cross-tools, ..."

termux_step_pre_configure() {
    if [[ "$TERMUX_ON_DEVICE_BUILD" == "false" ]]; then
        TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -DKF6_HOST_TOOLING=$TERMUX_PREFIX/opt/kf6/cross/lib/cmake/"
    fi
}
```

KF5 equivalent: `kf5-kconfig-cross-tools` and `-DKF5_HOST_TOOLING=`.

## Common KDE Dependencies

- `extra-cmake-modules` — KDE CMake macros (almost always required)
- `kf6-kdoctools` / `kf5-doctools` — documentation tools
- `kf6-*` framework libraries as needed

## Source URLs

```bash
TERMUX_PKG_HOMEPAGE="https://invent.kde.org/..."  # or https://kde.org/
TERMUX_PKG_SRCURL="https://download.kde.org/stable/..."  # or /unstable/
```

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

## GLib-based Packages

For any package depending on GLib:

```bash
TERMUX_PKG_BUILD_DEPENDS="glib-cross, ..."

termux_step_pre_configure() {
    termux_setup_glib_cross_pkg_config_wrapper
}
```

## Vala Packages

```bash
TERMUX_PKG_BUILD_DEPENDS="valac, ..."
# Vala packages almost always also need GIR:
termux_step_pre_configure() {
    termux_setup_gir
}
TERMUX_PKG_VERSIONED_GIR=false
```
