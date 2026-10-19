# Updating and Fixing Packages Reference

Covers the four update jobs: bumping a version, fixing a failed auto-update,
updating a package you did not port, and fixing a bug without a version change.
Patch work inside any of them follows [patch-workflow.md](patch-workflow.md).

## How auto-update works

`scripts/bin/update-packages` runs every 6 hours from
`.github/workflows/package_updates.yml`. It touches a package only when
`build.sh` contains a literal `TERMUX_PKG_AUTO_UPDATE=true` line. Detection
method comes from `TERMUX_PKG_SRCURL`: `github.com` URLs query the GitHub API,
URLs containing `/-/archive/` query the GitLab API (gitlab.gnome.org is
excluded, it 403s the bot), everything else falls back to Repology.

Per-package tunables in `build.sh`:

| Variable                           | Values                                             | Use                                              |
| ---------------------------------- | -------------------------------------------------- | ------------------------------------------------ |
| `TERMUX_PKG_UPDATE_METHOD`         | `github`, `gitlab`, `repology`                     | override the detected method                     |
| `TERMUX_PKG_UPDATE_TAG_TYPE`       | `latest-release-tag`, `latest-regex`, `newest-tag` | how to pick the newest tag                       |
| `TERMUX_PKG_UPDATE_VERSION_REGEXP` | regex                                              | filter which tags count, e.g. ignore prereleases |

`scripts/bin/check-auto-update <pkg>` tests whether a package can auto-update;
`--enable` writes the needed variables into `build.sh` for you. Do not trust it
for packages versioned by commit hash.

When the updater bumps a package it rewrites `TERMUX_PKG_VERSION`, deletes the
`TERMUX_PKG_REVISION` line, refreshes `TERMUX_PKG_SHA256` from the new SRCURL,
builds the package in Docker, and commits as
`bump(<repo>/<pkg>): <version>`. Repo prefix matches the subdir: `main` for
`packages/`, `x11` for `x11-packages/`, `root` for `root-packages/`.

## (a) Bump a package version

1. Read the package's `build.sh` and every patch in its folder first.
2. Edit `TERMUX_PKG_VERSION` to the new version. Keep any `N:` epoch prefix.
3. Delete the `TERMUX_PKG_REVISION=` line if present. A version bump resets it.
4. Update `TERMUX_PKG_SRCURL` only if the URL pattern changed.
5. Download the new archive and set `TERMUX_PKG_SHA256` from `sha256sum` on it.
   No real hash without running `sha256sum` (see
   [build-variables.md](build-variables.md)).
6. Handle every patch. First check if upstream merged the fix: drop the patch
   and renumber the rest. Otherwise redo the edits on the new source through the
   savepatch loop in [patch-workflow.md](patch-workflow.md). When the new
   version moved the code a patch's context lines depend on, rebase the fix
   commits onto the new upstream tag with `git rebase --onto` (see
   [complex-packages.md](complex-packages.md)).
7. Diff the old and new upstream build config (`meson_options.txt`,
   `CMakeLists.txt`, `configure.ac`) for new dependencies or renamed options;
   adjust `TERMUX_PKG_DEPENDS` and `TERMUX_PKG_EXTRA_CONFIGURE_ARGS`.
8. Commit as `bump(<repo>/<pkg>): <new-version>` and hand the build to the user.

## (b) Fix a failed auto-update

When a bumped build fails, the bot files an issue titled
`Auto update failing for <pkg>` with labels `auto update failing` and `bot`,
and skips the package while that issue stays open. The fix is a manual update
PR: do scenario (a), fix whatever broke the build, and the
`link_auto_update_issues.yml` workflow auto-links your PR to the open issue.

To find what failed, read the build log attached to the issue, then triage with
[porting-problems.md](porting-problems.md) and
[complex-packages.md](complex-packages.md).

When the failure is wrong update metadata instead of a broken build (a bad tag
regexp, a prerelease the filter missed), the fix touches only the
`TERMUX_PKG_UPDATE_*` lines in `build.sh`. Mark these commits `[no ci]` so no
rebuild runs, e.g. `fix(main/sqlcipher): ignore prerelease tags in auto-update
[no ci]`.

To stop the bot from bumping a package at all, set
`TERMUX_PKG_AUTO_UPDATE=false` in `build.sh`.

## (c) Update a package you did not port

Same as scenario (a), with extra research up front since the port is unfamiliar:

1. Read the existing `build.sh` header: deps, flags, `TERMUX_PKG_UPDATE_*`
   tunables, subpackages.
2. Read every patch in the folder and its description. Each is a solved problem
   the bump may re-break.
3. Read the upstream changelog or diff between the old and new tags for new
   deps, removed options, and build system switches.
4. Then follow scenario (a) from step 2.

## (d) Fix without a version bump

A rebuild of the same upstream version (a patch change, a config change, a
relink against a newer shared library) adds or increments
`TERMUX_PKG_REVISION` instead of touching `TERMUX_PKG_VERSION`:

```bash
TERMUX_PKG_REVISION=2
```

`scripts/bin/revbump <pkg>` does this edit for you, and
`scripts/bin/revbump --dependencies <pkg>` revbumps every package that lists
`<pkg>` in its dependencies. Commit as `fix(<repo>/<pkg>): ...` for fixes and
`revbump(<repo>/<pkg>): for '<dep>' <version>` for dependency rebuilds.

The next version bump deletes the `TERMUX_PKG_REVISION` line again.
