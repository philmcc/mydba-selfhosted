# Upgrading

How to move a running MyDBA installation to a newer version, what happens while it
upgrades, and how to go back if you need to.

## Do this first

These apply when you upgrade from 1.6.0 or older to 1.7.0 or later, which has [shared
memory](shared-memory.md).

1. **Check your own backup script now.** If you back up the stats database with a script of
   your own:
   - **It must run `pg_dump` as `STATS_DB_USER` or as a superuser.** With another role
     `pg_dump` fails, or it succeeds and **silently leaves out shared memory and more**.
   - **When it runs as `STATS_DB_USER`, add `--enable-row-security`.** Without it every backup
     after the upgrade fails with `query would be affected by row-level security policy` and
     leaves no usable file. A superuser's backup works with and without it. The option does no
     harm before the upgrade.
   - **Never add the option to make a backup by another role work.** Change the role instead.

   The commands in [Backup and restore](backup-and-restore.md#steps) do it right. After the
   upgrade, [check that a backup holds shared
   memory](backup-and-restore.md#check-that-a-backup-holds-shared-memory).
2. **Decide about the recording.** After the upgrade MyDBA records what AI assistants ask it
   and what it answered, and **everyone who can sign in can see it**. It is on, also for the
   access tokens you already have. [Shared memory](shared-memory.md) says what is recorded. To
   turn it off, an administrator opens **Settings** after the upgrade and unticks **Record what
   assistants ask and what MyDBA answers** on the card **Shared memory**. To have nothing
   recorded even for a moment, before the upgrade untick **Allow MCP access for this
   organisation** in **Settings → AI assistant access (MCP)**, turn the recording off after the
   upgrade, and tick it again. MyDBA's own log of tool calls, which has no questions or
   answers, goes on ([Shared memory](shared-memory.md#what-is-recorded-by-itself)).
3. **Take a backup just before the upgrade.** It is the only way back: 1.6.0 does not start on
   an upgraded database ([Going back](#going-back)).

## Check an existing offline licence before upgrading

Version 1.6.0 uses a new signing key and accepts only the previously verified offline files from the old issuer. Check your file before migrating. Keep the current image, original
licence and a tested database backup together. Keep the old installation running
while you check the new image.

Load the verified target image locally. Set `MYDBA_IMAGE` to that image,
`INSTALLATION_ID` to [your installation ID](licensing.md#your-installation-id)
and `LICENCE_FILE` to the path to your JSON file. This check runs without network
access and does not start the application or touch the database.

```bash manual
docker run --rm --pull=never --network=none -i \
  --entrypoint /usr/local/bin/dbtuner-license-tool "${MYDBA_IMAGE:?}" \
  inspect --file /dev/stdin --installation-id "${INSTALLATION_ID:?}" < "${LICENCE_FILE:?}"
```

Check the state, plan and expiry. For `valid` or `expiring`, confirm the term
covers the upgrade and your rollback window. For any other state or an unexpected
plan, pause the upgrade. If the signature fails, request a replacement for the
same installation and repeat the check before switching images. Keep the
original licence for rollback. Avoid sharing the file or the command output
publicly.

## Moving to Better Auth

Stop writes and take a complete backup including all schemas. Record the old image
and deployment settings. Test restore and console access before upgrading. For a
proxy, set `PUBLIC_BASE_URL` to the exact external HTTPS origin. Retire integrations
that use `/api/rpc/login` or send browser bearer tokens.

MyDBA checks normalized emails, profiles, roles, password formats and active
administrators before migration. Resolve any IDs reported by `auth_import_conflicts`
in an offline copy. Existing user IDs and permissions stay in place. All browser
sessions end. Verify both a member and an administrator before reopening traffic.
An older password of at least 72 bytes requires [recovery](troubleshooting.md#locked-out).
Company login and MFA are optional until you configure them.

If migration fails, keep the service offline. Restore the full pre-upgrade database
and matching image together. Rotate the old signing key before restoring access.
Reconcile disabled users and personal tokens with changes since the backup. Once
new writes have occurred, restoring will lose them. Prefer a forward fix then.

## What you need

- **A backup of the stats database taken just before the upgrade**
  ([Backup and restore](backup-and-restore.md#steps)). An upgrade changes the stats
  database, and restoring that backup is the only way back to the version you are
  leaving ([Going back](#going-back)).
- **The new image**, with its version: `ghcr.io/philmcc/mydba:1.7.0` for the version these guides
  ship with. Never use a tag without a version.
- **The release notes** of every version between yours and the new one
  ([Release notes](release-notes.md)). They say what changes, and anything to do before
  or after.
- About as much time as the first start took, plus a few minutes. MyDBA is unavailable
  from the moment the old container stops until the new one is healthy: the new one
  applies the new version's database changes before it answers.

### The image name from 1.3.0

From 1.3.0 the image is published under a new name: `ghcr.io/philmcc/mydba:1.7.0` (the name ends in
`/mydba`). 1.2.0 and earlier stay under the old name, which ends in
`/dbtuner-selfhosted`; nothing newer is published there. If your installation runs an
image whose name ends in `/dbtuner-selfhosted`, change the whole reference to the new
image when you upgrade, not only the version after the colon. The steps below do that:
they set `MYDBA_IMAGE` in `.env` (Docker Compose), the `image:` line or
`image.reference` (Kubernetes) and the `Image` parameter (Amazon ECS) to the new image.
Nothing else changes with the name: the stats database, your settings and your licence
carry over as with any upgrade.

### The daily call to mydba.dev

Starting with 1.6.0, an installation makes one small call a day to mydba.dev
after the upgrade, the first a few minutes after the new container starts. If you do
not want it, set `MYDBA_REGISTRATION=off` in your settings BEFORE you upgrade (in `.env`
for Docker Compose, the container environment on Kubernetes and Amazon ECS); set
afterwards, it stops the call from the next start, but the first call may already have
been made.

- **Not connected:** the call carries only the installation ID (a random identifier),
  its version, whether it is connected and a random secret that proves it is the same
  installation.
- **Connected** (only if an administrator connects it): the call fetches its licence
  and carries the installation's ID and version, a token that identifies the
  connection, and four counts (monitored servers, replicas, databases and users).

Neither call ever carries host names, database names, queries, query text, metrics or
anything read from the servers you monitor. An installation with an air-gapped licence
makes no call on its own. If mydba.dev cannot be reached, collection carries on. See
[The connection to mydba.dev](configuration.md#the-connection-to-mydbadev).

## Steps

The commands are for the Docker Compose install. Run them in the directory holding
`compose.yml` and `.env`. For Kubernetes and Amazon ECS see
[Kubernetes and Amazon ECS](#kubernetes-and-amazon-ecs).

1. Back up the stats database ([Backup and restore](backup-and-restore.md#steps)). If you
   have a backup script of your own, change it first ([Do this first](#do-this-first)).

2. Ask the new image what it will do, without changing anything. This runs the new
   image once, with your settings and on your MyDBA's network, so it reaches the
   stats database exactly the way MyDBA does, and saves its report in
   `pre-upgrade.json`:

   ```bash doctest group=upgrade
   MYDBA_IMAGE=ghcr.io/philmcc/mydba:1.7.0 docker compose run --rm --no-deps -T mydba mydba-selfcheck --pre-upgrade > pre-upgrade.json
   jq '{safe_to_upgrade, pending_count, image_version, last_applied_migration}' pre-upgrade.json
   # expect: "safe_to_upgrade": true
   ```

   - `safe_to_upgrade` must be `true`. It is `false` when the stats database cannot be
     reached, when a newer MyDBA has already changed it ([Going back](#going-back)), or
     when its PostgreSQL version is one the new image does not support. The command's
     exit code says which (see [Exit codes](#exit-codes)).
   - `pending_count` is the number of database changes (migrations) the new version will
     apply; `pending_migrations` in the file lists them. `0` means the new version
     changes nothing in the database.

   Outside Docker Compose, see [Kubernetes and Amazon ECS](#kubernetes-and-amazon-ecs);
   on any machine with Docker, the same check is
   `docker run --rm --env-file <file with the STATS_DB_ settings> ghcr.io/philmcc/mydba:1.7.0 mydba-selfcheck --pre-upgrade`.
   It needs a network from which the stats database can be reached: when the database
   is reached through a Docker network, add `--network <that network>`, or it reports
   the database as unreachable. `docker run --env-file` reads each value literally, so a
   value you put in single quotes for Docker Compose reaches it with the quotes.

3. Change `MYDBA_IMAGE` in `.env` to the new image. The command keeps the previous file
   as `.env.bak`, which still names the version you are leaving:

   ```bash doctest group=upgrade
   sed -i.bak 's|^MYDBA_IMAGE=.*|MYDBA_IMAGE=ghcr.io/philmcc/mydba:1.7.0|' .env
   grep '^MYDBA_IMAGE=' .env
   # expect: MYDBA_IMAGE=
   ```

4. Start the new version. Docker Compose stops the old container before it starts the
   new one; the new one applies the pending migrations and then starts its services:

   ```bash doctest group=upgrade
   docker compose up -d --wait
   # expect: Healthy
   ```

   If it reports the container unhealthy or exited, see
   [If an upgrade fails](#if-an-upgrade-fails).

## Check it worked

```bash doctest group=upgrade
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, image_version, installation_id, pending_count: .migrations.pending_count, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
# expect: "pending_count": 0
```

`image_version` is the new version, `pending_count` is `0`, `not_ok` lists any check that
is not `ok` (a `warning` there leaves MyDBA healthy, so read it), and `installation_id` is
the same as before: an upgrade never changes it, so your licence still applies. Sign in and
open a server: its history from before the upgrade is there, and new data arrives.

### Exit codes

Each command states its own codes; they do not follow one rule.

| Command | Codes |
|---|---|
| `mydba-selfcheck --pre-upgrade` | `0` safe to upgrade; `1` a check failed; `2` a newer MyDBA has already migrated the database; `3` the stats database cannot be reached; `4` the stats database's PostgreSQL version is not supported by this image; `64` wrong usage. |
| `mydba-selfcheck` | `0` healthy; `1` not healthy; `3` the stats database cannot be reached; `64` wrong usage. |
| `mydba-migrate pending`, `mydba-migrate check-not-newer` | `0` done; `1` the migration record could not be read; `2` a newer MyDBA has already migrated the database; `3` the stats database cannot be reached; `64` wrong usage. |
| `mydba-admin reset-password` | `0` changed; `1` no such user, password too short, passwords differ, or the database refused the change; `2` wrong usage; `3` the stats database cannot be reached. |

## Undo it

Going back to the version you upgraded from means restoring the backup you took in
step 1: see [Going back](#going-back).

## What happens during an upgrade

When the new container starts, it first checks that no newer MyDBA has changed the
stats database, then applies the new version's migrations, one at a time. Each
migration and the record that it was applied are one transaction: a migration that
fails is rolled back completely, nothing after it is applied, and the container stops
with a line containing `FATAL:` that names it. The stats database is then exactly as the
previous migration left it. When you start the container again it carries on from the
migration that failed.

A few migrations are recorded as skipped instead of applied: they belong to the hosted
service only. `pending_count` counts them; the start-up log lists them as `skipping`.

The log of the start shows each step:

```bash manual
docker compose logs mydba | grep -E 'applying|skipping|applied [0-9]+ incremental'
```

## If an upgrade fails

1. Read the reason: `docker compose logs mydba`. The last line containing `FATAL:` says what
   failed ([The container will not start](troubleshooting.md#the-container-will-not-start)).
2. If it names something you can change (the database cannot be reached, a missing
   right, a full disk), fix it and run `docker compose up -d --wait` again. The upgrade
   carries on from the migration that failed.
3. If it names a migration and the cause is not yours to fix, either stay on the new
   image and write to support@mydba.dev with the log, or go back to the old version by
   restoring your backup ([Going back](#going-back)). Do not start the old image against
   the partly upgraded database.

## Going back

From the version these guides ship with on, an image never runs against a database a newer image has
migrated. Started against one, it stops before it changes anything:

```text
This database was last migrated by a newer MyDBA image (<version>, migration <migration>). This image is <version> and ends at migration <number>. Start MyDBA <version> or newer. Nothing was changed.
```

`mydba-selfcheck --pre-upgrade` from that image reports `safe_to_upgrade` `false` and
exits `2`. There is no setting that overrides this.

So the only way back is the backup you took before the upgrade:

1. Stop the upgraded installation: in its directory, `docker compose down` (without
   `--volumes`).
2. Restore the backup into the stats database
   ([Restoring](backup-and-restore.md#restoring)), from a new directory next to the
   backup, as that section says, not from the installation directory. The `.env` saved
   with the backup names the old image, so the preparation start and the restored
   installation both run the old version. In a new shell, set `STATS_DB_MAJOR_VERSION` first
   ([What you need](backup-and-restore.md#what-you-need)). In step 3 of the restore, set
   `replace_installation` to your installation's ID.
3. Data collected since the upgrade is lost: it was in the database you replaced.

What has been tested: that restore procedure onto the original server, run with the image these
guides ship with, and with 1.6.0, going back to it from an upgrade to a version with shared
memory. What has not: the same with an image older than 1.6.0 doing the preparation start.
Older images have their own requirements for it; 1.2.0-rc.5, for example, sets the encryption
key as a database default on every start and stops unless `STATS_DB_USER` is a superuser (from
its start-up script; 1.2.0-rc.6 and later do that only for a superuser).

Images released before the version these guides ship with do not have this check: 1.1.0 and
1.2.0-rc.1 to rc.5 (checked on the images) and rc.6 to rc.8 (checked in the source they
were built from). Started against a database a newer image has migrated, they start and
apply nothing, but run their own older scheduled jobs and pages against the newer
database. Do not do that; restore the backup instead.

## One container at a time

Never start the new version beside the old one, and never run two MyDBA containers on
one stats database. Every start sets new passwords for the logins MyDBA's own programs
use, so a second container locks the first one out. An upgrade therefore always stops
the old container before the new one starts, with a short outage. If two were started
anyway, [Two containers on one stats database](troubleshooting.md#two-containers-on-one-stats-database)
shows the signs and how to recover. How each install method keeps to one container:

- **Docker Compose** does this with `docker compose up -d` (step 4). Do not run a second
  copy of the installation directory.
- **Kubernetes**: the manifests and the Helm chart run one replica with the `Recreate`
  strategy. Do not raise the replica count or change the strategy.
- **Amazon ECS**: the template runs one task, with a minimum healthy percent of 0 and a
  maximum percent of 100, so the old task stops first. Do not raise these values or add
  auto scaling.

## Kubernetes and Amazon ECS

Back up first: [On Kubernetes](backup-and-restore.md#on-kubernetes) or
[On Amazon ECS](backup-and-restore.md#on-amazon-ecs).

### Kubernetes

What has been run, in a `kind` cluster with the plain manifests: the check, the
`kubectl apply` and the health report below, with the same image as the one installed
(no newer image existed to upgrade to). The Helm commands have not been run as an
upgrade.

1. Ask the new image what it will do, without changing anything. This starts a pod of
   the new image with the `mydba` Deployment's environment, runs the check in it (the
   pod's command is `sleep`, so MyDBA itself does not start there), saves the report
   in `pre-upgrade.json` and removes the pod:

   ```bash doctest group=k8s-upgrade
   kubectl -n "$MYDBA_NAMESPACE" get deployment mydba -o json \
     | jq --arg image 'ghcr.io/philmcc/mydba:1.7.0' '{apiVersion: "v1", kind: "Pod", metadata: {name: "mydba-pre-upgrade"}, spec: {restartPolicy: "Never", containers: [{name: "pre-upgrade", image: $image, imagePullPolicy: "IfNotPresent", command: ["sleep", "600"], envFrom: (.spec.template.spec.containers[0].envFrom // []), env: (.spec.template.spec.containers[0].env // [])}]}}' \
     | kubectl -n "$MYDBA_NAMESPACE" apply -f -
   kubectl -n "$MYDBA_NAMESPACE" wait --for=condition=Ready pod/mydba-pre-upgrade --timeout=300s
   kubectl -n "$MYDBA_NAMESPACE" exec mydba-pre-upgrade -- mydba-selfcheck --pre-upgrade > pre-upgrade.json
   kubectl -n "$MYDBA_NAMESPACE" delete pod mydba-pre-upgrade
   jq '{safe_to_upgrade, pending_count, image_version, last_applied_migration}' pre-upgrade.json
   # expect: "safe_to_upgrade": true
   ```

   Read the report as in [Steps](#steps), step 2. The report is saved and the pod is
   removed even when the check finds a problem. If you run these lines in a script that
   stops at the first failing command, and it stops before the `delete`, remove the pod
   with `kubectl -n "$MYDBA_NAMESPACE" delete pod mydba-pre-upgrade`.

2. Change the image.

   - **With the plain manifests**: change the `image:` line in
     `mydba-k8s/deployment.yaml` to the new image, then:

     ```bash doctest group=k8s-upgrade
     kubectl apply -n "$MYDBA_NAMESPACE" -k mydba-k8s
     kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
     # expect: successfully rolled out
     ```

   - **With Helm**: set `image.reference` in `my-values.yaml` to the new image, then:

     ```bash manual
     helm upgrade mydba deploy/kubernetes/helm/mydba -n "$MYDBA_NAMESPACE" -f my-values.yaml
     kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
     ```

   The pod is ready only once the migrations are applied; the startup probe allows 30
   minutes by default ([Install on Kubernetes](install-kubernetes.md)).

3. Check it worked. This asks every 10 seconds, for up to five minutes, then shows the
   report; `not_ok` lists any check that is not `ok`:

   ```bash doctest group=k8s-upgrade
   for attempt in $(seq 1 30); do kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && break; sleep 10; done
   kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq '{healthy, image_version, pending_count: .migrations.pending_count, not_ok: [.checks[] | select(.status != "ok")]}'
   # expect: "healthy": true
   # expect: "pending_count": 0
   ```

### Amazon ECS

These commands have not been run: they need an AWS account.

1. Ask the new image what it will do, from a machine in the stats database's VPC with
   Docker, with the task's connection settings in your shell and the password read from
   its secret into the environment:

   ```bash manual
   export STATS_DB_HOST=<StatsDatabaseHost> STATS_DB_PORT=5432 STATS_DB_NAME=<StatsDatabaseName> STATS_DB_USER=<StatsDatabaseUser> STATS_DB_SSLMODE=require
   STATS_DB_PASSWORD="$(aws secretsmanager get-secret-value --secret-id mydba/stats-db-password --query SecretString --output text)"
   export STATS_DB_PASSWORD
   docker run --rm -e STATS_DB_HOST -e STATS_DB_PORT -e STATS_DB_NAME -e STATS_DB_USER -e STATS_DB_PASSWORD -e STATS_DB_SSLMODE \
       ghcr.io/philmcc/mydba:1.7.0 mydba-selfcheck --pre-upgrade > pre-upgrade.json
   jq '{safe_to_upgrade, pending_count, image_version, last_applied_migration}' pre-upgrade.json
   ```

   `safe_to_upgrade` must be `true` ([Steps](#steps), step 2).

2. Set `Image` in `my-parameters.json` to the new image and update the stack
   ([Install on Amazon ECS](install-ecs.md)):

   ```bash manual
   aws cloudformation update-stack --stack-name mydba \
       --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
       --parameters file://my-parameters.json \
       --capabilities CAPABILITY_IAM
   aws cloudformation wait stack-update-complete --stack-name mydba
   ```

3. Check it worked: `mydba-selfcheck` through ECS Exec
   ([Install on Amazon ECS](install-ecs.md#check-it-worked)) reports `"healthy": true`
   and the new `image_version`.

### Going back on Kubernetes or ECS

Set the old image again in `my-values.yaml`, `mydba-k8s/deployment.yaml` or
`my-parameters.json`, and restore the backup
([On Kubernetes](backup-and-restore.md#on-kubernetes),
[On Amazon ECS](backup-and-restore.md#on-amazon-ecs)). The Kubernetes restore was run
with the image under test, not with an older one. Do not use `helm rollback` or a
previous task definition on its own: an image from this version on refuses the upgraded
database, and an older one runs against it.

## Rotating secrets

MyDBA creates its session-signing secret and the built-in collector's API key itself
([Secrets](security.md#secrets)). To replace one, set its variable to `1` in `.env` for
one start, then remove or comment out the line and start again. `.env` from the Compose
install has both lines, commented out. The commands below keep the file as it was before
each change as `.env.before-rotation` and `.env.during-rotation`, so the `.env.bak` an
upgrade left (naming the version you came from) is not overwritten:

| Variable | What it does |
|---|---|
| `DBTUNER_ROTATE_JWT_SECRET=1` | A new session-signing secret: everyone is signed out and signs in again. |
| `DBTUNER_ROTATE_COLLECTOR_API_KEY=1` | A new API key for the built-in collector; the old one stops working at once. Nothing outside the container uses it. |

```bash doctest group=rotate-secrets
sed -i.before-rotation -e 's/^# DBTUNER_ROTATE_JWT_SECRET=1$/DBTUNER_ROTATE_JWT_SECRET=1/' \
    -e 's/^# DBTUNER_ROTATE_COLLECTOR_API_KEY=1$/DBTUNER_ROTATE_COLLECTOR_API_KEY=1/' .env
docker compose up -d --wait
docker compose logs mydba | grep -E 'JWT signing secret rotated|built-in collector API key rotated'
# expect: JWT signing secret rotated
# expect: built-in collector API key rotated
```

Look for those two sentences, not for the word `rotated`: every start also logs that
it rotated its own internal passwords. Then turn the variables off again, so the next
start does not rotate again:

```bash doctest group=rotate-secrets
sed -i.during-rotation -e 's/^DBTUNER_ROTATE_JWT_SECRET=1$/# DBTUNER_ROTATE_JWT_SECRET=1/' \
    -e 's/^DBTUNER_ROTATE_COLLECTOR_API_KEY=1$/# DBTUNER_ROTATE_COLLECTOR_API_KEY=1/' .env
docker compose up -d --wait
docker compose logs mydba | grep -E 'JWT signing secret rotated|built-in collector API key rotated' || echo "nothing rotated at this start"
docker compose exec -T mydba mydba-selfcheck | jq .healthy
# expect: nothing rotated at this start
# expect: true
```

The encryption key for stored passwords cannot be rotated: a new key would make every
stored password unreadable.

## Licence files across versions

A licence file says which format it is in (`"v":1` or `"v":2` at its start).

| Licence format | Read by |
|---|---|
| Version 1 (no server limit, not bound to an installation) | Every image. |
| Version 2 (a server limit, bound to one installation ID; what is issued now) | The version these guides ship with, and later. 1.1.0 and 1.2.0-rc.1 to rc.5 report `unsupported licence version: v=2` and treat it as not valid (checked on the images); rc.6 to rc.8 accept only version 1 (checked in the source they were built from). |

So after going back to an image older than the version these guides ship with, a version 2 licence no
longer counts: collection stops, and a mounted version 2 file stops the container.
Ask support@mydba.dev for a version 1 licence for that image, with your installation
ID, before you go back.
