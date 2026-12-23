#!/bin/bash
# Link this repo's claude/ config into the machine's global Claude settings.
# Safe to re-run: run it again after adding/removing files.
set -e

AI="$(cd "$(dirname "$0")" && pwd)"
SRC=$AI/claude
DST=$HOME/.claude

# link <source> <target>: absolute symlink; existing real files are backed up
link() {
    local src=$1 dst=$2
    if [ -L "$dst" ]; then
        rm "$dst"
    elif [ -e "$dst" ]; then
        mv "$dst" "$dst.bak.$(date +%Y%m%d%H%M%S)"
        echo "backed up: $dst"
    fi
    ln -s "$src" "$dst"
    echo "linked: $dst -> $src"
}

mkdir -p "$DST"

# global instructions
link "$SRC/CLAUDE.md" "$DST/CLAUDE.md"

# rules: whole directory
mkdir -p "$SRC/rules"
link "$SRC/rules" "$DST/rules"

# skills: link each skill individually, because ~/.claude/skills also holds
# Claude-managed content (synced/, .trash/) that must not be replaced.
mkdir -p "$SRC/skills" "$DST/skills"

# drop dangling links that used to point into this repo's skills
for l in "$DST"/skills/*; do
    if [ -L "$l" ] && [ ! -e "$l" ]; then
        case "$(readlink "$l")" in
            "$SRC"/skills/*) rm "$l"; echo "removed stale: $l" ;;
        esac
    fi
done

for s in "$SRC"/skills/*; do
    [ -e "$s" ] || continue
    link "$s" "$DST/skills/$(basename "$s")"
done

# third-party skills (needs Node.js); skipped if npx is missing
if command -v npx >/dev/null 2>&1; then
    "$SRC/install_skills.sh"
else
    echo "skipped skill install: npx not found (install Node.js, then run $SRC/install_skills.sh)"
fi

# MCP servers from claude/mcp.json, registered at user scope
if command -v claude >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    "$SRC/install_mcp.sh"
else
    echo "skipped MCP install: needs claude and jq (then run $SRC/install_mcp.sh)"
fi
