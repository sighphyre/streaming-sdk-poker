#!/usr/bin/env bash
set -euo pipefail

: "${UNLEASH_URL:?UNLEASH_URL is required, for example http://localhost:4242/api}"
: "${UNLEASH_API_KEY:?UNLEASH_API_KEY is required}"

OUTPUT_DIR="${OUTPUT_DIR:-/work/out}"
LOG_DIR="$OUTPUT_DIR/logs"
STATE_DIR="$OUTPUT_DIR/state"
BACKUP_DISCOVERY_TIMEOUT="${BACKUP_DISCOVERY_TIMEOUT:-120}"
BACKUP_STABLE_SECONDS="${BACKUP_STABLE_SECONDS:-2}"
mkdir -p "$LOG_DIR" "$STATE_DIR" "$OUTPUT_DIR/latest" "$OUTPUT_DIR/diffs"

# Put SDK home/cache defaults under the mounted output directory when possible.
export HOME="$STATE_DIR/home"
export TMPDIR="$STATE_DIR/tmp"
export MAVEN_OPTS="${MAVEN_OPTS:-} -Djava.io.tmpdir=$TMPDIR"
mkdir -p "$HOME" "$TMPDIR"

export PATH="/opt/streaming-venv/bin:$PATH"

pids=()
process_names=()

stop_all() {
  for pid in "${pids[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
  wait || true
}
trap stop_all EXIT INT TERM

start_processes() {
  export JAVA_TARGET_BACKUP_FILE="${JAVA_TARGET_BACKUP_FILE:-$STATE_DIR/unleash-java-scaffold-repo.json}"
  export NODE_BACKUP_PATH="${NODE_BACKUP_PATH:-$TMPDIR}"

  dotnet run --project dotnet-scaffold/dotnet-scaffold.csproj > "$LOG_DIR/dotnet.log" 2>&1 &
  pids+=("$!")
  process_names+=("dotnet")

  mvn -q -f java-scaffold/pom.xml compile exec:java > "$LOG_DIR/java.log" 2>&1 &
  pids+=("$!")
  process_names+=("java")

  node node-scaffold/index.js > "$LOG_DIR/node.log" 2>&1 &
  pids+=("$!")
  process_names+=("node")
}

resolve_backup_files() {
  python3 - "$OUTPUT_DIR" "$TMPDIR" /work "$BACKUP_DISCOVERY_TIMEOUT" \
    "${DOTNET_TARGET_BACKUP_FILE:-}" \
    "${JAVA_TARGET_BACKUP_FILE:-}" \
    "${NODE_TARGET_BACKUP_FILE:-}" <<'PY'
import json
import shlex
import sys
import time
from pathlib import Path

roots = [Path(p) for p in sys.argv[1:4]]
timeout = int(sys.argv[4])
explicit = {
    "dotnet": sys.argv[5],
    "java": sys.argv[6],
    "node": sys.argv[7],
}
deadline = time.time() + timeout

def feature_payload(data):
    if isinstance(data, dict) and isinstance(data.get("value"), dict):
        data = data["value"]
    return (
        isinstance(data, dict)
        and isinstance(data.get("features"), list)
        and isinstance(data.get("segments"), list)
    )

def candidates():
    seen = set(Path(p).resolve() for p in explicit.values() if p)
    for root in roots:
        if not root.exists():
            continue
        for path in root.rglob("*.json"):
            if path in seen:
                continue
            seen.add(path)
            try:
                if feature_payload(json.loads(path.read_text(encoding="utf-8-sig"))):
                    yield path
            except Exception:
                continue

while time.time() < deadline:
    found = list(candidates())
    resolved = {k: Path(v) for k, v in explicit.items() if v}
    used = set(p.resolve() for p in resolved.values())

    for label in ("dotnet", "java", "node"):
        if label in resolved:
            continue
        matches = [
            p for p in found
            if p.resolve() not in used and label in str(p).lower()
        ]
        if len(matches) == 1:
            resolved[label] = matches[0]
            used.add(matches[0].resolve())

    remaining_labels = [label for label in ("dotnet", "java", "node") if label not in resolved]
    remaining_files = [p for p in found if p.resolve() not in used]
    if len(remaining_labels) == 1 and len(remaining_files) == 1:
        resolved[remaining_labels[0]] = remaining_files[0]

    if all(label in resolved for label in ("dotnet", "java", "node")):
        print(f"DOTNET_TARGET_BACKUP_FILE={shlex.quote(str(resolved['dotnet']))}")
        print(f"JAVA_TARGET_BACKUP_FILE={shlex.quote(str(resolved['java']))}")
        print(f"NODE_TARGET_BACKUP_FILE={shlex.quote(str(resolved['node']))}")
        raise SystemExit(0)
    time.sleep(1)

print("Could not discover all SDK backup files.", file=sys.stderr)
print("Set DOTNET_TARGET_BACKUP_FILE, JAVA_TARGET_BACKUP_FILE, or NODE_TARGET_BACKUP_FILE explicitly if needed.", file=sys.stderr)
print("Candidates:", file=sys.stderr)
for path in candidates():
    print(f"  {path}", file=sys.stderr)
raise SystemExit(1)
PY
}

