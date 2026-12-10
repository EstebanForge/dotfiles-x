#!/usr/bin/env bash

# Time Machine exclusions for AI-tool and cache folders (macOS).
#
# These folders are rewritten constantly by Claude, Codex, Cursor, Antigravity,
# Gemini, Grok, pi and pnpm. Backing them up burns backup time and space for
# files nobody restores. Spotlight indexing has no supported CLI, so it stays a
# manual step: System Settings > Spotlight > Search Privacy.
#
# Uses fixed-path exclusions (tmutil addexclusion -p): the exclusion sticks to
# the path in Time Machine's own config, so it survives the app deleting and
# recreating its folder. Asks for your password once (sudo). Idempotent.
#
# Usage:
#   dots tm-exclusions            # apply
#   dots tm-exclusions --dry-run  # preview, change nothing
#   dots tm-exclusions --undo     # remove these exclusions again

# Re-exec under Bash when invoked from another shell.
source "$(dirname "$0")/lib/bash_compat.sh"

set -euo pipefail

# Folders relative to $HOME. Absent folders are still added: a fixed-path
# exclusion can be created before the folder exists (covers future installs).
FOLDERS=(
    "Library/Caches"
    "Library/pnpm"
    "Library/Application Support/Claude"
    "Library/Application Support/Codex"
    "Library/Application Support/Cursor"
    "Library/Application Support/Antigravity"
    ".claude"
    ".codex"
    ".cursor"
    ".gemini"
    ".grok"
    ".pi"
    ".agents"
)

die() {
    echo "ERROR: $1" >&2
    exit 1
}

usage() {
    cat << 'EOF'
Excludes AI-tool and cache folders from Time Machine backups (macOS).

Usage: dots tm-exclusions [apply|--dry-run|--undo]

  apply      Add fixed-path Time Machine exclusions (default)
  --dry-run  Show what would be excluded, change nothing
  --undo     Remove the exclusions again

Folders are listed in scripts/tm_exclusions.sh (FOLDERS array).
EOF
}

# tmutil isexcluded reports the item's own exclusion and inherited ones with
# the same "[Excluded]" marker; both mean "no need to add another exclusion".
is_excluded() {
    local status
    status="$(tmutil isexcluded "$1" 2>/dev/null | grep '\[Excluded\]')"
    [[ -n "$status" ]]
}

mode="apply"
for arg in "$@"; do
    case "$arg" in
        apply)                        mode="apply" ;;
        --dry-run|-n)                 mode="dry-run" ;;
        --undo|--remove|--uninstall)  mode="undo" ;;
        -h|--help)                    usage; exit 0 ;;
        *) die "Unknown option: $arg (try --help)" ;;
    esac
done

[[ "$(uname -s)" == "Darwin" ]] || die "Time Machine exclusions are macOS-only (this machine: $(uname -s))."
command -v tmutil >/dev/null 2>&1 || die "tmutil not found; is Time Machine available on this Mac?"
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    die "Run as your normal user; the script asks for sudo when it needs it."
fi

paths=()
for f in "${FOLDERS[@]}"; do
    paths+=("$HOME/$f")
done

if [[ "$mode" == "dry-run" ]]; then
    echo "=== Time Machine exclusions (dry run) ==="
    for p in "${paths[@]}"; do
        if [[ -e "$p" ]]; then
            echo "  $p"
        else
            echo "  $p (not present yet; still excluded via fixed path)"
        fi
    done
    echo "No changes made. Run 'dots tm-exclusions' to apply."
    exit 0
fi

echo "=== Time Machine exclusions ==="
sudo -v -p "Password for %u: " || die "Could not get admin rights."

if [[ "$mode" == "undo" ]]; then
    for p in "${paths[@]}"; do
        sudo tmutil removeexclusion -p "$p" >/dev/null 2>&1 || true
        if [[ -e "$p" ]]; then
            tmutil removeexclusion "$p" >/dev/null 2>&1 || true
        fi
        if [[ -e "$p" ]] && is_excluded "$p"; then
            echo "  ! still excluded (maybe excluded by macOS itself): $p"
        else
            echo "  included again: $p"
        fi
    done
    echo "Done. Check System Settings > General > Time Machine > Options."
    exit 0
fi

for p in "${paths[@]}"; do
    if is_excluded "$p"; then
        echo "  already excluded: $p"
        continue
    fi
    if [[ ! -e "$p" ]]; then
        if sudo tmutil addexclusion -p "$p" >/dev/null 2>&1; then
            echo "  excluded (not present yet): $p"
        else
            echo "  not present, skipped: $p (re-run after installing the app)"
        fi
        continue
    fi
    if sudo tmutil addexclusion -p "$p" >/dev/null 2>&1; then
        if is_excluded "$p"; then
            echo "  excluded: $p"
        else
            echo "  ! added, but tmutil does not report it excluded: $p"
        fi
    else
        echo "  ! failed: $p"
    fi
done

echo "Done. Check System Settings > General > Time Machine > Options."
