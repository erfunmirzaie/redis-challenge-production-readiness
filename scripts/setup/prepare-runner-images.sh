#!/usr/bin/env bash

set -euo pipefail

VERSION="19.6.3"

RUNNER="gitlab/gitlab-runner:alpine-v${VERSION}"
HELPER="gitlab/gitlab-runner-helper:alpine-latest-v${VERSION}"
LOCAL_HELPER="gitlab-runner-helper-local:x86_64-v${VERSION}"

docker pull --platform linux/amd64 "$RUNNER"

docker pull --platform linux/amd64 "$HELPER"

docker pull --platform linux/amd64 alpine:3.22

docker tag "$HELPER" "$LOCAL_HELPER"

docker run --rm "$RUNNER" --version

docker run --rm \
    --entrypoint gitlab-runner-helper \
    "$LOCAL_HELPER" --version

echo "GitLab Runner images are ready."
