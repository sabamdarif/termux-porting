# KDE / Qt Porting Reference

## Standard Boilerplate — Copy This Into Every KDE Package

These three blocks go into **every** KDE/KF6 package without exception:

```bash
# extra-cmake-modules is required by virtually all KDE packages.
# Add it to BUILD_DEPENDS alongside any other build-time deps.
TERMUX_PKG_BUILD_DEPENDS="extra-cmake-modules, ..."

TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_SYSTEM_NAME=Linux
-DKDE_INSTALL_QMLDIR=lib/qt6/qml
-DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins
"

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

| Feature | Add to `TERMUX_PKG_BUILD_DEPENDS` |
|---|---|
| Uses `kconfig_compiler_kf6` | `kf6-kconfig-cross-tools` |
| Uses `kconfig_compiler_kf5` | `kf5-kconfig-cross-tools` |
| Builds documentation | `kf6-kdoctools` / `kf5-doctools` |
| Any other KF6 framework | `kf6-<name>` as needed |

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
