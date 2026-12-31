# Patch workflow

Use this workflow for every upstream source change, both in new ports and in package updates. Keep one patch per logical problem (one patch may edit multiple files). Follow [Git permissions](pr-checklist.md#git-permissions) in both the source repo and `termux-packages/`. Generating patches requires no commits or pushes.

## Prepare the source repo

Work inside the extracted source directory for the exact upstream release.

1. If the directory came from a tarball and is not a Git repository yet, run `git init` in the source root. Do **not** make an initial commit.
2. If it is already a Git repository, run `git status --short` first and keep any existing user edits separate.
3. Before editing any file for a fix, record the unmodified original files in a temporary Git index. This lets `git diff` isolate only your current fix without touching the user's Git staging area:

```sh
tmp=$(mktemp -d) || exit 1
GIT_INDEX_FILE="$tmp/index" git add -- src/Makefile
```

- Replace `src/Makefile` with every existing file you plan to edit or delete for this fix.
- Reuse the exact same `$tmp/index` path when generating the patch.
- If your fix adds a brand-new file, create the file and mark it as intent-to-add in the temporary index:
  `GIT_INDEX_FILE="$tmp/index" git add -N -- path/to/new-file`
- Start a fresh temporary index for each separate patch, even if two patches edit the same file.

## Write one fix

Find the root cause before editing source code. Search for the failing symbol, path, or message, read the surrounding code, and check [Common problems](porting-problems.md) or similar Termux recipes when unsure.

- **Avoid unnecessary patches.** Check whether a missing build dependency, upstream configure flag, or generator solves the problem without patching source files. Avoid adding flags the build never uses or rewriting whole upstream build files.
- **Borrowed patches.** If adapting a patch from upstream or an official Linux distribution, verify it against the exact target release and keep dependent patches in order. Credit the original author and upstream URL in the patch description. Keep Termux-specific fixes in separate patches.
- **Keep diffs minimal and comment-free.** Change only the lines needed for the fix. Leave unrelated formatting and comments untouched. Do **not** add comments in source code to explain why you made the patch; put that explanation in the patch description instead.
- **Keep upstream Linux builds working.** Guard Android-specific changes with `#ifdef __ANDROID__` and Bionic-specific changes with `#ifdef __BIONIC__` when appropriate. Check what depends on a feature before disabling it.
- **Use Termux placeholders.** Never hardcode `com.termux`; use [patch placeholders](termux-paths.md#placeholders-in-patch-files) such as `@TERMUX_PREFIX@`.
- **Pick a clear subject and optional body.** Use a short subject for the filename. Leave the description empty if the diff is self-explanatory; otherwise explain what breaks and why the fix works (plus upstream credit for backports).

## Generate and copy the patch

Run this skill's bundled [scripts/savepatch](../scripts/savepatch) by its **absolute path** (resolved from the directory containing the `SKILL.md` you loaded), while keeping the source repo root as your current working directory.

- Never use `$PWD` to locate the skill directory.
- Never look up `savepatch` on `PATH` or run it by bare name.
- If the bundled script is missing or fails to run, report its exact path and error and stop. Never fall back to a different copy.

Review the diff against the temporary index, then generate the patch with `--worktree`:

```sh
GIT_INDEX_FILE="$tmp/index" git diff
GIT_INDEX_FILE="$tmp/index" "/path/to/termux-porting/scripts/savepatch" \
  --worktree "Fix glob on Bionic" "Bionic lacks glob(), so link libandroid-glob."
```

- If the fix is already an existing commit in the source repo, you may pass its commit hash instead of `--worktree SUBJECT [BODY]` (`savepatch` reads the subject and body from that commit). Never create a commit just to run `savepatch`.
- `savepatch` writes to `patches/NNNN-<slug>.patch` in the current directory, incrementing from the highest existing `NNNN-*.patch` number (for example `patches/0001-fix-glob-on-bionic.patch`). If upstream already has a `patches/` folder, run `savepatch` from a separate scratch subdirectory inside the repo and adjust the copy path.
- `savepatch` outputs a plain unified diff without `git format-patch` email headers, timestamps, diffstat, `diff --git` lines, `index` lines, or Git version footers.

Read the generated patch before copying it. With a description, it looks like this (without a description, it starts directly at `--- a/...`):

```diff
Bionic lacks glob(), so link libandroid-glob.

--- a/src/Makefile
+++ b/src/Makefile
@@ -1 +1 @@
-LDLIBS = -lm
+LDLIBS = -lm -landroid-glob
```

- **Never edit a generated `.patch` file by hand.** If you spot an unwanted line or comment, fix the source file and regenerate the patch against the same temporary index.
- If a change cannot be represented as a plain text diff (for example, executable mode bits or symlinks), handle it in `build.sh` instead (`savepatch` intentionally rejects mode changes and symlinks).

Copy the verified patch into the package directory and remove only your temporary index:

```sh
cp patches/0001-fix-glob-on-bionic.patch ../termux-packages/packages/foo/
rm "${tmp:?}/index" && rmdir "$tmp"
```

Check patch ordering in the package directory:

- Termux applies `*.patch` files in alphabetical filename order with `patch -p1`.
- Keep numbered prefixes consecutive (`0001-`, `0002-`, `0003-`), including after dropping an obsolete patch (unless parallel versioned packages deliberately keep matching patch numbers).
- Before symlinking a patch from another package, verify both packages always update together. Changing a shared patch can break the other package.
- For patches that need custom placeholders or run after a later build step, see [Applying `.diff` files manually](termux-paths.md#applying-diff-files-manually).

## Replace an existing patch

1. Start from a clean copy of the new target release and apply any earlier patches in order. Drop fixes already merged upstream.
2. [Record the unmodified files](#prepare-the-source-repo) in a fresh temporary index before applying the old patch you are replacing.
3. Apply what still fits from the old patch, fix any remaining rejects or new issues in the source, and keep `@TERMUX_*@` placeholders intact.
4. [Generate the replacement patch](#generate-and-copy-the-patch) against that temporary index. Replace the old patch in its original position rather than adding a second patch to undo it.
5. Verify the full patch series applies cleanly in order on a fresh copy of the release (accounting for [placeholder expansion](termux-paths.md) and any manual `.diff` steps). Leave changes in `termux-packages/` uncommitted unless asked to commit.
