FROM redis:7.4.12-bookworm@sha256:6b645a37f49b0546582468706b32e71a8b7fbb5ba4583d0f9e27a8004716b738 AS core

LABEL org.opencontainers.image.title="Redis for docker-gitlab" \
      org.opencontainers.image.source="https://github.com/HuChengSheng/docker-redis"

COPY --chmod=644 runtime/redis.conf /usr/local/etc/redis.conf
COPY --chmod=755 runtime/redis-* /usr/local/bin/
COPY --chmod=755 entrypoint.sh /usr/local/bin/gitlab-redis-entrypoint

# The official image provides /data, EXPOSE 6379 and the redis user.
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=6 \
  CMD redis-admin --raw ping | grep -qx PONG

ENTRYPOINT ["gitlab-redis-entrypoint"]
CMD ["redis-server"]

# Optional legacy binaries only. The standard image stays on the same
# patched Redis server and does not include or run Redis Stack.
FROM redis/redis-stack-server:7.4.0-v8@sha256:798ab84d9f266936b034ab11c4d04a2b8e4b441884c5aa7d17ac951eefdf742a AS legacy
FROM core AS stack
COPY --from=legacy --chown=root:root /opt/redis-stack/lib/rejson.so \
    /opt/redis-stack/lib/redisearch.so /opt/redis-stack/lib/redisbloom.so \
    /opt/redis-stack/lib/redistimeseries.so /usr/local/lib/redis/optional/

FROM core AS standard
