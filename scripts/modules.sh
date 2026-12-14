#!/usr/bin/env bash
# Exercise optional binaries against a real server on the runner architecture.
set -euo pipefail
image=${1:?pass the image tag}
name="modules-$$-$RANDOM"
volume="$name-data"
cleanup() {
    if (( $? != 0 )); then docker logs "$name" 2>&1 || true; fi
    docker rm -fv "$name" >/dev/null 2>&1 || true
    docker volume rm "$volume" >/dev/null
}
docker volume create "$volume" >/dev/null
trap cleanup EXIT
cli() { docker exec "$name" redis-cli --raw "$@"; }
launch() {
    local modules=$1
    shift
    docker run -d --name "$name" --network none -e REDIS_MODULES="$modules" \
        "$@" "$image" >/dev/null
}
start() {
    launch "$@"
    for ((i=0; i<60; i++)); do
        if [[ $(cli ping 2>/dev/null) == PONG ]]; then return; fi
        sleep 0.25
    done
    echo "Redis did not start for '$1'" >&2
    exit 1
}
reject() {
    launch "$@"
    local code
    code=$(timeout 20 docker wait "$name")
    [[ $code != 0 ]] || { echo "Unexpected success for '$1'" >&2; exit 1; }
    docker rm -v "$name" >/dev/null
}
check_list() {
    local actual
    actual=$(docker exec "$name" redis-cli --json module list |
        jq -r '[.[].name | select(. != "vectorset")] | sort | join(",")')
    [[ $actual == "$1" ]] || { echo "Expected '$1', got '$actual'" >&2; exit 1; }
}
for pair in ':' 'json:ReJSON' 'search:search' 'bloom:bf' 'timeseries:timeseries'; do
    start "${pair%:*}"
    expected=${pair#*:}
    check_list "$expected"
    docker rm -fv "$name" >/dev/null
done
reject 'json,../other'
reject 'all,bloom'
reject 'json,,bloom'

start ' Search, JSON,json ' -v "$volume:/data"
check_list 'ReJSON,search'
[[ $(cli FT.CREATE idx ON JSON SCHEMA '$.title' AS title TEXT) == OK ]]
[[ $(cli JSON.SET doc '$' '{"title":"hello"}') == OK ]]
[[ $(cli FT.SEARCH idx hello NOCONTENT | head -1) == 1 ]]
[[ $(cli save) == OK ]]
docker rm -fv "$name" >/dev/null

# Redis must reject the incompatible snapshot and leave it recoverable.
reject '' -v "$volume:/data"
start all -v "$volume:/data"
check_list 'ReJSON,bf,search,timeseries'
[[ $(cli JSON.GET doc) == '{"title":"hello"}' ]]
[[ $(cli BF.ADD visits example) == 1 ]]
[[ $(cli TS.ADD samples 1234 42) == 1234 ]]
[[ $(cli save) == OK ]]
docker rm -fv "$name" >/dev/null

start 'timeseries,bloom,search,json' -v "$volume:/data"
[[ $(cli BF.EXISTS visits example) == 1 ]]
[[ $(cli TS.GET samples | tail -1) == 42 ]]
[[ $(cli JSON.GET doc) == '{"title":"hello"}' ]]
echo "Module selection and snapshot recovery passed for $image"
