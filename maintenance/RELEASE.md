# Redis release checklist

The `7.2`, `7.4` and `8` branches track independent series. Keep `main` aligned with the GitLab default on `7.4`. Only standard images are published. The optional Redis 7 `stack` target is for local compatibility tests and use after reviewing [Redis Stack maintenance status](https://github.com/redis-stack/redis-stack#redis-stack) and the individual module licenses.

1. Review the [Redis release notes](https://github.com/redis/redis/releases), [security advisories](https://github.com/redis/redis/security/advisories), applicable [license](https://redis.io/legal/licenses/) and the Redis requirements of the targeted docker-gitlab version. Check the upgrade and rollback paths on copies of existing data.
2. Select an exact patch release. Inspect `docker buildx imagetools inspect redis:<version>-<variant>` and pin the **index** digest in Dockerfile. Confirm both Linux AMD64 and ARM64 are listed. Update VERSION, both Compose files and both READMEs.
3. Run `make test` and `make test-modules`. On Redis 7 verify the pinned donor digest and module versions for both platforms, and check that the standard build omits legacy binaries. On Redis 8 verify that upstream auto-loading remains disabled. Back up a module dataset, test recovery with and without the required modules, and check the GitLab override against a disposable copy of the companion stack. Start with a populated Redis volume, replace the container and read back the keys. Confirm the GitLab client can connect and Sidekiq can consume jobs. Verify backup restoration before touching production.
4. Merge the reviewed commit and confirm both native CI jobs passed. GitHub Packages uses the repository token. To also publish to Docker Hub, set the repository Actions secret `DOCKERHUB_TOKEN` to a Docker Hub token with write access to `huchengsheng/redis`. Check package access separately.
5. Verify that the Git tag and both registry tags are unused. From the reviewed commit, run the commands below. Pushing the tag starts publication. Never move a published tag.

```sh
version=$(cat VERSION)
bash scripts/check-release.sh "$version" &&
git tag -a "$version" -m "Redis $version" &&
git push origin "refs/tags/$version"
```

6. Check the [workflow](../.github/workflows/build.yml) and record the published digest. It checks the digest, both Linux platforms and the OCI index annotations for the package description, source and versioned documentation on GHCR and on Docker Hub when configured. Check anonymous access to each destination separately. A new GHCR package can be private even when its linked repository is public. Mention any access requirement in the release notes. If a push was interrupted, inspect the published indexes before retrying.
7. Create the GitHub release from the verified tag. Link the exact version on [GitHub Packages](https://github.com/HuChengSheng/docker-redis/pkgs/container/redis). Include pull commands for both the version tag and the verified multi-platform digest, plus links to the deployment guides, CI run and upstream release notes.
