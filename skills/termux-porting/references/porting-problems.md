# Common Porting Problems & Solutions

## Bionic libc Differences

| Problem                                | Fix                                                    |
| -------------------------------------- | ------------------------------------------------------ |
| `glob`, `globfree`, `<glob.h>` missing | `LDFLAGS+=" -landroid-glob"` + dep `libandroid-glob`   |
| `iconv`, `gettext`/`libintl` missing   | dep `libandroid-support`                               |
| `rindex(3)`                            | use `strrchr(3)`                                       |
| `<sys/termios.h>` / `<sys/fcntl.h>`    | use `<termios.h>` / `<fcntl.h>`                        |
| `<sys/timeb.h>` / `ftime(3)`           | use `gettimeofday(2)`                                  |
| SYSV shared memory                     | `LDFLAGS+=" -landroid-shmem"` + dep `libandroid-shmem` |
| SYSV semaphores                        | dep `libandroid-posix-semaphore`                       |
| `execinfo.h` / `backtrace()`           | disable via flag or `#ifdef __BIONIC__`                |
| `tmpnam()` hardcodes `/tmp`            | patch to `$TMPDIR`                                     |
| `__environ` / `environ`                | `LDFLAGS+=" -landroid-support"`                        |
| `no archive symbol table` for z        | wrong `libz` path — fix `-L` in toolchain              |
| `pthread_cancel`                       | Bionic lacks it — stub or redesign                     |
| `pthread_setname_np` differs           | Bionic sig `(pthread_t, const char*)`, no return       |
| `getpwuid`/`getgrgid` return NULL      | no `/etc/passwd` — patch callers for NULL              |
| `wordexp`/`wordfree`                   | `libandroid-wordexp` or rewrite with `glob`            |
| `bindtextdomain()` → `EINVAL`          | wrap try/except or `#ifndef __ANDROID__`               |
| `fts_open`/`fts_read`, `nftw`/`ftw`    | use `opendir`/`readdir`; or dep `libandroid-support`   |
| `<err.h>` / `err()`, `errx()`          | dep `libandroid-support` or inline stubs               |
| `syslog`                               | stub with `__android_log_print` or no-op               |
| `memfd_create` (API < 30)              | raw `syscall()` — see below                            |

`memfd_create` (in kernel but not libc before API 30) — put before other includes in the caller:

```c
#if defined(__ANDROID__) && __ANDROID_API__ < 30
#include <linux/memfd.h>
#include <sys/syscall.h>
#include <unistd.h>
#ifndef MFD_ALLOW_SEALING
#define MFD_ALLOW_SEALING 0x0002
#endif
#ifndef SYS_memfd_create
#include <asm/unistd.h>
#endif
#define memfd_create(name, flags) syscall(SYS_memfd_create, name, flags)
#endif
```

## Compiler / Linker

**Math (`-lm`):** NDK has no separate `libm` (math is in libc). Don't add `-lm`; strip if present:
`sed -i 's/-lm//g' configure CMakeLists.txt Makefile.am 2>/dev/null || true`

**`_FORTIFY_SOURCE`** manually set to 2 conflicts with Clang NDK (`memcpy ... error attribute`):

```bash
CFLAGS="${CFLAGS/-D_FORTIFY_SOURCE=*/}"; CXXFLAGS="${CXXFLAGS/-D_FORTIFY_SOURCE=*/}"
```

**64-bit atomics** on 32-bit ARM (`undefined reference to '__atomic_load_8'`): `LDFLAGS+=" -latomic"`

**`off_t`:** NDK uses 64-bit `off_t` (LFS on). Remove manual `_FILE_OFFSET_BITS=64`/`_LARGEFILE_SOURCE` (`conflicting types for 'lseek'`).

**`__stack_chk_guard` undefined:** mixing NDK/non-NDK objects — compile all with one toolchain.

**`-Werror`** (Clang stricter than GCC): `CFLAGS+=" -Wno-error"; CXXFLAGS+=" -Wno-error"` or
`sed -i 's/-Werror//g' CMakeLists.txt meson.build configure.ac`. Common breakers:
`-Wimplicit-function-declaration`, `-Wformat`, `-Wdeprecated-declarations`, `-Wunused-*`.

**Undefined symbol:** find provider — `pkg-config --libs libxyz` or `nm -D $TERMUX_PREFIX/lib/libxyz.so | grep XYZ`.

## pkg-config & CMake Discovery

`Could NOT find Foo` / Meson `dependency()` fails — always a cross-compile pkg-config path issue:

```bash
termux_step_pre_configure() {
    termux_setup_glib_cross_pkg_config_wrapper      # GLib pkgs
    termux_setup_wayland_cross_pkg_config_wrapper   # Wayland pkgs
    export PKG_CONFIG_LIBDIR="$TERMUX_PREFIX/lib/pkgconfig"  # anything else
    export TERMUX_MESON_ENABLE_SOVERSION=1          # Meson
}
```

CMake picks host libs → restrict search:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_FIND_ROOT_PATH=$TERMUX_PREFIX
-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY
"
```

`cannot find -lXXX`: `LDFLAGS+=" -L$TERMUX_PREFIX/lib"`

## CMake Android Detection Override

Packages that gate features on `CMAKE_SYSTEM_NAME STREQUAL "Linux"` break when CMake sets it
to `"Android"` (silently disabled features, "unsupported platform"). Patch the top of
`CMakeLists.txt`, before `cmake_minimum_required`/`project()`:

```diff
+if(CMAKE_SYSTEM_NAME MATCHES "Android" OR CMAKE_HOST_SYSTEM_NAME MATCHES "Android")
+    set(CMAKE_SYSTEM_NAME "Linux")
+    set(CMAKE_HOST_SYSTEM_NAME "Linux")
+    set(OS_LINUX TRUE)
+    set(OS_POSIX TRUE)
+    set(OS_ANDROID TRUE)   # keep so package's own if(OS_ANDROID) still works
+endif()
 cmake_minimum_required(VERSION 3.16)
