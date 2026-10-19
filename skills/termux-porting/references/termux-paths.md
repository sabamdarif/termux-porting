# Termux Paths Reference

Termux has no FHS. Everything lives under one app-private root, so every
hardcoded Linux path in upstream source is wrong. Hardcoded paths are the most
common porting breakage, and many fail only at runtime.

## Real paths

From `scripts/properties.sh` in termux-packages:

| Variable                   | Value                              |
| -------------------------- | ---------------------------------- |
| `TERMUX_PREFIX`            | `/data/data/com.termux/files/usr`  |
| `TERMUX_HOME`              | `/data/data/com.termux/files/home` |
| `TERMUX_BASE_DIR` (rootfs) | `/data/data/com.termux/files`      |
| `TERMUX_CACHE_DIR`         | `/data/data/com.termux/cache`      |

Forks of the Termux app replace `com.termux` with their own package name. Never
hardcode the absolute paths above in a patch; use the placeholders below so the
patch works on forks too.

## Linux to Termux mapping

| Linux              | Termux                           |
| ------------------ | -------------------------------- |
| `/usr`             | `@TERMUX_PREFIX@`                |
| `/etc`             | `@TERMUX_PREFIX@/etc`            |
| `/var`             | `@TERMUX_PREFIX@/var`            |
| `/tmp`             | `@TERMUX_PREFIX@/tmp`            |
| `/home`            | `@TERMUX_HOME@`                  |
| `/bin`, `/usr/bin` | `@TERMUX_PREFIX@/bin`            |
| `/lib`, `/lib64`   | `@TERMUX_PREFIX@/lib` (no lib64) |
| `/opt`             | `@TERMUX_PREFIX@/opt`            |

## Placeholders in `*.patch` files

`termux_step_patch_package.sh` runs every `*.patch` file in the package folder
through `sed` before applying it with `patch -p1`. Placeholders it substitutes:

| Placeholder                      | Becomes                                         |
| -------------------------------- | ----------------------------------------------- |
| `@TERMUX_PREFIX@`                | `$TERMUX_PREFIX`                                |
| `@TERMUX_HOME@`                  | `$TERMUX_HOME`                                  |
| `@TERMUX_BASE_DIR@`              | `$TERMUX_BASE_DIR`                              |
| `@TERMUX_CACHE_DIR@`             | `$TERMUX_CACHE_DIR`                             |
| `@TERMUX_APP_PACKAGE@`           | `com.termux` (or the fork's package name)       |
| `@TERMUX_PREFIX_CLASSICAL@`      | the Bionic prefix when building a glibc package |
| `@TERMUX_ENV__S_TERMUX@`         | `TERMUX__` env scope prefix                     |
| `@TERMUX_ENV__S_TERMUX_APP@`     | `TERMUX_APP__`                                  |
| `@TERMUX_ENV__S_TERMUX_API_APP@` | `TERMUX_API_APP__`                              |
| `@TERMUX_ENV__S_TERMUX_ROOTFS@`  | `TERMUX_ROOTFS__`                               |
| `@TERMUX_ENV__S_TERMUX_EXEC@`    | `TERMUX_EXEC__`                                 |

Patches apply in sorted order. Arch- and build-specific suffixes also apply:
`*.patch32`, `*.patch64`, `*.patch.debug`, `*.patch.ondevice`. A patch that
fails to apply fails the build.

## The `.diff` exception

Substitution runs only on `*.patch` files. A file with any other extension, for
example `.diff`, is skipped by `termux_step_patch_package`, so the package's
`build.sh` substitutes and applies it by hand. Use this when a path needs a
placeholder the build system does not substitute, or when you must control when
the patch applies.

`packages/ruby/tool-rbinstall.rb.diff` needs the Ruby API version, which is not
a standard placeholder:

```bash
sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
    -e "s|@RUBY_API_VERSION@|${_RUBY_API_VERSION}|g" \
    $TERMUX_PKG_BUILDER_DIR/tool-rbinstall.rb.diff \
    | patch --silent -p1
```

`packages/python/hardcode-android-api-level.diff` uses a custom
`@TERMUX_PKG_API_LEVEL@` placeholder, applied in `termux_step_post_get_source`.
`x11-packages/zed/` loops over `*.vendor.diff` files in its `build.sh` the same
way.

Python apps that need `@TERMUX_PYTHON_HOME@` (the versioned
`lib/python3.x/site-packages` path) must use a `.diff`, since
`termux_step_patch_package` does not substitute it. Worked example,
`x11-packages/cinnamon/fix-user-paths.diff` applied in
`termux_step_pre_configure`:

```bash
patch="$TERMUX_PKG_BUILDER_DIR/fix-user-paths.diff"
echo "Applying patch: $(basename "$patch")"
test -f "$patch" && sed \
    -e "s%\@TERMUX_PREFIX\@%${TERMUX_PREFIX}%g" \
    -e "s%\@TERMUX_PYTHON_HOME\@%${TERMUX_PYTHON_HOME}%g" \
    "$patch" | patch --silent -p1 -d"$TERMUX_PKG_SRCDIR"
```

## Python paths

`termux_step_massage.sh` rewrites shebang lines (`#!.../bin/...`) to the prefix
automatically after install, so `#!/usr/bin/env python3` needs no patch. Opt out
with `TERMUX_PKG_NO_SHEBANG_FIX` or per-file with
`TERMUX_PKG_NO_SHEBANG_FIX_FILES`.

Hardcoded paths inside Python code are not shebangs and get no automatic fix.
Patch them with a normal `.patch` using `@TERMUX_PREFIX@`, or use a `.diff` with
a manual `sed` in `build.sh` as above.
