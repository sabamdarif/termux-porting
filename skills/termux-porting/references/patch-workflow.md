# Patch Workflow Reference

## Before Touching Any Code

1. **Understand the issue first.** Read the error/log until you can state the root cause in
   one sentence. No cause = no patch yet.
2. **Understand the codebase token-efficiently.** Don't read files blindly: grep first for
   symbols/paths/strings related to the issue, see where they're mentioned, then read only
   the relevant files.
3. **Verify `patches/` is git-ignored in the source repo.** `savepatch` writes its output to
   `patches/` inside the repo. If it isn't ignored, a later `git add -A` silently sweeps old
   generated patches into your next fix commit — and they end up _inside_ the new patch.
   Step 0 sets this up at init time; if missing, fix now: `echo "patches/" >> .gitignore`.
4. **Stuck?** Check [complex-packages.md](complex-packages.md) and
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
   The commit message (subject + body) becomes the patch description — the free text at the
   top of the `.patch` file, before the first `diff` line. That's the only place explanation
   belongs, so write the commit body well (see Diff Hygiene below).
4. **Copy** (not move) the patch into the package folder:
   ```bash
   cp patches/0001-*.patch ../termux-packages/x11-packages/<pkgname>/
   ```
5. Keep the commit — the next fix stacks on top so patch contexts stay valid in sequence.

## Diff Hygiene

- **Smallest possible diff.** Fewest lines that fix the issue. No refactors, no drive-by cleanup,
  no unnecessary re-indentation (whitespace noise pollutes context lines).
- **Never — truly never — a comment inside a patch hunk.** The classic slip: while fixing, you
  add an explanatory comment next to the changed line, commit it, and it's baked into the patch
  forever. Comments fix nothing, bloat the diff, and shift context lines so the patch breaks on
  upgrades. Every explanation goes in the **patch description** — the commit message body, which
  `savepatch` places as free text at the top of the `.patch` file. A correct patch looks like:

  ```
  Bionic's NetworkInformation never reports "Online" reliably; only the
  Disconnected state is trustworthy, so invert the check.
                                          ← all explanation lives up here
  diff --git a/discover/qml/DiscoverWindow.qml b/discover/qml/DiscoverWindow.qml
  --- a/discover/qml/DiscoverWindow.qml
  +++ b/discover/qml/DiscoverWindow.qml
  @@ -48,7 +48,7 @@ Kirigami.ApplicationWindow {
           }
  -        if (NetworkInformation.reachability !== NetworkInformation.Reachability.Online) {
  +        if (NetworkInformation.reachability === NetworkInformation.Reachability.Disconnected) {
               connectionDialog.open();
           }
       }
  ```

  Inside the hunk: only real code and untouched context lines. No `// why: ...`, no
  `# changed for Termux` — if you feel the urge to annotate, that text belongs in the
  commit message body before you commit.

- Never break logic that works on Linux; wrap Android-specific code in `#ifdef __ANDROID__` /
  `#ifdef __BIONIC__`.
- Disable features impossible on Android rather than emulating them, unless another component
  needs the feature.
- A Termux-specific reimplementation only when patching would be so massive that version
  upgrades become impractical.

## One Issue = One Commit = One Patch

| Patch                             | Fixes                          |
| --------------------------------- | ------------------------------ |
| `0001-fix-glob-for-android.patch` | link `libandroid-glob`         |
| `0002-disable-udev.patch`         | udev optional via flag         |
| `0003-fix-hardcoded-paths.patch`  | `/usr` etc → `@TERMUX_PREFIX@` |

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
