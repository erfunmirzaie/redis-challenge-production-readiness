#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

echo "========== PREREQUISITES =========="

for tool in docker curl openssl python3; do

    command -v "$tool" >/dev/null

    echo "[PASS] $tool available"

done

docker info >/dev/null
docker compose version

if [[ "${1:-}" == "--verify-only" ]]; then
    bash scripts/validation/verify-lab.sh
    exit 0
fi

if [[ $# -ne 0 ]]; then
    echo "Usage: $0 [--verify-only]"
    exit 1
fi

echo "========== ENVIRONMENT CONFIGURATION =========="

# Prevent shell variables from overriding deployment settings.
unset APP_IMAGE APP_PORT REDIS_PASSWORD GRAFANA_ADMIN_PASSWORD

if [[ ! -f .env ]]; then

    umask 077

    {
        echo "APP_IMAGE=shop-catalog-simple:ha-1"
        echo "APP_PORT=8081"
        echo "REDIS_PASSWORD=$(openssl rand -hex 32)"
        echo "GRAFANA_ADMIN_PASSWORD=$(openssl rand -hex 24)"
    } > .env

    echo "[PASS] Environment configuration created."

else

    echo "[SKIP] Existing environment configuration preserved."

fi

chmod 600 .env

python3 - <<'PY'
from pathlib import Path

values = dict(
    line.split("=", 1)
    for line in Path(".env").read_text().splitlines()
    if line and not line.startswith("#") and "=" in line
)

for key in ("REDIS_PASSWORD", "GRAFANA_ADMIN_PASSWORD"):
    if not values.get(key) or values[key] == "CHANGE_ME":
        raise SystemExit(f"Invalid configuration: {key}")

print("[PASS] Credentials configured.")
PY

echo "========== VALIDATE COMPOSE =========="

docker compose config --quiet

echo "========== PREPARE IMAGES =========="

IMAGES=$(docker compose config --images | sort -u)

while IFS= read -r image; do

    [[ -n "$image" ]] || continue

    if docker image inspect "$image" >/dev/null 2>&1; then

        echo "[SKIP] Image available: $image"

    elif [[ "$image" == "shop-catalog-simple:ha-1" ]]; then

        docker build \
            --pull=false \
            --platform linux/amd64 \
            --provenance=false \
            --sbom=false \
            -t "$image" \
            .

    else

        docker pull --platform linux/amd64 "$image"

    fi

done <<< "$IMAGES"

echo "========== START ENVIRONMENT =========="

docker compose up -d \
    --pull never \
    --wait \
    --wait-timeout 120

echo "========== FINAL VERIFICATION =========="

bash scripts/validation/verify-lab.sh

echo
echo "Application:  http://localhost:8081"
echo "Grafana:      http://localhost:3001"
echo "Prometheus:   http://localhost:9091"
echo "Alertmanager: http://localhost:9094"

echo "BOOTSTRAP COMPLETED SUCCESSFULLY"