```

KDE packages already get this via `-DCMAKE_SYSTEM_NAME=Linux`; only patch directly for non-KDE
packages that re-detect internally.

## RTLD Flags (dlopen)

Bionic `RTLD_*` differ from glibc — never hardcode numeric values (check Python `DLFCN.py`).

- 32-bit: `RTLD_NOW=0, RTLD_LAZY=1, RTLD_GLOBAL=2, RTLD_NOLOAD=4`
- 64-bit: `RTLD_NOW=2, RTLD_LAZY=1, RTLD_GLOBAL=0x00100, RTLD_NOLOAD=4`
- `RTLD_BINDING_MASK` and other glibc-only flags absent.

## Android OS Restrictions

| Version | Restriction                                                                       |
| ------- | --------------------------------------------------------------------------------- |
| 8+      | Seccomp — some syscalls blocked (`Bad system call`)                               |
| 8+      | `tcsetattr()` `TCSAFLUSH` blocked by SELinux → use `TCSANOW`                      |
| 9+      | `setuid()`/`setgid()` blocked by Seccomp                                          |
| 10+     | Execute-only memory — can't `mprotect` exec pages readable                        |
| all     | No `/proc/sys/kernel/*` writes; no `/dev/input` without root; no D-Bus system bus |

## `/proc` Restrictions (API 26+, tighter 28+)

`/proc/stat`, `/proc/net/*`, other users' `/proc/[pid]/*` return `EACCES`. System monitors
crash on unpatched reads. **Rule: never crash, always degrade** — skip silently, disable the
feature, or estimate from accessible sources (`/proc/self/*`, `sysconf()`, `clock_gettime()`).

- **CPU usage w/o `/proc/stat` (API 28+):** guard with `android_get_device_api_level() >= 28`
  and sum per-process jiffies; link `-landroid` for that call. (Full example: htop/system-monitor ports.)
- **Fatal on failed open:** check first, degrade:
  ```c
  if (access("/proc/stat", R_OK) != 0) { cpu_stats_available = FALSE; return; }
  ```
- **PID iteration** (`ps`/`top`/`killall`): `if (!f) { if (errno == EACCES) continue; ... }`
- **`/proc/self/maps`** (JVM/loaders): Bionic formats differently — match by `strstr(line,"libjvm.so")`, don't count columns.

## Disabling Non-Functional Subsystems

Pattern for udev/gudev, polkit, systemd: add a meson `feature` option, set a `HAVE_*` config
macro, wrap all includes + usage in `#ifdef HAVE_*`, and add `-D<feat>=false` to configure args.

```diff
+enable_udev = get_option('udev')
+if enable_udev.enabled()
+  gudev_dep = dependency('gudev-1.0', version: '>= 232')
+else
+  gudev_dep = dependency('', required: false)
+endif
+config_h.set('HAVE_UDEV', enable_udev.enabled())
```

Systemd journald/sd-notify → no-op stubs:

```c
#else
#define sd_notify(...)
#define sd_notifyf(...)
#define sd_journal_send(...)
#endif
```

D-Bus: **system bus** unavailable, **session bus** works → `-Ddbus=session`.

## Android Guard Macros

```c
#ifndef __ANDROID__
#include "feature-not-on-android.h"
#endif
```

If codebase already uses `#ifdef __ANDROID__` but you need "desktop AND Termux":

```c
#if (defined(__ANDROID__) && !defined(__TERMUX__))   // Android-only, not Termux
#if !(defined(__ANDROID__) && !defined(__TERMUX__))  // desktop AND Termux
```

## Locale / Gettext

Locale files live in `$PREFIX/share/locale`; `bindtextdomain()` can fail `EINVAL` on Android.

**Hardcoded `LOCALEDIR` in C/C++** → redirect (build system substitutes the placeholder):

```diff
-#define LOCALEDIR "/usr/share/locale"
+#define LOCALEDIR "@TERMUX_PREFIX@/share/locale"
```

Via configure instead: `--with-localedir=$TERMUX_PREFIX/share/locale` / `-Dlocaledir=...`

**Python `bindtextdomain` → `OSError [Errno 22]`** at import → wrap:

```diff
+try:
     locale.bindtextdomain("package", LOCALEDIR)
     locale.textdomain("package")
+except OSError:
+    pass
```

**C/C++, translations dispensable:** `#ifndef __ANDROID__` around `bindtextdomain`/`textdomain`.

Decision: hardcoded path → patch `LOCALEDIR`; configure flag → add `--with-localedir`;
Python crash at launch (`EINVAL`) → try/except.

## General Build Rules

- Disable optional `docs`, `examples`, `translations`, compile-time `tests`.
- GLib pkgs: `termux_setup_glib_cross_pkg_config_wrapper` + `glib-cross` in `TERMUX_PKG_BUILD_DEPENDS`.
- Wayland pkgs: `termux_setup_wayland_cross_pkg_config_wrapper`.
- Meson libraries: `export TERMUX_MESON_ENABLE_SOVERSION=1` in `termux_step_pre_configure`.

## X11 Note

Termux supports X11 via [Termux:X11](https://github.com/termux/termux-x11) (Xfce, LXQt, MATE,
GNOME, Cinnamon, KDE Plasma; Openbox, i3, dwm, bspwm, Awesome, etc.). Don't disable X11 just
because the target is Android — only disable X11 features needing hardware-specific drivers or
`/dev/input`/udev. Packages: `x11-packages/`.
