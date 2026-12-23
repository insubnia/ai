#!/bin/bash
# Install Claude Code extensions from the lists next to this script, all at
# user scope (global):
#   skills.json   third-party skills, via the `skills` CLI (npx)
#                 { "skills": { "<owner/repo>": ["<skill>", ...] } }
#   mcp.json      MCP servers, same format as .mcp.json
#                 { "mcpServers": { "<name>": { ...server config... } } }
#   plugins.json  plugins and the marketplaces they come from
#                 { "marketplaces": { "<name>": "<source>" },
#                   "plugins": ["<plugin>@<marketplace>"] }
#
# Safe to re-run: listed items are reinstalled or updated to the latest
# version. Items not listed are left alone (removal is manual).
# A section whose tools are missing is skipped; a failing item does not
# stop the others, and all failures are reported at the end.
#
# Usage:
#   ./install.sh [all|skills|mcp|plugins] [--list]
#     all (default)  install every section, in the order skills, mcp, plugins
#     --list         show what would be installed, change nothing
#
# Secrets: never write keys into these files. In mcp.json reference env vars,
# e.g. "env": {"API_KEY": "${API_KEY}"}, or use OAuth (claude mcp login).
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SCOPE="user"
SKILLS_AGENT="claude-code"

failed=()
skipped=()

usage() {
    echo "usage: $0 [all|skills|mcp|plugins] [--list]" >&2
    exit 2
}

# need <section> <cmd...>: true if every command exists, else skip section
need() {
    local section=$1 cmd missing=()
    shift
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "skipped $section: ${missing[*]} not found"
        skipped+=("$section")
        return 1
    fi
}

# check_config <section> <file> <jq test>: true if the file passes the test
check_config() {
    local section=$1 file=$2 test=$3
    if ! jq -e "$test" "$file" >/dev/null 2>&1; then
        echo "error: $file is missing or malformed ($test)" >&2
        failed+=("$section:config")
        return 1
    fi
}

# Commands inside `while read` loops take </dev/null so they cannot swallow
# the loop's input.

install_skills() {
    local config="$DIR/skills.json" source s skills
    echo "### skills"
    need skills jq npx || return 0
    check_config skills "$config" '.skills | type == "object"' || return 0
    if [ "$LIST" = 1 ]; then
        jq -r '.skills | to_entries[] | "\(.key): \(.value | join(" "))"' "$config"
        return 0
    fi
    while read -r source; do
        skills=()
        while read -r s; do skills+=("$s"); done \
            < <(jq -r --arg src "$source" '.skills[$src][]' "$config")
        [ ${#skills[@]} -gt 0 ] || continue
        echo "==> $source: ${skills[*]}"
        npx -y skills add "$source" -g -a "$SKILLS_AGENT" -y --skill "${skills[@]}" </dev/null \
            || failed+=("skill:$source")
    done < <(jq -r '.skills | keys_unsorted[]' "$config")
}

install_mcp() {
    local config="$DIR/mcp.json" name json
    echo "### mcp"
    need mcp jq claude || return 0
    check_config mcp "$config" '.mcpServers | type == "object"' || return 0
    if [ "$LIST" = 1 ]; then
        jq -r '.mcpServers | to_entries[] | "\(.key): \(.value.url // ([.value.command] + (.value.args // []) | join(" ")))"' "$config"
        return 0
    fi
    while read -r name; do
        echo "==> $name"
        json="$(jq -c --arg n "$name" '.mcpServers[$n]' "$config")"
        claude mcp remove -s "$SCOPE" "$name" </dev/null >/dev/null 2>&1 || true
        claude mcp add-json -s "$SCOPE" "$name" "$json" </dev/null \
            || failed+=("mcp:$name")
    done < <(jq -r '.mcpServers | keys_unsorted[]' "$config")
}

install_plugins() {
    local config="$DIR/plugins.json" name source plugin known installed
    echo "### plugins"
    need plugins jq claude || return 0
    check_config plugins "$config" \
        '(.marketplaces | type == "object") and (.plugins | type == "array")' || return 0
    if [ "$LIST" = 1 ]; then
        jq -r '.marketplaces | to_entries[] | "marketplace: \(.key) <- \(.value)"' "$config"
        jq -r '.plugins[] | "plugin:      \(.)"' "$config"
        return 0
    fi

    known="$(claude plugin marketplace list --json </dev/null | jq -r '.[].name')"
    while IFS=$'\t' read -r name source; do
        echo "==> marketplace $name"
        if grep -qx "$name" <<<"$known"; then
            claude plugin marketplace update "$name" </dev/null \
                || failed+=("marketplace:$name")
        else
            claude plugin marketplace add "$source" --scope "$SCOPE" </dev/null \
                || failed+=("marketplace:$name")
        fi
    done < <(jq -r '.marketplaces | to_entries[] | "\(.key)\t\(.value)"' "$config")

    installed="$(claude plugin list --json </dev/null \
        | jq -r --arg s "$SCOPE" '.[] | select(.scope == $s) | .id')"
    while read -r plugin; do
        echo "==> plugin $plugin"
        if grep -qx "$plugin" <<<"$installed"; then
            claude plugin update "$plugin" --scope "$SCOPE" </dev/null \
                || failed+=("plugin:$plugin")
        else
            claude plugin install "$plugin" --scope "$SCOPE" </dev/null \
                || failed+=("plugin:$plugin")
        fi
    done < <(jq -r '.plugins[]' "$config")
}

SECTION="all"
LIST=0
for arg in "$@"; do
    case "$arg" in
        all|skills|mcp|plugins) SECTION=$arg ;;
        --list) LIST=1 ;;
        *) usage ;;
    esac
done

case "$SECTION" in
    all) install_skills; install_mcp; install_plugins ;;
    skills) install_skills ;;
    mcp) install_mcp ;;
    plugins) install_plugins ;;
esac

[ "$LIST" = 1 ] && exit 0

echo
[ ${#skipped[@]} -gt 0 ] && echo "skipped: ${skipped[*]}"
if [ ${#failed[@]} -gt 0 ]; then
    echo "failed: ${failed[*]}" >&2
    exit 1
fi
echo "done. restart Claude Code to load the changes."
