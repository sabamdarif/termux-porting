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
Avoid shared storage as a default since users may lack access.
[XDG review](https://github.com/termux/termux-packages/pull/12092#discussion_r979215889)
and [storage review](https://github.com/termux/termux-packages/pull/16129#discussion_r1164270306)

If a program needs a default editor, respect the user's `$EDITOR`. When it
is unset, use `@TERMUX_PREFIX@/bin/editor` in the patch so Termux can choose
the installed default editor.
[Espanso review](https://github.com/termux/termux-packages/pull/33842#discussion_r4813148181)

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
[Here-document review](https://github.com/termux/termux-packages/pull/30664#discussion_r3630245147)

For launchers and [service scripts](build-variables.md#package-build-script-variables-buildsh),
expand builder paths such as `$TERMUX_PREFIX` during the build. Leave
`$HOME` and `"$@"` for the installed script. For example, in an unquoted
here-document, write `exec "$TERMUX_PREFIX/lib/foo/foo" "\$@"`.
Use `<<-` with tabs to indent the body. When moving the body into a
standalone script, remove escapes that only delayed shell expansion.
Check the result for host paths and unexpanded build variables.
[Launcher and service review](https://github.com/termux/termux-packages/pull/23166#discussion_r1977892239)
and [standalone scripts](https://github.com/termux/termux-packages/pull/20579#discussion_r1645520965)

## Applying `.diff` files manually

For custom placeholders or a patch that must run at a specific build step,
[generate the patch](patch-workflow.md#generate-and-copy-the-patch) and
copy it to the package directory with a `.diff` extension. The normal patch
step skips these files. Expand the placeholders and apply the patch in
the appropriate `build.sh` function. Pipe substitutions into `patch`
so the checked-in file stays unchanged.
[Lua language server review](https://github.com/termux/termux-packages/pull/7869#discussion_r737786464)

`packages/ruby/tool-rbinstall.rb.diff` needs the Ruby API version, which has no standard placeholder.

```bash
sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
	-e "s|@RUBY_API_VERSION@|${_RUBY_API_VERSION}|g" \
	"$TERMUX_PKG_BUILDER_DIR/tool-rbinstall.rb.diff" \
	| patch --silent -p1
```

`packages/python/hardcode-android-api-level.diff` uses a custom
`@TERMUX_PKG_API_LEVEL@` placeholder. Its build script applies the patch in
`termux_step_post_get_source`.
`x11-packages/zed/` loops over `*.vendor.diff` files in its `build.sh` the same
way.

The patch step does not expand `@TERMUX_PYTHON_HOME@`. Replace it with
the [Python library directory](build-variables.md#reserved-internal-variables).
Append `/site-packages` only for modules installed there. For example, `x11-packages/cinnamon/build.sh` applies
`fix-user-paths.diff` in `termux_step_pre_configure`.

```bash
patch="$TERMUX_PKG_BUILDER_DIR/fix-user-paths.diff"
echo "Applying patch: $(basename "$patch")"
test -f "$patch" && sed \
	-e "s%\@TERMUX_PREFIX\@%${TERMUX_PREFIX}%g" \
	-e "s%\@TERMUX_PYTHON_HOME\@%${TERMUX_PYTHON_HOME}%g" \
	"$patch" | patch --silent -p1 -d"$TERMUX_PKG_SRCDIR"
```

## Python paths

The builder normally fixes installed shebangs such as
`#!/usr/bin/env python3`. Check the [shebang settings](build-variables.md#package-build-script-variables-buildsh)
before patching them. The builder does not fix paths inside Python code.
Use a regular patch for standard placeholders.
