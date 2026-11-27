#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR/.agents/skills"
DEST_DIR="${GEMINI_SKILLS_DIR:-$HOME/.gemini/config/skills}"
DRY_RUN=false

if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=true
fi

if [[ ! -d "$SRC_DIR" ]]; then
  echo "Source skills directory not found: $SRC_DIR" >&2
  exit 1
fi

echo "Installing SAP skills from $SRC_DIR -> $DEST_DIR"
if [[ "$DRY_RUN" == "false" ]]; then
  mkdir -p "$DEST_DIR"
fi

for skill_dir in "$SRC_DIR"/sap-*; do
  [[ -d "$skill_dir" ]] || continue
  skill_name="$(basename "$skill_dir")"
  target="$DEST_DIR/$skill_name"
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] Would install $skill_name -> $target"
  else
    rm -rf "$target"
    cp -R "$skill_dir" "$target"
    echo "Installed $skill_name -> $target"
  fi
done

echo "Done. Skills will be available in all workspaces on your next Antigravity turn."
