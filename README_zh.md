# 为 docker-gitlab 提供 Redis

[English](README.md) · [构建状态](https://github.com/HuChengSheng/docker-redis/actions/workflows/build.yml) · [发布清单](maintenance/RELEASE.md)

本项目为 [docker-gitlab](https://github.com/HuChengSheng/docker-gitlab) 提供 Redis **7.2.17**，可与 [docker-postgresql](https://github.com/HuChengSheng/docker-postgresql) 一起部署在 Linux AMD64 或 ARM64 主机上。镜像通过摘要锁定[官方 Redis 镜像](https://hub.docker.com/_/redis)，沿用其非 root 服务进程、`/data` 数据卷和命令行接口。

**网络安全**　GitLab 默认使用无密码连接。请将 Redis 限制在可信的 Docker 网络内。能访问 6379 端口的客户端都可以读写数据。两个 Compose 示例都没有将此端口映射到宿主机。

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

将两个仓库放在同一父目录下。已有部署请沿用原来的 docker-gitlab 目录和 Compose 项目名，确保复用原数据卷。切换前先备份数据卷，并预留 Redis 重启时间。全新部署请先在 GitLab 的基础 Compose 配置中设置密钥和数据库密码，再启动全部服务。

```sh
git clone --branch 7.2 https://github.com/HuChengSheng/docker-redis.git
git clone https://github.com/HuChengSheng/docker-gitlab.git
make -C docker-redis build
cd docker-gitlab
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml up -d --wait redis
docker compose exec -T redis redis-cli ping
```

收到 `PONG` 后，再用同一组配置文件启动全部服务。后续执行 `up` 时也要保留两个 `-f` 参数。

```sh
docker compose -f docker-compose.yml -f ../docker-redis/docker-compose.gitlab.yml up -d
```

[覆盖文件](docker-compose.gitlab.yml) 选用本地构建的镜像，让 GitLab 等待 Redis 健康检查通过后再启动。它保留原有的 `redis-data:/data` 挂载、PostgreSQL 依赖和 GitLab 配置，无需修改另外两个仓库的代码。

| GitLab 环境变量 | 取值 |
| --- | --- |
| `REDIS_HOST` | `redis` |
| `REDIS_PORT` | `6379` |
| `REDIS_DB_NUMBER` | `0`（默认） |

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
- 默认配置兼容 GitLab 原有 `redis:7` 的 RDB 数据卷。如果使用了 AOF、自定义数据目录或更新版本的 Redis，请先阅读[持久化与迁移说明](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/)。持久化模式不匹配可能导致读到旧数据或空库。切勿同时运行两个服务实例读写同一数据卷。`docker compose down -v` 会删除项目的数据卷。
- 可通过 `command: ["--loglevel", "notice"]` 等参数覆盖单项默认值。使用 `redis-server /path/to/redis.conf` 时会替换内置配置。如更改端口或启用认证，请同步调整健康检查与客户端。当前 GitLab 示例没有 Redis 密码配置项。

## 测试与发布

`make test` 构建镜像，检查服务就绪状态、网络连接、版本、进程身份、配置、队列操作以及重建容器后的数据。测试使用独立网络和数据卷。GitHub Actions 在原生 AMD64 和 ARM64 运行器上运行这些测试。只有与版本号一致的数字标签才能触发镜像发布，详见[发布清单](maintenance/RELEASE.md)。

使用 `make test-modules` 验证四个可选模块和快照恢复。测试需要 Bash、Docker Compose v2、jq 和 GNU coreutils。
