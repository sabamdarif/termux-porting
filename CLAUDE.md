## TERMUX-PORTING

termux-porting: a collection of Claude Code skills for porting Linux apps to Termux on
Android. The repo holds no app code, only markdown skills, reference docs, one bash script
(`scripts/savepatch`), and two vendored third-party skills. The main skill,
`skills/termux-porting/`, defines a fixed 0-8 step pipeline (workspace setup, PKGBUILD to
build.sh translation, dependency graph, patching, build handoff) that an agent follows to
produce a Termux package. The pipeline's rules bind the agent, not a human dev, so
`SKILL.md` stays the source of truth for how it reads.

## Hard requirements

- **No third-party runtime dependencies.** Content is markdown and bash; no new tooling
  beyond git and coreutils. Dev-only tooling (the check script) doesn't count.
- **The main skill is data for the harness, not a doc to be obeyed here.** When editing
  `skills/termux-porting/`, the goal is to keep the pipeline text precise for the agent
  that will load it; don't run its steps in this repo.
- **`skills-lock.json` must stay true.** Its `computedHash` values are sha256 of the
  SKILL.md of each vendored skill. Any change to a vendored file must update its lock
  entry (or come from upstream, in which case update both file and hash).
- **Never run `./build-package.sh` or `./scripts/run-docker.sh`.** Those live in the
  _user's_ termux-packages checkout, never in this repo, and the skill itself forbids the
  agent from running builds. If a port task needs a build, hand the command to the user.

## How to Work Here

### Output style

No narration: don't explain what you're checking or why. No reasoning trace, no
tool-call list. Work silently, speak only for a blocking question or a finding the user
genuinely needs to know, in a 1-2 line status, e.g.:
`tasks 1-5 (engine) done, tasks 6-13 (commands, tests, frontend) remain.`

Never use an em dash (or `--` standing in for one) in a sentence, anywhere: replies,
comments, commit messages, docs. A comma, a colon, parentheses or two sentences always
say it. Existing files may still contain em dashes: clean them only in files you already
need to touch; otherwise leave them.

No AI tells, anywhere the same: plain words (use, not utilize/leverage; is/has, not
serves as/boasts/features), name the mechanism or the number not a feeling, active
voice, no "not just X but Y", rule-of-three, or metaphor nouns. The vendored
`.agents/skills/unslop/SKILL.md` lists the full pattern set; use it as the checklist.

### Before implementing a feature

For anything past a small fix, switch to plan mode before writing code. Research how this
is typically solved, specifically the idiomatic way in this project's type of artifact
(skill docs, references, bash), not just the generic pattern that shows up first. Once a
candidate solution turns up, don't take it on faith: ask why it's actually the best fit,
whether a better option exists, and what could go wrong with it given this project's
specific constraints. Only start implementing once it survives that scrutiny.

### YAGNI

Default to the laziest solution that actually works, and write nothing that is not
needed. This governs docs, comments and commit messages alike.

Stop at the first rung that holds:

1. does this need to exist at all (skip speculative work);
2. does this repo already have a helper or pattern for it;
3. only then, the minimum new code.

No unrequested abstractions. If it takes a paragraph to justify, do not do it.

Never skimp on: input validation at trust boundaries, error handling that prevents data
loss, security, or anything explicitly requested.

#### Comments

Before writing a comment, check it against all four:

- A comment exists to save the next contributor time, so keep it short and plain.
- Does the code already say this? -> don't write it.
- Am I describing a change I just made? -> that belongs in the commit, not here.
- Would a future reader (human or agent) get this wrong without a note? -> only if
  yes, write it.

One line, two at most, atop the function or class. Never inline. In this repo, prose
inside skills is content, not a comment: the comment rules apply only to the bash script.

#### Commit messages

Before writing a body, check it against all three:

- Does the subject line alone already say it? -> stop, no body.
- Am I about to list the diff bullet-by-bullet? -> stop, that's not a body.
- Am I recapping reasoning that already lives in a comment or this file? -> cut it.

Only write a body if the subject truly can't carry the why. More than 2-3 sentences
means the commit is too big or the message is padded: split the commit, don't pad the
message.

Commits follow Conventional Commits: `type(scope): subject`, e.g. `fix(skills): ...`,
`docs(porting): ...`. Pick the type from what the commit does (`fix`, `feat`, `docs`,
`refactor`, `chore`) and the scope from the subsystem touched. A bare `scope: subject`
with no type is not acceptable.

#### Enforced, not just requested

Two rules are checked by tooling, not left to compliance:

- em dash: `.githooks/check-before-commit.sh` greps the staged _added_ lines for the
  em/en dash characters, so legacy content does not block a commit; a new line containing
  one fails the commit. The `--`-as-dash variant is not enforced because `--` is
  legitimate CLI syntax and this repo's docs are full of shell commands.
- commit body length: a `commit-msg` hook rejects a body over 5 lines.

#### This file

Same rules apply here too, and it is loaded into every request, so a line that does not
change what an agent does is pure cost. Record the invariant, not the bug that taught
it. Each rule lives in exactly one section; reference it from elsewhere rather than
restating it, so a change updates one place, not several.

### On long sessions

