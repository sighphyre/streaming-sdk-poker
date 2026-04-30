#!/usr/bin/env bash
set -euo pipefail

# One-shot remote deploy over SSH.
# - Creates a git archive from current HEAD
# - Copies archive + installer to remote host
# - Installs app remotely
# - Writes runtime env file remotely
# - Starts dotnet + java + node + python with nohup and PID files
#
# Usage:
#   UNLEASH_URL=... UNLEASH_API_KEY=... DOTNET_TARGET_BACKUP_FILE=... JAVA_TARGET_BACKUP_FILE=... NODE_TARGET_BACKUP_FILE=... \
#   ./deploy_remote.sh ec2-user@16.170.201.167 [remote_root] [remote_app_dir]
#
# Defaults:
#   remote_root: workspace
#   remote_app_dir: app

TARGET_HOST="${1:-}"
REMOTE_ROOT_INPUT="${2:-workspace}"
REMOTE_APP_DIR="${3:-app}"
ARCHIVE_NAME="streaming-test.tar.gz"

if [[ -z "$TARGET_HOST" ]]; then
  echo "Usage: UNLEASH_URL=... UNLEASH_API_KEY=... DOTNET_TARGET_BACKUP_FILE=... JAVA_TARGET_BACKUP_FILE=... NODE_TARGET_BACKUP_FILE=... ./deploy_remote.sh <user@host> [remote_root] [remote_app_dir]" >&2
  exit 1
fi

: "${UNLEASH_URL:?UNLEASH_URL is required}"
: "${UNLEASH_API_KEY:?UNLEASH_API_KEY is required}"
: "${DOTNET_TARGET_BACKUP_FILE:?DOTNET_TARGET_BACKUP_FILE is required}"
: "${JAVA_TARGET_BACKUP_FILE:?JAVA_TARGET_BACKUP_FILE is required}"
: "${NODE_TARGET_BACKUP_FILE:?NODE_TARGET_BACKUP_FILE is required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCHIVE_PATH="$SCRIPT_DIR/$ARCHIVE_NAME"

cleanup() {
  rm -f "$ARCHIVE_PATH"
}
trap cleanup EXIT

cd "$SCRIPT_DIR"

echo "Creating archive: $ARCHIVE_NAME"
git archive -o "$ARCHIVE_PATH" HEAD

echo "Copying archive + installer to $TARGET_HOST"
scp "$ARCHIVE_PATH" "$SCRIPT_DIR/install.sh" "$TARGET_HOST:$REMOTE_ROOT_INPUT/"

echo "Installing and starting services on $TARGET_HOST"
ssh "$TARGET_HOST" bash -s -- \
  "$REMOTE_ROOT_INPUT" \
  "$ARCHIVE_NAME" \
  "$REMOTE_APP_DIR" \
  "$UNLEASH_URL" \
  "$UNLEASH_API_KEY" \
  "$DOTNET_TARGET_BACKUP_FILE" \
  "$JAVA_TARGET_BACKUP_FILE" \
  "$NODE_TARGET_BACKUP_FILE" <<'REMOTE_SCRIPT'
set -euo pipefail

REMOTE_ROOT_INPUT="$1"
ARCHIVE_NAME="$2"
REMOTE_APP_DIR="$3"
UNLEASH_URL="$4"
UNLEASH_API_KEY="$5"
DOTNET_TARGET_BACKUP_FILE="$6"
JAVA_TARGET_BACKUP_FILE="$7"
NODE_TARGET_BACKUP_FILE="$8"

if [[ "$REMOTE_ROOT_INPUT" = /* ]]; then
  REMOTE_ROOT="$REMOTE_ROOT_INPUT"
else
  REMOTE_ROOT="$HOME/$REMOTE_ROOT_INPUT"
fi

quote_for_env() {
  printf "%s" "$1" | sed "s/'/'\"'\"'/g"
}

mkdir -p "$REMOTE_ROOT"
cd "$REMOTE_ROOT"

bash install.sh "$ARCHIVE_NAME" "$REMOTE_APP_DIR"
cd "$REMOTE_APP_DIR"

cat > runtime.env <<EOF
UNLEASH_URL='$(quote_for_env "$UNLEASH_URL")'
UNLEASH_API_KEY='$(quote_for_env "$UNLEASH_API_KEY")'
DOTNET_TARGET_BACKUP_FILE='$(quote_for_env "$DOTNET_TARGET_BACKUP_FILE")'
JAVA_TARGET_BACKUP_FILE='$(quote_for_env "$JAVA_TARGET_BACKUP_FILE")'
NODE_TARGET_BACKUP_FILE='$(quote_for_env "$NODE_TARGET_BACKUP_FILE")'
EOF

# Stop previous runs if pid files exist and processes are alive.
if [[ -f dotnet.pid ]]; then
  old_pid="$(cat dotnet.pid || true)"
  if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" || true
  fi
fi

if [[ -f python.pid ]]; then
  old_pid="$(cat python.pid || true)"
  if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" || true
  fi
fi

if [[ -f java.pid ]]; then
  old_pid="$(cat java.pid || true)"
  if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" || true
  fi
fi

if [[ -f node.pid ]]; then
  old_pid="$(cat node.pid || true)"
  if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" || true
  fi
fi

nohup bash -lc "set -a; source runtime.env; set +a; dotnet run --project dotnet-scaffold/dotnet-scaffold.csproj" > dotnet.log 2>&1 &
echo "$!" > dotnet.pid

nohup bash -lc "set -a; source runtime.env; set +a; source venv/bin/activate; python3 main.py" > python.log 2>&1 &
echo "$!" > python.pid

nohup bash -lc "set -a; source runtime.env; set +a; mvn -q -f java-scaffold/pom.xml compile exec:java" > java.log 2>&1 &
echo "$!" > java.pid

nohup bash -lc "set -a; source runtime.env; set +a; node node-scaffold/index.js" > node.log 2>&1 &
echo "$!" > node.pid

echo "Remote deploy complete."
echo "dotnet pid: $(cat dotnet.pid)"
echo "python pid: $(cat python.pid)"
echo "java pid: $(cat java.pid)"
echo "node pid: $(cat node.pid)"
echo "Check logs with: tail -f $REMOTE_ROOT/$REMOTE_APP_DIR/dotnet.log"
echo "Check logs with: tail -f $REMOTE_ROOT/$REMOTE_APP_DIR/java.log"
echo "Check logs with: tail -f $REMOTE_ROOT/$REMOTE_APP_DIR/node.log"
echo "Check logs with: tail -f $REMOTE_ROOT/$REMOTE_APP_DIR/python.log"
REMOTE_SCRIPT

echo "Done."
