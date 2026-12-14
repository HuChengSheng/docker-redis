#!/bin/sh
set -eu

# docker-gitlab passes "--loglevel warning" as one Compose argument.
case "${1:-}" in
    -*) set -- redis-server "$@" ;;
esac

if [ "${1:-}" = redis-server ]; then
    shift
    case "${1:-}" in
        --version|-v|--help|-h|--test-memory|--check-system) ;;
        ''|-*) set -- /usr/local/etc/redis.conf "$@" ;;
    esac
    set -- redis-server "$@"
fi

# Retain upstream volume ownership handling and privilege drop.
exec /usr/local/bin/docker-entrypoint.sh "$@"
