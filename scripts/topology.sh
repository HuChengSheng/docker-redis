#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
topology=${1:?expected replication, sentinel or cluster}
case $topology in replication|sentinel|cluster) ;; *) exit 2 ;; esac
project="redis-$topology-$$-$RANDOM"
compose=(docker compose -p "$project" -f "docker-compose.$topology.yml")
# shellcheck disable=SC2016 # Literal test password with quoting characters.
export REDIS_PASSWORD='test only $pecial #"value"\pass'
export REDIS_SENTINEL_MASTER_NAME=integration
export REDIS_SENTINEL_DOWN_AFTER=4000
unset REDIS_PASSWORD_FILE
cleanup() {
    if (( $? != 0 )); then "${compose[@]}" logs --tail 20 || true; fi
    "${compose[@]}" down -v --timeout 10 >/dev/null
}
trap cleanup EXIT
admin() {
    local service=$1
    shift
    timeout 5 docker exec "$project-$service-1" redis-admin --raw "$@"
}
await() {
    local expected=$1 result=''
    shift
    for _ in {1..60}; do
        result=$("$@" 2>/dev/null || true)
        if [[ $result == "$expected" ]]; then return 0; fi
        sleep 1
    done
    printf 'Expected %s, got %s from %s\n' "$expected" "$result" "$*" >&2
    exit 1
}
role() { admin "$1" role | head -1; }
elected() { admin sentinel-1 sentinel get-master-addr-by-name integration | head -1; }
discovered() {
    admin "$1" --json sentinel replicas integration | jq 'length'
}
cluster_ready() {
    admin redis-2 cluster info | tr -d '\r' | grep -x 'cluster_state:ok'
}
if [[ $topology == cluster ]]; then
    "${compose[@]}" up -d --no-build
    init=$(docker inspect -f '{{.Id}}' "$project-cluster-init-1")
    [[ $(timeout 120 docker wait "$init") == 0 ]]
    await cluster_state:ok cluster_ready
    # cluster-test hashes to slot 14783 on the third primary.
    [[ $(admin redis-2 -c set cluster-test persisted) == OK ]]
    await 1 admin redis-3 wait 1 2000
    "${compose[@]}" stop redis-3
    await persisted admin redis-2 -c get cluster-test
    "${compose[@]}" start redis-3
    await slave role redis-3
    await cluster_state:ok cluster_ready
    "${compose[@]}" run --rm --no-deps cluster-init
else
    "${compose[@]}" up -d --no-build --wait --wait-timeout 90
    [[ $(docker exec "$project-redis-primary-1" redis-cli ping) == *NOAUTH* ]]
    [[ $(admin redis-primary set verify replicated) == OK ]]
    for replica in redis-replica-1 redis-replica-2; do
        await replicated admin "$replica" get verify
        [[ $(admin "$replica" set verify blocked) == *READONLY* ]]
    done
    if [[ $topology == sentinel ]]; then
        await redis-primary elected
        # Replication can be live before Sentinel's next INFO polling cycle.
        # Every voter must have discovered the replicas before killing the seed.
        for voter in sentinel-1 sentinel-2 sentinel-3; do
            await 2 discovered "$voter"
            [[ $(admin "$voter" sentinel ckquorum integration) == "OK 3"* ]]
        done
        "${compose[@]}" stop redis-primary
        for _ in {1..60}; do
            promoted=$(elected || true)
            if [[ $promoted == redis-replica-* ]]; then break; fi
            sleep 1
        done
        [[ $promoted == redis-replica-* ]]
        await master role "$promoted"
        await replicated admin "$promoted" get verify
        [[ $(admin "$promoted" set verify promoted) == OK ]]
        "${compose[@]}" start redis-primary
        await slave role redis-primary
        await promoted admin redis-primary get verify
        "${compose[@]}" down
        "${compose[@]}" up -d --no-build --wait --wait-timeout 90
        await "$promoted" elected
        await master role "$promoted"
        await promoted admin "$promoted" get verify
    fi
fi
echo "Passed: $topology"
