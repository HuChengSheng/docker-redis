FROM redis:7.2.17-bookworm@sha256:8ee762cfc4d740ebe5f1371b108487a129cf5fd68b40156d183fc17f0ae512dc AS core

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
FROM redis/redis-stack-server:7.2.0-v20@sha256:510eff3742421043ace349f53ff071618520ea1f13d4d7826a65986784b8c36f AS legacy
FROM core AS stack
COPY --from=legacy --chown=root:root /opt/redis-stack/lib/rejson.so \
    /opt/redis-stack/lib/redisearch.so /opt/redis-stack/lib/redisbloom.so \
    /opt/redis-stack/lib/redistimeseries.so /usr/local/lib/redis/optional/

FROM core AS standard
