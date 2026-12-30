# Common porting problems and fixes

Use these examples to diagnose the problem. For source changes, edit the
source repo and [generate each patch](patch-workflow.md).

## Bionic libc differences

Check what the caller expects before replacing a missing function. A stub
that reports success without doing the work can break the program. Check
the upstream tests for the original behavior. For file operations, check
what should happen when a path is a symbolic link.
[Bun regression](https://github.com/termux/termux-packages/pull/31607#discussion_r3982759573)
and [retest](https://github.com/termux/termux-packages/pull/31607#discussion_r3988989273)

| Problem                                | Fix                                                                 |
| -------------------------------------- | ------------------------------------------------------------------- |
| `glob`, `globfree`, `<glob.h>` missing | `LDFLAGS+=" -landroid-glob"` and dependency `libandroid-glob`       |
| `iconv`, `gettext`/`libintl` missing   | Add dependency `libandroid-support`                                 |
| `rindex(3)`                            | use `strrchr(3)`                                                    |
| `<sys/termios.h>` / `<sys/fcntl.h>`    | use `<termios.h>` / `<fcntl.h>`                                     |
| `<sys/timeb.h>` / `ftime(3)`           | use `gettimeofday(2)`                                               |
| SYSV shared memory                     | `LDFLAGS+=" -landroid-shmem"` and dependency `libandroid-shmem`     |
| POSIX `shm_open`, `shm_unlink`         | Check [how the caller shares memory](#posix-shared-memory)          |
| SYSV semaphores                        | Add dependency `libandroid-posix-semaphore`                         |
| `execinfo.h` / `backtrace()`           | disable via flag or `#ifdef __BIONIC__`                             |
| `tmpnam()` hardcodes `/tmp`            | patch to `$TMPDIR`                                                  |
| `__environ` / `environ`                | `LDFLAGS+=" -landroid-support"`                                     |
| `no archive symbol table` for z        | wrong `libz` path, fix `-L` in toolchain                            |
| `pthread_cancel`                       | Bionic lacks it. Check how the caller stops the thread.             |
| `pthread_setname_np` differs           | Bionic signature is `(pthread_t, const char*)`.                     |
| `getpwuid`/`getgrgid` return NULL      | No `/etc/passwd`. Handle NULL in callers.                           |
| `wordexp`/`wordfree`                   | `libandroid-wordexp` or rewrite with `glob`                         |
| `bindtextdomain()` returns `EINVAL`    | See [locale errors](#locale-and-gettext)                            |
| `fts_open`/`fts_read`, `nftw`/`ftw`    | Use `opendir`/`readdir` or add dependency `libandroid-support`      |
| `<err.h>` / `err()`, `errx()`          | Check `libandroid-support` or implement the required error handling |
| `syslog`                               | Use `__android_log_print` if Android logging fits the caller        |
| `memfd_create` (API < 30)              | See [memfd_create on Android](#memfd_create-on-android)             |

### POSIX shared memory

Bionic lacks `shm_open` and `shm_unlink`. The System V library
`libandroid-shmem` does not provide them. Check how processes share the
object. If they pass a file descriptor, they can use
[`memfd_create`](#memfd_create-on-android). If they reopen the object by
name, `memfd_create` cannot replace `shm_open` directly.

### memfd_create on Android

The Linux system call `memfd_create` creates an anonymous file and returns
a file descriptor. Check whether the project or its runtime already
supports it on Android. If the code falls back to `shm_open`, exclude
that fallback on Android. Preserve retries on `EINTR` and propagate
`ENOSYS` if no supported fallback exists.

**C and C++.** Bionic provides `memfd_create` starting at API 30. For
lower target API levels, the kernel may still support the system call.
If the project lacks a wrapper, put this code before the other includes
in the caller.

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

**Rust.** In [vendored crates](complex-packages.md#rust) such as
`wayland-cursor` and `smithay-client-toolkit`, keep the `memfd_create`
path on Android. Exclude the `rustix::shm` imports along with the fallback.
See the [Wayland patch for CadCraft](https://github.com/termux-user-repository/tur/pull/3409/changes#diff-7aa77bf7e37078da8609c4dd495e77c0e25dd0c7fdc5a002c8c7ae2ef1fd1876R1).

## Compiler and linker

If a nested build produces host objects, inspect its compiler and linker
commands. Pass the configured tools and flags through to subprojects.
Use `$CXX` for C++ compilation and linking. Check the language standard
for the selected release. Leave stripping to the builder, since
`install -s` can invoke the host's strip tool on Android binaries.
[Nested Makefile](https://github.com/termux/termux-packages/pull/33273#issuecomment-6948493963)
and [stripping](https://github.com/termux/termux-packages/pull/12555#issuecomment-1291669114)

**Math functions.** Check the toolchain, library search paths and link
order before changing `-lm`. Only change the failing target.

**`_FORTIFY_SOURCE`.** If an upstream definition conflicts with NDK
Clang, remove the duplicate definition where upstream sets it. Keep the
toolchain's flags.

**64-bit atomics.** On 32-bit ARM, if you get `undefined reference to '__atomic_load_8'`, try `LDFLAGS+=" -latomic"`

**`off_t`.** If manual `_FILE_OFFSET_BITS=64` or `_LARGEFILE_SOURCE` definitions
conflict with the NDK's large-file support, try removing them. An error example is
`conflicting types for 'lseek'`.

**Undefined `__stack_chk_guard`.** Check whether the build mixes NDK and non-NDK
objects. Compile them all with the same toolchain.

**`-Werror`.** Read the warning first. Fix the code if the warning
exposes a bug, such as a missing declaration. If the warning is harmless,
check whether upstream has an option to stop treating it as an error.
Limit any flag change to the warning and target involved.

**Undefined symbol.** Find the library that provides it with `pkg-config --libs libxyz` or `nm -D "$TERMUX_PREFIX/lib/libxyz.so" | grep XYZ`.

## When Android loads the wrong library

If a program starts with a missing symbol error, check which library it
actually loaded. Trace which dependency brought it in. Android and Termux
can ship different libraries with the same name.

Run `readelf -d` on the installed executable and the library that makes
the failing call. Inspect `NEEDED` and `RUNPATH`. Libraries opened with
`dlopen` can be absent from `NEEDED`, so test the feature that loads them.
[Runtime path check](https://github.com/termux/termux-packages/pull/24052#issuecomment-2767661186)

If an installed binary cannot find a library under `$TERMUX_PREFIX/lib`,
check its runtime search path first. If the build dropped that path, fix
the link step before adding `LD_LIBRARY_PATH` to a launcher. This check
is separate from setting paths for tools running on the build host.
[Linker review](https://github.com/termux/termux-packages/pull/32643#discussion_r4883724515)

For a name clash, check whether a versioned shared library name (SONAME)
would fix it. See the [Meson example](build-functions.md#meson-libraries).
If the name changes, [rebuild affected packages](updating.md#rebuild-the-same-version).
The [libjxl review](https://github.com/termux/termux-packages/pull/33947#issuecomment-7553758537)
explains why the maintainers chose this fix. They also discussed
[libandroid-stub](https://github.com/termux/termux-packages/pull/33947#issuecomment-7525317864)
for cases where an Android library pulls in a conflicting dependency.

## Finding dependencies with pkg-config and CMake

If CMake reports `Could NOT find Foo` or Meson's `dependency()` fails, check
that pkg-config searches the target packages and that the dependency is installed.

If a build works with locally built libraries but fails with prebuilt
packages, compare the shipped headers, [static subpackages](build-variables.md#dependency-lists)
and exported CMake targets. Fix a broken export in the library that
installs it. For Python bindings, check that the interpreter used to run
generators is a host program and the headers and libraries match the
target Python. [Prebuilt dependencies](https://github.com/termux/termux-packages/pull/11426#issuecomment-1202645838)
and [Python detection](https://github.com/termux/termux-packages/pull/11712#issuecomment-1238796479)

Use the [matching pkg-config wrapper](build-functions.md#cross-compilation-helpers)
when a build needs GLib or Wayland host tools. Check `PKG_CONFIG_LIBDIR`
before changing it. Replacing it after the wrapper runs can hide the
directories the wrapper added.

If CMake finds host libraries instead of target libraries, restrict its search.

```bash
TERMUX_PKG_EXTRA_CONFIGURE_ARGS="
-DCMAKE_FIND_ROOT_PATH=$TERMUX_PREFIX
-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY
-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY
"
```

For `cannot find -lXXX`, check the library search path. If needed, add `LDFLAGS+=" -L$TERMUX_PREFIX/lib"`

## CMake platform detection

Check which feature depends on `CMAKE_SYSTEM_NAME STREQUAL "Linux"`.
For KDE, see the [Qt settings](qt-porting.md#common-build-settings).
If a feature works on Android but the project excludes it, patch that
specific test. Keep host checks separate from target checks.

## RTLD flags (dlopen)

Bionic and glibc use different values for `RTLD_*` flags. Use the
constants from the target headers. Check for glibc-only flags such as
`RTLD_BINDING_MASK` before using them.

## Android OS restrictions

Before exposing a previously disabled system call, test the operation
in an ordinary Termux process. Android's seccomp filter can terminate
the process with `SIGSYS` instead of returning a permission error. For
features that support root, check the privileged and unprivileged paths
separately. [Python review](https://github.com/termux/termux-packages/pull/30310#discussion_r3468818527)

If an operation fails on one device, check whether the program can test
for support at runtime. For example, a terminal app can check whether the
required `ioctl` calls work and use a fallback only when they fail. Avoid
disabling the feature on every Android device based on one failure.
[Yazi review](https://github.com/termux/termux-packages/pull/32181#discussion_r4153343055)

| Version | Restriction                                                                       |
| ------- | --------------------------------------------------------------------------------- |
| 8+      | Seccomp blocks some syscalls (`Bad system call`)                                  |
| 8+      | `tcsetattr()` `TCSAFLUSH` is blocked by SELinux. Try `TCSANOW`.                   |
| 9+      | `setuid()`/`setgid()` blocked by Seccomp                                          |
| 10+     | Execute-only memory, can't `mprotect` exec pages readable                         |
| all     | No `/proc/sys/kernel/*` writes; no `/dev/input` without root; no D-Bus system bus |

## `/proc` restrictions (API 26+, stricter from API 28)

Reading `/proc/stat`, `/proc/net/*` and other users' `/proc/[pid]/*` can return
`EACCES`. Handle the error so that system monitors can keep running. Skip the
read, disable the affected feature or estimate the value using accessible
sources such as `/proc/self/*`, `sysconf()` and `clock_gettime()`.

- **CPU usage without `/proc/stat` (API 28+).** Check
  `android_get_device_api_level() >= 28` and sum per-process jiffies. Link
  `-landroid` for that call. See the htop and system monitor ports for examples.
- **Failed open.** Check whether the file is readable.
  ```c
  if (access("/proc/stat", R_OK) != 0) { cpu_stats_available = FALSE; return; }
  ```
- When listing PIDs in `ps`, `top` or `killall`, skip those you cannot read. `if (!f) { if (errno == EACCES) continue; ... }`
- Bionic formats **`/proc/self/maps`** differently. For JVMs and loaders, find
  the library by name with `strstr(line,"libjvm.so")` instead of counting columns.

## Disabling unsupported subsystems

For udev/gudev, polkit and systemd, consider adding a Meson feature option
that sets a `HAVE_*` config macro. Put the relevant includes and calls inside
`#ifdef HAVE_*` blocks and disable the feature in the configure arguments.

```diff
+enable_udev = get_option('udev')
+if enable_udev.enabled()
+  gudev_dep = dependency('gudev-1.0', version: '>= 232')
+else
+  gudev_dep = dependency('', required: false)
+endif
+config_h.set('HAVE_UDEV', enable_udev.enabled())
```

For systemd journald and sd-notify, use stubs if the package can work without them.

```c
#else
#define sd_notify(...)
#define sd_notifyf(...)
#define sd_journal_send(...)
#endif
```

The D-Bus system bus is unavailable. The session bus works, so try
`-Ddbus=session` if the package supports it.

## Android guard macros

```c
#ifndef __ANDROID__
#include "feature-not-on-android.h"
#endif
```

If a change applies to Termux alone, check that the compiler defines
`__TERMUX__` before relying on it. To exclude only Android builds outside
Termux, use `#if defined(__ANDROID__) && !defined(__TERMUX__)`.

## Locale and gettext

Termux installs locale files under `$TERMUX_PREFIX/share/locale`. On Android, `bindtextdomain()` can
fail with `EINVAL`.

For a hardcoded `LOCALEDIR` in C or C++, use a placeholder that the build
system replaces.

```diff
-#define LOCALEDIR "/usr/share/locale"
+#define LOCALEDIR "@TERMUX_PREFIX@/share/locale"
```

If the build has a configure option, use `--with-localedir=$TERMUX_PREFIX/share/locale` / `-Dlocaledir=...`

When translations are optional and Python raises `OSError` for an invalid
locale path, handle only the expected error.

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

If the C or C++ program can work without translations, try putting
`bindtextdomain` and `textdomain` inside `#ifndef __ANDROID__`.

## X11 support

Keep working [Termux:X11](https://github.com/termux/termux-x11) features
enabled. Check whether a failing module needs an unavailable driver,
`/dev/input` or udev. Disable only the affected module. See the
[Plasma example](qt-porting.md#disabling-hardware-and-x11-modules).
