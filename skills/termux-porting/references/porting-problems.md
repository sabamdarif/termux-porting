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

---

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
| `pthread_cancel` missing | Bionic lacks POSIX thread cancellation — stub or redesign |
| `pthread_setname_np` differs | Bionic signature: `(pthread_t, const char*)` — no return value |
| `getpwuid`, `getgrgid` return NULL | Bionic has no `/etc/passwd` — patch callers to handle NULL |
| `wordexp` / `wordfree` missing | Use `libandroid-wordexp` or rewrite with `glob` |
| `bindtextdomain()` → `EINVAL` | Bionic locale support is limited — wrap in `try/except` or `#ifndef __ANDROID__` |
| `fts_open`, `fts_read` missing | Patch to use `opendir`/`readdir` or dep `libandroid-support` |
| `<err.h>` / `err()`, `errx()` missing | Dep `libandroid-support` or provide inline stubs |
| `nftw` / `ftw` missing | Patch to use `opendir`/`readdir` recursion |
| `syslog` missing | Stub with `__android_log_print` or no-op |
| `memfd_create` missing (API < 30) | Implement as `syscall()` — see below |

### `memfd_create` missing (API < 30)

`memfd_create(2)` was added to Bionic in API 30. On older API levels it exists in the
kernel but not in libc. Implement it as a raw `syscall()` fallback:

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

Place this block in the `.cpp`/`.c` file that calls `memfd_create`, before any
other includes that might pull in a conflicting declaration. Also raise the API level
if the rest of the package needs API 30+ features — otherwise this fallback lets you
keep `TERMUX_PKG_API_LEVEL` at the default (24).

---

### Math library (`-lm`)

The NDK has no separate `libm` — math functions are in `libc`. **Do not add `-lm`.**
If the build system adds `-lm` explicitly and it causes warnings, remove it:

```bash
termux_step_pre_configure() {
    sed -i 's/-lm//g' configure CMakeLists.txt Makefile.am 2>/dev/null || true
}
```

### `_FORTIFY_SOURCE` breakage

Some packages define `_FORTIFY_SOURCE=2` manually, which conflicts with Clang's NDK
implementation. If you see errors like:

```
error: 'memcpy' declared with 'error' attribute: memcpy called with length bigger than...
```

Remove it:
```bash
termux_step_pre_configure() {
    CFLAGS="${CFLAGS/-D_FORTIFY_SOURCE=*/}"
    CXXFLAGS="${CXXFLAGS/-D_FORTIFY_SOURCE=*/}"
}
```

### Atomic operations (`__atomic_*`, `__sync_*`)

64-bit atomic operations on 32-bit ARM may fail to link:

```
undefined reference to '__atomic_load_8'
```

Fix:
```bash
termux_step_pre_configure() {
    LDFLAGS+=" -latomic"
}
```

### `off_t` size — 32-bit vs 64-bit

The NDK uses 64-bit `off_t` by default (LFS enabled). If a package defines
`_FILE_OFFSET_BITS=64` or `_LARGEFILE_SOURCE` manually, it may cause conflicts:

```
error: conflicting types for 'lseek'
```

Remove the manual definition from the source or configure flags — the NDK already
enables this.

### `__stack_chk_guard` / stack protector issues

```
undefined reference to '__stack_chk_guard'
```

Usually caused by mixing NDK and non-NDK object files. Make sure all object files
are compiled with the same toolchain.

### Warnings treated as errors (`-Werror`)

Clang is stricter than GCC. Disable `-Werror` globally:

```bash
termux_step_pre_configure() {
    CFLAGS+=" -Wno-error"
    CXXFLAGS+=" -Wno-error"
    # Or surgically remove it:
    sed -i 's/-Werror//g' CMakeLists.txt meson.build configure.ac 2>/dev/null || true
}
```

Common Clang warnings that break builds:
- `-Wimplicit-function-declaration` — function used without a prototype
- `-Wformat` — wrong printf format specifier
- `-Wdeprecated-declarations` — using deprecated API
- `-Wunused-variable` / `-Wunused-parameter`

### `clang: error: linker command failed` — undefined symbols

Identify the symbol:
```
ld.lld: error: undefined symbol: XYZ
```

Then find what Termux library provides it:
```bash
pkg-config --libs libxyz
# or: nm -D $TERMUX_PREFIX/lib/libxyz.so | grep XYZ
```

---

## pkg-config & CMake Discovery Failures

### CMake `Could NOT find Foo` — library exists but not detected

Always a pkg-config path issue during cross-compilation:

