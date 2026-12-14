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
options=()
start() {
    docker run -d --name "$server" --network "$project" --network-alias redis \
        -v "$volume:/data" "${options[@]}" "$image" "$@" >/dev/null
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
    docker exec "$server" redis-cli --raw "$@"
}

docker network create "$project" >/dev/null
docker volume create "$volume" >/dev/null
trap cleanup EXIT
start
expect "$version" "$(client info server | sed -n 's/^redis_version://p' | tr -d '\r')"
expect PONG "$(docker run --rm --network "$project" "$image" redis-cli -h redis -p 6379 -n 0 ping)"
expect '[]' "$(docker exec "$server" redis-cli --json module list | jq -c '[.[] | select(.name != "vectorset")]')"
expect '' "$(docker port "$server")"
expect "$(docker exec "$server" id -u redis)" "$(docker exec "$server" awk '/^Uid:/{print $2}' /proc/1/status)"
expect noeviction "$(client config get maxmemory-policy | tail -1)"
expect /data "$(client config get dir | tail -1)"
expect OK "$(client set gitlab:test persisted)"
expect 1 "$(client rpush queue:default job)"
docker stop -t 30 "$server" >/dev/null
docker rm "$server" >/dev/null

# Reuse the volume and the exact argument format in docker-gitlab.
options=(-e REDIS_MAXMEMORY=128mb -e REDIS_MAXMEMORY_POLICY=allkeys-lru -e REDIS_LOGLEVEL=notice)
start '--loglevel warning' --maxclients 512
expect warning "$(client config get loglevel | tail -1)"
expect 134217728 "$(client config get maxmemory | tail -1)"
expect allkeys-lru "$(client config get maxmemory-policy | tail -1)"
expect 512 "$(client config get maxclients | tail -1)"
expect '900 1 300 100 60 10000' "$(client config get save | tail -1)"
expect persisted "$(client get gitlab:test)"
expect job "$(client lpop queue:default)"
docker rm -fv "$server" >/dev/null
reject() {
    local output
    if output=$(timeout 20 docker run --rm --network none -v "$volume:/data" -e "$1" "$image" 2>&1); then
        echo "Unexpected success with $1" >&2
        exit 1
    fi
    [[ $output == *"$2"* ]] || { echo "$output" >&2; exit 1; }
}
reject REDIS_APPENDONLY=yes "Existing RDB"
reject REDIS_LOGLEVEL=unknown "Invalid REDIS_LOGLEVEL"
reject REDIS_MAXMEMORY_POLICY=other "Invalid REDIS_MAXMEMORY_POLICY"
reject REDIS_MAXMEMORY=-1 "Invalid REDIS_MAXMEMORY"
if [[ $version == 7.* ]]; then
    reject REDIS_MODULES=json "requires Redis 8"
fi

docker volume rm "$volume" >/dev/null
docker volume create "$volume" >/dev/null
options=(-e REDIS_APPENDONLY=yes)
start
expect yes "$(client config get appendonly | tail -1)"
expect OK "$(client set aof:test saved)"
docker stop -t 30 "$server" >/dev/null
docker rm "$server" >/dev/null
reject REDIS_APPENDONLY=no "Existing AOF"
start
expect saved "$(client get aof:test)"

# Use a different temporary container to test a file-only secret. This
# covers the same paths used by the Compose secret and the health check.
docker rm -fv "$server" >/dev/null
secret_dir=$(mktemp -d)
trap 'rm -f "$secret_dir/password"; rmdir "$secret_dir"; cleanup' EXIT
printf '%s\n' 'secret with spaces #42' > "$secret_dir/password"
options=(-e REDIS_APPENDONLY=yes -e REDIS_PASSWORD_FILE=/run/secrets/password
    -v "$secret_dir/password:/run/secrets/password:ro")
start
[[ $(client ping) == *NOAUTH* ]]
expect PONG "$(docker exec "$server" redis-admin ping)"
expect saved "$(docker exec "$server" redis-admin get aof:test)"
echo "Redis $version passed on $(docker image inspect -f '{{.Architecture}}' "$image")"
