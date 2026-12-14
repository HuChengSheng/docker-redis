# Redis for docker-gitlab

Redis on Linux AMD64 and ARM64 with a persistent `/data` volume, a PING health check and `noeviction` for Sidekiq queues.

Choose an available numeric tag from the registry. Put Redis and GitLab on the same trusted network. The default client uses no password, so keep port 6379 private.

```sh
docker network create gitlab-net
docker run -d --name redis --network gitlab-net --restart always \
  --stop-timeout 60 -v redis-data:/data "huchengsheng/redis:${VERSION:?Set VERSION to a published tag}"
docker exec redis redis-cli ping
```

Use `REDIS_HOST=redis`, `REDIS_PORT=6379` and `REDIS_DB_NUMBER=0` in GitLab. For an existing Compose deployment, follow the [integration and migration guide](https://github.com/HuChengSheng/docker-redis#use-with-gitlab) to preserve the original volume.

[Source](https://github.com/HuChengSheng/docker-redis) · [中文说明](https://github.com/HuChengSheng/docker-redis/blob/main/README_zh.md)
