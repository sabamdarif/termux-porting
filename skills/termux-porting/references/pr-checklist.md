# Pull request checklist

Use this checklist for every new port, version update, and package fix. Always check the current [CONTRIBUTING.md](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md) and helper scripts in the user's local `termux-packages/` checkout if a rule seems updated.

## Before starting a new port

Check the [Termux packaging policy](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#packaging-policy) before investing time in a port, and flag any policy concern to the user early:

- [ ] **Active and redistributable.** Confirm upstream is active and uses a redistributable open-source license. Termux rejects closed-source apps, binary-only components, and EULAs. Ask maintainers about unusual non-free terms.
- [ ] **Not redundant with language managers or existing ports.** Check if `pip`, `npm`, or `cargo` already installs the package cleanly on Termux (for Python, see [Python packages from PyPI](complex-packages.md#python-packages-from-pypi)). Check for similar Termux packages and explain what extra value this port adds (such as a GUI or compiled native bindings).
- [ ] **Libraries and size limits.** For a standalone library, name the Termux package that requires it. For packages 100 MiB or larger, note that maintainers must approve an exception.
- [ ] **Policy exclusions.** Confirm the package does not violate Termux rules against destructive tools or privacy violations.
- [ ] **Correct repository directory:**
  - `root-packages/`: requires root, permissive SELinux, or custom firmware.
  - `x11-packages/`: requires X11 or GUI libraries.
  - `packages/`: everything else.
  - Check each dependency individually. An X11 app goes in `x11-packages/`, while a pure CLI/core library it uses can stay in `packages/` if its own dependencies allow it.
- [ ] **Clear package naming.** Check names against existing Termux packages and Linux distributions. Avoid ambiguous names. For suites of independent tools, consider [subpackages](build-variables.md#subpackage-variables) or separate recipes for separate releases.

## Check the recipe

Verify `build.sh` and every `*.subpackage.sh` against [Build variables](build-variables.md) and [Build functions](build-functions.md):

- [ ] **Source, checksum, and licenses.** Confirm quoted [`TERMUX_PKG_SRCURL`](build-variables.md#versions-and-source-urls), real `sha256sum` values (no placeholders), and [`TERMUX_PKG_LICENSE`](build-variables.md#licenses) names accepted by [scripts/lint-packages.sh](https://github.com/termux/termux-packages/blob/master/scripts/lint-packages.sh).
- [ ] **Dependencies separated and sorted.** Split runtime (`TERMUX_PKG_DEPENDS`) and build-only (`TERMUX_PKG_BUILD_DEPENDS`) lists accurately. Omit tools the builder provides (such as CMake and Ninja). Sort every dependency list alphabetically, including inside subpackages (for example, keep Qt plugin runtime deps in the plugin's subpackage).
- [ ] **Keep execution order intact.** Do not sort build commands or module lists alphabetically when prerequisite order matters.
- [ ] **Minimal flags.** Check [configure options](build-variables.md#configure-options) and preserve the builder's default `CFLAGS`/`LDFLAGS`. Append only flags needed for a real issue.
- [ ] **No file collisions.** Check if another Termux package already ships the same headers or files. Use the existing packaged library or exclude duplicates.
- [ ] **Shell completions.** For CLI tools, check whether upstream ships or generates [shell completions](complex-packages.md#shell-completions) for Bash, Fish, and Zsh.
- [ ] **Auto-update and revision.** Verify [`TERMUX_PKG_AUTO_UPDATE`](updating.md#automatic-updates) and [`TERMUX_PKG_REVISION`](updating.md#rebuild-the-same-version).
- [ ] **Shell syntax and formatting:**
  - Quote shell variable expansions unless word splitting or globbing is intentional.
  - Prefer `[[ ... ]]` and `==` in Bash recipes; keep `sh` scripts POSIX-compatible.
  - Use **tabs** for indentation in `build.sh`, strip trailing whitespace, end with one newline, and keep the executable bit off.
  - Declare temporary and loop variables `local` inside functions. Forward arguments with `"$@"` or quoted arrays. Remove duplicate assignments, unused helpers, debug prints, and commented-out experiments.

## Lint the recipe

Review every [generated patch](patch-workflow.md#generate-and-copy-the-patch) first to confirm there are no explanatory comments inside source code and every explanation sits above the diff.

Run these checks from `termux-packages/` (replace `packages/foo` with the real package path):

```sh
bash -n packages/foo/build.sh
./scripts/lint-packages.sh packages/foo/build.sh
git diff --check
git diff --cached --check
```

- Run `bash -n` on every changed `*.subpackage.sh` as well.
- Inspect `git status` and `git diff` for unintended edits or leftover untracked files.
- Fix any failures, or report them clearly to the user if blocked.

## Check the installed files

- [ ] **File list and binaries.** Compare installed files in the main package and subpackages against the previous release or a [distribution recipe](arch-termux-reference.md#compare-related-termux-packages). Use `file` to confirm target architecture and verify [`TERMUX_PKG_PLATFORM_INDEPENDENT`](build-variables.md#architecture-conditions).
- [ ] **Dynamic library links.** Run `readelf -d` on compiled binaries and libraries to verify `NEEDED` libraries (including `libc++_shared.so`) match `TERMUX_PKG_DEPENDS` for each output.
- [ ] **Links vs. copies.** Test any hard links on Android. Prefer symlinks when the app works through them; if an app resolves resources relative to the real executable path and breaks via symlink, test copying the binary instead.
- [ ] **Editable config files.** List shipped config files in [`TERMUX_PKG_CONFFILES`](build-variables.md#packaging-cleanup-and-check-variables). For configs that need device-specific values, ship a template under `share/<pkg>/` and have `postinst` copy it into `etc/` only when missing so upgrades preserve user edits.
- [ ] **Never overwrite shipped files in `postinst`.** Modifying a package-owned file in `postinst` breaks checksum verification (`dpkg --verify foo`). If shell completions can only be generated on the device, create them in `postinst` and remove them in `prerm`.
- [ ] **Service permissions.** If a daemon cannot read its files, check [post-massage file permissions](build-functions.md#file-permissions-after-installation).
- [ ] **Conflicts and replacements.** Verify every `TERMUX_PKG_CONFLICTS`, `BREAKS`, or `REPLACES` entry against actual Termux package names and versions, especially when [moving files between packages](updating.md#move-files-between-packages).

## Test before opening the PR

- [ ] Ask the user to install the freshly built package and run a real operation beyond just printing `--help` or `--version` (or repeat the exact bug steps). For a library, test an app or binary that links against it.
- [ ] For a [no-build change](updating.md#changes-that-do-not-need-a-build), verify the metadata or run `scripts/bin/check-auto-update` to confirm tag detection.
- [ ] Confirm the user tested the **current** build (check installed version) and test a clean install if old files could hide missing assets.
- [ ] For [package manager scripts](build-functions.md#package-manager-scripts), test install, upgrade, and removal in each affected package format (`.deb` and Pacman).
- [ ] Report cross-build, on-device build, and device runtime results separately, noting exact commands and architectures. List every untested case honestly; never claim a test passed without observed output.

## Git permissions

Keep one commit per package, with dependencies committed before dependents. Put a new app and its newly ported libraries in one PR, while keeping unrelated changes separate. (Mechanical tree-wide cleanups across many recipes may use a single commit.)

- **Default (no commit requested).** Leave all edits uncommitted and unstaged, and preserve anything the user already staged. This includes fixes after build failures and PR review comments.
- **Commit requested.** Check the current branch, base branch, and commit history for this package. If the package's PR commit is `HEAD`, run `git commit --amend` with only the requested package files, keeping the message unless it needs updating.
- **Earlier or missing commit.** Never amend a different package, the base branch, or an unrelated commit. If the package's commit is earlier in the branch, ask before rebasing unless already authorized. If there is no clear commit to amend, leave edits uncommitted and ask whether to amend a specific commit or create a new one.
- **New commit.** Create a new commit only when the user explicitly asks for one. Never make a fixup commit just because amending is inconvenient.
- **Push.** Permission to commit does **not** include permission to push. Never push or force-push without explicit user permission.

## Commit messages

When drafting a commit message or making an authorized commit:

- Keep the user's Git author and identity settings intact, and verify there are no placeholder author values.
- Follow the [Termux commit format](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#commit-guidelines) using `main`, `x11`, or `root` as the scope, keeping lines at 80 characters or fewer. Examples:
  - `addpkg(main/foo): command-line image viewer`
  - `bump(x11/foo): 2.1`
  - `fix(root/foo): prevent crash at startup`
- **Disclose AI assistance.** Add an `Assisted-by:` trailer after a blank line at the end of every AI-assisted commit message ([Termux PR rule](https://github.com/termux/termux-packages/blob/master/CONTRIBUTING.md#submitting-pull-requests)). Use `LLM` or the actual model/agent name. Never list an AI as a human `Co-authored-by:`.

```text
bump(main/foo): 2.1

Assisted-by: LLM
```

- Credit substantial human contributions with `Co-authored-by: Name <email>` using their real details. Minor review suggestions do not require co-authorship.

## Describe the pull request

- If the branch is behind `master` and relies on stale dependencies, let the user know a rebase may help (follow [Git permissions](#git-permissions) before rewriting history).
- Summarize what changed, why it changed, and how the user tested it. Note any disabled features, known limits, or backported upstream fixes.
- For review replies, give the user a short factual summary and evidence so they can reply in their own words.
- For a PR from a fork, remind the user that Termux checks for [Allow edits by maintainers](https://github.com/termux/termux-packages/blob/master/.github/workflows/lint_pr.yml) (leave enabling it up to the user).
