# Redis for docker-gitlab

[简体中文](README_zh.md) · [Build status](https://github.com/HuChengSheng/docker-redis/actions/workflows/build.yml) · [Release checklist](maintenance/RELEASE.md) · [Changelog](Changelog.md) · [Security policy](SECURITY.md)

[Releases](https://github.com/HuChengSheng/docker-redis/releases) · [8.12.2](https://github.com/HuChengSheng/docker-redis/releases/tag/8.12.2) · [7.4.12](https://github.com/HuChengSheng/docker-redis/releases/tag/7.4.12) · [7.2.17](https://github.com/HuChengSheng/docker-redis/releases/tag/7.2.17) · [GitHub Packages](https://github.com/HuChengSheng/docker-redis/pkgs/container/redis)

Run Redis on Linux AMD64 and ARM64 in standalone, replication, Sentinel or Cluster mode. Use `7.4.12` for the default GitLab deployment or `8.12.2` for new applications that need optional modules.

Choose either [Docker Hub](https://hub.docker.com/r/huchengsheng/redis/tags) or GitHub Packages to pull the same standard image for this branch.

```sh
docker pull huchengsheng/redis:7.4.12
# Alternatively, use GitHub Packages
docker pull ghcr.io/huchengsheng/redis:7.4.12
```

The **7.4.12** image pins the [official Redis image](https://hub.docker.com/_/redis) by digest and keeps its non-root server, `/data` volume and command-line interface. See [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab) and [docker-postgresql](https://github.com/HuChengSheng/docker-postgresql) for the companion services.

**Network safety** — GitLab's default client connects without a password. Keep Redis on a trusted Docker network. Anyone who can reach port 6379 can read and modify data. The examples do not publish this port.

The [MIT License](LICENSE) covers this repository's original code and documentation. Redis, its modules and other bundled components retain their respective licenses. [Redis licensing](https://redis.io/legal/licenses/)

## Deployment modes

Run these examples from a checkout of the desired branch with Docker Compose v2. Each example uses its own project and data volumes. Use the same `-p` and `-f` options on subsequent commands. Switching examples does not migrate data. Back up existing deployments first. `down` retains the named volumes. Adding `-v` deletes them.

| Mode | Nodes | Write endpoint | Automatic promotion |
| --- | --- | --- | --- |
| [Standalone](docker-compose.yml) | 1 | `redis:6379` | No |
| [Replication](docker-compose.replication.yml) | 1 primary, 2 replicas | `redis-primary:6379` | No |
| [Sentinel](docker-compose.sentinel.yml) | 1 primary, 2 replicas, 3 Sentinels | Ask Sentinel for `mymaster` | Yes |
| [Cluster](docker-compose.cluster.yml) | 3 shards, 1 replica per shard | Cluster-aware client, database 0 | Yes, per shard |

All nodes use the same image. `REDIS_MODE` accepts `standalone` (default), `primary`, `replica`, `sentinel` and `cluster`. The examples assign roles per container. Each node needs its own persistent `/data`. Single-host examples demonstrate process failover. For host failure tolerance, distribute nodes across independent hosts, use addresses reachable by every client and peer, and separate each primary from its replicas. Replication is asynchronous and acknowledged writes can be lost during failover.

### Authentication

Keep the network private. Set `REDIS_PASSWORD` in your local `.env` for all nodes, or mount a Docker secret and set `REDIS_PASSWORD_FILE` inside each container. Never set both. The examples use one password for Redis and Sentinel. For a different upstream password, use `REDIS_PRIMARY_PASSWORD` or `REDIS_PRIMARY_PASSWORD_FILE` on each node that authenticates to the primary. Use `redis-admin` inside a container to run redis-cli with its configured authentication and port. Protect Sentinel volumes and backups because Sentinel writes credentials to its configuration. Passwords do not encrypt traffic.

For a standalone Docker secret, set `REDIS_SECRET_FILE` to the host path of an existing password file. Leave `REDIS_PASSWORD` empty.

```sh
docker compose -p cache -f docker-compose.yml -f docker-compose.secret.yml up -d --build --wait
docker compose -p cache exec -T redis redis-admin ping
```

### Replication

Replicas use `REDIS_PRIMARY_HOST` and `REDIS_PRIMARY_PORT` (6379). They are read-only and must be promoted manually if no Sentinel monitors the group.

```sh
docker compose -p repl -f docker-compose.replication.yml up -d --build --wait
docker compose -p repl -f docker-compose.replication.yml exec -T redis-primary redis-admin info replication
```

Wait for two online replicas. PING alone only verifies that a process responds.

### Sentinel

```sh
docker compose -p ha -f docker-compose.sentinel.yml up -d --build --wait
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel ckquorum mymaster
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel get-master-addr-by-name mymaster
```

Connect Sentinel-aware clients to `sentinel-1:26379,sentinel-2:26379,sentinel-3:26379` with group `REDIS_SENTINEL_MASTER_NAME` (default `mymaster`). Use the configured name in the checks. Sentinel port 26379 serves discovery. Send writes to the elected Redis endpoint on port 6379. The [GitLab integration](https://github.com/HuChengSheng/docker-gitlab/blob/master/README.md#redis-sentinel) configures native discovery.

The example uses `REDIS_SENTINEL_QUORUM=2`, `REDIS_SENTINEL_DOWN_AFTER=5000` and `REDIS_SENTINEL_FAILOVER_TIMEOUT=60000` (times in milliseconds). Each Sentinel persists its identity, peers, epochs and current primary. At startup the data nodes consult `REDIS_SENTINEL_HOSTS` and wait for two matching answers before assuming a role. `REDIS_ANNOUNCE_HOST` must match the stable address reported by Sentinel. The initial service name can refer to a replica after failover. Preserve all six volumes and the group name across restarts.

### Redis Cluster

GitLab does not support Redis Cluster. Use a cluster-aware client on the same network for other applications. Set `REDIS_CLUSTER_SUBNET_PREFIX` before first boot if `172.29.93.0/24` overlaps another network. Keep these addresses stable. Keep the internal Docker network isolated. Only trusted peers should reach ports 6379 and 16379. The example uses an unencrypted cluster bus. For Redis 8 the Compose example explicitly acknowledges private bus access. Use mutually authenticated TLS on untrusted networks. `REDIS_CLUSTER_NODE_TIMEOUT` defaults to 5000 ms.

```sh
docker compose -p shards -f docker-compose.cluster.yml up -d --build
docker compose -p shards -f docker-compose.cluster.yml wait cluster-init
docker compose -p shards -f docker-compose.cluster.yml exec -T redis-1 redis-admin cluster info
```

The one-shot initializer uses `REDIS_CLUSTER_REPLICAS=1` for six nodes. It creates a cluster only on six empty unassigned nodes. It checks an existing cluster and refuses to reset partial state. Expect `cluster_state:ok` and 16384 assigned slots. Each node stores its own `nodes.conf`. Run `make test-topologies` on an isolated Docker host to test replication, Sentinel failover, recovery after recreation and shard promotion.

## Optional modules

Choose the [8 branch](https://github.com/HuChengSheng/docker-redis/tree/8) for new applications that need modules. The Redis 8 image ships with four upstream binaries. By default none of the four are loaded. Vector Sets is built into Redis 8 and may appear as `vectorset` in `MODULE LIST`.

```sh
git clone --branch 8 https://github.com/HuChengSheng/docker-redis.git redis8
cd redis8
cp .env.example .env
```

In the new `.env`, set `REDIS_MODULES=json,search`. Then run:

```sh
docker compose up -d --build --wait
docker compose exec -T redis redis-cli --json MODULE LIST
```

For existing Redis 7 applications, [7.4](https://github.com/HuChengSheng/docker-redis/tree/7.4) (also on `main`) and [7.2](https://github.com/HuChengSheng/docker-redis/tree/7.2) offer a separate local `stack` build. [Redis Stack maintenance ended in December 2025](https://github.com/redis-stack/redis-stack#redis-stack). Assess security and licensing before using these legacy binaries. The standard Redis 7 image excludes them and rejects a nonempty module list. The optional build copies only four binaries from the matching Stack series and retains this branch's Redis server.

```sh
git clone --branch 7.4 https://github.com/HuChengSheng/docker-redis.git redis74
cd redis74
echo 'REDIS_MODULES=json,search' > .env
docker compose -f docker-compose.yml -f docker-compose.stack.yml up -d --build --wait
docker compose exec -T redis redis-cli --json MODULE LIST
```

Keep the same Compose files when recreating containers. No module compilation or startup downloads are required. Use separate volumes for each series. The GitLab override uses the standard build and leaves optional modules off.

| Variable | Default | Options |
| --- | --- | --- |
| `REDIS_MODULES` | empty | Comma-separated `json`, `search`, `bloom`, `timeseries`, or `all` alone |
| `REDIS_MAXMEMORY` | `0` | Bytes or a size such as `512mb` or `2gb`. Zero disables the limit. |
| `REDIS_MAXMEMORY_POLICY` | `noeviction` | Keep this for GitLab. A dedicated cache can use `allkeys-lru`. |
| `REDIS_APPENDONLY` | `no` | `yes` enables AOF. Migrate existing RDB data first. |
| `REDIS_LOGLEVEL` | `warning` | For example `notice`, `verbose` or `debug` |

These variables apply to the Redis service in the standalone Compose file. Command-line settings take precedence. Module names ignore case, surrounding spaces and duplicates. Unknown names stop startup. Use `search` for hashes and `json,search` for JSON indexes. JSON loads first regardless of input order.

**Protect your data.** Back up and test on a copy before removing modules or changing series. If Redis cannot load a snapshot because a module is missing, restore the previous image and module list. Migrate dependent data and indexes before trying again. With the default paths, the entrypoint rejects switching an RDB-only volume to AOF at startup or ignoring an existing AOF manifest. Custom configurations require their own migration checks.

## Use with GitLab

For a new deployment use [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab/blob/19.6.4/docker-compose.yml) with Docker Compose 2.30 or later. It already selects `huchengsheng/redis:7.4.12` and [PostgreSQL 18.7](https://github.com/HuChengSheng/docker-postgresql/tree/18). Set the GitLab keys and matching database passwords before starting. Run these commands in the directory containing the linked Compose file.

```sh
docker compose config --images
docker compose up -d --wait redis postgresql
docker compose exec -T redis redis-admin ping
docker compose up -d gitlab
```

Expect `PONG`. The default connection uses `REDIS_HOST=redis`, `REDIS_PORT=6379` and `REDIS_DB_NUMBER=0` on a private network. GitLab waits for the Redis health check. Keep `noeviction` for queues. Do not use Redis Cluster with GitLab.

For a legacy checkout or an explicit version test, place this repository next to docker-gitlab. The optional [override](docker-compose.gitlab.yml) selects `huchengsheng/redis:7.4.12` from this branch. It uses a local image if present and pulls it otherwise. Check compatibility first. Use an isolated volume to test a different series. Keep both files on subsequent commands.

```sh
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml config --images
```

For migration, retain the Compose project name and `redis-data:/data`. Check the original server version, volume and persistence mode. Back up and restore on a copy before replacing a container. An older example may have mounted `/var/lib/redis` while the data lived in an anonymous volume at `/data`. Never downgrade existing data in place.

For authentication and failover use the [GitLab Sentinel guide](https://github.com/HuChengSheng/docker-gitlab/tree/master#redis-sentinel). The published GitLab images `19.4.13`, `19.5.11` and `19.6.4` do not include the authenticated Redis client and Sentinel support from [PR #13](https://github.com/HuChengSheng/docker-gitlab/pull/13). The Sentinel overlay builds an updated client and starts a separate set of volumes. It does not migrate existing keys.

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
- Check RDB compatibility before migrating from the former `redis:7` image. If you use AOF, a custom data directory or a newer Redis version, check [persistence and migration](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/) before switching. Starting with the wrong persistence mode can load stale or empty data. Never run two servers against the same volume. `docker compose down -v` deletes project volumes.
- Pass options such as `command: ["--loglevel", "notice"]` to override individual defaults. A custom `redis-server /path/to/redis.conf` replaces the bundled configuration. Adjust the health check and clients if you change the port.

## Test and publish

`make test` builds the image and checks readiness, network access, version, server identity, configuration, queue operations and data after container replacement. It uses an isolated network and volume. GitHub Actions runs these tests on native AMD64 and ARM64 runners. Only a matching numeric version tag can publish images. See the [release checklist](maintenance/RELEASE.md).

Run `make test-modules` to test the four optional binaries and snapshot recovery. Tests require Bash, Docker Compose v2, jq and GNU coreutils.
