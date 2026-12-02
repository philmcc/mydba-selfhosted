# Release notes

What changed in each version of MyDBA, newest first. How to upgrade, and how to go back,
is in [Upgrading](upgrading.md). Back up the stats database before every upgrade
([Backup and restore](backup-and-restore.md)): restoring that backup is the only way back
to an older image once a newer one has migrated the database.

## 1.3.0

> This entry describes 1.3.0, the release that follows 1.2.0-rc.8 and 1.2.0. It is
> completed, with its date and image digest, when 1.3.0 is published.

### Before you upgrade

- **The image has a new name.** From 1.3.0 the image is published as `ghcr.io/philmcc/mydba:1.3.0-rc.5`
  (the name ends in `/mydba`). 1.2.0 and earlier stay where they were, under the name
  ending in `/dbtuner-selfhosted`, and nothing newer is published there. When you
  upgrade, change the whole image reference, not only the version: `MYDBA_IMAGE` in
  `.env` (Docker Compose), the `image:` line or `image.reference` (Kubernetes), or the
  `Image` parameter (Amazon ECS) ([Upgrading](upgrading.md#the-image-name-from-130)).
- **Licences.** Licence files issued now are version 2. No released image (1.1.0, or
  1.2.0-rc.1 to 1.2.0-rc.8) reads them; this release does
  ([Licence files across versions](upgrading.md#licence-files-across-versions)).
- **PostgreSQL 14.** 1.1.0 and the 1.2.0 release candidates cannot be installed on a
  PostgreSQL 14 stats database. This release supports PostgreSQL 14 to 18
  ([Requirements](requirements.md#stats-database)).
- **Rotate secrets if you ever ran 1.1.0 or earlier, 1.2.0-rc.1 or 1.2.0-rc.2**, even if
  you have since moved to a later image. In those images any signed-in user could read
  the container's secrets through the API: the session signing secret, the encryption
  key, the built-in collector's API key and the licence. 1.2.0-rc.3 and later close
  this, but a secret read then stays known until it is replaced. After upgrading,
  rotate the session signing secret and the collector's API key
  ([Rotating secrets](upgrading.md#rotating-secrets)). The encryption key cannot be
  rotated in place: if anyone you would not trust with your monitored servers' passwords
  had a login, change those passwords on the servers and enter the new ones in MyDBA,
  and re-create alert channel addresses and the AI key if they matter to you.
- **Restoring onto a new server** needs a preparation start before the restored
  installation runs normally ([Restoring](backup-and-restore.md#restoring)).
- **A first start on a server that already has MyDBA's role names stops** and names
  them, instead of taking them over. If they are left from a MyDBA installation you
  removed, set `MYDBA_ADOPT_EXISTING_ROLES=true` for that first start
  ([Configuration](configuration.md#optional)). An installation that already exists is
  not affected: restarts and upgrades never check this.
- **Existing users keep administrator access after the upgrade.** This release adds a
  Member role; every user who existed before it stays an administrator until you change
  their role in **Settings → Team Members** ([Add people](first-steps.md#add-people)).
  New users you add from now on are members unless you choose Administrator.
- **Everyone signs in again once a password changes.** Changing or resetting a password
  now ends every session and AI assistant (MCP) token of that user, including the session
  that made the change. Tell users who change their own password to expect it.
- **Do not start an older image against an upgraded database.** This release refuses a
  database a newer image has migrated, but older images have no such check: restore the
  backup instead ([Going back](upgrading.md#going-back)).

### Changes since 1.2.0-rc.8

**The image**

- The image is signed, with an SBOM and build provenance attached, by the release
  workflow of the MyDBA source repository (keyless signing through GitHub's identity
  service). The exact `cosign verify` command for each release, with its digest, is
  published with it. Its form, with cosign 2 or later:

  ```bash manual
  cosign verify ghcr.io/philmcc/mydba:1.3.0-rc.5 \
    --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com
  # expect: Verification for ... -- The following checks were performed
  ```

  A failing check means the image did not come from that workflow: do not run it.
- The image verifies licences only against the production licence key. A release image
  is never built with any other key: the release workflow refuses to build without it.
- A release candidate (`-rc.N`) is published under its own tag only. The `1.3` and
  `latest` tags move only with a final release.

**Upgrades**

- Each database migration is applied in one transaction together with its record, so a
  migration is either fully applied or not at all. A migration that fails is rolled back,
  the container stops naming it, and the next start carries on from it.
- Two containers started together share the migrations under a lock and never apply one
  twice. Still run only one MyDBA container per stats database
  ([One container at a time](upgrading.md#one-container-at-a-time)).
- `mydba-migrate pending` and `mydba-selfcheck --pre-upgrade`, run with the new image
  before you start it, show what the upgrade will do and change nothing.
- A database last migrated by a newer image is refused before anything is written:
  `This database was last migrated by a newer MyDBA image (<version>, migration <name>).
  This image is <version> and ends at migration <n>. Start MyDBA <version> or newer.
  Nothing was changed.`

**Licences**

- Version 2 licences: a server limit, and binding to the installation ID shown in
  **Settings → License** ([Licensing](licensing.md)).
- Free mode: a free trial on one server, with no time limit and no licence installed. A
  licence covers every server you monitor, including the first.

**History and disk space**

- An hourly clean-up removes old rows from every table that holds history; before, some
  history tables were never cleaned. **Settings → Data retention** sets how long detailed
  history and long-term summaries are kept, and shows the stats database's size and its
  largest tables ([Set how long history is kept](first-steps.md#set-how-long-history-is-kept)).
- The container's scheduled-job logs are rotated once they pass 10 MiB.
- Scheduled jobs that did not run in the container before now do: the trend, drift and
  runway insights, the pgvector storage runway and alert rules, cluster role maintenance
  and the clean-up of old query statistics.

**Alerts**

- The channel form names the host and port MyDBA will connect to, and **Test** reports
  what actually happened: delivered, refused by the destination, or not reachable, with
  the container's own error
  ([Alerts are not arriving](troubleshooting.md#alerts-are-not-arriving)).
- PagerDuty channels work (Events API v2, US or EU region). MyDBA opens PagerDuty
  incidents but does not resolve them.
- `HTTPS_PROXY` is honoured for alert delivery ([Using a proxy](security.md#using-a-proxy)).

**Users and passwords**

- Two roles: an **Administrator** manages the installation; a **Member** sees every page
  and the current settings, but not the controls that change the licence, users,
  servers, alert channels, AI or retention settings: only administrators see those. The
  database enforces the role, not only the interface
  ([Users and sessions](security.md#users-and-sessions)). A member can still run AI
  questions, acknowledge alerts and manage their own AI assistant (MCP) tokens.
- The first user and every user from before this release are administrators; a user an
  administrator adds is a member unless the administrator chooses otherwise.
- Administrator-only changes can be made only from the web interface, never through the
  AI features or an AI assistant (MCP).
- `mydba-admin reset-password <email>`, run inside the container, sets a new password,
  enables the account, clears a sign-in lockout and ends the user's other sessions and
  API tokens ([Locked out](troubleshooting.md#locked-out)).
- **Change my password** asks for the current password.
- Changing or resetting a password ends that user's sessions and AI assistant (MCP)
  tokens.
- MyDBA keeps at least one active administrator, and nobody can disable their own account.
- Disabling a user revokes their AI assistant (MCP) tokens for good, and ends their
  sessions at their next request.

**AI**

- AI works with your own provider and key, set in **Settings → AI**. The image contains
  no AI key, and no environment variable turns AI on ([AI](ai.md)).
- The AI assistant endpoint (MCP) works in free mode
  ([Connect your AI assistant](ai.md#connect-your-ai-assistant-mcp)).
- AI Analysis works for a single server: each standalone server has its own entry in the
  server picker.
- **Promote to incident** works without AI, with the rule-based report.

**Installing and documentation**

- Three install methods, each with its own guide and deployment files:
  - [Docker Compose](install-docker-compose.md): run by hand from the guide against
    PostgreSQL 14 and 18 stats databases, including **Check it worked** and **Undo it**.
  - [Kubernetes](install-kubernetes.md), from plain manifests or the Helm chart: run by
    hand on a single-node test cluster (Kubernetes 1.35.0, Helm 4.1). No cloud provider's
    Kubernetes, ingress controller or TLS mount has been tested.
  - [Amazon ECS](install-ecs.md), from a CloudFormation template or a task definition:
    checked for correct structure only, never deployed to AWS. Its health checks ask
    for `/livez`, which the web server answers alone, so an outage of the stats
    database does not get the task replaced.
- Backup, restore and the pre-upgrade check for Kubernetes: run on a single-node test
  cluster (backup, restore over the same installation, and the pre-upgrade check with
  the plain manifests). For Amazon ECS they are written as commands but
  have not been run ([Backup and restore](backup-and-restore.md#on-kubernetes),
  [Upgrading](upgrading.md#kubernetes-and-amazon-ecs)).
- `mydba-selfcheck`, run inside the container, checks the stats database, the
  migrations, every program in the container, the web interface, the collector, the
  licence, history clean-up and the scheduled jobs, and prints one JSON report
  ([Start here](troubleshooting.md#start-here-mydba-selfcheck)).
  `mydba-selfcheck --pre-upgrade`, run with a new image, says whether it is safe to
  upgrade ([Upgrading](upgrading.md#steps)).
- The guides are inside the image: **Help** lists them under **Guides** and shows them
  without loading anything from another host. For shell users they are also in
  `/usr/share/mydba/docs/` in the container.
- `AGENTS.md` lets an AI coding agent with shell access install MyDBA: it asks four
  questions, runs `deploy/preflight.sh`, follows the same steps as the guides and hands
  over the address, where each secret is kept and the installation ID.
- Licence terms are provided with your licence. Contact us at support@mydba.dev for a
  licence.

**Other changes**

- **Test Connection** needs a signed-in session ([Routes and sessions](security.md#routes-and-sessions)).
- A monitored server that stops answering is marked offline, never archived, and returns
  to active with its next successful collection.
- First start works with a stats database role that is not a superuser.
- Repeated identical PostgreSQL log lines are stored once per minute with a count.

**How this release was tested**

The release is built only from source on which the full set of checks has passed; the
release workflow refuses to publish otherwise. Each check runs from a clean copy of that
source:
the database migrations and their tests on each supported PostgreSQL version (14 to 18),
upgrades from 1.1.0 and 1.2.0-rc.8 rebuilt exactly as those releases built their
databases, the image built and started with its acceptance tests, licence behaviour
(free mode, server limits, installation binding, a failover), every screen opened in a
browser as an administrator and as a member, the guides' commands run as written
(Docker Compose and Kubernetes), the backup, restore and upgrade drills, and the Amazon
ECS files checked offline.

**Not in this release**

- Licence terms are provided with your licence; they are not published here.
- Contact us at support@mydba.dev for a licence.
- Amazon ECS: the deployment files are checked for correct structure but have not been
  deployed to AWS by us; treat the first deployment as a test.
- PostgreSQL 13 and older are not supported for the stats database.
- Roles are Administrator and Member only: no per-server access, custom roles or single
  sign-on.
- MyDBA does not send email, and public share links are not part of the self-hosted
  edition.

### Known issues

- One MyDBA container per stats database: two at once do not both start
  ([Two containers on one stats database](troubleshooting.md#two-containers-on-one-stats-database)).
- When you add both a primary and its replica as servers, the cluster view can list the
  replica a second time, under the address the primary reports in its replication
  status. That second entry is not a monitored server and does not count against the
  licence.
- A backup made while `STATS_DB_USER` was a superuser, restored onto a server where it is
  not, stops at one known last entry and leaves MyDBA's own stats-database entry at the
  old address ([Restoring](backup-and-restore.md#restoring), step 6).
- An offline server is not flagged in the dashboard header; the server's own status is
  `offline`.
- The rightsizing, capacity and configuration questions in AI Analysis need host metrics
  (CPU, memory, disk) for the server, from the pg_proctab extension, from MyDBA running on
  the database server itself, or from CloudWatch for Amazon RDS and Aurora. Without them
  they say there is not enough system-metric history.

## 1.3.0 release candidates

A release candidate is a pre-release of 1.3.0 for testing. It is published under the new
image name (ending in `/mydba`) with its own version, it is not signed, and `latest` does
not point at it. Everything under 1.3.0 above applies to it.

| Image | First included |
|---|---|
| 1.3.0-rc.1 | Everything listed under 1.3.0 above. Published 2026-11-30 for testing before 1.3.0. |
| 1.3.0-rc.2 | Adds the guide "Connect your AI assistant", moves the AI assistant access (MCP) card to the top of Settings with simpler steps, and lists MyDBA's own database in its own section of the Clusters card. Published 2026-12-01. |
| 1.3.0-rc.3 | An administrator sees a short note where AI would appear, until AI is set up. MyDBA no longer connects to databases it lists but does not monitor. The first-steps guide describes the other databases listed on a server. Published 2026-12-01. |
| 1.3.0-rc.4 | **New:** when an administrator adds a server, MyDBA offers its other databases to monitor, each with the server's login or its own, and a database can be switched on later from the server's **Databases** tab. **Edit Connection** has a **List the other databases on this server** setting. **Fixed:** the connection test now accepts passwords containing spaces, quotes or `=`; MyDBA no longer tries to list databases for a server it holds no password for. A database password containing a space, quote or `=` no longer stops collection. Published 2026-12-02. |
| 1.3.0-rc.5 | **Fixed:** only an administrator can test a connection with its saved password; a member who called the same function directly could previously read it. Published 2026-12-02. |

## 1.2.0

Released 2026-11-30, as version `1.2.0` of the image whose name ends in
`/dbtuner-selfhosted` (linux/amd64 and linux/arm64), digest
`sha256:145b5e75a7ada407b8c22e84d75b7612ff0ad8e7458182c243974b3d5a961639`.

1.2.0 is 1.2.0-rc.8 released as final: the same source, with nothing added. What it includes
over 1.1.0 is the list under "1.2.0 release candidates" below.

- It reads only version 1 licences.
- It cannot be installed on PostgreSQL 14.
- The advice to rotate secrets under 1.3.0 "Before you upgrade" applies to an installation
  that has ever run 1.1.0 or earlier, 1.2.0-rc.1 or 1.2.0-rc.2, including one now on 1.2.0.
- It is the last release under the image name ending in `/dbtuner-selfhosted`. From 1.3.0
  the name ends in `/mydba`.

## 1.2.0 release candidates

1.2.0-rc.1 to 1.2.0-rc.8 were pre-releases. They read only version 1 licences and cannot
be installed on PostgreSQL 14. What each one first included:

| Image | First included |
|---|---|
| 1.2.0-rc.1 | The AI assistant endpoint (MCP): Claude Code, Cursor, Claude desktop or another MCP client can read what MyDBA has collected, read-only, at `/mcp`. |
| 1.2.0-rc.2 | System Metrics works without TimescaleDB. Faster query lookups by identifier for AI assistants. Organisation checks on incident, tuning, AI-history and connection functions. |
| 1.2.0-rc.3 | **Signed-in users can no longer read the container's secrets** (see Before you upgrade above). A pasted licence is verified before it is installed, and the License page says whether it was installed or refused, and why. Creating a connection no longer returns its encrypted password. |
| 1.2.0-rc.6 | Time without a valid licence no longer counts as connection failures, so servers are not paused for it, and a server paused that way resumes on its own when a licence is installed. |
| 1.2.0-rc.7 | Amazon RDS and Aurora log collection works with the container's own AWS role (blank access keys). Connections saved with blank keys on an earlier image: open **Edit** on the connection and save once. |
| 1.2.0-rc.8 | Amazon RDS log lines in the default `log_line_prefix` format are read; before, slow-query samples, plans and error-log entries from RDS were dropped. |

## 1.1.0

1.1.0 reads only version 1 licences, cannot be installed on PostgreSQL 14, and lets any
signed-in user read the container's secrets: upgrade, and rotate secrets as described
under Before you upgrade.
