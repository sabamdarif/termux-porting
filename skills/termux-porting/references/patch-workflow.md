# Create and update patches

Use this workflow for every source fix, including fixes during updates.
Make one patch per problem. One fix can touch several files. Follow
[Git permissions](pr-checklist.md#git-permissions) in both the source
repo and the package fork. Generating a patch needs no commit or push.

## Prepare the source repo

Work in the source directory for the exact upstream release. If it is
a fresh archive outside any repo, run `git init` there. Leave it without
an initial commit. For an existing repo, check `git status --short` and
keep the user's changes separate.

Before editing, save the original files for this fix in a temporary Git
index. This records their current contents without changing the user's
staging area. Run the commands from the source root. Replace
`src/Makefile` with all existing files you plan to change or delete.

```sh
tmp=$(mktemp -d) || exit 1
GIT_INDEX_FILE="$tmp/index" git add -- src/Makefile
```

Keep the same temporary index path for the next step. If your shell
changes, use the actual path again. For a new file, use
`GIT_INDEX_FILE="$tmp/index" git add -N -- path/to/new-file` after
creating it. Start a fresh temporary index for each fix, including when
two fixes touch the same file.

## Write one fix

Find the cause first. Search the source for the failing symbol, path or
message. Read the code that uses it. Check similar Termux packages and
[common problems](porting-problems.md) if the cause is unclear.

- Check the release archive, the build dependencies and upstream options
  before patching. Supply a missing generator or module when possible.
  Verify the failing code runs with the chosen options. Avoid adding
  switches the build never sets or replacing an entire upstream build file.
  [KPatience review](https://github.com/termux/termux-packages/pull/30055#discussion_r3369544110)
- For a fix from another distribution, check its current patch series
  against this release. Keep the order of dependent fixes. Record the
  original author and source URL for each borrowed patch in its description.
  Keep Termux-specific changes separate.
  [Series review](https://github.com/termux/termux-packages/pull/26949#discussion_r2446627981)
  and [attribution](https://github.com/termux/termux-packages/pull/33273#issuecomment-7056786329)
- Change only the lines needed for the fix. Leave unrelated formatting
  and existing comments alone. Do not add comments above, beside or below
  the change to explain it.
- Keep Linux behavior working. Use `__ANDROID__` for Android differences and
  `__BIONIC__` for Bionic differences where needed. Disable an unsupported
  feature only after checking what depends on it. Replace a whole component
  only if smaller fixes would be impractical to maintain.
- Use [Termux placeholders](termux-paths.md#placeholders-in-patch-files) for
  paths. Do not hardcode `com.termux`.
  [Path review](https://github.com/termux/termux-packages/pull/31636#discussion_r4000899020)
- Use a short subject for the patch filename. Leave the description empty
  if the fix is clear. Otherwise explain what fails and why the fix works.
  For a backport, include the upstream URL and author credit.
  [Backport example](https://github.com/termux/termux-packages/pull/31682#discussion_r4019730297)

## Generate and copy the patch

Replace `/path/to/termux-porting` below with the absolute directory that
contains the [SKILL.md](../SKILL.md) you loaded. Keep the source repo as
your working directory. Never use `$PWD` to locate the skill, look up
`savepatch` on `PATH`, or run it by name. If the [bundled script](../scripts/savepatch)
cannot run, report its path and the error. Do not fall back to another copy.

After editing, review the diff against the temporary index. Pass a subject
and an optional description to `--worktree`. Keep `GIT_INDEX_FILE` on
each command so other edits stay out of the patch.

```sh
GIT_INDEX_FILE="$tmp/index" git diff
GIT_INDEX_FILE="$tmp/index" "/path/to/termux-porting/scripts/savepatch" \
  --worktree "Fix glob on Bionic" "Bionic lacks glob(), so link libandroid-glob."
```

If the fix is already committed in the source repo, you can pass its
commit hash instead of `--worktree` and the text. The script reads the
subject and body from that commit. Never commit just to generate a patch.

The script writes to `patches/` in the current directory. If upstream
uses that directory, run the script from a separate directory inside the
source repo and adjust the copy path. It uses the next number after the
highest `NNNN-*.patch` there. With an empty output directory, the example
produces `patches/0001-fix-glob-on-bionic.patch`.

Read the file before copying it. With no body, it starts at `--- a/...`
for an existing file. With a body, it looks like this.

```diff
Bionic lacks glob(), so link libandroid-glob.

--- a/src/Makefile
+++ b/src/Makefile
@@ -1 +1 @@
-LDLIBS = -lm
+LDLIBS = -lm -landroid-glob
```

Use a plain unified diff. Do not use `git format-patch`. Leave out email
headers, file timestamps, statistics, `diff --git` and `index` lines, and the Git version
footer. If an added line only explains the fix, remove it from the source
and regenerate the patch against the same temporary index. Never strip
lines from a generated patch.

If a change cannot be saved as a plain text diff, handle it in the
recipe. For example, set executable permissions during installation.

Create the package directory if needed. Copy the patch there. Once you
have verified it, remove only the temporary index you created for this fix.

```sh
cp patches/0001-fix-glob-on-bionic.patch ../termux-packages/packages/foo/
rm "${tmp:?}/index" && rmdir "$tmp"
```

Termux applies ordinary patches in filename order with `patch -p1`.
Check the order against existing files in the destination. Keep numbered
patches consecutive, including after you drop a patch. If parallel
versions deliberately share patch numbers, preserve the correspondence
and check both series.
[Numbering review](https://github.com/termux/termux-packages/pull/32312#discussion_r4187851577)
and [parallel versions](https://github.com/termux/termux-packages/pull/28486#discussion_r2814208796)

Before linking to a patch in another package, check whether both projects
update the same code together. If they update separately, a change in one
can break the other. Check both packages when changing a shared patch.
[Thunderbird discussion](https://github.com/termux/termux-packages/pull/31806#discussion_r4086674327)

For files that appear later in the build, follow the
[manual patch instructions](termux-paths.md#applying-diff-files-manually).

## Replace an existing patch

1. Start with a clean copy of the target release. Apply the earlier patches
   in order. Drop fixes already present upstream.
2. [Save the original files](#prepare-the-source-repo) before applying the
   patch you want to replace. Apply the old fix where it still fits, then
   correct the source. Keep placeholders intact when preparing the patch.
3. [Generate the replacement](#generate-and-copy-the-patch) against that
   temporary index. Keep the old patch's position in the series. Replace
   the old file instead of adding another patch to undo it.
4. Verify the full series on a clean copy. Account for
   [placeholder replacement](termux-paths.md) and any manual steps.
   Leave the package changes uncommitted unless the user asks to commit.
