# Security policy for docker-redis

[Report a vulnerability privately](https://github.com/HuChengSheng/docker-redis/security/advisories/new) through GitHub. Reports in English or Simplified Chinese are welcome. Reserve public issues and pull requests for non-sensitive bugs and improvements.

## Versions and scope

Use the latest published patch for the 7.2, 7.4 or 8 series. Identify any optional modules and their versions. The local Redis 7 Stack target uses legacy module binaries and is outside the standard image release process. Check the [published releases](https://github.com/HuChengSheng/docker-redis/releases) for image tags and digests. A commit on a development branch can precede the release containing its fix.

This project handles reports about the image build, entrypoint, password handling, persistence checks, Sentinel discovery and Cluster setup. For problems in Redis itself, follow the [upstream security process](https://github.com/redis/redis/security/policy). If the affected component is unclear, start with a private report here.

## What to include

- The image registry, exact tag or digest, CPU architecture, Docker and Compose versions.
- The deployment mode, affected feature, prerequisites, expected behavior and observed impact.
- Minimal steps from an isolated test installation using synthetic data, plus relevant redacted logs or configuration.
- Any workaround you have tested and whether the issue persists after a restart or upgrade.

Remove password files, ACLs, Sentinel configuration, client addresses, keys, RDB snapshots and AOF files before sharing evidence. Revoke any exposed credential at its provider and replace it wherever it was used.

## Coordinated disclosure

Keep technical details in the private advisory while the report is assessed. Maintainers can request clarification there and coordinate a fix and disclosure with the reporter. Check release notes for the fixed image digest and migration instructions. Test recovery on a copy before upgrading a deployment with persistent data.
