#!/bin/bash
# Fails if staged added lines introduce an em or en dash character.
# Takes a path argument to check just that path's staged diff.
# Double-dash-as-dash is not checked: '--' is legitimate CLI syntax and this
# repo's docs are full of shell commands.

set -u

staged_diff() {
    if [ -n "${1:-}" ]; then
        git diff --cached --unified=0 -- "$1"
    else
        git diff --cached --unified=0
    fi
}

violations=$(staged_diff "$@" | grep -P '^\+[^+]' | grep -P "\x{2014}|\x{2013}" || true)

if [ -n "$violations" ]; then
    echo "commit blocked: em/en dash in added lines:" >&2
    echo "$violations" >&2
    exit 1
fi
