# Termux paths and placeholders

Android does not use the standard Linux filesystem layout (FHS). Termux installs everything inside the app's private data directory. Hardcoded Linux paths like `/usr`, `/etc`, or `/tmp` often compile fine but fail at runtime, so always check upstream source files for them.

## Real Termux paths

These default paths come from `scripts/properties.sh` in `termux-packages/`:

| Variable                   | Default path                       |
| -------------------------- | ---------------------------------- |
| `TERMUX_PREFIX`            | `/data/data/com.termux/files/usr`  |
| `TERMUX_HOME`              | `/data/data/com.termux/files/home` |
| `TERMUX_BASE_DIR` (rootfs) | `/data/data/com.termux/files`      |
| `TERMUX_CACHE_DIR`         | `/data/data/com.termux/cache`      |

Termux forks replace `com.termux` with their own Android package name. Always use placeholders in patch files (and `$TERMUX_*` variables in `build.sh`) instead of hardcoding `/data/data/com.termux/...`.

## Linux to Termux path mapping

| Standard Linux path  | Termux patch placeholder                      |
| -------------------- | --------------------------------------------- |
| `/usr`               | `@TERMUX_PREFIX@`                             |
| `/usr/local`         | `@TERMUX_PREFIX@`                             |
| `/etc`               | `@TERMUX_PREFIX@/etc`                         |
| `/var`               | `@TERMUX_PREFIX@/var`                         |
| `/tmp`               | `@TERMUX_PREFIX@/tmp`                         |
| `/home`              | `@TERMUX_HOME@`                               |
| `/bin`, `/usr/bin`   | `@TERMUX_PREFIX@/bin`                         |
| `/sbin`, `/usr/sbin` | `@TERMUX_PREFIX@/bin`                         |
| `/lib`, `/lib64`     | `@TERMUX_PREFIX@/lib` (Termux has no `lib64`) |
| `/run`               | `@TERMUX_PREFIX@/var/run`                     |
| `/opt`               | `@TERMUX_PREFIX@/opt`                         |

Common path edge cases to check:

- **Fallback defaults.** Check config templates, helper scripts, and libraries for fallback paths. Keep user environment overrides (like `XDG_CONFIG_DIRS`) working, and fix only the Linux default (for example, `/etc/xdg` becomes `@TERMUX_PREFIX@/etc/xdg`).
- **Shared storage.** Do not store app config or data under `$HOME/storage` by default. Users may not have granted storage permission, and running `termux-setup-storage` can recreate that directory.
- **Default editor.** Respect `$EDITOR` when set. If unset, fall back to `@TERMUX_PREFIX@/bin/editor` so Termux's configured default editor runs.

## Placeholders in patch files

Before applying each `*.patch` file with `patch -p1`, `termux_step_patch_package.sh` runs `sed` over it to expand Termux placeholders. It also applies `.patch32` or `.patch64` by pointer width, `.patch.debug` only on debug builds, and `.patch.ondevice` only on device builds. Check [termux_step_patch_package.sh](https://github.com/termux/termux-packages/blob/master/scripts/build/termux_step_patch_package.sh) in the local checkout for the exact order and list.

| Placeholder                      | Expanded value                              |
| -------------------------------- | ------------------------------------------- |
| `@TERMUX_PREFIX@`                | `$TERMUX_PREFIX`                            |
| `@TERMUX_HOME@`                  | `$TERMUX_ANDROID_HOME`                      |
| `@TERMUX_BASE_DIR@`              | `$TERMUX_BASE_DIR`                          |
| `@TERMUX_CACHE_DIR@`             | `$TERMUX_CACHE_DIR`                         |
| `@TERMUX_APP_PACKAGE@`           | `com.termux` (or the fork's package name)   |
| `@TERMUX_PREFIX_CLASSICAL@`      | Bionic prefix when building a glibc package |
| `@TERMUX_ENV__S_TERMUX@`         | `TERMUX__` environment variable prefix      |
| `@TERMUX_ENV__S_TERMUX_APP@`     | `TERMUX_APP__`                              |
| `@TERMUX_ENV__S_TERMUX_API_APP@` | `TERMUX_API_APP__`                          |
| `@TERMUX_ENV__S_TERMUX_ROOTFS@`  | `TERMUX_ROOTFS__`                           |
| `@TERMUX_ENV__S_TERMUX_EXEC@`    | `TERMUX_EXEC__`                             |

## Generated scripts

The builder does **not** expand `@TERMUX_*@` placeholders inside `build.sh` here-documents or standalone script files.

- In an unquoted here-document inside `build.sh`, expand build-time paths (`$TERMUX_PREFIX`) immediately, and escape runtime variables (`\$HOME`, `"\$@"`) so they survive into the installed script:
  `exec "$TERMUX_PREFIX/lib/foo/foo" "\$@"`
- Use `<<-` with leading tabs if you want to indent the here-document body cleanly.
- If you later move a here-document into a standalone script file (or use a quoted `<<'EOF'`), remove the backslashes that delayed expansion and substitute `@TERMUX_PREFIX@` explicitly with `sed` during installation.
- Always inspect the generated script to verify it has no Linux host paths and no unexpanded placeholders or variables.

## Applying `.diff` files manually

Use a `.diff` file instead of `.patch` when a patch needs custom placeholders (such as `@TERMUX_PKG_API_LEVEL@` or `@TERMUX_PYTHON_HOME@`) or must apply after a later step (such as vendoring dependencies). The normal patch step ignores `.diff` files.

1. [Generate the patch with `scripts/savepatch`](patch-workflow.md#generate-and-copy-the-patch), then copy it into the package directory with a `.diff` extension.
2. Pipe `sed` into `patch` inside the right `build.sh` hook so the checked-in `.diff` file stays untouched:

```bash
sed -e "s|@TERMUX_PREFIX@|${TERMUX_PREFIX}|g" \
	-e "s|@TERMUX_PKG_API_LEVEL@|${TERMUX_PKG_API_LEVEL}|g" \
	"$TERMUX_PKG_BUILDER_DIR/foo.diff" \
	| patch --silent -p1 -d "$TERMUX_PKG_SRCDIR"
```

- For `@TERMUX_PYTHON_HOME@`, substitute [`$TERMUX_PYTHON_HOME`](build-variables.md#reserved-internal-variables). Append `/site-packages` only when referencing installed site-packages modules.
- For vendored dependencies (such as Rust crates vendored in `termux_step_post_get_source`), apply the `.diff` files right after vendoring and before compilation, checking that `-p1` matches the directory depth:

```bash
for patch_file in "$TERMUX_PKG_BUILDER_DIR"/*.vendor.diff; do
	[ -f "$patch_file" ] || continue
	patch --silent -p1 -d "$TERMUX_PKG_SRCDIR" < "$patch_file"
done
```

## Python paths

The builder automatically rewrites installed script shebangs (like `#!/usr/bin/env python3`) unless disabled via [`TERMUX_PKG_NO_SHEBANG_FIX`](build-variables.md#packaging-cleanup-and-check-variables), so do not patch shebangs unnecessarily. The builder does **not** rewrite hardcoded Linux paths inside Python source code; fix those with a normal `.patch` file using `@TERMUX_PREFIX@`.
