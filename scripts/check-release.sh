#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid VERSION' >&2; exit 1; }
if [[ $# -gt 0 && $1 != "$version" ]]; then
    echo "Tag $1 does not match VERSION ($version)" >&2
    exit 1
fi
base=$(awk '/^FROM / {print $2}' Dockerfile)
[[ $base == "redis:$version-bookworm@sha256:"* && ${base#*@sha256:} =~ ^[0-9a-f]{64}$ ]] || {
    echo "Pin the official Redis $version multi-platform base by digest" >&2
    exit 1
}
for compose in docker-compose.yml docker-compose.gitlab.yml; do
    grep -Fxq "    image: huchengsheng/redis:$version" "$compose" || {
        echo "Incorrect image in $compose" >&2
        exit 1
    }
done
docker compose config --quiet
sh -n entrypoint.sh
for script in scripts/*.sh; do bash -n "$script"; done
