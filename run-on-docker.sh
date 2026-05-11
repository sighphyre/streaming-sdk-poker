#!/usr/bin/env bash
set -euo pipefail

IMAGE_NAME="${IMAGE_NAME:-streaming-sdk-poker:local}"
CONTAINER_NAME="${CONTAINER_NAME:-streaming-sdk-poker}"
UNLEASH_URL="${1:-${UNLEASH_URL:-http://localhost:4242/api}}"
OUTPUT_DIR="${2:-${OUTPUT_DIR:-$(pwd)/docker-out}}"

: "${UNLEASH_API_KEY:?UNLEASH_API_KEY is required}"

mkdir -p "$OUTPUT_DIR"

echo "Rebuilding Docker image: $IMAGE_NAME"
docker build --pull -f Dockerfile.streaming -t "$IMAGE_NAME" .

docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true

docker run --rm \
  --name "$CONTAINER_NAME" \
  --network=host \
  -e UNLEASH_URL="$UNLEASH_URL" \
  -e UNLEASH_API_KEY="$UNLEASH_API_KEY" \
  -e UNLEASH_TOGGLE_NAME="${UNLEASH_TOGGLE_NAME:-my-toggle}" \
  -e UNLEASH_CLIENT_ID="${UNLEASH_CLIENT_ID:-streaming-sdk-poker}" \
  -e JAVA_UNLEASH_MODE="${JAVA_UNLEASH_MODE:-streaming}" \
  -e OUTPUT_DIR="/work/out" \
  -e DOTNET_TARGET_BACKUP_FILE="${DOTNET_TARGET_BACKUP_FILE:-}" \
  -e JAVA_TARGET_BACKUP_FILE="${JAVA_TARGET_BACKUP_FILE:-}" \
  -e NODE_TARGET_BACKUP_FILE="${NODE_TARGET_BACKUP_FILE:-}" \
  -v "$OUTPUT_DIR:/work/out" \
  "$IMAGE_NAME"
