# Redis release checklist

1. Review the [Redis release notes](https://github.com/redis/redis/releases), [security advisories](https://github.com/redis/redis/security/advisories), applicable [license](https://redis.io/legal/licenses/) and the Redis requirements of the targeted docker-gitlab version. Check the upgrade and rollback paths on copies of existing data.
2. Select an exact patch release. Inspect `docker buildx imagetools inspect redis:<version>-bookworm` and pin the **index** digest in Dockerfile. Confirm both Linux AMD64 and ARM64 are listed. Update VERSION, both Compose files and both READMEs.
3. Run `make test` and check the GitLab override against a disposable copy of the companion stack. Start with a populated Redis volume, replace the container and read back the keys. Confirm the GitLab client can connect and Sidekiq can consume jobs. Verify backup restoration before touching production.
4. Merge the reviewed commit and confirm both native CI jobs passed. Set the repository Actions secret `DOCKERHUB_TOKEN` to a Docker Hub token with write access to `huchengsheng/redis`. The workflow uses the repository token for GHCR. Check package access separately.
5. Verify that the Git tag and both registry tags are unused. From the reviewed commit, run the commands below. Pushing the tag starts publication. Never move a published tag.

```sh
version=$(cat VERSION)
bash scripts/check-release.sh "$version" &&
git tag -a "$version" -m "Redis $version" &&
git push origin "refs/tags/$version"
```

6. Check the [workflow](../.github/workflows/build.yml) and record the published digest. It verifies identical indexes for `docker.io/huchengsheng/redis` and `ghcr.io/huchengsheng/redis`, each with Linux AMD64 and ARM64. Confirm anonymous pulls from both registries before advertising a public release. If a push was interrupted, inspect both indexes before retrying.
