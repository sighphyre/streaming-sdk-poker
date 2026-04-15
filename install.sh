#!/usr/bin/env bash
set -euo pipefail

# Installs the project from an archive on the target machine.
# Usage: ./install.sh [archive_path] [target_dir]
# Example: ./install.sh streaming-test.tar.gz app

ARCHIVE_PATH="${1:-streaming-test.tar.gz}"
TARGET_DIR="${2:-app}"

if [[ ! -f "$ARCHIVE_PATH" ]]; then
  echo "Error: archive not found at '$ARCHIVE_PATH'" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: python3 is required but not installed." >&2
  exit 1
fi

mkdir -p "$TARGET_DIR"
tar -xzf "$ARCHIVE_PATH" -C "$TARGET_DIR"

cd "$TARGET_DIR"

python3 -m venv venv
# shellcheck disable=SC1091
source venv/bin/activate

if [[ ! -f requirements.txt ]]; then
  echo "Error: requirements.txt not found in '$TARGET_DIR'" >&2
  exit 1
fi

pip install --upgrade pip
pip install -r requirements.txt

cat <<'EOF'
Install complete.

Set required environment variables before running:
  UNLEASH_URL
  UNLEASH_API_KEY
  DOTNET_TARGET_BACKUP_FILE
  JAVA_TARGET_BACKUP_FILE

Run services in background:
  nohup dotnet run --project dotnet-scaffold/dotnet-scaffold.csproj > dotnet.log 2>&1 &
  nohup mvn -q -f java-scaffold/pom.xml exec:java > java.log 2>&1 &
  nohup python3 main.py > python.log 2>&1 &
EOF
