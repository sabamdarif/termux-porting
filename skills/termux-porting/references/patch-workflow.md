# Patch Workflow Reference

## Before Touching Any Code

1. **Understand the issue first.** Read the error/log until you can state the root cause in
   one sentence. No cause = no patch yet.
2. **Understand the codebase token-efficiently.** Don't read files blindly: grep first for
   symbols/paths/strings related to the issue, see where they're mentioned, then read only
   the relevant files.
3. **Stuck?** Check [complex-packages.md](complex-packages.md) and
   [porting-problems.md](porting-problems.md), or grep the `termux-packages/` folder for a
   keyword from the issue — another package likely hit it already.

## The Fix Loop

Every fix, in this order:

1. Edit in the **package source directory** (never inside `termux-packages/`).
2. Commit — all changes for this one issue in a single commit:
   ```bash
   git add path/to/changed/file.c
   git commit -m "fix glob for android bionic" -m "why: Bionic has no glob(); link libandroid-glob"
   ```
3. Generate the patch with `savepatch` (bundled at `scripts/savepatch`; install once:
   `cp scripts/savepatch ~/.local/bin/ && chmod +x ~/.local/bin/savepatch`):
   ```bash
   savepatch <commit-hash>
   # → patches/0001-fix-glob-for-android-bionic.patch
   ```
4. **Copy** (not move) the patch into the package folder:
   ```bash
   cp patches/0001-*.patch ../termux-packages/x11-packages/<pkgname>/
   ```
5. Keep the commit — the next fix stacks on top so patch contexts stay valid in sequence.

## Diff Hygiene

- **Smallest possible diff.** Fewest lines that fix the issue. No refactors, no drive-by cleanup,
  no unnecessary re-indentation (whitespace noise pollutes context lines).
- **No comments in the code diff.** Comments fix nothing and bloat the diff. All explanation
  goes in the patch description — i.e. the commit message body — where there's unlimited room.
- Never break logic that works on Linux; wrap Android-specific code in `#ifdef __ANDROID__` /
  `#ifdef __BIONIC__`.
- Disable features impossible on Android rather than emulating them, unless another component
  needs the feature.
- A Termux-specific reimplementation only when patching would be so massive that version
  upgrades become impractical.

## One Issue = One Commit = One Patch

| Patch | Fixes |
|---|---|
| `0001-fix-glob-for-android.patch` | link `libandroid-glob` |
| `0002-disable-udev.patch` | udev optional via flag |
| `0003-fix-hardcoded-paths.patch` | `/usr` etc → `@TERMUX_PREFIX@` |

Never:
- **Split one issue across several patches.** All changes for the same issue belong in the
  same commit, even across many files.
- **Bundle unrelated issues in one patch.** Each must be independently applicable/skippable
  on upgrades.
- **Fix a wrong old patch with a new patch.** If you learn patch N is wrong or insufficient,
  amend that commit and regenerate — never add a later patch that undoes or partially redoes it:
  ```bash
  # if it's the last commit:
  git add <files> && git commit --amend
  # if older: git rebase -i <commit>^  → mark "edit", change, git commit --amend, continue
  rm patches/000N-*.patch
  savepatch <amended-hash>   # rename result to keep the original 000N number/order
  cp patches/000N-*.patch ../termux-packages/<subdir>/<pkgname>/  # overwrite the stale copy
  ```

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

## Commit Message Conventions

- `fix ...` — Bionic/Android compat fixes
- `disable ...` — features turned off
- `termux: ...` — only for truly Termux-specific changes (e.g. path replacements)
