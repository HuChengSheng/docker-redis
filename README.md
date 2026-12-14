# Redis for docker-gitlab

[简体中文](README_zh.md) · [Build status](https://github.com/HuChengSheng/docker-redis/actions/workflows/build.yml) · [Release checklist](maintenance/RELEASE.md)

Run Redis **7.4.12** on Linux AMD64 or ARM64 alongside [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab) and [docker-postgresql](https://github.com/HuChengSheng/docker-postgresql). The image pins the [official Redis image](https://hub.docker.com/_/redis) by digest and keeps its non-root server, `/data` volume and command-line interface.

**Network safety** — GitLab's default client connects without a password. Keep Redis on a trusted Docker network. Anyone who can reach port 6379 can read and modify data. Neither Compose example publishes this port.

## Use with GitLab

Check out both repositories side by side. If you already run docker-gitlab, use its existing checkout and Compose project name so Docker reuses the same volume. Back up the volume first and plan for a Redis restart. On a new GitLab installation, set the GitLab secrets and database password in the base Compose configuration before starting the full stack.

```sh
git clone https://github.com/HuChengSheng/docker-redis.git
git clone https://github.com/HuChengSheng/docker-gitlab.git
make -C docker-redis build
cd docker-gitlab
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml up -d --wait redis
docker compose exec -T redis redis-cli ping
```

Expect `PONG`. Start the full stack with the same pair of files. Keep both `-f` options on subsequent `up` commands.

```sh
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml up -d
```

The [override](docker-compose.gitlab.yml) selects the locally built image and makes GitLab wait for Redis health. It preserves the existing `redis-data:/data` mount, PostgreSQL dependency and GitLab settings. No edits to either companion repository are required.

| GitLab environment variable | Value |
| --- | --- |
| `REDIS_HOST` | `redis` |
| `REDIS_PORT` | `6379` |
| `REDIS_DB_NUMBER` | `0` (default) |

## Run Redis alone

From this repository, use Docker Compose v2. This creates a separate network and volume.

```sh
docker compose up -d --build --wait
docker compose exec -T redis redis-cli ping
docker compose logs redis
docker compose down
```

## Data and configuration

- [redis.conf](runtime/redis.conf) sets `noeviction` to protect Sidekiq jobs. Monitor memory usage. Redis can reject writes when a configured memory limit is reached.
- Redis saves `/data/dump.rdb` after 900 seconds with one change, 300 seconds with 100 changes, or 60 seconds with 10,000 changes. A crash can lose writes since the last snapshot. Normal shutdown saves pending changes. Allow enough time for large datasets.
- The defaults support GitLab's stock `redis:7` RDB volume. If you use AOF, a custom data directory or a newer Redis version, check [persistence and migration](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/) before switching. Starting with the wrong persistence mode can load stale or empty data. Never run two servers against the same volume. `docker compose down -v` deletes project volumes.
- Pass options such as `command: ["--loglevel", "notice"]` to override individual defaults. A custom `redis-server /path/to/redis.conf` replaces the bundled configuration. Adjust the health check and client settings if you change the port or require authentication. The current GitLab example has no password setting.

## Test and publish

`make test` builds the image and checks readiness, network access, version, server identity, configuration, queue operations and data after container replacement. It uses an isolated network and volume. GitHub Actions runs these tests on native AMD64 and ARM64 runners. Only a matching numeric version tag can publish images. See the [release checklist](maintenance/RELEASE.md).
