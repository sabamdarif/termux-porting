# Check a Termux pull request

Use this list for new ports, updates and fixes. Check the current
[contribution guide](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md)
and scripts in the user's checkout. If an old review conflicts with current
project rules, follow the current rules. A fix for one package can depend on
its build system or source version.

## Before a new port

Read the [packaging policy](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#packaging-policy).
Flag any problem before spending time on an upstream submission.

- Check that upstream is active and the license allows distribution. Termux
  rejects closed source, binary-only components and software under an end-user
  license agreement. Check with maintainers about other non-free terms.
- Check whether a language package manager such as `pip`, `npm` or `cargo`
  already installs it in Termux. Check for similar Termux packages. Explain
  what users gain, such as a GUI or a feature the other package lacks.
  For Python, check [both ways to install with pip](complex-packages.md#python-packages-from-pypi).
- For a library, name the package that needs it. For a package of 100 MiB
  or more, explain why it deserves an exception. Maintainers decide exceptions.
- Check the policy exclusions for destructive tools and privacy violations.
- Use `root-packages/` for packages that require root, permissive SELinux
  or custom firmware. Otherwise use `x11-packages/` for packages that
  require X11 or its GUI libraries, and `packages/` for the rest.

## Check the recipe

Use the [build variables](build-variables.md#package-build-script-variables-buildsh)
and [build functions](build-functions.md#build-steps-you-can-override)
that match the user's checkout.

- Use a source URL tied to the selected release. Check each checksum and
  license. Remove draft values. Use a license spelling accepted by
  [the linter](https://github.com/termux/termux-packages/blob/master/scripts/lint-packages.sh).
- List runtime dependencies in the package that uses them. Put tools or
  libraries used only during compilation in the build dependencies. Leave
  out standard tools the builder already provides, such as CMake and Ninja.
  [Build tools review](https://github.com/termux/termux-packages/pull/31540#discussion_r3952633436)
- Sort each dependency list alphabetically. Check any
  [subpackage](build-variables.md#subpackage-variables-namesubpackagesh)
  separately. For example, put Qt libraries used only by a Qt plugin in the
  plugin's runtime list. Keep any required host tools in the build list.
  [Ordering review](https://github.com/termux/termux-packages/pull/32312#discussion_r4187865159)
  and [Qt example](https://github.com/termux/termux-packages/pull/32411#discussion_r4477137344)
- Keep the builder's default flags. Add compiler or linker flags only when
  needed. Leave out options the builder already supplies, such as `--prefix`
  and `--host`. Check that the chosen build system accepts every added option.
- Check for files another package already installs. If both ship the same
  headers, use the packaged library or exclude the duplicate files.
  [Library conflict](https://github.com/termux/termux-packages/pull/31427#issuecomment-5490271055)
- For a command-line tool, check whether upstream ships or can generate
  [shell completions](complex-packages.md#shell-completions). Include the
  available ones for Bash, Fish and Zsh.
  [Azure CLI review](https://github.com/termux/termux-packages/pull/31523#issuecomment-5561324576)
- Check [automatic updates](updating.md#automatic-updates) and whether the
  change needs a [rebuild](updating.md#rebuild-the-same-version).
- Quote shell variable expansions unless the command needs word splitting
  or a filename pattern. In new Bash recipes, prefer `[[ ... ]]` and `==`
  for string comparisons. Keep scripts that run under `sh` compatible with
  that shell. [Quoting](https://github.com/termux/termux-packages/pull/28582#discussion_r2837259704)
  and [Bash style](https://github.com/termux/termux-packages/pull/28486#discussion_r2814071067)
- Use tabs for indentation in Termux recipes. Remove trailing spaces. End
  `build.sh` with one newline and leave its executable bit off.

## Lint the recipe

Review the [generated patches](patch-workflow.md#generate-and-copy-the-patch).
Check that added source lines are needed for the fix and any explanation
appears above the diff.

Run these checks from the fork after assembling the package. Replace
`packages/foo` with the real path.

```sh
bash -n packages/foo/build.sh
./scripts/lint-packages.sh packages/foo/build.sh
git diff --check
git diff --cached --check
```

Check each changed subpackage script with `bash -n` too. Read the final diff
and check for untracked files. If a check fails, fix it or report the failure.

## Check the installed files

- If a recipe creates hard links, test the install on Android. Use a
  symbolic link if the program works through it. Some apps find their
  resources relative to the real executable. Test that path too. In
  [Bruno](https://github.com/termux/termux-packages/pull/32097#discussion_r4173935115),
  a copy worked where a symbolic link loaded the wrong app's files.
- Mark editable configuration files shipped by the package in
  [`TERMUX_PKG_CONFFILES`](build-variables.md#package-build-script-variables-buildsh).
  If `postinst` generates a default config, create it only when the file
  is missing. Check that an upgrade keeps the user's changes.
  [Garage review](https://github.com/termux/termux-packages/pull/29330#discussion_r3076969632)
- Do not ship a file and overwrite it in `postinst`. Its checksum will no
  longer match the package record. If you can only generate shell
  completions on the device, create them in `postinst` and remove those files in `prerm`.
  [Checksum issue](https://github.com/termux/termux-packages/pull/31592#discussion_r3978013556)
  and [accepted exception](https://github.com/termux/termux-packages/pull/31592#pullrequestreview-5169790211)
- Check [file permissions after cleanup](build-functions.md#file-permissions-after-installation)
  if a service cannot read its installed files.
- When adding package conflicts or replacements, check which Termux
  packages and versions are actually affected. Explain the conflict.
  Do not copy another distribution's list into the recipe.
  [Bazel review](https://github.com/termux/termux-packages/pull/31646#discussion_r3999943881)

## Test before opening the PR

For a package build, have the user install the result and test the changed
feature or reproduce the original bug. For a library, test a program that
uses it. For a [change that needs no build](updating.md#changes-that-do-not-need-a-build),
verify the metadata or the release selected by the updater.

Record the commands, architecture where relevant, and results. List untested
cases. Never claim a test passed based on a planned command.

[Testing request](https://github.com/termux/termux-packages/pull/34279#issuecomment-7761650376)

## Git permissions

Keep one commit per package in the PR, with dependencies first.
[Two-package review](https://github.com/termux/termux-packages/pull/33204#pullrequestreview-5807690727)

- **Fix only.** Leave edits uncommitted and unstaged. Preserve anything
  the user already staged. This includes fixes after failed builds and
  review comments. Report what changed and what still needs testing.
- **Commit requested.** Check the current branch, the PR's base and the
  history for the package. Find the commit that introduced or updated
  this package in this PR. If it is `HEAD`, use `git commit --amend` with
  only the requested changes. Keep the message unless it needs updating.
- **Earlier or missing commit.** Never amend another package, the base
  branch or an unrelated commit. If the target is earlier in the branch,
  ask before rebasing unless the user already authorized that rewrite.
  If there is no clear target, leave the edits uncommitted and ask which
  commit to amend or whether to create a new one.
- **New commit requested.** Only create a new commit when the user
  explicitly requests one. Do not create a follow-up or fixup commit
  just because the current commit is hard to amend.
- **Push requested.** Permission to commit does not include permission to
  push. A push request alone covers only existing commits. Never force-push
  without explicit permission to rewrite the remote branch.

## Commit messages

Apply these rules when drafting a message or making an authorized commit.

- Use the [recommended commit format](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#commit-guidelines).
  Use `main`, `x11` or `root` for the repository. Examples include
  `addpkg(main/foo): command-line image viewer`, `bump(x11/foo): 2.1`
  and `fix(root/foo): prevent a crash at startup`. Aim for 80 characters
  or fewer per line.
- **Disclose AI assistance.** Add an `Assisted-by:` line at the end of
  each assisted commit message, after a blank line. Use `LLM` or the
  actual model or agent name. Specialized tools are optional. Omit editors,
  Git and ordinary build scripts. Never name an AI as a human co-author.
  [Project rule](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#submitting-pull-requests)
  and [review request](https://github.com/termux/termux-packages/pull/33809#issuecomment-7382561229)

  ```text
  bump(main/foo): 2.1

  Assisted-by: Codex
  ```

- Credit substantial work by another person with
  `Co-authored-by: Name <email>`. Use their real attribution details.
  A minor suggestion alone does not require co-authorship.
  [Reviewer clarification](https://github.com/termux/termux-packages/pull/34467#issuecomment-7914627903)

## Describe the change

If the branch uses stale dependencies, tell the user a rebase may be needed.
Follow [Git permissions](#git-permissions) before rewriting history.
[Rebase request](https://github.com/termux/termux-packages/pull/34135#issuecomment-7760582776)

Explain what changed, why, and how the user tested it. Link the related issue
and any fixes taken from upstream. Mention disabled features and known limits.
For a fork PR, remind the user that Termux requests
[Allow edits by maintainers](https://github.com/termux/termux-packages/blob/master/.github/workflows/lint_pr.yml).
Leave that permission choice to the user.
