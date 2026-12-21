# Create and update patches

Use this workflow for every source fix, including fixes during updates.
Keep one source commit and one patch per problem. One fix can touch several
files. Keep unrelated fixes separate so a future update can drop just one.

## Prepare the source repo

Work in the source directory for the exact upstream release. For a fresh
archive, start a local history before you edit anything. Keep all upstream
files, including any files already in `patches/`.

```sh
git init
git add -A
git commit -m orig
```

For an existing Git repo, keep its history and check the release with
`git log -1`. Check `git status --short` for unrelated edits.

`savepatch` writes to `patches/` in the current directory. Run it at the
source root. If upstream uses that directory, run it from a separate
ignored directory inside the repo and adjust the copy path. For example,
use `.local-patches/` as the working directory and ignore `/.local-patches/`.

For a source tree without an upstream `patches/` directory, keep generated
files out of commits with this local rule.

```sh
git check-ignore -q patches/0001-example.patch ||
  printf '/patches/\n' >> "$(git rev-parse --git-path info/exclude)"
```

## Write one fix

Find the cause first. Search the source for the failing symbol, path or
message. Read the code that uses it. Check similar Termux packages and
[common problems](porting-problems.md) if the cause is unclear.

- Change only the lines needed for the fix. Avoid unrelated formatting.
- Keep Linux behavior working. Use `__ANDROID__` for Android differences and
  `__BIONIC__` for Bionic differences where needed. Disable an unsupported
  feature only after checking what depends on it. Replace a whole component
  only if smaller fixes would be impractical to maintain.
- Use [Termux placeholders](termux-paths.md#placeholders-in-patch-files) for
  paths. Do not hardcode `com.termux`.
  [Path review](https://github.com/termux/termux-packages/pull/31636#discussion_r4000899020)
- Put the reason for the change in the commit message. Do not add explanation
  comments inside the changed code. If you adapted an upstream fix, include
  its URL and credit the author in the message.
  [Backport example](https://github.com/termux/termux-packages/pull/31682#discussion_r4019730297)

## Generate and copy the patch

Use the bundled [savepatch](../scripts/savepatch) script. If it is not
on your `PATH`, call it by its absolute path or install it once from the
skill directory.

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 scripts/savepatch "$HOME/.local/bin/savepatch"
```

In the source repo, replace the example names and paths with the real ones.

```sh
git add src/file.c
git diff --cached
git commit -m "Fix glob on Bionic" -m "Use libandroid-glob where libc lacks glob()."
savepatch HEAD
```

The script takes one commit. It creates `patches/` if needed and uses the
next number after the highest `NNNN-*.patch` there. It uses the commit subject
for the filename. It writes the full commit message above the Git diff.
Check the path it prints. With an empty output directory, this example gives
`patches/0001-fix-glob-on-bionic.patch`.

Create the package directory if needed. Copy the patch there and keep
the original and the source commit.

```sh
cp patches/0001-fix-glob-on-bionic.patch ../termux-packages/packages/foo/
```

Termux applies ordinary patches in filename order with `patch -p1`.
Check the order against existing files in the destination. Keep numbered
patches consecutive, including after you drop a patch.
[Numbering review](https://github.com/termux/termux-packages/pull/32312#discussion_r4187851577)

Before linking to a patch in another package, check whether both projects
update the same code together. If they update separately, a change in one
can break the other. Check both packages when changing a shared patch.
[Thunderbird discussion](https://github.com/termux/termux-packages/pull/31806#discussion_r4086674327)

For files that appear later in the build, follow the
[manual patch instructions](termux-paths.md#applying-diff-files-manually).

## Replace an existing patch

Fix the original source commit. If you only have patch files, recreate
the commits on the matching release. Apply and commit each patch in order.
Do not add a patch that undoes an earlier one.

1. For the latest local fix, stage the corrected files and use
   `git commit --amend`. For an earlier local fix, use `git rebase -i` on
   its parent, mark the commit for editing, amend it and continue the rebase.
2. If upstream changed, replay the fixes on the new release. For a local
   branch of fix commits, use `git rebase --onto NEW_BASE OLD_BASE` with
   the actual release commits. Drop fixes already present upstream.
3. Run `savepatch` on each changed commit in order. It assigns a new number.
   Rename the output to keep the intended order. Replace the old copy in
   the package directory and remove any stale copy with a different name.
4. Verify that the complete series applies in order to clean source. Account
   for [placeholder replacement](termux-paths.md) and any manual steps.
   Check that only the intended files changed.
