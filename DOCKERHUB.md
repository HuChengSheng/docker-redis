# Redis for Linux AMD64 and ARM64

[Source code](https://github.com/HuChengSheng/docker-redis) · [English guide](https://github.com/HuChengSheng/docker-redis/blob/main/README.md) · [简体中文](https://github.com/HuChengSheng/docker-redis/blob/main/README_zh.md) · [Release notes](https://github.com/HuChengSheng/docker-redis/releases) · [Report an issue](https://github.com/HuChengSheng/docker-redis/issues)

Run Redis as a standalone service, a primary with replicas, a Sentinel group or a sharded cluster. The image stores data in `/data`, checks health with `PING` and defaults to `noeviction` to protect queued jobs. All examples keep Redis on a private Docker network.

## Choose a version

| Image tag | Use case |
| --- | --- |
| [7.4.12](https://github.com/HuChengSheng/docker-redis/releases/tag/7.4.12) | Default for this project's GitLab integration. Start here for a Sidekiq queue. |
| [7.2.17](https://github.com/HuChengSheng/docker-redis/releases/tag/7.2.17) | Applications pinned to the Redis 7.2 series. |
| [8.12.2](https://github.com/HuChengSheng/docker-redis/releases/tag/8.12.2) | Applications that need optional JSON, Search, Bloom or Time Series modules. |

Each release is also available through [GitHub Packages](https://github.com/HuChengSheng/docker-redis/pkgs/container/redis). For example, pull `ghcr.io/huchengsheng/redis:7.4.12` to use the same version from GHCR.

## Run a standalone instance

Create a dedicated network and named volume. This example uses the default passwordless mode. Only attach trusted clients to this network. Anyone who can connect to the server can read and change keys.

```sh
docker network create redis-net
docker run -d --name cache --network redis-net --restart unless-stopped --stop-timeout 60 -v cache-data:/data huchengsheng/redis:7.4.12
docker exec cache redis-admin ping
docker exec cache redis-admin set demo:message hello
docker exec cache redis-admin get demo:message
```

Expect `PONG`, `OK` and `hello`. From another container on `redis-net`, connect to `cache:6379`. Check the service with `docker logs --tail 30 cache` and `docker exec cache redis-admin info server`. The bundled `redis-admin` helper uses the configured password and port.

## Use a password with Compose

For a separate deployment, save this example as `compose.yaml`. Create a private password file next to it. With a POSIX shell, run `(umask 077 && openssl rand -hex 32 > redis-password.txt)` once in a new directory. Keep the file out of version control.

```yaml
services:
  redis:
    image: huchengsheng/redis:7.4.12
    restart: unless-stopped
    stop_grace_period: 1m
    environment:
      REDIS_PASSWORD_FILE: /run/secrets/redis_password
      REDIS_MAXMEMORY: 512mb
      REDIS_MAXMEMORY_POLICY: noeviction
    secrets:
      - redis_password
    volumes:
      - redis-data:/data
secrets:
  redis_password:
    file: ./redis-password.txt
volumes:
  redis-data:
```

```sh
docker compose up -d --wait
docker compose exec -T redis redis-admin ping
docker compose exec -T redis redis-admin info memory
```

Give clients the same password and connect to `redis:6379` from the Compose network. Passwords authenticate clients. For traffic across untrusted networks, configure [TLS](https://redis.io/docs/latest/operate/oss_and_stack/management/security/encryption/).

## Configuration

| Setting | How to use it |
| --- | --- |
| `REDIS_MODE` | Select `standalone`, `primary`, `replica`, `sentinel` or `cluster`. Use the topology examples below for the required peer settings. |
| `REDIS_PASSWORD_FILE` or `REDIS_PASSWORD` | Provide one password source. A file can be supplied through Docker secrets. |
| `REDIS_MAXMEMORY` | Set a limit such as `512mb`. Leave extra container memory for persistence, replication and allocator overhead. |
| `REDIS_MAXMEMORY_POLICY` | With `noeviction`, writes that need more memory fail at the limit. For a disposable cache, consider `allkeys-lru` on a separate instance. |
| `REDIS_APPENDONLY` | Defaults to `no` with RDB snapshots enabled. Use `yes` on a fresh volume for append-only persistence. |
| `REDIS_MODULES` | On Redis 8, supply a comma-separated list or `all`. Leave empty for standard operation. |

## Replication, Sentinel and Cluster

Each node needs a separate volume. The [replication example](https://github.com/HuChengSheng/docker-redis/blob/main/docker-compose.replication.yml) runs one primary and two read replicas. For automatic promotion, choose [Sentinel](https://github.com/HuChengSheng/docker-redis/blob/main/docker-compose.sentinel.yml). For sharding with a cluster-aware client, use the [six-node Cluster example](https://github.com/HuChengSheng/docker-redis/blob/main/docker-compose.cluster.yml).

The following example runs Sentinel on one Docker host. Use independent hosts for host-level failover. Clone the repository and pull the pinned image before starting the topology.

```sh
git clone --branch 7.4.12 https://github.com/HuChengSheng/docker-redis.git redis-ha
cd redis-ha
docker pull huchengsheng/redis:7.4.12
docker compose -p ha -f docker-compose.sentinel.yml up -d --no-build
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel ckquorum mymaster
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel get-master-addr-by-name mymaster
```

Wait for quorum before checking the current primary. Configure Sentinel-aware clients with the group `mymaster` and all three Sentinel endpoints on port `26379`. After promotion the original primary can become a replica. Replication is asynchronous, so failover can lose recent writes. [Sentinel guide](https://redis.io/docs/latest/operate/oss_and_stack/management/sentinel/) · [Redis Cluster guide](https://redis.io/docs/latest/operate/oss_and_stack/management/scaling/)

## Optional modules on Redis 8

```sh
docker run -d --name redis8 -e REDIS_MODULES=json,search -v redis8-data:/data huchengsheng/redis:8.12.2
docker exec redis8 redis-admin module list
```

Supported module names are `json`, `search`, `bloom` and `timeseries`. Restore the same modules before loading a dataset that depends on them. The published Redis 7 images exclude legacy Redis Stack binaries. [Module compatibility notes](https://github.com/HuChengSheng/docker-redis/blob/main/README.md#optional-modules)

## Use with GitLab

Use a dedicated instance with `noeviction`. Set `REDIS_HOST=redis`, `REDIS_PORT=6379` and `REDIS_DB_NUMBER=0` when the Redis service is named `redis`. GitLab requires a non-sharded Redis deployment. The [GitLab 19.6.4 stack](https://github.com/HuChengSheng/docker-gitlab/blob/19.6.4/docker-compose.yml) selects `huchengsheng/redis:7.4.12` and PostgreSQL 18.7. The optional [GitLab Compose overlay](https://github.com/HuChengSheng/docker-redis/blob/main/docker-compose.gitlab.yml) pulls the selected image when missing. GitLab 19.6.4, 19.5.11 and 19.4.13 lack the Redis authentication and Sentinel changes in [PR #13](https://github.com/HuChengSheng/docker-gitlab/pull/13). These features require the [GitLab master overlay](https://github.com/HuChengSheng/docker-gitlab/blob/master/README.md#redis-sentinel), which starts with separate volumes. It does not migrate existing keys. Keep the original project name and volume when switching an existing stack. [Integration guide](https://github.com/HuChengSheng/docker-redis/blob/main/README.md#use-with-gitlab) · [GitLab image](https://hub.docker.com/r/huchengsheng/gitlab)

## Backups and troubleshooting

- **Create an RDB backup** — Run `docker exec cache redis-admin bgsave`, then `docker exec cache redis-admin info persistence`. After the save finishes, check `rdb_bgsave_in_progress:0` and `rdb_last_bgsave_status:ok`. Copy the snapshot with `docker cp cache:/data/dump.rdb ./cache-backup.rdb`. Test recovery on a separate volume.
- **Changing persistence** — The entrypoint checks for existing RDB and AOF files. Migrate a populated server to AOF while Redis is running before changing its startup setting. [Redis persistence guide](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/)
- **NOAUTH** — Check the client password and use `redis-admin` for local diagnostics. **OOM** — Inspect `INFO memory`, queue growth and the configured memory limit before changing eviction policy.

[Dockerfile](https://github.com/HuChengSheng/docker-redis/blob/main/Dockerfile) · [Upstream Redis source](https://github.com/redis/redis) · [Redis commands](https://redis.io/docs/latest/commands/) · [All deployment examples](https://github.com/HuChengSheng/docker-redis/blob/main/README.md#deployment-modes)
