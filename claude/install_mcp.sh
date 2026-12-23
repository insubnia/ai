#!/bin/bash
# Register the MCP servers in mcp.json (same format as .mcp.json) with
# Claude Code at user scope, so they work in every project.
# Safe to re-run: each listed server is removed and added again.
# Servers not listed in mcp.json are left alone.
#
# Usage:
#   ./install_mcp.sh          register every server in mcp.json
#   ./install_mcp.sh --list   show the servers that would be registered
#
# Secrets: never write keys into mcp.json. Reference env vars instead,
# e.g. "env": {"API_KEY": "${API_KEY}"}, or use OAuth (claude mcp login).
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG="$DIR/mcp.json"
SCOPE="user"

for cmd in claude jq; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "error: $cmd not found." >&2
        exit 1
    fi
done

if ! jq -e '.mcpServers | type == "object"' "$CONFIG" >/dev/null; then
    echo "error: $CONFIG has no mcpServers object." >&2
    exit 1
fi

case "${1:-}" in
    --list)
        jq -r '.mcpServers | keys[]' "$CONFIG"
        exit 0
        ;;
    "") ;;
    *)
        echo "usage: $0 [--list]" >&2
        exit 2
        ;;
esac

failed=()
while read -r name; do
    echo "==> $name"
    json="$(jq -c --arg n "$name" '.mcpServers[$n]' "$CONFIG")"
    claude mcp remove -s "$SCOPE" "$name" >/dev/null 2>&1 || true
    if ! claude mcp add-json -s "$SCOPE" "$name" "$json"; then
        failed+=("$name")
    fi
done < <(jq -r '.mcpServers | keys[]' "$CONFIG")

echo
if [ ${#failed[@]} -gt 0 ]; then
    echo "failed: ${failed[*]}" >&2
    exit 1
fi
echo "done. check with: claude mcp list"
