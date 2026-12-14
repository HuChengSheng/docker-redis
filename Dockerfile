FROM redis:8.12.2-trixie@sha256:e490f9a6ba3361161b216cfd6f2fc4126c6e41d63b4c3611fb36dd3f14757030

LABEL org.opencontainers.image.title="Redis for docker-gitlab" \
      org.opencontainers.image.source="https://github.com/HuChengSheng/docker-redis"

# The official entrypoint automatically loads every .so in modules/.
# Keep that directory empty and select the bundled binaries at startup.
RUN cd /usr/local/lib/redis && mv modules optional && mkdir modules \
 && for file in rejson redisearch redisbloom redistimeseries; do test -s "optional/$file.so" || exit 1; done

COPY --chmod=644 runtime/redis.conf /usr/local/etc/redis.conf
COPY --chmod=755 runtime/redis-* /usr/local/bin/
COPY --chmod=755 entrypoint.sh /usr/local/bin/gitlab-redis-entrypoint

# The official image provides /data, EXPOSE 6379 and the redis user.
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=6 \
  CMD redis-admin --raw ping | grep -qx PONG

ENTRYPOINT ["gitlab-redis-entrypoint"]
CMD ["redis-server"]
