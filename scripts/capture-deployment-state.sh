#!/usr/bin/env bash

set -euo pipefail

echo "========== APPLICATION IMAGES =========="

for service in app app2; do

    echo "$service"

    docker inspect \
        --format '{{.Config.Image}} {{.Image}} {{.State.Health.Status}}' \
        "$(docker compose ps -q "$service")"

done

echo "========== INFRASTRUCTURE CONTAINERS =========="

for service in \
    redis \
    nginx \
    prometheus \
    grafana \
    alertmanager \
    redis-exporter \
    blackbox-exporter
do

    echo "$service"

    docker inspect \
        --format '{{.Id}}' \
        "$(docker compose ps -q "$service")"

done

echo "========== REDIS VOLUME =========="

docker inspect \
    --format '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Name}}{{end}}{{end}}' \
    "$(docker compose ps -q redis)"

echo "========== DEPLOYMENT CONFIGURATION =========="

grep '^APP_IMAGE=' .env
