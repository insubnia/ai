#!/bin/bash
# Install required third-party skills globally for Claude Code via the
# `skills` CLI (https://skills.sh). Safe to re-run: existing skills are
# reinstalled. Requires Node.js (npx).
#
# Usage:
#   ./install_skills.sh            install everything in SKILLS
#   ./install_skills.sh --list     show what would be installed
#   ./install_skills.sh --update   update all globally installed skills
set -euo pipefail

# One entry per line: "<source> <skill> [skill ...]"
#   source: GitHub owner/repo or URL
#   skill : skill name inside that repo ('*' for all; quote it)
# Check what a repo offers with: npx skills add <source> --list
SKILLS=(
    "vercel-labs/skills find-skills"
)

AGENT="claude-code"

if ! command -v npx >/dev/null 2>&1; then
    echo "error: npx not found. Install Node.js first." >&2
    exit 1
fi

case "${1:-}" in
    --list)
        printf '%s\n' "${SKILLS[@]}"
        exit 0
        ;;
    --update)
        npx -y skills update -g -y
        exit 0
        ;;
    "") ;;
    *)
        echo "usage: $0 [--list|--update]" >&2
        exit 2
        ;;
esac

failed=()
for entry in "${SKILLS[@]}"; do
    read -r source skills <<<"$entry"
    echo "==> $source: $skills"
    # shellcheck disable=SC2086  # word-split skill names on purpose
    if ! npx -y skills add "$source" -g -a "$AGENT" -y --skill $skills; then
        failed+=("$source")
    fi
done

echo
if [ ${#failed[@]} -gt 0 ]; then
    echo "failed: ${failed[*]}" >&2
    exit 1
fi
echo "done. restart Claude Code to load new skills."
