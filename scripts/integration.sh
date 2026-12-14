#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat VERSION)
image=${1:-huchengsheng/redis:$version}
project="redis-test-$$-$RANDOM"
server="$project-server"
volume="$project-data"

cleanup() {
    if [[ $? != 0 ]]; then docker logs "$server" 2>&1 || true; fi
    docker rm -fv "$server" >/dev/null 2>&1 || true
    docker volume rm "$volume" >/dev/null
    docker network rm "$project" >/dev/null
}
expect() {
    if [[ $1 != "$2" ]]; then
        printf 'Expected <%s>, got <%s>\n' "$1" "$2" >&2
        exit 1
    fi
}
start() {
    docker run -d --name "$server" --network "$project" --network-alias redis \
        -v "$volume:/data" "$image" "$@" >/dev/null
    for ((i=0; i<45; i++)); do
        case $(docker inspect -f '{{.State.Status}}:{{.State.Health.Status}}' "$server") in
            running:healthy) return ;;
            running:starting) sleep 1 ;;
            *) break ;;
        esac
    done
    echo 'Redis failed its health check' >&2
    exit 1
}
client() {
    docker run --rm --network "$project" "$image" redis-cli --raw -h redis -p 6379 -n 0 "$@"
}

docker network create "$project" >/dev/null
docker volume create "$volume" >/dev/null
trap cleanup EXIT
start
expect "$version" "$(client info server | sed -n 's/^redis_version://p' | tr -d '\r')"
expect PONG "$(client ping)"
expect '' "$(docker port "$server")"
expect "$(docker exec "$server" id -u redis)" "$(docker exec "$server" awk '/^Uid:/{print $2}' /proc/1/status)"
expect noeviction "$(client config get maxmemory-policy | tail -1)"
expect /data "$(client config get dir | tail -1)"
expect OK "$(client set gitlab:test persisted)"
expect 1 "$(client rpush queue:default job)"
docker stop -t 30 "$server" >/dev/null
docker rm "$server" >/dev/null

# Reuse the volume and the exact argument format in docker-gitlab.
start '--loglevel warning' --maxclients 512
expect warning "$(client config get loglevel | tail -1)"
expect 512 "$(client config get maxclients | tail -1)"
expect '900 1 300 100 60 10000' "$(client config get save | tail -1)"
expect persisted "$(client get gitlab:test)"
expect job "$(client lpop queue:default)"
echo "Redis $version passed on $(docker image inspect -f '{{.Architecture}}' "$image")"
