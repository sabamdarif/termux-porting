# Termux-porting

This repository contains skills for porting, updating and fixing Termux packages.
`skills/termux-porting/SKILL.md` defines the porting workflow. Its instructions
apply to porting tasks in the user's package workspace.

## Maintaining skills

- Read `.agents/skills/unslop/SKILL.md` and apply its checklist when editing skills
  or references.
- Keep the main skill concise. Put detailed instructions in
  `skills/termux-porting/references/` and update the skill's gates, reference
  tables and cross-references when adding, renaming or removing a reference.
- Write self-contained guidance. When a package review reveals a useful fix,
  explain when it applies, how to make the change and how to verify it.
  Use `foo` or `<pkg>` for the package being ported. Omit package-specific
  names and links to recipes, patches, diffs, issues, PRs and review comments.
- Document build variables, functions and defaults in `build-variables.md` and
  `build-functions.md`. Link to the relevant sections from other references.
- Keep `skills/termux-porting/scripts/savepatch` and
  `skills/termux-porting/references/patch-workflow.md` in sync.
- Vendored skills live in `.agents/skills/`. The corresponding directories in
  `.claude/skills/` are symlinks. Update the `skills-lock.json` entry, including
  its `computedHash`, whenever a vendored skill changes.

## Writing and formatting

- Keep writing and user-facing updates concise. Report blockers and relevant findings.
- Avoid em dashes, en dashes and double hyphens used as punctuation.
- Follow `.editorconfig` for indentation and whitespace.
- The root GPL-3 license covers repository content. Preserve vendored skill licenses.

## Pre-commit checks

- The `.githooks/commit-msg` hook rejects em and en dashes in staged added lines
  and commit bodies over five nonblank lines. Run it without arguments to check
  staged changes before committing.
- Use POSIX `sh` for shell scripts. Check changed scripts with `sh -n` and `shellcheck`.
- Use Conventional Commits, such as `docs(porting): update patch workflow` or
  `chore(vendor): update skill-creator`. Add a body only when the subject needs
  more context.

Enable the commit-msg hook with `git config core.hooksPath .githooks`.
