# 为 docker-gitlab 提供 Redis

[English](README.md) · [构建状态](https://github.com/HuChengSheng/docker-redis/actions/workflows/build.yml) · [发布清单](maintenance/RELEASE.md) · [更新日志](Changelog.md) · [安全政策与私密漏洞报告](SECURITY.md)

[正式版本](https://github.com/HuChengSheng/docker-redis/releases) · [8.12.2](https://github.com/HuChengSheng/docker-redis/releases/tag/8.12.2) · [7.4.12](https://github.com/HuChengSheng/docker-redis/releases/tag/7.4.12) · [7.2.17](https://github.com/HuChengSheng/docker-redis/releases/tag/7.2.17) · [GitHub Packages](https://github.com/HuChengSheng/docker-redis/pkgs/container/redis)

本项目提供 Linux AMD64 和 ARM64 双架构 Redis 镜像，支持单机、主从复制、哨兵自动切换和分片集群。GitLab 部署建议使用 `7.4.12`，需要预装可选模块的新应用可选 `8.12.2`。

从 [Docker Hub](https://hub.docker.com/r/huchengsheng/redis/tags) 或 GitHub Packages 拉取本分支的标准镜像，任选一条命令即可。

```sh
docker pull huchengsheng/redis:7.4.12
# Alternatively, use GitHub Packages
docker pull ghcr.io/huchengsheng/redis:7.4.12
```

本分支的 **7.4.12** 镜像通过摘要锁定[官方 Redis 镜像](https://hub.docker.com/_/redis)，沿用其非 root 服务进程、`/data` 数据卷和命令行接口，可搭配 [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab) 和 [docker-postgresql](https://github.com/HuChengSheng/docker-postgresql) 使用。

**网络安全**　GitLab 默认使用无密码连接。请将 Redis 限制在可信的 Docker 网络内。能访问 6379 端口的客户端都可以读写数据。Compose 示例均未将此端口映射到宿主机。

本仓库的原创代码和文档采用 [MIT 许可证](LICENSE)。Redis、模块及其他随镜像分发的组件各自沿用原有许可证。[Redis 许可说明](https://redis.io/legal/licenses/)

## 部署模式

在所需分支的仓库目录下使用 Docker Compose v2。下列示例分别使用独立的项目名和数据卷，后续命令请沿用相同的 `-p` 和 `-f` 参数。切换示例不会自动迁移数据。已有部署请先备份。`down` 保留命名卷，加上 `-v` 会删除它们。

| 模式 | 节点 | 写入入口 | 自动切换 |
| --- | --- | --- | --- |
| [单机](docker-compose.yml) | 1 个节点 | `redis:6379` | 无 |
| [主从复制](docker-compose.replication.yml) | 1 主 2 从 | `redis-primary:6379` | 无 |
| [哨兵](docker-compose.sentinel.yml) | 1 主 2 从、3 个哨兵 | 向哨兵查询 `mymaster` | 支持 |
| [分片集群](docker-compose.cluster.yml) | 3 主 3 从，每个分片 1 个副本 | 支持 Cluster 的客户端，数据库 0 | 各分片独立切换 |

所有节点共用同一镜像。`REDIS_MODE` 可设为 `standalone`（默认）、`primary`、`replica`、`sentinel` 或 `cluster`。示例已为各容器指定角色，每个节点都需要独立的 `/data` 持久卷。单机上的多容器示例只能演示进程故障切换。要容忍宿主机故障，需要将节点分布在独立主机，保证各节点和客户端能互相访问，并将每个主节点与其副本分开部署。复制是异步的，故障切换可能丢失已确认的写入。

### 密码认证

请使用可信内网。在本地 `.env` 中为所有节点设置 `REDIS_PASSWORD`，或将 Docker Secret 挂载到每个容器并设置容器内的 `REDIS_PASSWORD_FILE`。两者不能同时设置。示例中 Redis 和哨兵共用一个密码。如果主节点使用单独的密码，在需要向主节点认证的节点设置 `REDIS_PRIMARY_PASSWORD` 或 `REDIS_PRIMARY_PASSWORD_FILE`。在容器内用 `redis-admin` 调用 redis-cli，自动使用本节点的密码和端口。哨兵会把凭据写入配置文件，请保护好哨兵卷和备份。密码认证不会加密网络流量。

单机使用 Docker Secret 时，将 `REDIS_SECRET_FILE` 设为宿主机已有密码文件的路径，留空 `REDIS_PASSWORD`。

```sh
docker compose -p cache -f docker-compose.yml -f docker-compose.secret.yml up -d --build --wait
docker compose -p cache exec -T redis redis-admin ping
```

### 主从复制

副本使用 `REDIS_PRIMARY_HOST` 和 `REDIS_PRIMARY_PORT`（默认 6379）连接主节点。副本只读，没有哨兵时需要手动提升副本。

```sh
docker compose -p repl -f docker-compose.replication.yml up -d --build --wait
docker compose -p repl -f docker-compose.replication.yml exec -T redis-primary redis-admin info replication
```

请等两个副本都显示在线。PING 只能确认进程可以响应。

### 哨兵

```sh
docker compose -p ha -f docker-compose.sentinel.yml up -d --build --wait
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel ckquorum mymaster
docker compose -p ha -f docker-compose.sentinel.yml exec -T sentinel-1 redis-admin sentinel get-master-addr-by-name mymaster
```

客户端需支持 Sentinel，配置地址 `sentinel-1:26379,sentinel-2:26379,sentinel-3:26379` 和组名 `REDIS_SENTINEL_MASTER_NAME`（默认 `mymaster`）。如更改组名，检查命令也需替换。26379 端口用于发现主节点，写入请求发送给选出的 Redis 主节点的 6379 端口。[GitLab 接入示例](https://github.com/HuChengSheng/docker-gitlab/blob/master/README_zh.md#redis-sentinel) 使用客户端原生的哨兵发现机制。

示例使用 `REDIS_SENTINEL_QUORUM=2`、`REDIS_SENTINEL_DOWN_AFTER=5000` 和 `REDIS_SENTINEL_FAILOVER_TIMEOUT=60000`，时间单位为毫秒。每个哨兵持久保存自己的标识、其他哨兵、选举轮次和当前主节点。数据节点启动时会查询 `REDIS_SENTINEL_HOSTS`，收到两个一致的答复后才确定角色。`REDIS_ANNOUNCE_HOST` 必须与哨兵返回的稳定地址一致。切换后最初的主节点服务名可能指向副本。重启时应保留全部六个卷和原组名。

### Redis Cluster 分片集群

GitLab 不支持 Redis Cluster。其他应用请使用同一网络内支持 Cluster 的客户端。如果 `172.29.93.0/24` 与现有网络冲突，请在首次启动前设置 `REDIS_CLUSTER_SUBNET_PREFIX`，后续保持地址不变。保留独立内部网络，只允许可信节点访问 6379 和 16379 端口。示例中的集群总线未加密，Redis 8 的 Compose 文件显式允许可信内网访问总线。不可信网络请使用双向 TLS。`REDIS_CLUSTER_NODE_TIMEOUT` 默认 5000 毫秒。

```sh
docker compose -p shards -f docker-compose.cluster.yml up -d --build
docker compose -p shards -f docker-compose.cluster.yml wait cluster-init
docker compose -p shards -f docker-compose.cluster.yml exec -T redis-1 redis-admin cluster info
```

一次性初始化容器按六节点、`REDIS_CLUSTER_REPLICAS=1` 创建集群。只有六个节点均为空且未分配槽位时才会初始化。已有集群只做检查，状态不完整时拒绝自动重置。正常应看到 `cluster_state:ok` 和 16384 个已分配的槽位。每个节点单独保存 `nodes.conf`。在隔离的 Docker 主机上执行 `make test-topologies` 可测试主从复制、哨兵切换、重建容器后恢复和分片主节点切换。

## 选配模块

需要模块的新应用建议使用 [8 分支](https://github.com/HuChengSheng/docker-redis/tree/8)。Redis 8 镜像已预装四个官方模块，默认都不加载。Vector Sets 是 Redis 8 的内置功能，执行 `MODULE LIST` 时仍可能看到 `vectorset`。

```sh
git clone --branch 8 https://github.com/HuChengSheng/docker-redis.git redis8
cd redis8
cp .env.example .env
```

在新建的 `.env` 中设置 `REDIS_MODULES=json,search`，然后运行以下命令。

```sh
docker compose up -d --build --wait
docker compose exec -T redis redis-cli --json MODULE LIST
```

已有 Redis 7 应用可在 [7.4](https://github.com/HuChengSheng/docker-redis/tree/7.4)（也适用于 `main`）或 [7.2](https://github.com/HuChengSheng/docker-redis/tree/7.2) 分支选择单独的本地 `stack` 构建。[Redis Stack 已于 2025 年 12 月停止维护](https://github.com/redis-stack/redis-stack#redis-stack)，使用旧版二进制模块前请评估安全风险和许可证要求。Redis 7 标准镜像不包含这些模块，模块列表非空时会拒绝启动。选配构建仅从对应系列的 Stack 镜像复制四个模块，保留本分支的 Redis 服务端版本。

```sh
git clone --branch 7.4 https://github.com/HuChengSheng/docker-redis.git redis74
cd redis74
echo 'REDIS_MODULES=json,search' > .env
docker compose -f docker-compose.yml -f docker-compose.stack.yml up -d --build --wait
docker compose exec -T redis redis-cli --json MODULE LIST
```

重建容器时沿用相同的 Compose 文件。无需编译模块，启动时也不下载模块。不同版本系列应使用独立数据卷。GitLab 覆盖文件使用标准镜像，默认不开启可选模块。

| 环境变量 | 默认值 | 可选配置 |
| --- | --- | --- |
| `REDIS_MODULES` | 空 | 用英文逗号分隔 `json`、`search`、`bloom`、`timeseries`，或单独使用 `all` |
| `REDIS_MAXMEMORY` | `0` | 字节数或 `512mb`、`2gb` 等大小，零表示不限制 |
| `REDIS_MAXMEMORY_POLICY` | `noeviction` | GitLab 请保留默认值，独立缓存可选择 `allkeys-lru` |
| `REDIS_APPENDONLY` | `no` | `yes` 开启 AOF，已有 RDB 数据需先迁移 |
| `REDIS_LOGLEVEL` | `warning` | 也可使用 `notice`、`verbose` 或 `debug` 等 |

这些变量作用于独立 Compose 文件中的 Redis 服务，命令行参数优先。模块名忽略大小写、两侧空格和重复项，未知名称会阻止启动。索引哈希数据只需 `search`，索引 JSON 数据需要 `json,search`。无论填写顺序如何，启动脚本都先加载 JSON。

**保护数据**　停用模块或切换版本前，先备份并在副本上测试。若因缺少模块而无法读取快照，请恢复原镜像和模块列表，迁移依赖这些模块的数据和索引后再试。使用默认路径时，启动脚本会阻止直接将只有 RDB 的卷切换至 AOF，也会阻止忽略已有的 AOF 清单。自定义配置需要单独检查迁移条件。

## 接入 GitLab

新部署请使用 [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab/blob/19.6.4/docker-compose.yml) 和 Docker Compose 2.30 或更新版本。该配置已选用 `huchengsheng/redis:7.4.12` 和 [PostgreSQL 18.7](https://github.com/HuChengSheng/docker-postgresql/tree/18)。先设置 GitLab 密钥及一致的数据库密码，再在上述 Compose 文件所在目录中执行以下命令。

```sh
docker compose config --images
docker compose up -d --wait redis postgresql
docker compose exec -T redis redis-admin ping
docker compose up -d gitlab
```

预期返回 `PONG`。默认通过私有网络连接，使用 `REDIS_HOST=redis`、`REDIS_PORT=6379` 和 `REDIS_DB_NUMBER=0`。GitLab 等待 Redis 健康检查通过后才启动。请保留 `noeviction` 策略以保护队列。GitLab 不支持 Redis Cluster。

使用旧版配置或需要显式测试指定版本时，将本仓库放在 docker-gitlab 旁边。可选的[叠加配置](docker-compose.gitlab.yml) 选用本分支的 `huchengsheng/redis:7.4.12`，本地已有镜像时直接使用，否则拉取。请先确认兼容性，跨系列测试使用独立数据卷。后续命令应始终带上两个文件。

```sh
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml config --images
```

迁移时保持 Compose 项目名和 `redis-data:/data` 不变。核对原服务端版本、实际卷与持久化模式。替换容器前先备份并在副本上验证恢复。旧示例可能将卷挂载到 `/var/lib/redis`，实际数据却在 `/data` 的匿名卷中。切勿原地降级已有数据。

认证和故障切换请参阅 [GitLab Sentinel 指南](https://github.com/HuChengSheng/docker-gitlab/tree/master#redis-sentinel)。已发布的 GitLab 镜像 `19.4.13`、`19.5.11` 和 `19.6.4` 尚未包含 [PR #13](https://github.com/HuChengSheng/docker-gitlab/pull/13) 中支持认证的 Redis 客户端和 Sentinel 功能。Sentinel 叠加配置会构建更新后的客户端，使用单独的一组数据卷，不会自动迁移已有键。

## 单独运行 Redis

在本仓库目录下使用 Docker Compose v2 执行以下命令。单独启动会创建独立的网络和数据卷。

```sh
docker compose up -d --build --wait
docker compose exec -T redis redis-cli ping
docker compose logs redis
docker compose down
```

## 数据与配置

- [redis.conf](runtime/redis.conf) 使用 `noeviction`，防止 Redis 淘汰 Sidekiq 队列中的任务。请监控内存占用，达到配置的内存上限时 Redis 可能拒绝写入。
- Redis 在 900 秒内有 1 次修改、300 秒内有 100 次修改或 60 秒内有 10,000 次修改时，将快照写入 `/data/dump.rdb`。异常宕机可能丢失上次快照后的写入。正常关停会保存未落盘的修改，大数据集需预留足够时间。
- 从旧版 `redis:7` 镜像迁移前请核对 RDB 兼容性。如果使用了 AOF、自定义数据目录或更新版本的 Redis，请先阅读[持久化与迁移说明](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/)。持久化模式不匹配可能导致读到旧数据或空库。切勿同时运行两个服务实例读写同一数据卷。`docker compose down -v` 会删除项目的数据卷。
- 可通过 `command: ["--loglevel", "notice"]` 等参数覆盖单项默认值。使用 `redis-server /path/to/redis.conf` 时会替换内置配置。如更改端口，请同步调整健康检查与客户端。

## 测试与发布

`make test` 构建镜像，检查服务就绪状态、网络连接、版本、进程身份、配置、队列操作以及重建容器后的数据。测试使用独立网络和数据卷。GitHub Actions 在原生 AMD64 和 ARM64 运行器上运行这些测试。只有与版本号一致的数字标签才能触发镜像发布，详见[发布清单](maintenance/RELEASE.md)。

使用 `make test-modules` 验证四个可选模块和快照恢复。测试需要 Bash、Docker Compose v2、jq 和 GNU coreutils。
