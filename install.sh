#!/usr/bin/env bash
set -euo pipefail

# Installs the project from an archive on the target machine.
# Usage: ./install.sh [archive_path] [target_dir]
# Example: ./install.sh streaming-test.tar.gz app

ARCHIVE_PATH="${1:-streaming-test.tar.gz}"
TARGET_DIR="${2:-app}"

run_privileged() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
    return
  fi

  if command -v sudo >/dev/null 2>&1; then
    sudo "$@"
    return
  fi

  echo "Error: need root or sudo to install missing system packages." >&2
  exit 1
}

install_maven() {
  echo "Maven not found. Installing Maven..."

  if command -v apt-get >/dev/null 2>&1; then
    run_privileged apt-get update -y
    run_privileged apt-get install -y maven
  elif command -v dnf >/dev/null 2>&1; then
    run_privileged dnf install -y maven
  elif command -v yum >/dev/null 2>&1; then
    run_privileged yum install -y maven
  elif command -v zypper >/dev/null 2>&1; then
    run_privileged zypper --non-interactive install maven
  else
    echo "Error: unsupported package manager. Please install Maven manually (package: maven)." >&2
    exit 1
  fi

  if ! command -v mvn >/dev/null 2>&1; then
    echo "Error: Maven installation completed but 'mvn' is still unavailable." >&2
    exit 1
  fi
}

install_nodejs() {
  echo "Node.js or npm not found. Installing Node.js..."

  if command -v apt-get >/dev/null 2>&1; then
    run_privileged apt-get update -y
    run_privileged apt-get install -y nodejs npm
  elif command -v dnf >/dev/null 2>&1; then
    run_privileged dnf install -y nodejs npm
  elif command -v yum >/dev/null 2>&1; then
    run_privileged yum install -y nodejs npm
  elif command -v zypper >/dev/null 2>&1; then
    run_privileged zypper --non-interactive install nodejs npm
  else
    echo "Error: unsupported package manager. Please install Node.js and npm manually." >&2
    exit 1
  fi

  if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
    echo "Error: Node.js installation completed but 'node' or 'npm' is still unavailable." >&2
    exit 1
  fi
}

if [[ ! -f "$ARCHIVE_PATH" ]]; then
  echo "Error: archive not found at '$ARCHIVE_PATH'" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: python3 is required but not installed." >&2
  exit 1
fi

if ! command -v mvn >/dev/null 2>&1; then
  install_maven
fi

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  install_nodejs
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

if [[ -f node-scaffold/package-lock.json ]]; then
  npm ci --prefix node-scaffold
elif [[ -f node-scaffold/package.json ]]; then
  npm install --prefix node-scaffold
else
  echo "Error: node-scaffold/package.json not found in '$TARGET_DIR'" >&2
  exit 1
fi

cat <<'EOF'
Install complete.

Set required environment variables before running:
  UNLEASH_URL
  UNLEASH_API_KEY
  DOTNET_TARGET_BACKUP_FILE
  JAVA_TARGET_BACKUP_FILE
  NODE_TARGET_BACKUP_FILE

Run services in background:
  nohup dotnet run --project dotnet-scaffold/dotnet-scaffold.csproj > dotnet.log 2>&1 &
  nohup mvn -q -f java-scaffold/pom.xml compile exec:java > java.log 2>&1 &
  nohup node node-scaffold/index.js > node.log 2>&1 &
  nohup python3 main.py > python.log 2>&1 &
EOF
