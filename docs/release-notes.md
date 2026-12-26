# Release notes

What changed in each version of MyDBA, newest first. How to upgrade, and how to go back,
is in [Upgrading](upgrading.md). Back up the stats database before every upgrade
([Backup and restore](backup-and-restore.md)): restoring that backup is the only way back
to an older image once a newer one has migrated the database.

## 1.7.0

### Before you upgrade

- **After upgrading, MyDBA records what AI assistants ask it and what it answered. Everyone who
  can sign in can see it.** This is the new [shared memory](shared-memory.md). It is on after
  the upgrade, also for the access tokens you already have. An administrator turns the
  recording off in **Settings**, on the card **Shared memory**, by unticking **Record what
  assistants ask and what MyDBA answers**. To have nothing recorded even for a moment, [switch
  assistants off first](upgrading.md#do-this-first). MyDBA's log of tool calls, without
  questions and answers, is older than this and goes on.
- **A backup script of your own may need a change.** If it runs `pg_dump` as `STATS_DB_USER`,
  add `--enable-row-security`, or it stops with an error and leaves no usable backup. A
  superuser's backup works as before. **Do not use another role:** with that option its
  `pg_dump` can succeed and silently leave shared memory and more out. See [Do this
  first](upgrading.md#do-this-first), also for how to check a backup.
- **Going back to 1.6.0 means restoring the backup you took before the upgrade.** 1.6.0 does
  not start on an upgraded database. What was recorded and saved since is then lost ([Going
  back](upgrading.md#going-back)).

### New

- **Shared memory for AI assistants.** Assistants connected to MyDBA save decisions, actions,
  changes and findings, and find what colleagues asked and learned about the same query, table
  or server. New access tokens may save. Tokens made before the upgrade can only read until an
  administrator allows it. Administrators can search, delete and export everything, and set how
  long it is kept. Read [Shared memory](shared-memory.md) before you leave it on: it says what
  is shared, what MyDBA cannot catch, and how to check what an assistant saved. Tested with
  Claude Code only.
- **Your name.** Everyone can set the name that colleagues see, in **Settings → Your name**.
  The first administrator should do it: until then their name is unknown to others.
- **A workflow for meeting notes** in **Settings → AI assistant access (MCP) → DBA workflows**.
  It turns pasted notes into decisions and actions ([Run a
  workflow](ai-assistant.md#run-a-workflow)).
- MyDBA creates five more database roles, whose names begin with `pgengram_`
  ([Requirements](requirements.md#stats-database)). On PostgreSQL 14 and 15, [check who may
  create roles](security.md#shared-memory).

### Fixed

- **AI clients that check tool descriptions strictly could not use MyDBA's MCP server.** They
  refused the whole list of tools, because ten of them were described in a way that such
  clients do not accept. The fault is older than shared memory.

## 1.6.0

- **Check existing offline licences first.** The new image trusts a different
  signing key. [Check the file with the target image](upgrading.md#check-an-existing-offline-licence-before-upgrading)
  before migrating the database. Keep the old image and licence together for rollback.

- **Sign-in changes on upgrade.** Better Auth replaces the local password RPC.
  Everyone signs in again. Set `PUBLIC_BASE_URL` for non-loopback installations.
  Back up the entire stats database before upgrading. See [Upgrading](upgrading.md)
  and [Users and sessions](security.md#users-and-sessions) for MFA and company login.

- Existing offline files on the compatibility list keep their original expiry, limits and installation binding. New licences come from Shipyard.

- **After upgrading, MyDBA makes one small call a day to mydba.dev.** Set
  `MYDBA_REGISTRATION=off` BEFORE you upgrade if you do not want it; set after the
  upgrade, it stops the call from the next container start, but the first call may
  already have been made. While the installation is not connected, the call carries only
  its installation ID, its version, whether it is connected and a random secret that
  proves it is the same installation. If an administrator connects it, the daily call
  fetches its licence and carries the installation's ID and version, a token that
  identifies the connection, and four counts (monitored servers, replicas, databases and
  users). Neither call ever carries host names, database names, queries, query text,
  metrics or anything read from the servers you monitor. An installation with an
  air-gapped licence makes no call on its own. See
  [The connection to mydba.dev](configuration.md#the-connection-to-mydbadev) and
  [Upgrading](upgrading.md#the-daily-call-to-mydbadev).
- **Connect an installation to a mydba.dev account.** An administrator presses
  **Connect to mydba.dev** on **Settings → License**, opens the link the page shows in any
  browser and approves there; the installation then gets its licence from the account's
  plan and keeps it renewed by itself once a day. **Check now** and **Disconnect** are on
  the same page; members see the state only. See
  [Connecting to mydba.dev](licensing.md#connecting-to-mydbadev).
- Without a licence, the messages that say one database on one server is monitored now
  say to connect to mydba.dev or install a licence.
- `mydba-selfcheck` has a twelfth check, `mydba_connection`, and a `mydba_connection`
  object in its report: a warning when a connected installation's licence check has failed
  for 3 days, or its last successful check is more than 3 days old ([mydba.dev cannot be reached](troubleshooting.md#mydbadev-cannot-be-reached)).

## 1.6.0 release candidates

| Image | Status |
|---|---|
| 1.6.0-rc.1 | Reserved for the release rehearsal. Unpublished. |

## 1.5.4

Published 2026-12-12, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:a568816d3a4573cfe3b7acb98e563e7d98b73c7a1204eb1ca4c669477d7965cb`. It follows 1.5.3.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:a568816d3a4573cfe3b7acb98e563e7d98b73c7a1204eb1ca4c669477d7965cb \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Nothing to do** beyond the usual backup of the stats database. Two database
  migrations apply when the new image starts. An Aurora cluster that is identified by
  its cluster endpoint takes the cluster identifier from that endpoint as its name on the
  next discovery pass (every five minutes), instead of the whole host name; a display name
  set on the **Topology** page is never changed. The other migration adds functions that
  a self-hosted installation does not use.
- **CloudWatch needs `cloudwatch:GetMetricData`.** Servers that had no CloudWatch metrics
  start collecting them (see below). If the container's role or the access key you
  entered lacks that permission, the log shows `cloudwatch_api_error` every minute; add
  the permission
  ([Install on Amazon ECS](install-ecs.md#collecting-logs-and-metrics-from-rds-or-aurora)).
- **Helm chart 0.3.5** changes only its version and `appVersion`.

### Changes since 1.5.3

- **CloudWatch metrics for RDS and Aurora instances.** CPU, memory, storage and I/O from
  Amazon CloudWatch were read only for servers added by an Aurora cluster endpoint. A
  server added by its own instance address, which the servers file asks for, never got
  them, with or without an access key. They are now read for every RDS or Aurora
  instance address.
- **CloudWatch uses the container's role.** A server with an `aws` block in the servers
  file, or one whose RDS settings in the web interface have no access key, now reads
  CloudWatch with the container's AWS role (ECS task role, instance profile or EKS
  service account), as its log collection already did. This includes a servers-file entry
  with `log_collection: false`. A server with neither an access key nor one of those
  settings logs `cloudwatch_skipped_no_aws_credentials` once, saying why.
- **Database counts on the dashboard.** A cluster with one server, such as an RDS
  instance with no replicas, showed **Databases 0 · 0 B** and 0 connections on the
  dashboard although it was collecting. It now shows its databases, their size and its
  connections, and grouping the dashboard by tag puts it in its own group instead of
  **Unassigned**.

## 1.5.3

Published 2026-12-09, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:273613ecdc5c3ae700c8a6b771d26bd2d0f31efd4f760cc677d67787eada0f2e`. It follows 1.5.2.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:273613ecdc5c3ae700c8a6b771d26bd2d0f31efd4f760cc677d67787eada0f2e \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Nothing to do** beyond the usual backup of the stats database. One database
  migration applies when the new image starts. Aurora clusters on the **Topology** page
  take their Aurora cluster identifier as their name on the next discovery pass (every
  five minutes).
- **Helm chart 0.3.4** changes only its version and `appVersion`.

### Changes since 1.5.2

- **Aurora is detected on Aurora PostgreSQL 17.** The Aurora functions can be called
  but are not listed in the `pg_proc` catalog, so the collector never recognised an
  Aurora server: Aurora topology discovery did not run, and grouping relied only on
  `aws.cluster_identifier` in the servers file. Discovery now runs, and the log no longer
  shows `declared_aurora_cluster_not_detected` for every Aurora server.
- **Fewer Aurora warnings.** The collector no longer reads WAL statistics on Aurora, and
  Aurora readers no longer read `pg_stat_wal_receiver`. Aurora refuses both, which logged
  `failed_to_collect_wal_stats` and `failed_to_get_upstream` on every collection.
- **Aurora clusters are named after their cluster identifier.** A cluster grouped by its
  Aurora cluster identifier is called by that identifier, including a cluster that an
  earlier version named after one of its readers. A display name set on the **Topology**
  page is never changed.
- **No API-key warning after a restart.** For about ten minutes after an upgrade or
  restart, the collector logged `api_key_shared_across_machines` naming the container
  it replaced. That is now an information message. If the warning appears more than 11
  minutes after the collector started, a second MyDBA container is writing to the same
  stats database, and the warning says to stop it.

## 1.5.2

Published 2026-12-09, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:af1d42ddd6020fcc0cf88cdd9d0db6632d16f400cc520ce0454403ae649dfe68`. It follows 1.5.1.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:af1d42ddd6020fcc0cf88cdd9d0db6632d16f400cc520ce0454403ae649dfe68 \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Nothing to do** beyond the usual backup of the stats database. One database
  migration applies when the new image starts. Aurora clusters on the **Topology** page
  are regrouped on the next discovery pass (every five minutes).
- **Helm chart 0.3.3** changes only its version and `appVersion`.

### Changes since 1.5.1

- **Aurora clusters are grouped again.** An Aurora writer and its readers appear as one
  cluster again. A reader you already monitor is no longer
  shown a second time as a `Not monitored` server, and the writer is shown as the
  primary instead of a standalone server.
- **Declare a cluster in the servers file.** Servers that give the same
  `aws.cluster_identifier` form one cluster when discovery cannot group them on its own,
  and `mydba-admin servers check` lists the clusters the file declares ([Replicas and
  clusters](servers-file.md#replicas-and-clusters)).
- **Replication details with a logical replication client.** On a server that also
  feeds a logical replication client, such as AWS DMS, replication details failed to
  collect; they are collected again, and the client is not counted as a replica.
- **One name per cluster.** A replica no longer renames the cluster it belongs to.
- **Clearer Aurora warnings.** When the monitoring user cannot run the Aurora status
  functions, the collector log says so with the fix, instead of grouping nothing
  silently.
- **Collector keys.** A collector key that keeps failing is refused at once instead of
  after a two-second wait.

## 1.5.1

Published 2026-12-08, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:68f8104f43447b13bd9ef7bb863d0f7c6c0e28ea0ca838f587e1229c175b68be`. It follows 1.5.0.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:68f8104f43447b13bd9ef7bb863d0f7c6c0e28ea0ca838f587e1229c175b68be \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Nothing to do** beyond the usual backup of the stats database. Four database
  migrations apply when the new image starts. Cluster groupings already on the
  **Topology** page are corrected on the next discovery pass (every five minutes).
- **Helm chart 0.3.2** changes only its version and `appVersion`.

### Changes since 1.5.0

- **The Topology page shows only what is there.** Replica discovery no longer counts
  logical replication clients (subscriptions, AWS DMS), base backups or WAL archivers
  (`pg_receivewal`, Barman) as replicas, so they no longer appear as `Not monitored`
  servers.
- **A replica is matched to its own entry.** A replica is paired with its primary by the
  PostgreSQL system identifier both report, not by address, so an Amazon RDS replica that
  the primary sees at an internal address is no longer shown twice.
- **Clusters stay put.** Two primaries are never merged into one cluster, an unchanged
  estate adds no new cluster rows, and a cluster no longer keeps the name of a server that
  has left it. Clusters left behind by the old behaviour are removed by a daily job when
  nothing refers to them, and stay hidden otherwise.
- **Discovery is always on.** It never adds a server to monitor or to your licence; it
  only groups the servers you have into clusters ([Replicas and
  clusters](servers-file.md#replicas-and-clusters)).

## 1.5.0

Published 2026-12-08, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:70bcd49d96f248a83478937dd80024d4be3a6e6009737772d511d541aed060b4`. It follows 1.4.0.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:70bcd49d96f248a83478937dd80024d4be3a6e6009737772d511d541aed060b4 \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Nothing to do** beyond the usual backup of the stats database. One database migration
  applies when the new image starts. A servers file without `aws` blocks is applied exactly
  as before, and servers whose cloud provider and log settings you set in the web interface
  keep them.
- **Helm chart 0.3.1** changes only an example comment (the monitoring user's name).

### Changes since 1.4.0

- **Set Amazon RDS and Aurora log collection in the servers file.** A server entry takes an
  optional `aws` block: the cloud provider, region, instance and cluster identifiers (read
  from the RDS host name when you leave them out) and whether to collect the PostgreSQL log,
  read with the AWS credentials the container already has. While the block is there, those
  settings are shown read-only in **Monitoring settings**; remove it to edit them in the web
  interface again ([Amazon RDS and Aurora](servers-file.md#amazon-rds-and-aurora)).
- **`servers check` warns about endpoint addresses.** A host that is an Aurora cluster,
  reader or custom endpoint or an RDS Proxy moves between instances, so it is reported with
  the fix (one entry per instance address, writer first). The file can still be applied.
- **Docs:** the guide says to give instance addresses, and that each RDS or Aurora instance
  is one server on the licence. The monitoring user is `mydba_collector` in every example,
  and the SQL that creates it no longer mentions `connections.yaml`.
- **Docs:** [First steps](first-steps.md) explains how to name your clusters and servers,
  and [Licensing](licensing.md) points to the **Need more servers?** quote request on the
  licence page.

## 1.4.0

Published 2026-12-08, signed by MyDBA's release workflow, for `linux/amd64` and
`linux/arm64`, digest `sha256:dcff61ac43e25353d8052770b31029dac23093f6a2b9442197891e77b9b79a56`. It follows 1.4.0-rc.2 and 1.3.0.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:dcff61ac43e25353d8052770b31029dac23093f6a2b9442197891e77b9b79a56 \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **From 1.3.0 there is nothing to do** beyond the usual backup of the stats database
  ([Backup and restore](backup-and-restore.md)). Five database migrations apply when the
  new image starts and take seconds. Licences, settings and data carry over unchanged.
- **Alert rule changes are now recorded.** Every change to an alert rule, from the
  dashboard or from an AI assistant, is kept with its before and after values for 365 days.
- **No existing AI assistant token can change alert rules** until an administrator turns
  that on for one of their own tokens (**Settings → AI assistant access (MCP)**). Reading alerts
  needs nothing new.
- **The servers file is off unless you set `MYDBA_SERVERS_FILE`.** Without it, servers are
  managed in the web interface exactly as before.
- **Helm chart 0.3.0** adds `serversFile.content` and `serversFile.existingSecretMounts`.
  Without them the chart renders exactly as 0.2.0 did.

### Changes since 1.3.0

- **Manage the servers MyDBA monitors from a file in your own Git repository.** Set
  `MYDBA_SERVERS_FILE` to a mounted YAML file; MyDBA applies it at start and every minute,
  adds, updates and archives servers and databases to match, and refuses changes made in
  the web interface or the API, saying which file to edit. Each database can have its own
  login. Passwords come from environment variables or mounted secret files, never from the
  file. Check a file first with `mydba-admin servers check`; `mydba-selfcheck` has a new
  `servers_file` check. Servers beyond your licence, or with no licence, are registered
  and shown as `Waiting for licence` or `Over licence limit`, and start collecting as soon
  as the licence allows ([Manage servers from a file](servers-file.md)).
- **Talk through your alerts with your AI assistant:** what fired, how noisy each rule has
  been, which never fire, what a rule's metric looked like, and what a different repeat
  interval would have changed. On a token an administrator allows, the assistant can also
  change alert rules: it previews every change and applies it only when you agree; it can
  switch a rule off but not delete it, and cannot change where alerts are sent
  ([Connect your AI assistant](ai-assistant.md#discuss-and-tune-alerts)).

## 1.4.0 release candidates

A release candidate is a pre-release of 1.4.0 for testing, signed by the same workflow;
`latest` never points at one. Everything in them is in 1.4.0 above.

| Image | First included |
|---|---|
| 1.4.0-rc.1 | **New:** talk through your alerts with your AI assistant: what fired, how noisy each rule has been, which never fire, what a rule's metric looked like, and what a different repeat interval would have changed. An administrator can allow one of their own tokens to change alert rules: the assistant previews every change and applies it only when you agree; it can switch a rule off but not delete it, and cannot change where alerts are sent. Every change to an alert rule, from the dashboard or an assistant, is now recorded ([Connect your AI assistant](ai-assistant.md#discuss-and-tune-alerts)). Published 2026-12-07. |
| 1.4.0-rc.2 | **New:** keep the servers MyDBA monitors in a file in your own Git repository and let MyDBA follow it. Set `MYDBA_SERVERS_FILE` to a mounted YAML file; MyDBA applies it at start and every minute, adds, updates and archives servers and databases to match, and refuses changes made in the web interface or the API, saying which file to edit. Each database can have its own login. Passwords come from environment variables or mounted secret files, never from the file. Check a file first with `mydba-admin servers check`; `mydba-selfcheck` has a new `servers_file` check. Servers beyond your licence, or with no licence, are registered and shown as `Waiting for licence` or `Over licence limit`, and start collecting as soon as the licence allows. The Helm chart gains `serversFile.content` and `serversFile.existingSecretMounts`. See [Manage servers from a file](servers-file.md). Without the setting nothing changes. Published 2026-12-08. |

## 1.3.0

Published 2026-12-05: the first image signed by MyDBA's release workflow, for
`linux/amd64` and `linux/arm64`, digest `sha256:b73983df6bee0a6254de84c64c9afe89c5d8686c68dc048e2be018d4c2020051`. It follows 1.2.0-rc.8 and 1.2.0.
To check that the image you pull is this one, signed by that workflow (cosign 3 or later):

```bash manual
cosign verify ghcr.io/philmcc/mydba:1.7.0@sha256:b73983df6bee0a6254de84c64c9afe89c5d8686c68dc048e2be018d4c2020051 \
  --certificate-identity-regexp '^https://github.com/philmcc/Dbtuner/\.github/workflows/selfhosted-image-release\.yml@refs/(tags/selfhosted-v.+|heads/main)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
# expect: Verification for ... -- The following checks were performed
```

### Before you upgrade

- **Security fix: Test connection could be used without signing in.** In 1.2.0 and
  1.3.0-rc.1 to 1.3.0-rc.5, once anyone had signed in, requests to
  `/api/test-connection` and `/api/list-databases` with no session were let through:
  anyone who could reach MyDBA's port could make the container connect to a host and
  port of their choosing, learn whether it answered, and try a database user name and
  password against it. (1.1.0 and earlier did not check for a session there at all.)
  Upgrade, and keep MyDBA's port reachable only by the people who use it. If MyDBA was
  reachable by people you do not trust, look in your monitored servers' logs for
  failed sign-ins from the MyDBA container's address. Nothing else was exposed: the
  tester returns only whether a connection worked, and every other route checked the
  session correctly.
- **MyDBA needs a licence to collect data.** With no licence installed the dashboard
  works and one server can be added, but nothing is collected. A free licence for one
  server takes a minute: get it at <https://mydba.dev/self-hosted/licence>, renew it
  yearly at no cost, and paste it in **Settings → License**. A licence is a file MyDBA
  checks offline; it never contacts us and sends no usage data
  ([Without a licence](licensing.md#without-a-licence)).
- **Upgrading from a 1.3.0 release candidate that ran without a licence** (1.3.0-rc.1
  to 1.3.0-rc.5 collected one server in "free mode"): after the upgrade that
  installation **stops collecting** until a licence is installed. Your data stays
  readable. Paste a licence (a free one is enough for one server) in
  **Settings → License** and collection resumes within about a minute, for the server
  you already have, with no other step: nothing to restart, re-add or resume.
  **If you alert on `mydba-selfcheck`, check what you alert on.** No licence is a
  `warning` in the `licence` check and `healthy` stays `true`, so an alert that fires
  only on `healthy: false` stays silent while nothing is collected. Alert on the
  `licence` check's status (anything but `ok`) or on `.licence.state` (anything but
  `valid`, `expiring` or `grace`) as well
  ([Start here: mydba-selfcheck](troubleshooting.md#start-here-mydba-selfcheck)).
- **The image has a new name.** From 1.3.0 the image is published as `ghcr.io/philmcc/mydba:1.7.0`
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
  published with it. Its form, with cosign 3 or later (cosign 2 cannot read the signature
  format the workflow writes and reports `no signatures found`):

  ```bash manual
  cosign verify ghcr.io/philmcc/mydba:1.7.0 \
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
- A licence is needed to collect data. Without one the dashboard works, one server can be
  added, and **Settings → License**, a banner on every page, `mydba-selfcheck` and the
  start-up log all say that nothing is collected and where to get a free licence. A
  free licence covers one server and is shown as `Free licence`; a server added before
  the licence starts collecting as soon as it is installed.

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
- The AI assistant endpoint (MCP) works with any licence, free or paid, and reads what is
  already stored when none is installed
  ([Connect your AI assistant](ai.md#connect-your-ai-assistant-mcp)).
- AI Analysis works for a single server: each standalone server has its own entry in the
  server picker.
- **Promote to incident** works without AI, with the rule-based report.

**Applying changes**

- **Apply SQL works.** An administrator can approve a suggested change (an action item
  or a playbook step) and the built-in SQL runner in the container applies it to the
  server it is for. The runner only acts on runs an administrator approves
  ([What the built-in SQL runner can do](security.md#what-the-built-in-sql-runner-can-do)).
- **A change that modifies a server needs a write credential.** In **Edit database**, an
  administrator adds a separate login for the server under "Write credential (for
  approved changes)". Servers without one show **Monitoring only** and refuse approved
  changes; MyDBA's own stats database never accepts one. Monitoring itself is unchanged
  and still uses the read-only login.
- **Read-only runs are enforced by the database,** not by inspecting the SQL.
- **Two more programs run in the container** (ten in all), each as its own
  operating-system user, and the first start after upgrading creates one more
  stats-database login, `executor_api`. Where your stats-database role cannot give
  `executor_api` its login or remove extra rights from it (a managed provider can
  withhold some of these), the start still succeeds, the runner stays idle and
  `mydba-selfcheck` reports `executor_runner`. A role without CREATEROLE stops the
  start before this point, as in earlier releases
  ([Requirements](requirements.md)).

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
(no licence collects nothing, a free licence, server limits, installation binding, a failover), every screen opened in a
browser as an administrator and as a member, the guides' commands run as written
(Docker Compose and Kubernetes), the backup, restore and upgrade drills, and the Amazon
ECS files checked offline.

**Not in this release**

- Licence terms are provided with your licence; they are not published here.
- Get a free licence for one server at <https://mydba.dev/self-hosted/licence>; contact
  us at support@mydba.dev for a paid licence.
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
