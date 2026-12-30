# Termux paths

Termux stores its files in the app's private directory instead of the standard
Linux directory layout (FHS). Check upstream source for hardcoded Linux paths.
They can cause errors at runtime even when the package builds successfully.

## Real paths

These are the default values in `scripts/properties.sh` in termux-packages.

| Variable                   | Value                              |
| -------------------------- | ---------------------------------- |
| `TERMUX_PREFIX`            | `/data/data/com.termux/files/usr`  |
| `TERMUX_HOME`              | `/data/data/com.termux/files/home` |
| `TERMUX_BASE_DIR` (rootfs) | `/data/data/com.termux/files`      |
| `TERMUX_CACHE_DIR`         | `/data/data/com.termux/cache`      |

Forks of the Termux app replace `com.termux` with their own package name. Use the placeholders below in patches so the paths also work on forks.

## Linux to Termux mapping

| Linux                | Termux                           |
| -------------------- | -------------------------------- |
| `/usr`               | `@TERMUX_PREFIX@`                |
| `/usr/local`         | `@TERMUX_PREFIX@`                |
| `/etc`               | `@TERMUX_PREFIX@/etc`            |
| `/var`               | `@TERMUX_PREFIX@/var`            |
| `/tmp`               | `@TERMUX_PREFIX@/tmp`            |
| `/home`              | `@TERMUX_HOME@`                  |
| `/bin`, `/usr/bin`   | `@TERMUX_PREFIX@/bin`            |
| `/lib`, `/lib64`     | `@TERMUX_PREFIX@/lib` (no lib64) |
| `/run`               | `@TERMUX_PREFIX@/var/run`        |
| `/sbin`, `/usr/sbin` | `@TERMUX_PREFIX@/bin`            |
| `/opt`               | `@TERMUX_PREFIX@/opt`            |

Check configuration templates, helper scripts and dependencies for
fallback paths. Preserve user settings such as `XDG_CONFIG_DIRS` and fix
the Linux default, for example `/etc/xdg` becomes `@TERMUX_PREFIX@/etc/xdg`.
Avoid shared storage as a default since users may lack access. Keep app
data out of `$HOME/storage`. Running `termux-setup-storage` can replace
that directory.

If a program needs a default editor, respect the user's `$EDITOR`. When it
is unset, use `@TERMUX_PREFIX@/bin/editor` in the patch so Termux can choose
the installed default editor.

## Placeholders in patch files

`termux_step_patch_package.sh` runs every `*.patch` file in the package folder
through `sed` before applying it with `patch -p1`. It also selects `.patch32`
or `.patch64` for the target width. It applies `.patch.debug` only for debug
builds and `.patch.ondevice` only for builds on the device. Check the
[patch step](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_patch_package.sh)
for the order and the placeholders it replaces.

| Placeholder                      | Becomes                                         |
| -------------------------------- | ----------------------------------------------- |
| `@TERMUX_PREFIX@`                | `$TERMUX_PREFIX`                                |
| `@TERMUX_HOME@`                  | `$TERMUX_ANDROID_HOME`                          |
| `@TERMUX_BASE_DIR@`              | `$TERMUX_BASE_DIR`                              |
| `@TERMUX_CACHE_DIR@`             | `$TERMUX_CACHE_DIR`                             |
| `@TERMUX_APP_PACKAGE@`           | `com.termux` (or the fork's package name)       |
| `@TERMUX_PREFIX_CLASSICAL@`      | the Bionic prefix when building a glibc package |
| `@TERMUX_ENV__S_TERMUX@`         | `TERMUX__` environment variable prefix          |
| `@TERMUX_ENV__S_TERMUX_APP@`     | `TERMUX_APP__`                                  |
| `@TERMUX_ENV__S_TERMUX_API_APP@` | `TERMUX_API_APP__`                              |
| `@TERMUX_ENV__S_TERMUX_ROOTFS@`  | `TERMUX_ROOTFS__`                               |
| `@TERMUX_ENV__S_TERMUX_EXEC@`    | `TERMUX_EXEC__`                                 |

## Generated scripts

The builder does not expand patch placeholders in a shell here-document
in `build.sh`. Use shell variables such as `$TERMUX_PREFIX` where the shell
expands them, or replace the placeholders explicitly.

For launchers and [service scripts](build-variables.md#package-build-script-variables-buildsh),
expand builder paths such as `$TERMUX_PREFIX` during the build. Leave
`$HOME` and `"$@"` for the installed script. For example, in an unquoted
here-document, write `exec "$TERMUX_PREFIX/lib/foo/foo" "\$@"`.
Use `<<-` with tabs to indent the body. When moving the body into a
standalone script, remove escapes that only delayed shell expansion.
Check the result for host paths and unexpanded build variables.

## Applying `.diff` files manually

For custom placeholders or a patch that must run at a specific build step,
[generate the patch](patch-workflow.md#generate-and-copy-the-patch) and
copy it to the package directory with a `.diff` extension. The normal patch
step skips these files. Expand the placeholders and apply the patch in
the appropriate `build.sh` function. Pipe substitutions into `patch`
so the checked-in file stays unchanged.

This example expands the target [Android API level](build-variables.md#package-build-script-variables-buildsh)
and prefix. Replace `foo.diff` with the generated filename.

```bash
sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
    -e "s|@TERMUX_PKG_API_LEVEL@|${TERMUX_PKG_API_LEVEL}|g" \
    "$TERMUX_PKG_BUILDER_DIR/foo.diff" \
    | patch --silent -p1 -d "$TERMUX_PKG_SRCDIR"
```

For a language runtime's API version, use the version from the target
build. For `@TERMUX_PYTHON_HOME@`, use the
[Python library directory](build-variables.md#reserved-internal-variables).
Append `/site-packages` only for modules installed there.

Apply patches once the files exist and before the build reads them.
For example, if `termux_step_post_get_source` vendors dependencies into
the source tree, apply the patches there after vendoring. Check that
each patch path matches the directory layout after `-p1` strips the
first component.

```bash
for patch_file in "$TERMUX_PKG_BUILDER_DIR"/*.vendor.diff; do
    [ -f "$patch_file" ] || continue
    patch --silent -p1 -d "$TERMUX_PKG_SRCDIR" < "$patch_file"
done
```

## Python paths

The builder normally fixes installed shebangs such as
`#!/usr/bin/env python3`. Check the [shebang settings](build-variables.md#package-build-script-variables-buildsh)
before patching them. The builder does not fix paths inside Python code.
Use a regular patch for standard placeholders.