```bash
termux_step_pre_configure() {
    # For GLib-dependent packages:
    termux_setup_glib_cross_pkg_config_wrapper

    # For Wayland-dependent packages:
    termux_setup_wayland_cross_pkg_config_wrapper

    # For anything else — add the Termux pkgconfig dir:
    export PKG_CONFIG_LIBDIR="$TERMUX_PREFIX/lib/pkgconfig"
}
```

### CMake picks up host system libraries instead of Termux ones

Force CMake to search only under Termux prefix:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_FIND_ROOT_PATH=$TERMUX_PREFIX
-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY
"
```

### `cannot find -lXXX` — library installed but linker can't find it

```bash
termux_step_pre_configure() {
    LDFLAGS+=" -L$TERMUX_PREFIX/lib"
}
```

### Meson `dependency()` fails — library exists but not detected

```bash
termux_step_pre_configure() {
    export TERMUX_MESON_ENABLE_SOVERSION=1
    termux_setup_glib_cross_pkg_config_wrapper  # or wayland variant
}
```

---

## CMake Android Detection Override

Some packages use CMake and strictly check for `CMAKE_SYSTEM_NAME STREQUAL "Linux"` to
enable features or enter the correct build path. When cross-compiling for Android, CMake
sets `CMAKE_SYSTEM_NAME` to `"Android"`, which causes these checks to fail and the build
to take a broken path — even though Termux is a perfectly capable Linux-like environment.

**Symptom:** Features are silently disabled, wrong platform branch is taken, or the build
outright fails with a message like "unsupported platform" or "Linux required".

**Fix:** Patch the top-level `CMakeLists.txt` to detect Android and forcibly reset the
system name to `"Linux"` before any feature detection runs:

```diff
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
+# Termux/Android: override system name so Linux feature detection paths are taken.
+if(CMAKE_SYSTEM_NAME MATCHES "Android" OR CMAKE_HOST_SYSTEM_NAME MATCHES "Android")
+    message(STATUS "Android platform detected. Enforcing Linux build paths.")
+    set(CMAKE_SYSTEM_NAME "Linux")
+    set(CMAKE_HOST_SYSTEM_NAME "Linux")
+    set(OS_LINUX TRUE)
+    set(OS_POSIX TRUE)
+    set(OS_ANDROID TRUE)
+endif()
+
 cmake_minimum_required(VERSION 3.16)
```

**Why keep `OS_ANDROID TRUE`?** Setting it preserves the ability for the package's own
code to conditionally handle Android-specific cases (like disabling udev or crash reporters)
via `if(OS_ANDROID)` checks, while still passing all the `"Linux"` platform gates.

**Where to insert it:** Always at the very top of `CMakeLists.txt`, before
`cmake_minimum_required` or `project()` — before any platform detection logic runs.

**Note:** For KDE packages this is already handled by `-DCMAKE_SYSTEM_NAME=Linux` in
`TERMUX_PKG_EXTRA_CONFIGURE_ARGS`. Only patch `CMakeLists.txt` directly for non-KDE
packages where the configure flag alone is not enough (i.e. the package re-detects
the platform internally and ignores the passed-in value).

---

## RTLD Flags (dlopen)

Bionic `RTLD_*` values differ from glibc — they must not be hardcoded. Check for hardcoded
numeric values in Python bindings (e.g., `DLFCN.py`) and remove or conditionalize them.

32-bit: `RTLD_NOW=0, RTLD_LAZY=1, RTLD_GLOBAL=2, RTLD_NOLOAD=4`
64-bit: `RTLD_NOW=2, RTLD_LAZY=1, RTLD_GLOBAL=0x00100, RTLD_NOLOAD=4`

Missing from Bionic: `RTLD_BINDING_MASK` and other glibc-only flags.

---

## Android OS Restrictions

| Android Version | Restriction |
|---|---|
| Android 8+ | Seccomp enabled — some syscalls blocked → `Bad system call` |
| Android 8+ | `tcsetattr()` with `TCSAFLUSH` blocked by SELinux → use `TCSANOW` |
| Android 9+ | `setuid()`/`setgid()` blocked by Seccomp |
| Android 10+ | Execute-only memory — cannot `mprotect` executable pages as readable |
| All | No `/proc/sys/kernel/*` writes |
| All | No `/dev/input` direct access without root |
| All | No D-Bus system bus |

---

## `/proc` Filesystem Restrictions (API 26+)

Starting with Android 8.0 (API 26) and tightened further in Android 9.0 (API 28), Google
locked down the `/proc` pseudo-filesystem. Reading files like `/proc/stat`, `/proc/net/*`,
or `/proc/[pid]/` for processes owned by other users returns `EACCES` (Permission Denied).

Linux desktop tools that assume unrestricted `/proc` access — system monitors, process
managers, status bars — will crash immediately on an unpatched read.

**Affected files / patterns:**

| `/proc` path | What reads it | Android behaviour |
|---|---|---|
| `/proc/stat` | CPU usage (global) | Blocked API 28+ |
| `/proc/net/*` | Network connections | Blocked API 28+ |
| `/proc/[pid]/cmdline` | Process name (other users) | EACCES |
| `/proc/[pid]/status` | Process memory/state (other users) | EACCES |
| `/proc/self/maps` | Own memory map | Unreliable (Bionic-formatted) |

### Fix 1 — CPU usage without `/proc/stat` (API 28+)

When `/proc/stat` is blocked, estimate CPU usage by summing per-process jiffies
from the processes Termux can see. Guard with `android_get_device_api_level() >= 28`:

```c
#ifdef __ANDROID__
#include <android/api-level.h>
static GArray *_tasks = NULL;

gboolean
get_cpu_usage_android_28(gushort *cpu_count, gfloat *cpu_user, gfloat *cpu_system)
{
    static gulong jiffies_total = 0, jiffies_total_old = 0;
    struct timespec ts;

    *cpu_count = sysconf(_SC_NPROCESSORS_ONLN);
    jiffies_total_old = jiffies_total;
    if (clock_gettime(CLOCK_BOOTTIME, &ts) >= 0)
        jiffies_total = (ts.tv_sec + ts.tv_nsec * 1.0e-9) * sysconf(_SC_CLK_TCK);
    if (jiffies_total > jiffies_total_old)
        jiffies_total_delta = (jiffies_total - jiffies_total_old) * *cpu_count;

    *cpu_user = *cpu_system = 0;
    /* Rebuild task list and sum up per-process CPU times */
    if (_tasks) g_array_free(_tasks, TRUE);
    _tasks = g_array_new(FALSE, FALSE, sizeof(Task));
    get_task_list_orig(_tasks);
    for (guint i = 0; i < _tasks->len; i++) {
        Task t = g_array_index(_tasks, Task, i);
        *cpu_user   += t.cpu_user;
        *cpu_system += t.cpu_system;
    }
    return TRUE;
}
#endif

