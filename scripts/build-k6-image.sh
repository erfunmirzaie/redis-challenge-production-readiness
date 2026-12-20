#!/usr/bin/env bash

set -euo pipefail

VERSION="1.0.0"
ARCHIVE="k6-v${VERSION}-linux-amd64.tar.gz"
CHECKSUMS="k6-v${VERSION}-checksums.txt"
IMAGE="redis-challenge-k6:${VERSION}"

RELEASE_URL="https://github.com/grafana/k6/releases/download/v${VERSION}"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cd "$WORK_DIR"

echo "========== DOWNLOAD K6 =========="

curl -fL --retry 3 \
    -o "$ARCHIVE" \
    "$RELEASE_URL/$ARCHIVE"

curl -fL --retry 3 \
    -o "$CHECKSUMS" \
    "$RELEASE_URL/$CHECKSUMS"

echo "========== VERIFY CHECKSUM =========="

awk -v name="$ARCHIVE" \
    '$2 == name || $2 == "*" name' \
    "$CHECKSUMS" > archive.sha256

test -s archive.sha256

sha256sum -c archive.sha256

echo "========== EXTRACT BINARY =========="

tar -xzf "$ARCHIVE"

mkdir -p build

install -m 755 \
    "k6-v${VERSION}-linux-amd64/k6" \
    build/k6

echo "========== CREATE DOCKERFILE =========="

cat > build/Dockerfile <<'DOCKERFILE'
FROM alpine:3.22

COPY k6 /usr/local/bin/k6

ENV HOME=/tmp

USER 12345:12345

ENTRYPOINT ["/usr/local/bin/k6"]
DOCKERFILE

echo "========== BUILD LOCAL IMAGE =========="

docker build \
    --pull=false \
    --platform linux/amd64 \
    -t "$IMAGE" \
    build

echo "========== VERIFY IMAGE =========="

docker run --rm "$IMAGE" version

echo "[PASS] Local k6 image is ready."
