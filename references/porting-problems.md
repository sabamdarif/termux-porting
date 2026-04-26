# Common Porting Problems & Solutions

## Path Replacements

All hardcoded Linux paths must be replaced with Termux equivalents:

| Linux Path | Termux Replacement |
|---|---|
| `/usr/` | `@TERMUX_PREFIX@/` |
| `/etc` | `@TERMUX_PREFIX@/etc` |
| `/tmp` | `@TERMUX_PREFIX@/tmp` |
| `/home` | `@TERMUX_HOME@` |
| `/opt` | `@TERMUX_PREFIX@/opt` |
| `/lib`, `/lib64` | `@TERMUX_PREFIX@/lib` (no lib64) |
| `/bin` | `@TERMUX_PREFIX@/bin` |

The `@TERMUX_PREFIX@` and `@TERMUX_HOME@` placeholders are substituted by the build system
from `$TERMUX_PREFIX` and `$TERMUX_HOME`.

## Bionic libc Differences

| Problem | Fix |
|---|---|
| `glob`, `globfree` missing | `LDFLAGS+=" -landroid-glob"` + dep `libandroid-glob` |
| `iconv`, `gettext`/`libintl` missing | dep `libandroid-support` |
| `rindex(3)` missing | Use `strrchr(3)` |
| `<sys/termios.h>` missing | Use `<termios.h>` |
| `<sys/fcntl.h>` missing | Use `<fcntl.h>` |
| `<sys/timeb.h>` / `ftime(3)` missing | Use `gettimeofday(2)` |
| `<glob.h>` missing | dep `libandroid-glob` |
| SYSV shared memory | `LDFLAGS+=" -landroid-shmem"` + dep `libandroid-shmem` |
| SYSV semaphores | dep `libandroid-posix-semaphore` |
| `execinfo.h` / `backtrace()` | Disable via configure flag or `#ifdef __BIONIC__` |
| `tmpnam()` may use `/tmp` hardcoded | Patch to use `$TMPDIR` |
| `__environ` / `environ` missing | `LDFLAGS+=" -landroid-support"` |
| `error: z: no archive symbol table` | Wrong `libz` path — fix `-L` in toolchain |

## RTLD Flags (dlopen)

Bionic `RTLD_*` values differ from glibc — they must not be hardcoded. Check for hardcoded
numeric values in Python bindings (e.g., `DLFCN.py`) and remove or conditionalize them.

32-bit: `RTLD_NOW=0, RTLD_LAZY=1, RTLD_GLOBAL=2, RTLD_NOLOAD=4`
64-bit: `RTLD_NOW=2, RTLD_LAZY=1, RTLD_GLOBAL=0x00100, RTLD_NOLOAD=4`

Missing from Bionic: `RTLD_BINDING_MASK` and other glibc-only flags.

## Android Restrictions

| Android Version | Restriction |
|---|---|
| Android 8+ | Seccomp enabled — some syscalls blocked → `Bad system call` |
| Android 8+ | `tcsetattr()` with `TCSAFLUSH` blocked by SELinux → use `TCSANOW` |
| Android 9+ | `setuid()`/`setgid()` blocked by Seccomp |

## Disabling Non-Functional Subsystems

### Udev / gudev

Udev does not work on Android. Make it optional with a build flag:

```diff
--- a/meson_options.txt
+++ b/meson_options.txt
+option('udev', type: 'feature', value: 'enabled', description: 'Enable udev support')
```

```diff
--- a/meson.build
-gudev_dep = dependency('gudev-1.0', version: '>= 232')
+enable_udev = get_option('udev')
+if enable_udev.enabled()
+  gudev_dep = dependency('gudev-1.0', version: '>= 232')
+else
+   gudev_dep = dependency('', required: false)
+endif
+config_h.set('HAVE_UDEV', enable_udev.enabled(),
+             description: 'Defined if to build with udev support')
```

Then in C code wrap all udev usage in `#ifdef HAVE_UDEV` blocks. In `build.sh`:
```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS+=" -Dudev=false"
```

### Polkit

Polkit does not work under Termux. Same pattern: add meson option, set `HAVE_POLKIT_SUPPORT`,
wrap includes and all polkit code in `#ifdef HAVE_POLKIT_SUPPORT`, add `-Dpolkit=false`.

### Systemd

Termux has no init system. Same pattern: add option, set `HAVE_SYSTEMD`, wrap systemd includes
and code with `#ifdef HAVE_SYSTEMD`. For journald/sd-notify macros, provide no-op stubs:

```c
#else
#define sd_notify(...)
#define sd_notifyf(...)
#define sd_journal_send(...)
#endif
```

Add `-Dsystemd=false` to configure args.

## Android-Specific Guard Macros

When no separate build option is possible, use preprocessor guards directly:

```c
#ifndef __ANDROID__
#include "feature-not-on-android.h"
#endif
```

If the codebase already uses `#ifdef __ANDROID__` for Android-specific code, use:
```c
#if (defined(__ANDROID__) && !defined(__TERMUX__))
// Android-only, not Termux
#endif

// And for existing #ifndef __ANDROID__:
#if !(defined(__ANDROID__) && !defined(__TERMUX__))
// This runs on desktop AND Termux
#endif
```

## General Build Rules

- Disable `docs`, `examples`, and `translations` if optional — don't install them
- Disable `tests` that run during compilation
- GLib-dependent packages: use `termux_setup_glib_cross_pkg_config_wrapper` + `glib-cross` in `TERMUX_PKG_BUILD_DEPENDS`
- Wayland packages: use `termux_setup_wayland_cross_pkg_config_wrapper` (or `termux_setup_pkg_config_wrapper`)
- Meson libraries: always add `export TERMUX_MESON_ENABLE_SOVERSION=1` in `termux_step_pre_configure`

## X11 Note

Termux **does** support X11 via [Termux:X11](https://github.com/termux/termux-x11). Supported
desktop environments include Xfce, LXQt, MATE, GNOME, Cinnamon, KDE Plasma. Window managers
include Openbox, i3, dwm, bspwm, Awesome, Fluxbox, IceWM, WMaker.

X11 packages are in: https://github.com/termux/termux-packages/tree/master/x11-packages

Do **not** disable X11 features simply because the target is Android — Termux:X11 may provide
a working display. Only disable X11 features if they depend on hardware-specific X11 drivers
(like touchpad/mouse KCMs) or if they genuinely cannot work without `/dev/input`, udev, etc.
