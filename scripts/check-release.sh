#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid VERSION' >&2; exit 1; }
if [[ $# -gt 0 && $1 != "$version" ]]; then
    echo "Tag $1 does not match VERSION ($version)" >&2
    exit 1
fi
base=$(awk '/^FROM redis:/ {print $2}' Dockerfile)
variant=bookworm
if [[ $version == 8.* ]]; then variant=trixie; fi
[[ $base == "redis:$version-$variant@sha256:"* && ${base#*@sha256:} =~ ^[0-9a-f]{64}$ ]] || {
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
if [[ $version == 7.* ]]; then
    grep -Fxq "    image: huchengsheng/redis:$version-stack" docker-compose.stack.yml
    docker compose -f docker-compose.yml -f docker-compose.stack.yml config --quiet
fi
bash -n entrypoint.sh
for script in scripts/*.sh; do bash -n "$script"; done
for topology in replication sentinel cluster; do
    compose="docker-compose.$topology.yml"
    grep -Fxq "  image: huchengsheng/redis:$version" "$compose"
    docker compose -f "$compose" config --quiet
done
for script in runtime/redis-*; do bash -n "$script"; done
