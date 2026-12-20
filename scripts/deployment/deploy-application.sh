#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

: "${DEPLOY_DIR:?DEPLOY_DIR is required}"
: "${PUBLISHED_IMAGE:?PUBLISHED_IMAGE is required}"
: "${PUBLISHED_DIGEST_REF:?Published digest is required}"
: "${PUBLISHED_IMAGE_ID:?Published image ID is required}"

ROLLBACK_DRILL="${ROLLBACK_DRILL:-0}"

case "$ROLLBACK_DRILL" in
    0)
        ;;
    1)
        [[ "${CI_JOB_MANUAL:-}" == "true" ]]
        [[ "${CI_ENVIRONMENT_NAME:-}" == "docker-lab" ]]
        echo "[WARNING] Controlled rollback drill enabled."
        ;;
    *)
        echo "[FAIL] Invalid ROLLBACK_DRILL value."
        exit 1
        ;;
esac

DC=(
    docker compose
    --project-directory "$DEPLOY_DIR"
    --env-file "$DEPLOY_DIR/.env"
    -f "$DEPLOY_DIR/compose.yaml"
    -p redis-challenge-simple
)

TOUCHED=()
AUTH_DIR=""

smoke() {
    bash "$ROOT_DIR/scripts/validation/smoke-test.sh"
}

container_id() {
    "${DC[@]}" ps -q "$1"
}

current_image() {
    docker inspect \
        --format '{{.Config.Image}}' \
        "$(container_id "$1")"
}

wait_healthy() {
    local service="$1"
    local image="$2"
    local expected_id="$3"
    local cid
    local actual

    for attempt in $(seq 1 30); do

        cid=$(container_id "$service")

        if [[ -n "$cid" ]]; then

            actual=$(docker inspect \
                --format '{{.State.Health.Status}}|{{.Config.Image}}|{{.Image}}' \
                "$cid" 2>/dev/null || true)

            if [[ "$actual" == "healthy|$image|$expected_id" ]]; then
                echo "[PASS] $service is healthy."
                return 0
            fi
        fi

        echo "Waiting for $service: $attempt/30"
        sleep 2

    done

    echo "[FAIL] $service did not become healthy."
    return 1
}

deploy_one() {
    local service="$1"
    local image="$2"
    local image_id="$3"

    echo "Deploying $service using $image"

    APP_IMAGE="$image" "${DC[@]}" up -d \
        --no-deps \
        --force-recreate \
        --pull never \
        "$service" || return 1

    wait_healthy "$service" "$image" "$image_id" || return 1

    # Allow Nginx Docker DNS resolution to refresh.
    sleep 6
}

finish() {
    local result=$?

    trap - EXIT
    set +e

    if (( result != 0 && ${#TOUCHED[@]} > 0 )); then

        echo "========== AUTOMATIC ROLLBACK =========="

        local rollback_failed=0

        for ((i=${#TOUCHED[@]}-1; i>=0; i--)); do

            deploy_one \
                "${TOUCHED[$i]}" \
                "$PREVIOUS_IMAGE" \
                "$PREVIOUS_ID" || rollback_failed=1

        done

        if (( rollback_failed == 0 )) &&
           [[ "$(current_image app)" == "$PREVIOUS_IMAGE" ]] &&
           [[ "$(current_image app2)" == "$PREVIOUS_IMAGE" ]] &&
           smoke
        then

            echo "[PASS] Previous release restored successfully."

        else

            echo "[CRITICAL] Rollback validation failed."

        fi

    fi

    if [[ -n "$AUTH_DIR" ]]; then
        rm -rf "$AUTH_DIR"
    fi

    exit "$result"
}

trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "========== PREFLIGHT =========="

"${DC[@]}" config --quiet

smoke

PREVIOUS_IMAGE=$(current_image app)

test "$PREVIOUS_IMAGE" = "$(current_image app2)"

PREVIOUS_ID=$(docker image inspect \
    --format '{{.Id}}' \
    "$PREVIOUS_IMAGE")

wait_healthy app "$PREVIOUS_IMAGE" "$PREVIOUS_ID"
wait_healthy app2 "$PREVIOUS_IMAGE" "$PREVIOUS_ID"

echo "Previous image: $PREVIOUS_IMAGE"
echo "New image: $PUBLISHED_IMAGE"

echo "========== PULL VERIFIED IMAGE =========="

AUTH_DIR=$(mktemp -d)

export DOCKER_CONFIG="$AUTH_DIR"

printf '%s' "$CI_REGISTRY_PASSWORD" |
    docker login "$CI_REGISTRY" \
        --username "$CI_REGISTRY_USER" \
        --password-stdin

docker pull \
    --platform linux/amd64 \
    "$PUBLISHED_DIGEST_REF"

ACTUAL_ID=$(docker image inspect \
    --format '{{.Id}}' \
    "$PUBLISHED_DIGEST_REF")

test "$ACTUAL_ID" = "$PUBLISHED_IMAGE_ID"

docker tag "$PUBLISHED_DIGEST_REF" "$PUBLISHED_IMAGE"

docker logout "$CI_REGISTRY"

echo "========== UPDATE APPLICATION 1 =========="

TOUCHED+=(app)

deploy_one app "$PUBLISHED_IMAGE" "$PUBLISHED_IMAGE_ID"

smoke

if [[ "$ROLLBACK_DRILL" == 1 ]]; then
    echo "[DRILL] Injecting controlled deployment failure."
    exit 1
fi

echo "========== UPDATE APPLICATION 2 =========="

TOUCHED+=(app2)

deploy_one app2 "$PUBLISHED_IMAGE" "$PUBLISHED_IMAGE_ID"

echo "========== FINAL VALIDATION =========="

wait_healthy app "$PUBLISHED_IMAGE" "$PUBLISHED_IMAGE_ID"
wait_healthy app2 "$PUBLISHED_IMAGE" "$PUBLISHED_IMAGE_ID"

smoke

echo "========== PERSIST DEPLOYED IMAGE =========="

python3 - "$DEPLOY_DIR/.env" "$PUBLISHED_IMAGE" <<'PY'
import os
import sys
import tempfile
from pathlib import Path

path = Path(sys.argv[1])
image = sys.argv[2]

metadata = path.stat()

lines = path.read_text().splitlines()

matches = [
    i for i, line in enumerate(lines)
    if line.startswith("APP_IMAGE=")
]

assert len(matches) == 1

lines[matches[0]] = f"APP_IMAGE={image}"

with tempfile.NamedTemporaryFile(
    mode="w",
    dir=path.parent,
    delete=False,
) as temp:

    os.fchown(temp.fileno(), metadata.st_uid, metadata.st_gid)
    os.fchmod(temp.fileno(), 0o600)

    temp.write("\n".join(lines) + "\n")

    temporary_path = temp.name

os.replace(temporary_path, path)

print("[PASS] Deployment configuration updated.")
PY

TOUCHED=()

"${DC[@]}" ps

echo "========== DEPLOYMENT SUCCESS =========="
echo "Image: $PUBLISHED_IMAGE"
echo "Digest: $PUBLISHED_DIGEST_REF"