gboolean
get_cpu_usage(gushort *cpu_count, gfloat *cpu_user, gfloat *cpu_system)
{
#ifdef __ANDROID__
    if (android_get_device_api_level() >= 28)
        return get_cpu_usage_android_28(cpu_count, cpu_user, cpu_system);
#endif
    /* original /proc/stat path below */
    ...
}
```

Add `-landroid` to `LDFLAGS` to link `android_get_device_api_level()`:
```bash
termux_step_pre_configure() {
    LDFLAGS+=" -landroid"
}
```

### Fix 2 — Graceful fallback instead of fatal error

When a tool calls `CRT_fatalError()` or `abort()` on a failed `/proc/stat` open,
patch it to check accessibility first and degrade gracefully:

```c
/* Before opening /proc/stat, check if Android blocks it */
if (access("/proc/stat", R_OK) != 0) {
    /* Disable the CPU stats widget silently instead of crashing */
    cpu_stats_available = FALSE;
    return;
}
FILE *file = fopen("/proc/stat", "r");
```

### Fix 3 — Silently skip inaccessible PIDs

Tools that iterate `/proc` looking for PIDs (`ps`, `top`, `killall`, `pstree`) will
hit `EACCES` on system processes. Patch the `readproc` loop to skip them:

```c
DIR *dir = opendir("/proc");
struct dirent *entry;
while ((entry = readdir(dir)) != NULL) {
    if (!isdigit(entry->d_name[0])) continue;

    pid_t pid = atoi(entry->d_name);
    char path[64];
    snprintf(path, sizeof(path), "/proc/%d/status", pid);

    FILE *f = fopen(path, "r");
    if (!f) {
        if (errno == EACCES) continue;  /* Android blocks this PID — skip silently */
        continue;
    }
    /* process the file */
    fclose(f);
}
```

### Fix 4 — `/proc/self/maps` for JVM / dynamic linker

JVMs and some dynamic plugin loaders read `/proc/self/maps` to find where their own
`.so` is loaded. Bionic formats this file differently from glibc. Patch the parser
to be lenient about field counts and path formats:

```c
/* Bionic /proc/self/maps lines may have fewer fields than glibc */
/* Use strstr() to find the library name rather than counting columns */
if (strstr(line, "libjvm.so") != NULL) {
    sscanf(line, "%lx-%*lx", &base_addr);
}
```

### General rule

For any `/proc` read failure: **never crash, always degrade**. The right response is
always one of:
- Skip the item silently (`continue` in a loop)
- Disable the feature that requires the data
- Estimate the value from sources Termux can access (`/proc/self/*`, `sysconf()`, `clock_gettime()`)

---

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
TERMUX_PKG_EXTRA_CONFIGURE_ARGS+="-Dudev=false"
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

### D-Bus system bus

The D-Bus **system bus** (`/run/dbus/system_bus_socket`) is unavailable. The **session bus**
works fine in Termux. If a package hardcodes the system bus:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS+="-Ddbus=session"
```

---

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

---

## Locale / Gettext Support

Termux installs locale files under `$PREFIX/share/locale`, not `/usr/share/locale`.
Bionic's locale support is also minimal — `setlocale()` mostly works, but
`bindtextdomain()` can fail with `EINVAL` on some Android versions.

### Fix 1 — Patch hardcoded `LOCALEDIR` in C/C++ sources

Any `#define LOCALEDIR "/usr/share/locale"` must be redirected:

```diff
 #ifndef LOCALEDIR
-#define LOCALEDIR "/usr/share/locale"
+#define LOCALEDIR "@TERMUX_PREFIX@/share/locale"
 #endif
```

The `@TERMUX_PREFIX@` placeholder is substituted by the build system at install time.
This is the standard fix and should always be applied when the source hardcodes the path.

If the path is passed via configure instead of hardcoded, set it explicitly:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
--with-localedir=$TERMUX_PREFIX/share/locale
-Dlocaledir=$TERMUX_PREFIX/share/locale
"
```

### Fix 2 — `OSError: [Errno 22] Invalid argument` from Python `bindtextdomain`

Python apps that call `locale.bindtextdomain()` at import time may crash even after
the path is corrected:

```
File ".../site-packages/package/__init__.py", line 21, in <module>
    locale.bindtextdomain("package", LOCALEDIR)
OSError: [Errno 22] Invalid argument
```

This happens because Bionic's `bindtextdomain()` rejects locale categories that Android
doesn't support. The app launches fine on desktop Linux but fails at startup on Termux.

**Fix:** Patch the `bindtextdomain` call to be a no-op under Android:

```diff
-locale.bindtextdomain("package", LOCALEDIR)
-locale.textdomain("package")
+try:
+    locale.bindtextdomain("package", LOCALEDIR)
+    locale.textdomain("package")
+except OSError:
+    pass  # Bionic locale support is limited; translations unavailable
```

Or, if the entire locale setup block should be skipped:

```diff
-import locale
-locale.bindtextdomain("package", LOCALEDIR)
-locale.textdomain("package")
+try:
+    import locale
+    locale.bindtextdomain("package", LOCALEDIR)
+    locale.textdomain("package")
+except (OSError, locale.Error):
+    pass
```

The app will run without translated strings but will not crash.

### Fix 3 — C/C++ apps: guard `bindtextdomain` with `__ANDROID__`

For C/C++ apps where disabling translations entirely is acceptable:

```diff
+#ifndef __ANDROID__
 bindtextdomain(PACKAGE, LOCALEDIR);
 textdomain(PACKAGE);
+#endif
```

### Decision tree

```
Does the package use gettext/locale?
├── YES — hardcoded path in C/C++ source
│   └── Patch #define LOCALEDIR to @TERMUX_PREFIX@/share/locale
├── YES — path set via configure flag
│   └── Add --with-localedir=$TERMUX_PREFIX/share/locale to TERMUX_PKG_EXTRA_CONFIGURE_ARGS
└── YES — Python app calling bindtextdomain()
    └── App builds fine but crashes at launch with OSError EINVAL?
        ├── YES → Wrap bindtextdomain call in try/except OSError (Fix 2)
        └── NO  → Path fix alone was sufficient
```

---

## General Build Rules

- Disable `docs`, `examples`, and `translations` if optional — don't install them
- Disable `tests` that run during compilation
- GLib-dependent packages: use `termux_setup_glib_cross_pkg_config_wrapper` + `glib-cross` in `TERMUX_PKG_BUILD_DEPENDS`
- Wayland packages: use `termux_setup_wayland_cross_pkg_config_wrapper`
- Meson libraries: always add `export TERMUX_MESON_ENABLE_SOVERSION=1` in `termux_step_pre_configure`

---

## X11 Note

Termux **does** support X11 via [Termux:X11](https://github.com/termux/termux-x11). Supported
desktop environments include Xfce, LXQt, MATE, GNOME, Cinnamon, KDE Plasma. Window managers
include Openbox, i3, dwm, bspwm, Awesome, Fluxbox, IceWM, WMaker.

X11 packages are in: https://github.com/termux/termux-packages/tree/master/x11-packages

Do **not** disable X11 features simply because the target is Android — Termux:X11 may provide
a working display. Only disable X11 features if they depend on hardware-specific X11 drivers
(like touchpad/mouse KCMs) or if they genuinely cannot work without `/dev/input`, udev, etc.
