# Changelog

## December 14, 2026

The first standard images for these three series are available on Docker Hub and GHCR for Linux AMD64 and ARM64. Each GitHub Release records the shared image index digest.

| Image release | Upstream notes | Choosing a series |
| --- | --- | --- |
| [8.12.2](https://github.com/HuChengSheng/docker-redis/releases/tag/8.12.2) | [Redis 8.12.2](https://github.com/redis/redis/releases/tag/8.12.2) | JSON, Search, Bloom and TimeSeries are off by default. Select the required modules with `REDIS_MODULES` before loading module data. |
| [7.4.12](https://github.com/HuChengSheng/docker-redis/releases/tag/7.4.12) | [Redis 7.4.12](https://github.com/redis/redis/releases/tag/7.4.12) | Default for the [GitLab stack](https://github.com/HuChengSheng/docker-gitlab/blob/19.6.4/docker-compose.yml). Use a dedicated instance with `noeviction`. GitLab does not support Redis Cluster. |
| [7.2.17](https://github.com/HuChengSheng/docker-redis/releases/tag/7.2.17) | [Redis 7.2.17](https://github.com/redis/redis/releases/tag/7.2.17) | Keeps applications on the 7.2 series. Both Redis 7 images exclude legacy Stack binaries. The optional Stack target is a local build. |

Use a separate `/data` volume for each node. Before changing versions, back up the complete volume, including any AOF files. Restore a copy with the target version and the required modules, then check application reads. For rollback, start the previous image with the untouched backup. An older server may be unable to load files written by a newer version.
