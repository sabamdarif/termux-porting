# Common porting problems

Use this reference as diagnostic knowledge when a build or installed program fails on Android or Termux. If you know a cleaner fix that fits Termux and the upstream codebase, use it. For any upstream source change, edit the source repo and [generate a patch](patch-workflow.md).

## Bionic libc differences

Android uses Bionic libc instead of glibc. Before replacing a missing function, check what callers expect and review upstream tests. A stub that returns success without doing real work can silently break the app. For example, if a file helper must leave symlink targets untouched, test symlinks to both files and directories (including paths with trailing slashes) to confirm target permissions stay intact.

| Missing or different feature            | Common Termux solution                                                           |
| --------------------------------------- | -------------------------------------------------------------------------------- |
| `glob`, `globfree`, `<glob.h>`          | Add `libandroid-glob` to `TERMUX_PKG_DEPENDS` and `LDFLAGS+=" -landroid-glob"`   |
| `iconv`, `gettext`, `libintl`           | Add `libandroid-support` to `TERMUX_PKG_DEPENDS`                                 |
| `rindex(3)`                             | Replace with `strrchr(3)`                                                        |
| `<sys/termios.h>`, `<sys/fcntl.h>`      | Include `<termios.h>` or `<fcntl.h>`                                             |
| `<sys/timeb.h>`, `ftime(3)`             | Replace with `gettimeofday(2)`                                                   |
| SYSV shared memory                      | Add `libandroid-shmem` to `TERMUX_PKG_DEPENDS` and `LDFLAGS+=" -landroid-shmem"` |
| POSIX `shm_open`, `shm_unlink`          | Check [POSIX shared memory](#posix-shared-memory)                                |
| SYSV semaphores                         | Add `libandroid-posix-semaphore` to `TERMUX_PKG_DEPENDS`                         |
| `<execinfo.h>`, `backtrace()`           | Disable via configure flag or guard with `#ifdef __BIONIC__`                     |
| `tmpnam()` hardcodes `/tmp`             | Patch to use `$TMPDIR` or `@TERMUX_PREFIX@/tmp`                                  |
| `__environ`, `environ`                  | Link with `LDFLAGS+=" -landroid-support"`                                        |
| `no archive symbol table` for `libz`    | Wrong `libz` search path; fix `-L` in the build flags                            |
| `pthread_cancel`                        | Bionic omits it; check how the caller stops worker threads cleanly               |
| `pthread_setname_np` mismatch           | Bionic signature is `(pthread_t, const char*)`                                   |
| `getpwuid` or `getgrgid` returns `NULL` | Android has no `/etc/passwd`; handle `NULL` in callers                           |
| `wordexp`, `wordfree`                   | Link `libandroid-wordexp` or replace with `glob`                                 |
| `bindtextdomain()` returns `EINVAL`     | See [Locale and gettext](#locale-and-gettext)                                    |
| `fts_open`, `fts_read`, `nftw`, `ftw`   | Use `opendir`/`readdir` or link `libandroid-support`                             |
| `<err.h>`, `err()`, `errx()`            | Check `libandroid-support` or add small error helpers                            |
| `syslog`                                | Use `__android_log_print` when Android logging fits the app                      |
| `memfd_create` on API below 30          | See [memfd_create on Android](#memfd_create-on-android)                          |

### POSIX shared memory

Bionic does not provide `shm_open` or `shm_unlink`, and `libandroid-shmem` only provides System V shared memory. Check how processes share the buffer:

- If they pass a file descriptor between processes (for example, Wayland buffers), [`memfd_create`](#memfd_create-on-android) is usually a clean replacement.
- If another process reopens the object by name, `memfd_create` cannot drop in directly without changing how the handle is shared.

### `memfd_create` on Android

The Linux `memfd_create` syscall creates an anonymous file descriptor. Check if the app or runtime already supports it on Android. When excluding a `shm_open` fallback on Android, keep `EINTR` retries intact and propagate `ENOSYS` if no working fallback exists.

Test the feature in a normal Termux session and confirm the receiving process can map and read the shared descriptor.

- **C and C++.** Bionic exposes `memfd_create()` starting at API 30, though older kernels may still support the syscall. If the codebase lacks a wrapper, place this before other includes in the caller:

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

- **Rust.** In a [vendored crate](complex-packages.md#rust) that shares file descriptors, confirm its `cfg` attributes enable `memfd_create` on Android and guard the POSIX `shm_open` fallback and imports with `#[cfg(not(target_os = "android"))]`.

### `RTLD` flags in `dlopen`

Bionic defines different numeric values for `RTLD_*` constants than glibc and omits glibc-only flags such as `RTLD_BINDING_MASK`. Always read constants from the target Android headers instead of hardcoding Linux numbers, and guard glibc-only flags before use.

## Android OS and API level restrictions

### Android API levels

Termux defaults to [`TERMUX_PKG_API_LEVEL=24`](build-variables.md#package-metadata). Raising the API level drops support for older Android versions, so check whether a small fallback works before raising it:

```bash
TERMUX_PKG_API_LEVEL=28
```

If Clang complains that `__ANDROID_MIN_SDK_VERSION__` is missing, inspect the actual compiler invocation first. The Android target triple must include the API level (for example `aarch64-linux-android24`). Fix the broken target triple instead of defining the macro manually or copying headers.

| Symbol                                               | Minimum Android API level |
| ---------------------------------------------------- | ------------------------- |
| `sendfile` (full)                                    | 21                        |
| `getifaddrs`, `freeifaddrs`, `pthread_barrierattr_*` | 24 (known bugs below 28)  |
| `pthread_getname_np`                                 | 26                        |
| `posix_spawn`                                        | 28                        |
| `reallocarray`, `timespec_get`                       | 29                        |
| `memfd_create` (Bionic wrapper)                      | 30                        |
| `mallinfo2`                                          | 31                        |

### Seccomp, SELinux, and OS limits

Before enabling a previously disabled syscall, test it in a normal unprivileged Termux session. Android's seccomp filter kills the process with `SIGSYS` (`Bad system call`) instead of returning `EPERM`. For tools that support optional root features, test both unprivileged and root paths separately.

When an operation fails on one device, prefer runtime detection with a graceful fallback (for example, checking whether an `ioctl` succeeds) instead of disabling the feature unconditionally for all Android devices.

| Android version | Restriction                                                                          |
| --------------- | ------------------------------------------------------------------------------------ |
| 8+              | Seccomp blocks selected syscalls (`Bad system call` / `SIGSYS`)                      |
| 8+              | SELinux blocks `tcsetattr()` with `TCSAFLUSH`; try `TCSANOW`                         |
| 9+              | Seccomp blocks `setuid()` and `setgid()`                                             |
| 10+             | Execute-only memory prevents `mprotect` from marking exec pages readable             |
| All             | No writes to `/proc/sys/kernel/*`; no `/dev/input` without root; no D-Bus system bus |

### `/proc` filesystem restrictions

Starting on Android 8 (API 26) and tightened on Android 9 (API 28), reading `/proc/stat`, `/proc/net/*`, and other users' `/proc/[pid]/*` returns `EACCES`. Handle `EACCES` gracefully so system tools keep running instead of crashing.

- **Missing `/proc/stat`.** Check readability first (`if (access("/proc/stat", R_OK) != 0)`) and disable only that metric or estimate using `/proc/self/*`, `sysconf()`, and `clock_gettime()`.
- **CPU usage on API 28+.** Check `android_get_device_api_level() >= 28` (link `-landroid`) and sum per-process jiffies when `/proc/stat` is blocked.
- **Process lists (`ps`, `top`, `killall`).** Skip unreadable PIDs when `errno == EACCES`.
- **`/proc/self/maps` format.** Bionic formats columns differently from glibc. Search lines by library name (such as `strstr(line, "libjvm.so")`) instead of counting fixed columns.

### Android guard macros

Guard Linux-only headers or code cleanly so upstream Linux builds still work:

```c
#ifndef __ANDROID__
#include "feature-not-on-android.h"
#endif
```

If a change applies only to Termux, confirm the compiler defines `__TERMUX__` before relying on it. To target non-Termux Android builds only, use `#if defined(__ANDROID__) && !defined(__TERMUX__)`.

## Compiler, linker, and library loading

### Common compiler and linker errors

- **Host objects inside nested builds.** Inspect the subproject's compiler and linker commands. Pass `$CC`, `$CXX`, `$AR`, and flags through to subprojects, use `$CXX` for C++ linking, and verify the C/C++ standard. Let the builder strip binaries; `install -s` can invoke the Linux host's `strip` on Android ELF files.
- **Math functions (`-lm`).** Check link order and library paths before adding `-lm`, and scope any change to the failing target.
- **`_FORTIFY_SOURCE` conflicts.** Remove upstream's duplicate `-D_FORTIFY_SOURCE` definition and keep the NDK toolchain's flags.
- **64-bit atomics on 32-bit ARM.** For `undefined reference to '__atomic_load_8'`, append `LDFLAGS+=" -latomic"`.
- **`off_t` / `lseek` type conflicts.** Upstream `_FILE_OFFSET_BITS=64` or `_LARGEFILE_SOURCE` defines can conflict with NDK large-file headers; try removing those manual defines.
- **Undefined `__stack_chk_guard`.** Usually means NDK and non-NDK object files were mixed. Compile all objects with the same toolchain.
- **`-Werror` failures.** Read the warning first. Fix real bugs (like missing declarations). If the warning is harmless, disable `-Werror` via upstream's build option or limit the flag override to that warning and target.
- **Undefined symbol.** Locate the providing library with `pkg-config --libs libxyz` or `nm -D "$TERMUX_PREFIX/lib/libxyz.so" | grep XYZ`.

### When Android loads the wrong library

If a compiled binary starts with a missing-symbol error, Android may have loaded a system library from `/system/lib*` that shares a name with a Termux library.

1. Run `readelf -d` on both the executable and the calling shared library. Check `NEEDED` and `RUNPATH`.
2. Remember that `dlopen()` targets do not appear in `NEEDED`; test the specific runtime feature that loads them.
3. If an executable cannot find a library under `$TERMUX_PREFIX/lib`, check whether the build dropped `-Wl,-rpath=$TERMUX_PREFIX/lib`. Restore it on the affected link step and verify `RUNPATH` with `readelf -d` (do not mask a missing `RUNPATH` with `LD_LIBRARY_PATH` in a launcher).
4. If a Termux library collides by filename with an Android system library, giving it a versioned SONAME often solves it (see [Meson libraries](build-functions.md#meson-libraries)). Whenever a library's SONAME changes, [rebuild its reverse dependencies](updating.md#rebuild-reverse-dependencies).

## Finding dependencies with pkg-config and CMake

When CMake says `Could NOT find Foo` or Meson's `dependency()` fails:

- Confirm the dependency is in `TERMUX_PKG_DEPENDS` or `TERMUX_PKG_BUILD_DEPENDS` and that pkg-config searches the target prefix.
- If a build works with locally built libraries but fails with prebuilt packages, check whether the needed headers or `.a` files live in a separate `-static` subpackage, or whether the package can link the shared `.so` instead. Fix broken CMake exports in the library package that installs them.
- For Python bindings, verify code generators run under the **host** Python while headers and libraries come from the **target** Python.
- For GLib or Wayland host tools, call the matching [cross-compilation pkg-config wrapper](build-functions.md#cross-compilation-helpers). Do not overwrite `PKG_CONFIG_LIBDIR` after calling the wrapper, or you will hide the wrapper's directory.
- If CMake picks up Linux host libraries instead of target libraries, restrict its search root:

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_FIND_ROOT_PATH=$TERMUX_PREFIX
-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY
"
```

- For `cannot find -lXXX`, verify the library exists in `$TERMUX_PREFIX/lib` and add `LDFLAGS+=" -L$TERMUX_PREFIX/lib"` if the build dropped it.

### CMake platform detection

Many projects gate Linux features behind `if(CMAKE_SYSTEM_NAME STREQUAL "Linux")`. On Android, `CMAKE_SYSTEM_NAME` is `Android`.

- For KDE/Qt projects, check [Qt common build settings](qt-porting.md#common-build-settings).
- For other projects, patch only the specific CMake check for the working feature rather than breaking host vs. target detection.

## Disabling unsupported subsystems

Android does not run `udev`/`gudev`, `polkit`, `systemd`, or the D-Bus system bus.

- **Meson feature guard.** When upstream lacks an option to disable `udev` or similar daemons, adding a Meson feature option and guarding includes/calls with `#ifdef HAVE_*` keeps the patch clean and upstreamable:

```diff
+enable_udev = get_option('udev')
+if enable_udev.enabled()
+  gudev_dep = dependency('gudev-1.0', version: '>= 232')
+else
+  gudev_dep = dependency('', required: false)
+endif
+config_h.set('HAVE_UDEV', enable_udev.enabled())
```

- **systemd stubs.** When `sd_notify` or `journald` are optional, no-op macro stubs let the app run cleanly:

```c
#else
#define sd_notify(...)
#define sd_notifyf(...)
#define sd_journal_send(...)
#endif
```

- **D-Bus.** The D-Bus session bus works in Termux even though the system bus does not. Try `-Ddbus=session` or equivalent when supported.

## Locale and gettext

Termux installs locale catalogs under `$TERMUX_PREFIX/share/locale`. On Android, `bindtextdomain()` can return `EINVAL`.

- Replace hardcoded `/usr/share/locale` with `@TERMUX_PREFIX@/share/locale` in a patch, or pass `--with-localedir=$TERMUX_PREFIX/share/locale` / `-Dlocaledir=...` when the build supports it.
- In Python apps where translations are optional, catch only `EINVAL` so real errors still surface:

```python
import errno
import locale

try:
    locale.bindtextdomain("package", LOCALEDIR)
    locale.textdomain("package")
except OSError as error:
    if error.errno != errno.EINVAL:
        raise
```

- In C or C++ programs that work without translations, guarding `bindtextdomain()` and `textdomain()` inside `#ifndef __ANDROID__` is another option.

## X11 support

Keep working Termux:X11 features enabled. If one module fails because it needs an unavailable kernel driver, `/dev/input`, or `udev`, disable only that specific module (see [Qt/Plasma hardware modules](qt-porting.md#disabling-hardware-and-x11-modules)).

## When a fix is still missing

If an error is not covered here, check upstream release notes, changelogs, and newer release commits in Git history to see whether upstream already fixed it for Android or Bionic in a newer version. If a fix exists upstream, [backport that commit](patch-workflow.md#write-one-fix) with author credit in the patch description. Otherwise, recheck [Bionic libc differences](#bionic-libc-differences) and [Disabling unsupported subsystems](#disabling-unsupported-subsystems).
