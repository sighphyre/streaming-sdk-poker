#!/usr/bin/env bash
set -euo pipefail

# Pull remote out/ directory from the streaming tester app to the local machine.
#
# Usage:
#   ./harvest_out.sh <user@host> [remote_root] [remote_app_dir] [local_dest_dir]
#
# Defaults:
#   remote_root: workspace
#   remote_app_dir: app
#   local_dest_dir: ./harvest

TARGET_HOST="${1:-}"
REMOTE_ROOT_INPUT="${2:-workspace}"
REMOTE_APP_DIR="${3:-app}"
LOCAL_DEST_ROOT="${4:-harvest}"

if [[ -z "$TARGET_HOST" ]]; then
  echo "Usage: ./harvest_out.sh <user@host> [remote_root] [remote_app_dir] [local_dest_dir]" >&2
  exit 1
fi

# Match deploy script behavior: relative remote_root is rooted under remote HOME.
if [[ "$REMOTE_ROOT_INPUT" = /* ]]; then
  REMOTE_ROOT="$REMOTE_ROOT_INPUT"
else
  REMOTE_ROOT="~/$REMOTE_ROOT_INPUT"
fi

REMOTE_OUT_PATH="$REMOTE_ROOT/$REMOTE_APP_DIR/out"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
SAFE_HOST="${TARGET_HOST//@/_}"
LOCAL_DEST_DIR="$LOCAL_DEST_ROOT/${SAFE_HOST}_$TIMESTAMP"

mkdir -p "$LOCAL_DEST_DIR"

echo "Harvesting $TARGET_HOST:$REMOTE_OUT_PATH -> $LOCAL_DEST_DIR/out"

# Copy the out directory recursively. The trailing slash on source copies contents into out/.
scp -r "$TARGET_HOST:$REMOTE_OUT_PATH" "$LOCAL_DEST_DIR/"

echo "Harvest complete."
echo "Saved to: $LOCAL_DEST_DIR/out"

# Quick local summary for convenience.
if [[ -d "$LOCAL_DEST_DIR/out" ]]; then
  echo "File counts:"
  latest_count="$(find "$LOCAL_DEST_DIR/out/latest" -type f 2>/dev/null | wc -l | tr -d ' ')"
  diffs_count="$(find "$LOCAL_DEST_DIR/out/diffs" -type f 2>/dev/null | wc -l | tr -d ' ')"
  echo "  out/latest files: ${latest_count:-0}"
  echo "  out/diffs files: ${diffs_count:-0}"
fi
