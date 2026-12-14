#!/bin/bash
set -euo pipefail
upstream=/usr/local/bin/docker-entrypoint.sh

# Preserve the upstream CLI, including commands such as redis-cli and sh.
case "${1:-}" in
    redis-server) shift ;;
    -*|*.conf) ;;
    *) exec "$upstream" "$@" ;;
esac
case "${1:-}" in
    --version|-v|--help|-h|--test-memory|--check-system) exec "$upstream" redis-server "$@" ;;
esac

# shellcheck source=runtime/redis-topology
source /usr/local/bin/redis-topology
config=/usr/local/etc/redis.conf
if [[ $# -gt 0 && $1 != -* ]]; then
    config=$1
    shift
fi
args=(redis-server "$config")
if [[ $mode == sentinel && ( $config != /usr/local/etc/redis.conf || $# -gt 0 ) ]]; then
    fail "Sentinel uses managed configuration. Remove server command overrides"
fi
if [[ -n ${REDIS_SENTINEL_HOSTS:-} ]]; then args=(redis-server --include "$config"); fi
configure_role

# Only accept fixed module identifiers. Always load JSON before Search.
modules=${REDIS_MODULES:-}
modules=${modules,,}
if [[ -n $modules ]]; then
    dir=/usr/local/lib/redis/optional
    [[ -d $dir ]] || fail "REDIS_MODULES requires Redis 8 or the optional Redis 7 stack build"
    [[ $modules != *$'\n'* && $modules != *, ]] || fail "Invalid REDIS_MODULES list"
    IFS=, read -ra requested <<< "$modules"
    declare -A files=([json]=rejson [search]=redisearch [bloom]=redisbloom [timeseries]=redistimeseries)
    declare -A enabled=()
    for name in "${requested[@]}"; do
        name=${name#"${name%%[![:blank:]]*}"}
        name=${name%"${name##*[![:blank:]]}"}
        case "$name" in
            json|search|bloom|timeseries) enabled[$name]=1 ;;
            all) (( ${#requested[@]} == 1 )) || fail "Use REDIS_MODULES=all on its own"
                 enabled[all]=1 ;;
            *) fail "Invalid REDIS_MODULES entry. Choose json, search, bloom, timeseries or all" ;;
        esac
    done
    for name in json search bloom timeseries; do
        if [[ -n ${enabled[all]:-} || -n ${enabled[$name]:-} ]]; then
            file="$dir/${files[$name]}.so"
            [[ -r $file ]] || fail "Missing module $name"
            args+=(--loadmodule "$file")
        fi
    done
fi

if [[ -n ${REDIS_MAXMEMORY:-} ]]; then
    [[ ${REDIS_MAXMEMORY,,} =~ ^[0-9]+([kmgt]b?|b)?$ ]] || fail "Invalid REDIS_MAXMEMORY"
    args+=(--maxmemory "$REDIS_MAXMEMORY")
fi
case "${REDIS_MAXMEMORY_POLICY:-}" in
    '') ;;
    noeviction|allkeys-lru|allkeys-lfu|allkeys-random|volatile-lru|volatile-lfu|volatile-random|volatile-ttl)
        args+=(--maxmemory-policy "$REDIS_MAXMEMORY_POLICY") ;;
    *) fail "Invalid REDIS_MAXMEMORY_POLICY" ;;
esac
case "${REDIS_LOGLEVEL:-}" in
    '') ;;
    debug|verbose|notice|warning|nothing) args+=(--loglevel "$REDIS_LOGLEVEL") ;;
    *) fail "Invalid REDIS_LOGLEVEL" ;;
esac
case "${REDIS_APPENDONLY:-}" in
    '') ;;
    yes|no) args+=(--appendonly "$REDIS_APPENDONLY") ;;
    *) fail "REDIS_APPENDONLY must be yes or no" ;;
esac

# Avoid silently starting with the wrong dataset in the standard volume.
# Custom config files are responsible for their own persistence settings.
if [[ $config == /usr/local/etc/redis.conf ]]; then
    aof=${REDIS_APPENDONLY:-no}
    previous=''
    for option in "$@"; do
        case "${option,,}" in
            '--appendonly yes') aof=yes ;;
            '--appendonly no') aof=no ;;
            yes|no) if [[ $previous == --appendonly ]]; then aof=${option,,}; fi ;;
        esac
        previous=${option,,}
    done
    if [[ -e /data/appendonlydir/appendonly.aof.manifest || -e /data/appendonly.aof ]]; then
        [[ $aof == yes ]] || fail "Existing AOF detected. Restore REDIS_APPENDONLY=yes or migrate first"
    elif [[ $aof == yes && -e /data/dump.rdb ]]; then
        fail "Existing RDB detected. Migrate to AOF on the running server before changing REDIS_APPENDONLY"
    fi
fi

# Keep upstream volume handling and privilege drop. CLI flags take precedence.
exec "$upstream" "${args[@]}" "$@"