This file doesn't decay with turn count, and it doesn't come out of a compaction any
weaker than it went in. If anything you recall from earlier in this session conflicts
with what's written here, this file wins, not your summary of your own past behavior.

### Coding rules

- Don't write monolithic code; the codebase should be modular and structured, but don't
  just start making everything modular. Codebases are made modular so it's easy to
  maintain and find any relevant section fast, not to make a giant mess of files.
- Be careful with unrequested destructive actions (deletions, force-pushes, overwrites).
- Keep comments in sync with the code they sit on; a stale comment is worse than none.
- When referencing anything in comments or commits, make sure the thing you are
  referencing is valid in a way other users/contributors seeing it on their own system
  can understand and access. Don't reference anything that only exists on your system.
- License: GPL-3 (top-level `LICENSE`). No per-file headers; the root license covers the
  content, and vendored skills keep their own licenses.
- Indentation always follows `.editorconfig`: 2 spaces for markdown, JSON, HTML, and CSS,
  4 for bash and Python. Markdown keeps trailing spaces (hard line breaks).

## What Is Already Documented

There is no README; each skill's own `SKILL.md` is the reference for that skill and the
source of truth for its content. The main skill's deep reference docs live in
`skills/termux-porting/references/`:

- `arch-termux-reference.md` - Arch PKGBUILD to Termux build.sh translation, dep lookup,
  source URL rules, worked example.
- `build-variables.md` / `build-functions.md` - every `TERMUX_PKG_*` variable, step
  functions, setup helpers (`termux_setup_rust`, `termux_setup_gir`, ...).
- `patch-workflow.md` - the git commit to savepatch to package-folder fix loop.
- `porting-problems.md` / `complex-packages.md` - Bionic pitfalls, build failure triage.
- `qt-porting.md` / `gir.md` / `electron-packages.md` - package-type-specific guides.

Vendored skills (under `.agents/skills/`, symlinked from `.claude/skills/`): `unslop`
(writing de-slopping patterns), `skill-creator` (Anthropic's skill authoring toolkit).

Deliberately undocumented: none. Everything is in the tree.

## Architecture

```
skills/termux-porting/            ← the product: SKILL.md (pipeline) + references/ + scripts/savepatch
.agents/skills/<name>/            ← vendored third-party skills, canonical copies
.claude/skills/<name> → symlink   ← how Claude Code finds them, points into .agents/
skills-lock.json                  ← provenance + sha256 of each vendored SKILL.md
.githooks/                        ← em-dash check + commit-msg body limit
```

### Content layout

- `skills/termux-porting/SKILL.md` is the entry the harness loads; it gates every step
  on references in the same folder, so a reference rename there is a breaking change for
  the pipeline text.
- References are read by the porting agent mid-pipeline; keep them token-lean (the
  pipeline deliberately points at one file per problem class instead of inlining).
- Chain references instead of duplicating. When a reference uses a variable or
  function documented in `build-variables.md` or `build-functions.md`, link the
  exact section (`[build-functions.md](build-functions.md)`, Build System Setup)
  rather than re-explaining it, and never restate defaults in two files.
- `scripts/savepatch` converts a git commit in upstream source into a numbered
  `.patch` file in `patches/` of that repo; its UX, not just its behavior, is documented
  in `patch-workflow.md`, so changes to output naming need both updated.
- Vendored skills are managed by lockfile: re-vendor means update file and hash
  together; a local edit to a vendored file also updates its hash (git tracks the
  symlink, the canonical file is the target).

### Common tasks

Unslop before writing skill files: unslop is `disable-model-invocation`, so the Skill
tool can't load it. Read `.agents/skills/unslop/SKILL.md` and apply its pattern list to
every line you write or edit in any file under `skills/` or `.agents/skills/`.

Adding or changing a reference doc:

1. Edit `skills/termux-porting/references/<name>.md`.
2. If you renamed or added it, update every mention in `SKILL.md` (the pipeline's gates
   and step tables cite references by filename) and in other references that link it.
3. Commit as `docs(porting): ...`.

Re-vendoring or updating a vendored skill:

1. Copy upstream files into `.agents/skills/<name>/`.
2. `sha256sum .agents/skills/<name>/SKILL.md`, update `skills-lock.json` entry
   (source, sourceType, skillPath, computedHash).
3. Commit as `chore(vendor): ...`.

Committing anything:

1. `git add` the files.
2. Run `.githooks/check-before-commit.sh` (same checks as the hook).
3. Commit; the commit-msg hook also checks body length.

## Build, test, lint

There is no build and no test suite; the repo is docs plus one script. The checks that
exist are the commit gates below. Run `.githooks/check-before-commit.sh` before every
commit.

```bash
.githooks/check-before-commit.sh                  # staged added lines: no em/en dash chars
bash -n skills/termux-porting/scripts/savepatch   # syntax-check the one script
git ls-files | xargs grep -rlP '\x{2014}|\x{2013}'  # audit: legacy dash chars in the tree
```

The check script covers only newly added lines; the audit greps the whole tree to find
legacy em dashes to clean opportunistically.

To run a single check on one file: `.githooks/check-before-commit.sh <file>` checks that
path's staged diff. Hooks live in `.githooks/`; activate once with
`git config core.hooksPath .githooks`.