wait_for_backup_readiness() {
  python3 - "$BACKUP_STABLE_SECONDS" \
    "$DOTNET_TARGET_BACKUP_FILE" \
    "$JAVA_TARGET_BACKUP_FILE" \
    "$NODE_TARGET_BACKUP_FILE" <<'PY'
import json
import sys
import time
from pathlib import Path

stable_seconds = float(sys.argv[1])
paths = [Path(p) for p in sys.argv[2:]]
last_state = None
stable_since = None

def feature_payload(data):
    if isinstance(data, dict) and isinstance(data.get("value"), dict):
        data = data["value"]
    return (
        isinstance(data, dict)
        and isinstance(data.get("features"), list)
        and isinstance(data.get("segments"), list)
    )

while True:
    try:
        state = tuple((p.stat().st_size, p.stat().st_mtime_ns) for p in paths)
        for path in paths:
            if not feature_payload(json.loads(path.read_text(encoding="utf-8-sig"))):
                raise ValueError(f"{path} does not contain a feature payload yet")
    except Exception as exc:
        print(f"Waiting for SDK backup files to be readable: {exc}", flush=True)
        last_state = None
        stable_since = None
        time.sleep(1)
        continue

    now = time.time()
    if state != last_state:
        last_state = state
        stable_since = now
        time.sleep(0.25)
        continue

    if stable_since is not None and now - stable_since >= stable_seconds:
        raise SystemExit(0)

    time.sleep(0.25)
PY
}

start_processes

export DOTNET_TARGET_BACKUP_FILE
export JAVA_TARGET_BACKUP_FILE
export NODE_TARGET_BACKUP_FILE

resolved_backup_env="$(resolve_backup_files)"
eval "$resolved_backup_env"

cat > "$LOG_DIR/resolved-backup-files.txt" <<EOF
DOTNET_TARGET_BACKUP_FILE=$DOTNET_TARGET_BACKUP_FILE
JAVA_TARGET_BACKUP_FILE=$JAVA_TARGET_BACKUP_FILE
NODE_TARGET_BACKUP_FILE=$NODE_TARGET_BACKUP_FILE
EOF

echo "Resolved backup files:"
cat "$LOG_DIR/resolved-backup-files.txt"
echo "Logs are being written to $LOG_DIR"
wait_for_backup_readiness

python3 main.py > "$LOG_DIR/python.log" 2>&1 &
pids+=("$!")
process_names+=("python")

set +e
failed_pid=""
wait -n -p failed_pid "${pids[@]}"
exit_code="$?"
set -e
failed_name="unknown"
if [[ -n "${failed_pid:-}" ]]; then
  for i in "${!pids[@]}"; do
    if [[ "${pids[$i]}" == "$failed_pid" ]]; then
      failed_name="${process_names[$i]}"
      break
    fi
  done
fi
echo "Streaming test process '$failed_name' exited with status $exit_code. Check $LOG_DIR/$failed_name.log." >&2
exit "$exit_code"
