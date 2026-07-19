# Patch Workflow Reference

## One Patch Per Problem

**Never bundle unrelated changes into one file.**
Split patches by their purpose, for example:

| Patch file | What it fixes |
|---|---|
| `0001-fix-glob-for-android.patch` | Link against `libandroid-glob` |
| `0002-disable-udev.patch` | Make udev optional via build flag |
| `0003-fix-hardcoded-paths.patch` | Replace `/usr`, `/etc`, `/tmp` with `@TERMUX_PREFIX@` |
| `0004-disable-systemd.patch` | Guard systemd includes behind `HAVE_SYSTEMD` |

This makes each patch self-contained — when upgrading to a new upstream version, you can
apply, skip, or update each patch independently without untangling unrelated changes.

---

## Patch Format — Unified Diff

```
--- a/path/to/file.c
+++ b/path/to/file.c
@@ -N,M +N,M @@
 context line
-removed line
+added line
 context line
```

---

## How to Create a Patch — Strict Workflow

`savepatch` is a small bash helper bundled with this skill at `scripts/savepatch`.
It takes a git commit hash, derives a numbered filename from the commit subject,
and writes the patch to a `patches/` folder. Install it once:
```bash
cp /path/to/termux-porting/scripts/savepatch ~/.local/bin/savepatch
chmod +x ~/.local/bin/savepatch
```

### Step-by-step

1. Make your changes inside the **package source directory** (never inside `termux-packages/`)
2. Stage and commit only the files for this one fix:
   ```bash
   git add path/to/changed/file.c
   git commit -m "termux: fix glob for android bionic"
   ```
3. Run `savepatch` with that commit hash:
   ```bash
   savepatch $(git rev-parse HEAD)
   # → writes patches/0001-termux-fix-glob-for-android-bionic.patch
   ```
4. **Copy** (do not move) the patch into the termux-packages folder:
   ```bash
   cp patches/0001-termux-fix-glob-for-android-bionic.patch \
      ../termux-packages/x11-packages/<pkgname>/
   ```
5. **Do not discard or reset your changes after committing.** The next fix must be
   committed on top of the previous one. If two patches touch the same file or nearby
   lines, the second patch's context lines must reflect the already-patched state —
   otherwise `git apply` will fail when applying both patches in sequence.

Repeat steps 1–5 for every separate fix. Each commit builds on the last.

---

## Commit Message Conventions

Good commit message prefixes:
- `fix ...` for Bionic/Android compat fixes
- `disable ...` for features being turned off
- `termux: replace hardcoded paths` for path patches (if it really really termux specific)

---

## Patching Rules

1. Make the fewest changes necessary — do not refactor
2. Never break existing logic or features that work on Linux
3. Wrap Android-specific code in `#ifdef __ANDROID__` or `#ifdef __BIONIC__` blocks
4. Only create a Termux-specific reimplementation if the changes would be so massive
   that future version upgrades become impractical
5. Don't indent unnecessarily — extra whitespace creates noise in patch context lines
6. Disable features that are impossible on Android rather than trying to emulate them,
   *unless* that feature is required by other components
