FROM redis:7.4.12-bookworm@sha256:6b645a37f49b0546582468706b32e71a8b7fbb5ba4583d0f9e27a8004716b738

LABEL org.opencontainers.image.title="Redis for docker-gitlab" \
      org.opencontainers.image.source="https://github.com/HuChengSheng/docker-redis"

COPY --chmod=644 runtime/redis.conf /usr/local/etc/redis.conf
COPY --chmod=755 entrypoint.sh /usr/local/bin/gitlab-redis-entrypoint

# The official image provides /data, EXPOSE 6379 and the redis user.
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=6 \
  CMD redis-cli --raw ping | grep -qx PONG

ENTRYPOINT ["gitlab-redis-entrypoint"]
CMD ["redis-server"]
