# Backup and restore

**Do you back up with a script of your own?** Run its `pg_dump` as a superuser, or as
`STATS_DB_USER` with `--enable-row-security`, which is needed from the first version with
[shared memory](shared-memory.md) on. With another role the backup fails, or **succeeds and
silently leaves out shared memory and more** ([Steps](#steps), step 1). You can [check a
backup](#check-that-a-backup-holds-shared-memory) that you already have.

What to back up so that a MyDBA installation can be rebuilt, how to restore it, and
how to reclaim disk space in the stats database.

## What you need

- Docker Compose and the installation directory (the one holding `compose.yml` and
  `.env`). For Kubernetes and Amazon ECS, see [On Kubernetes](#on-kubernetes) and
  [On Amazon ECS](#on-amazon-ecs): the steps are the same, with each platform's
  commands.
- **The major version of your stats database server**, 14 to 18. The commands below run the
  client tools from the PostgreSQL image of that version (`postgres:<major version>`), because
  those inside the MyDBA image can be older, and `pg_dump` refuses a server newer than itself. A
  newer one is wrong too: `pg_restore` 17 and later stops on PostgreSQL 14 to 16 with
  `unrecognized configuration parameter "transaction_timeout"`. Set the version once in the shell
  you work in, before anything else on this page. In a new shell, set it again; if it is missing,
  the commands stop and say so:

  ```bash manual
  export STATS_DB_MAJOR_VERSION=18
  ```

  If you do not know it, set `18`, define the helper below and run
  `stats_db psql -X -tAc 'SHOW server_version'`, which works with every version. Then set the
  number before the first dot. When you restore onto another server, set the version of that one:
  it must not be older than the server the backup came from.
- A place for the backup that only you can read. **The backup is a secret** (see below).

The commands below reach the stats database the way MyDBA does: they run the client
tools once as MyDBA's own service, with its network and the `STATS_DB_*` settings in
`.env`, connected as `STATS_DB_USER` (which owns every MyDBA object). Define this
helper in the shell you work in; each group of steps below starts by defining it:

```bash manual
stats_db() {
    MYDBA_IMAGE="postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" docker compose run --rm --no-deps -T --entrypoint sh mydba -c \
        'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}" PGSSLROOTCERT="${STATS_DB_SSLROOTCERT:-}"; exec "$@"' sh "$@"
}
```

So `stats_db psql …`, `stats_db pg_dump …` and `stats_db pg_restore …` always act on
the database `.env` names: the one this MyDBA uses, or will use.

## What to back up

| Item | Where it is | What you lose without it |
|---|---|---|
| The stats database | Your PostgreSQL server (`STATS_DB_NAME`) | Everything: the history of every server, your settings, users and their passwords, the servers you monitor and their stored passwords, alert channels, what assistants saved and what MyDBA recorded in [shared memory](shared-memory.md), the installation ID, the installed licence, and the encryption key, session-signing secret and collector API key MyDBA generated. Without it the installation cannot be rebuilt. |
| `.env` (or your Kubernetes or ECS settings) | The installation directory | The settings you chose (`PUBLIC_BASE_URL`, TLS, `ORGANIZATION_NAME`, the image version). You write them again by hand; the stats database's address and password change anyway when you restore to another server. Nothing stored in the database is lost. |
| Files you mount: a licence (`LICENSE_FILE`), TLS certificate and key, the stats database's CA certificate | Where you keep them | A mounted file that is missing stops the container. A licence installed or mounted before the backup is also stored in the database and comes back with it. |
| The `mydba-collector-state` Docker volume | Docker, named after the installation directory | The built-in collector's last counters and its own ID. Without it the collector starts with a new ID (seen in the restore test) and keeps collecting. Its next collection of per-query statistics has no previous counters to compare with, so the time since its last collection before the backup is missing from the per-query history (from how the collector works, not observed). Nothing else: everything else is in the stats database. |

**The dump is a secret.** MyDBA keeps its installation encryption key, its session signing
secret and its collector API key as rows in the stats database
([Secrets](security.md#secrets)), and every stored password of the servers you monitor is
encrypted with that key. Whoever holds the dump holds all of them, and everything in shared
memory as clear text. Store, copy and delete it as you would a password: readable by you only,
encrypted where it leaves the machine.

**`pg_dump` does not carry roles.** MyDBA's own roles are server-wide, not part of the
database: `authenticator`, `authenticated`, `web_anon`, `collector_role`,
`collector_writer`, `webhook_service`, `mcp_service`, `ai_service` and, where the stats
role may grant `pg_monitor`, `mydba_statsdb_monitor`, and shared memory's `pgengram_owner`,
`pgengram_exec`, `pgengram_admin`, `pgengram_host` and `pgengram_runtime`, with their
memberships of one another. On a new PostgreSQL server none of them exist. The restore below creates them
first, with one start of MyDBA against the empty database.

## Steps

Run these in the installation directory. They write the backup into a new directory
next to it, `../mydba-backup-<date and time>`, readable by you only.

1. Dump the stats database. MyDBA keeps running:

   ```bash doctest group=backup
   stats_db() {
       MYDBA_IMAGE="postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" docker compose run --rm --no-deps -T --entrypoint sh mydba -c \
           'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}" PGSSLROOTCERT="${STATS_DB_SSLROOTCERT:-}"; exec "$@"' sh "$@"
   }
   backup_directory="../mydba-backup-$(date -u +%Y%m%dT%H%M%SZ)"
   mkdir -m 700 "$backup_directory"
   stats_db pg_dump --format=custom --enable-row-security > "$backup_directory/mydba-stats.dump"
   stats_db pg_restore --list < "$backup_directory/mydba-stats.dump" | grep "Format:"
   # expect: Format: CUSTOM
   ```

   `--format=custom` is the format `pg_restore` reads; listing the file proves it can be
   read back.

   `--enable-row-security` is needed from the first version with shared memory. Without it,
   `pg_dump` stops with `query would be affected by row-level security policy` and **leaves no
   usable backup**, so add it to any backup script of your own when you upgrade. The dump is
   complete with it: `STATS_DB_USER` may read every row that MyDBA writes. Run it as that role
   or as a superuser. With another role, also one that may read every table
   (`pg_read_all_data`), `pg_dump` fails, or with this option it can end without an error
   although rows are missing: all of shared memory, and rows of other tables such as the users
   and the monitored servers. Only a role that also has `BYPASSRLS` gets everything. (On
   PostgreSQL 14 and 15 one kind of row is hidden from `STATS_DB_USER`: facts older than 90
   days that the memory component extracted from a recorded session. MyDBA never writes any; a
   superuser's dump would have them.) It does no harm with older versions.

2. Keep the settings with it:

   ```bash doctest group=backup
   cp .env compose.yml "$backup_directory/"
   ```

   Copy any file you mount (licence, certificates) there too.

3. Copy the collector's state. The collector writes it constantly, so MyDBA is stopped
   for the copy and started again; it is down for about a minute:

   ```bash doctest group=backup
   docker compose stop mydba
   docker compose cp mydba:/var/lib/dbtuner-collector "$backup_directory/collector-state"
   docker compose up -d --wait
   # expect: Healthy
   ```

   This step is the least important of the three (see the table). For a routine
   nightly backup, steps 1 and 2 are enough.

## Restoring

A restore replaces everything in the target database. The same steps restore onto the
server the backup came from (also how you go back after an upgrade:
[Going back](upgrading.md#going-back)) or onto a new one.

Use one PostgreSQL server per MyDBA installation. Restoring onto a server that already
hosts another MyDBA installation is not supported: the roles are shared by the whole
server, so the two would take over each other's logins.

1. Prepare the target. On a new server: a role that owns an empty database and has
   `CREATEROLE`, as for a new install ([Install with Docker Compose](install-docker-compose.md)).
   On the original server and database, nothing. Stop every MyDBA that uses the target
   database: in its installation directory, `docker compose down` (without `--volumes`).

2. Make a new, empty directory next to the backup directory, **with a name different
   from the old installation's directory**: Docker Compose names the installation after
   its directory, and the next steps remove everything of the installation with this
   name. Run the rest of the commands there. Copy the settings in, without any
   `COMPOSE_PROJECT_NAME` line, which would name the installation after the old one, and
   with `MYDBA_ADOPT_EXISTING_ROLES=true` for the preparation start (step 5):

   ```bash doctest group=restore fills=.env
   backup_directory="$(ls -d ../mydba-backup-* | tail -n 1)"
   ( umask 077 && { grep -v -e '^COMPOSE_PROJECT_NAME=' -e '^MYDBA_ADOPT_EXISTING_ROLES=' "$backup_directory/.env"; echo 'MYDBA_ADOPT_EXISTING_ROLES=true'; } > .env )
   cp "$backup_directory/compose.yml" .
   ```

   `backup_directory` is the newest backup next to this directory; set it to another
   one by name if you restore an older backup. Then edit `.env`:

   - `STATS_DB_HOST`, `STATS_DB_PORT`, `STATS_DB_NAME`, `STATS_DB_USER` and
     `STATS_DB_PASSWORD` for the target database. **Every command below acts on the
     database these name**: on a move, this is where you stop them from naming the
     old server;
   - `ADMIN_EMAIL` and `ADMIN_PASSWORD` set to any address and any password of 12
     characters or more. They are used only by the preparation start in step 5, whose
     administrator the restore replaces: you sign in afterwards with your users' own
     passwords. Remove `ADMIN_PASSWORD` again when the restore is done;
   - leave `MYDBA_IMAGE` as the backup has it: restore with the version that made the
     backup, and upgrade afterwards if you want to.

   `MYDBA_ADOPT_EXISTING_ROLES=true` lets the preparation start use MyDBA's roles when
   they already exist on the target server, as they do when you restore onto the server
   the backup came from. Without it that start stops, naming the roles
   ([Configuration](configuration.md#optional)). Remove it again when the restore is
   done.

   For Better Auth, reuse the same stats database owner if the old roles remain.
   The preparation start can replace an orphaned `mydba_auth` login only when
   its installer marker matches both role IDs and the login has no active sessions,
   unexpected memberships, elevated privileges or database dependencies. If the
   installer refuses it, check for a surviving installation or use a clean server.
   Do not remove a role still used by another database.

3. Check the target before anything is deleted. This shows the server and database the
   commands will act on, and passes only if that database holds nothing (no tables,
   views, sequences or functions outside extensions), or holds exactly the MyDBA
   installation you mean to replace. It also refuses if an installation with this
   directory's name already exists on this host (its containers or its volume), or if
   `COMPOSE_PROJECT_NAME` is set in your shell. When it passes, it records the target
   it checked in the file `.restore-target-checked` in this directory, for step 4:

   ```bash doctest group=restore
   stats_db() {
       MYDBA_IMAGE="postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" docker compose run --rm --no-deps -T --entrypoint sh mydba -c \
           'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}" PGSSLROOTCERT="${STATS_DB_SSLROOTCERT:-}"; exec "$@"' sh "$@"
   }
   rm -f .restore-target-checked
   project_name="$(docker compose config --format json | jq -r .name)"
   existing_installation="$(docker compose ps -a -q; docker volume ls -q --filter "label=com.docker.compose.project=$project_name")"
   target_line="$(stats_db psql -X -tA -v ON_ERROR_STOP=1 -f - <<'SQL'
   \set connection_host :HOST
   \set connection_port :PORT
   \set connection_user :USER
   SELECT to_regclass('public.self_hosted_config') IS NOT NULL AS has_installation \gset
   \if :has_installation
   SELECT coalesce(max(config_value), 'unknown') AS installation FROM public.self_hosted_config WHERE config_key = 'organization_id' \gset
   \else
   \set installation none
   \endif
   SELECT format('connection %s:%s as %s; server %s port %s; database %s (oid %s); objects %s; MyDBA installation %s',
                 :'connection_host', :'connection_port', :'connection_user',
                 coalesce(host(inet_server_addr()), 'local socket'), current_setting('port'), current_database(), d.oid,
                 o.object_count, :'installation') AS target_identity,
          o.object_count, :'installation' AS installation
   FROM pg_database d,
        (SELECT (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                 WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
                   AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                   AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_class'::regclass AND e.objid = c.oid AND e.deptype = 'e'))
              + (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
                 WHERE n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                   AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_proc'::regclass AND e.objid = p.oid AND e.deptype = 'e'))
                AS object_count) o
   WHERE d.datname = current_database();
   SQL
   )"
   IFS='|' read -r target_identity target_object_count target_installation <<< "$target_line"
   echo "target: ${target_identity:-could not be read}"
   if [ -n "${COMPOSE_PROJECT_NAME:-}" ]; then
       echo "STOP: COMPOSE_PROJECT_NAME is set in this shell, which would name the installation after another one. Run: unset COMPOSE_PROJECT_NAME, then this step again."
       false
   elif [ -z "$project_name" ] || [ "$project_name" = null ]; then
       echo "STOP: could not read this installation's name from docker compose config, so the check for an existing installation cannot run. Run this step in the installation directory, with Docker Compose working."
       false
   elif [ -n "$existing_installation" ]; then
       echo "STOP: an installation named after this directory ($project_name) already exists on this host. Use a directory with another name."
       false
   elif [ -z "$target_identity" ]; then
       echo "STOP: the target database could not be read. Check STATS_DB_* in .env."
       false
   elif [ "$target_object_count" = 0 ] || { [ "$target_installation" != none ] && [ "$target_installation" = "${replace_installation:-}" ]; }; then
       ( umask 077 && printf '%s\n' "$target_identity" > .restore-target-checked )
       echo "target check passed"
   else
       echo "STOP: the target database is not empty ($target_object_count objects; MyDBA installation: $target_installation). Fix STATS_DB_* in .env if it is the wrong one; to replace the installation in it, set replace_installation to its ID shown above and run this step again."
       false
   fi
   # expect: target check passed
   ```

   To restore over an existing installation (the original server, or going back after
   an upgrade), read its ID in the output, then set it and run the step again:

   ```bash manual
   replace_installation=<the installation ID shown>
   ```

4. Empty the target database. **This deletes everything the stats role owns in it, and
   shared memory, which has roles of its own.** It runs only after step 3 passed in this
   directory, and only on the database step 3 checked: in the same database session that
   deletes, it reads the target again (the connection settings in `.env`, the server, the
   database and what it holds) and compares it with what step 3 recorded. If anything
   differs, for example `.env` was edited since, it deletes nothing and stops. It also
   stops, before it deletes anything, when the schema `engram` belongs to a memory
   component that another application installed, or when one of shared memory's schemas
   belongs to another role. After a restore that failed, it can be run again in the same
   way.

   MyDBA supports [one installation per server](requirements.md#stats-database). If the
   server has another MyDBA database with the same stats role all the same, for example a
   copy, then on PostgreSQL 16 and later its shared memory does not work and its `pg_dump`
   fails from this step until step 5 has finished: emptying also ends what the stats role
   granted itself on the whole server. Restarting that MyDBA does not help. If step 5 does
   not follow, run this in that installation's directory, then restart it:

   ```bash manual
   stats_db psql -X -v ON_ERROR_STOP=1 -f - <<'SQL'
   GRANT pgengram_owner, pgengram_exec TO CURRENT_USER WITH SET TRUE, INHERIT FALSE;
   GRANT pgengram_admin, pgengram_host TO CURRENT_USER WITH SET TRUE, INHERIT TRUE;
   SQL
   ```

   On a same-server restore the installer can leave a schema permission behind
   on PostgreSQL's default public schema. The following transaction removes
   that permission only for the authentication login marked by this installer.
   The next start still checks that the login has no other dependencies.

   ```bash doctest group=restore
   stats_db() {
       MYDBA_IMAGE="postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" docker compose run --rm --no-deps -T --entrypoint sh mydba -c \
           'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}" PGSSLROOTCERT="${STATS_DB_SSLROOTCERT:-}"; exec "$@"' sh "$@"
   }
   if [ ! -s .restore-target-checked ]; then
       echo "Not run: the target check in step 3 did not pass."
       false
   else
       stats_db psql -X -tA -v ON_ERROR_STOP=1 -v checked_target="$(cat .restore-target-checked)" -f - <<'SQL' \
           && docker compose down --volumes && rm -f .restore-target-checked
   \set connection_host :HOST
   \set connection_port :PORT
   \set connection_user :USER
   SELECT to_regclass('public.self_hosted_config') IS NOT NULL AS has_installation \gset
   \if :has_installation
   SELECT coalesce(max(config_value), 'unknown') AS installation FROM public.self_hosted_config WHERE config_key = 'organization_id' \gset
   \else
   \set installation none
   \endif
   SELECT format('connection %s:%s as %s; server %s port %s; database %s (oid %s); objects %s; MyDBA installation %s',
                 :'connection_host', :'connection_port', :'connection_user',
                 coalesce(host(inet_server_addr()), 'local socket'), current_setting('port'), current_database(), d.oid,
                 o.object_count, :'installation') AS target_identity,
          o.object_count, :'installation' AS installation
   FROM pg_database d,
        (SELECT (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                 WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
                   AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                   AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_class'::regclass AND e.objid = c.oid AND e.deptype = 'e'))
              + (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
                 WHERE n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                   AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_proc'::regclass AND e.objid = p.oid AND e.deptype = 'e'))
                AS object_count) o
   WHERE d.datname = current_database() \gset
   SELECT :'target_identity' = :'checked_target' AS target_unchanged \gset
   \if :target_unchanged
   BEGIN;
   DO $memory$
   DECLARE
       mydba_comment constant text := 'Installed by MyDBA for its shared memory.';
       schema_comment text := (SELECT obj_description(oid, 'pg_namespace') FROM pg_namespace WHERE nspname = 'engram');
       memory_schema record;
       other_owners text := (SELECT string_agg(format('%s (%s)', nspname, pg_get_userbyid(nspowner)), ', ') FROM pg_namespace
           WHERE nspname IN ('engram', 'engram_admin', 'engram_host') AND pg_get_userbyid(nspowner) NOT IN ('pgengram_owner', current_user));
   BEGIN
       IF schema_comment IS DISTINCT FROM mydba_comment AND EXISTS (
           SELECT FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'engram' AND c.relname = 'schema_migration'
       ) THEN
           RAISE EXCEPTION 'STOP: the schema engram belongs to a memory component that MyDBA did not install. Nothing was deleted.'
               USING HINT = 'Restore into another database, or remove that component first if nothing uses it.';
       END IF;
       IF schema_comment = mydba_comment AND other_owners IS NOT NULL THEN
           RAISE EXCEPTION 'STOP: schemas of shared memory belong to another role: %. Nothing was deleted.', other_owners
               USING HINT = 'Run for each, as a superuser or as that role: DROP SCHEMA <schema> CASCADE; then run this step again.';
       END IF;
       -- Shared memory's schemas belong to a role of its own, or to this one after a restore.
       FOR memory_schema IN
           SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner_name FROM pg_namespace
           WHERE schema_comment = mydba_comment AND nspname IN ('engram', 'engram_admin', 'engram_host')
           ORDER BY nspname DESC
       LOOP
           EXECUTE format('SET LOCAL ROLE %I', memory_schema.owner_name);
           EXECUTE format('DROP SCHEMA %I CASCADE', memory_schema.name);
           RESET ROLE;
       END LOOP;
   END
   $memory$;
   DROP OWNED BY CURRENT_USER;
   CREATE SCHEMA IF NOT EXISTS public;
   \if :has_installation
   DO $restore$
   BEGIN
       IF EXISTS (
           SELECT FROM pg_catalog.pg_roles AS login_role
           WHERE login_role.rolname = 'mydba_auth'
             AND pg_catalog.shobj_description(login_role.oid, 'pg_authid') =
                 format('mydba-auth-v1:%s:%s', current_user::regrole::oid, login_role.oid)
       ) THEN
           REVOKE USAGE ON SCHEMA public FROM mydba_auth;
       END IF;
   END
   $restore$;
   \endif
   COMMIT;
   \echo emptied: :target_identity
   \else
   \echo STOP: the target is not the database step 3 checked. Nothing was deleted.
   \echo Checked: :checked_target
   \echo Now: :target_identity
   \echo Fix STATS_DB_* in .env if needed, then run step 3 again.
   DO $$ BEGIN RAISE EXCEPTION 'the target changed after the check'; END $$;
   \endif
   SQL
   fi
   ```

5. The preparation start: MyDBA installs itself into the empty database once, which
   creates its roles and their memberships on the server (or, with
   `MYDBA_ADOPT_EXISTING_ROLES=true` from step 2, takes over the ones already there).
   Then it is stopped; the restore replaces what it created, and its collector state is
   thrown away:

   ```bash doctest group=restore
   docker compose up -d --wait
   docker compose down --volumes
   # expect: Healthy
   ```

6. Restore the dump over it:

   ```bash doctest group=restore
   stats_db psql -X -q -v ON_ERROR_STOP=1 -f - <<'SQL' \
       && stats_db pg_restore --clean --if-exists --no-owner --exit-on-error --dbname=postgresql:// < "$backup_directory/mydba-stats.dump"
   SELECT format('GRANT pgengram_owner, pgengram_exec TO %I WITH INHERIT TRUE', current_user)
   WHERE current_setting('server_version_num')::integer >= 160000 AND to_regrole('pgengram_owner') IS NOT NULL
     AND NOT (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) \gexec
   SQL
   ```

   `--dbname=postgresql://` means the database the helper connects to. `--no-owner`
   makes the role that restores the owner of everything. `--exit-on-error` stops at the
   first error instead of carrying on with a partly restored database.

   Shared memory's objects belong to roles of its own. The first command lets the stats
   role replace what the preparation start made of them (PostgreSQL 16 and later need
   that; before 16 it does nothing). When MyDBA starts in step 7, it ends that
   permission, whatever the backup contains and also if this step stopped halfway, and
   gives the restored objects back to those roles. If you give up on the restore, start
   MyDBA once all the same. If the stats role was given that permission by a role whose
   privileges it does not have, such as a superuser, it cannot end it: shared memory works,
   and MyDBA's log has the event `memory_schema_permission_remains` with the command to
   run. Until the start the assistants' memory tools are not available; if
   they stay so, the reason and what to do are in **Settings → Shared memory**.

   One error has a known cause. If the backup was made while `STATS_DB_USER` was a
   superuser, and the target's `STATS_DB_USER` is not, this step can stop with
   `permission denied to change default privileges` on
   `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public …`. That entry is the
   last one in the backup, so everything else is already restored: carry on with step 7.
   Stop at any other error.

7. Put the collector's state back, then start MyDBA:

   ```bash doctest group=restore
   docker compose create
   docker compose cp "$backup_directory/collector-state/." mydba:/var/lib/dbtuner-collector
   docker compose up -d --wait
   # expect: Healthy
   ```

   Without a copy of the collector state, leave out the `docker compose cp` line.

Why the preparation start: the roles are made by MyDBA's first install, not by every
start, and the dump does not carry them. Without them, step 6 stops at its first error
(`role "authenticated" does not exist`), leaving a partly restored database, and the
container then stops on its first start with
`could not apply the self-hosted grant policy (apply_self_hosted_grants()); the SQL error is above.`
Step 4 runs **before** the preparation start, never after it: with PostgreSQL 16 and
later, `DROP OWNED` also removes the role memberships the stats role granted, and the
preparation start is what makes them again. On a server that already has MyDBA's roles
(the server the backup came from), a first start without `MYDBA_ADOPT_EXISTING_ROLES=true`
stops with `this PostgreSQL server already has roles MyDBA would take over`, which is
why step 2 sets it.

### On Kubernetes

The same backup and restore, with `kubectl`. The client tools run in a short-lived pod,
`mydba-client`, made from the PostgreSQL image of your server's version ([What you
need](#what-you-need)) with the environment of the `mydba` Deployment, so they reach the stats database exactly as MyDBA does, and stream through
`kubectl exec`. The commands are the same for the plain manifests and for Helm.

What has been run, in a `kind` cluster with the plain manifests: the backup, then a restore
onto the same server and database (the way back after an upgrade). That was before shared
memory. The option `--enable-row-security` and the lines about `engram` and `pgengram` have
since been added and have not been run on Kubernetes; the same SQL has been run with Docker
Compose. Also not run on Kubernetes: a restore onto another server, and a stats database
reached with `STATS_DB_SSLROOTCERT` (the client pod does not mount the CA file; add the same
volume to it if you use one).

Start the client pod and define the helper:

```bash doctest group=k8s-backup
kubectl -n "$MYDBA_NAMESPACE" get deployment mydba -o json \
  | jq --arg client_image "postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" '{apiVersion: "v1", kind: "Pod", metadata: {name: "mydba-client"}, spec: {restartPolicy: "Never", containers: [{name: "client", image: $client_image, imagePullPolicy: "IfNotPresent", command: ["sleep", "7200"], envFrom: (.spec.template.spec.containers[0].envFrom // []), env: (.spec.template.spec.containers[0].env // [])}]}}' \
  | kubectl -n "$MYDBA_NAMESPACE" apply -f -
kubectl -n "$MYDBA_NAMESPACE" wait --for=condition=Ready pod/mydba-client --timeout=300s
stats_db() {
    kubectl -n "$MYDBA_NAMESPACE" exec -i mydba-client -- sh -c \
        'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}"; exec "$@"' sh "$@"
}
# expect: condition met
```

**Back up.** Dump the stats database next to your installation's files, and keep the
settings with it (`mydba-k8s`, or `my-values.yaml` with Helm, which may hold a
password). MyDBA keeps running:

```bash doctest group=k8s-backup
backup_directory="../mydba-backup-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -m 700 "$backup_directory"
stats_db pg_dump --format=custom --enable-row-security > "$backup_directory/mydba-stats.dump"
stats_db pg_restore --list < "$backup_directory/mydba-stats.dump" | grep "Format:"
cp -R mydba-k8s "$backup_directory/"
# expect: Format: CUSTOM
```

**Restore.** First note the ID of the installation the Deployment runs: restoring over
it is what the check below then allows (to restore into an empty database instead, skip
this):

```bash doctest group=k8s-backup
replace_installation="$(kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq -r .installation_id)"
echo "installation: $replace_installation"
# expect: installation: 
```

Stop MyDBA and wait until its pod is gone:

```bash doctest group=k8s-backup
kubectl -n "$MYDBA_NAMESPACE" scale deployment/mydba --replicas=0
for attempt in $(seq 1 60); do [ -z "$(kubectl -n "$MYDBA_NAMESPACE" get pods -l app.kubernetes.io/name=mydba -o name)" ] && break; sleep 5; done
kubectl -n "$MYDBA_NAMESPACE" get pods -l app.kubernetes.io/name=mydba
# expect: No resources found
```

Check the target, as step 3 above does, and record it for the emptying step:

```bash doctest group=k8s-backup
rm -f .restore-target-checked
target_line="$(stats_db psql -X -tA -v ON_ERROR_STOP=1 -f - <<'SQL'
\set connection_host :HOST
\set connection_port :PORT
\set connection_user :USER
SELECT to_regclass('public.self_hosted_config') IS NOT NULL AS has_installation \gset
\if :has_installation
SELECT coalesce(max(config_value), 'unknown') AS installation FROM public.self_hosted_config WHERE config_key = 'organization_id' \gset
\else
\set installation none
\endif
SELECT format('connection %s:%s as %s; server %s port %s; database %s (oid %s); objects %s; MyDBA installation %s',
              :'connection_host', :'connection_port', :'connection_user',
              coalesce(host(inet_server_addr()), 'local socket'), current_setting('port'), current_database(), d.oid,
              o.object_count, :'installation') AS target_identity,
       o.object_count, :'installation' AS installation
FROM pg_database d,
     (SELECT (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
              WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
                AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_class'::regclass AND e.objid = c.oid AND e.deptype = 'e'))
           + (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
              WHERE n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_proc'::regclass AND e.objid = p.oid AND e.deptype = 'e'))
             AS object_count) o
WHERE d.datname = current_database();
SQL
)"
IFS='|' read -r target_identity target_object_count target_installation <<< "$target_line"
echo "target: ${target_identity:-could not be read}"
if [ -z "$target_identity" ]; then
    echo "STOP: the target database could not be read. Check the stats database settings."
    false
elif [ "$target_object_count" = 0 ] || { [ "$target_installation" != none ] && [ "$target_installation" = "${replace_installation:-}" ]; }; then
    ( umask 077 && printf '%s\n' "$target_identity" > .restore-target-checked )
    echo "target check passed"
else
    echo "STOP: the target database is not empty ($target_object_count objects; MyDBA installation: $target_installation)."
    false
fi
# expect: target check passed
```

Empty it. **This deletes everything the stats role owns in it, and shared memory**, and only
after the check passed, on the database it checked. (For another MyDBA database on
the same server, see step 4 of [Restoring](#restoring).)

```bash doctest group=k8s-backup
if [ ! -s .restore-target-checked ]; then
    echo "Not run: the target check did not pass."
    false
else
    stats_db psql -X -tA -v ON_ERROR_STOP=1 -v checked_target="$(cat .restore-target-checked)" -f - <<'SQL' \
        && rm -f .restore-target-checked
\set connection_host :HOST
\set connection_port :PORT
\set connection_user :USER
SELECT to_regclass('public.self_hosted_config') IS NOT NULL AS has_installation \gset
\if :has_installation
SELECT coalesce(max(config_value), 'unknown') AS installation FROM public.self_hosted_config WHERE config_key = 'organization_id' \gset
\else
\set installation none
\endif
SELECT format('connection %s:%s as %s; server %s port %s; database %s (oid %s); objects %s; MyDBA installation %s',
              :'connection_host', :'connection_port', :'connection_user',
              coalesce(host(inet_server_addr()), 'local socket'), current_setting('port'), current_database(), d.oid,
              o.object_count, :'installation') AS target_identity,
       o.object_count, :'installation' AS installation
FROM pg_database d,
     (SELECT (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
              WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
                AND n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_class'::regclass AND e.objid = c.oid AND e.deptype = 'e'))
           + (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
              WHERE n.nspname NOT IN ('pg_catalog', 'information_schema') AND n.nspname NOT LIKE 'pg\_%'
                AND NOT EXISTS (SELECT 1 FROM pg_depend e WHERE e.classid = 'pg_proc'::regclass AND e.objid = p.oid AND e.deptype = 'e'))
             AS object_count) o
WHERE d.datname = current_database() \gset
SELECT :'target_identity' = :'checked_target' AS target_unchanged \gset
\if :target_unchanged
BEGIN;
DO $memory$
DECLARE
    mydba_comment constant text := 'Installed by MyDBA for its shared memory.';
    schema_comment text := (SELECT obj_description(oid, 'pg_namespace') FROM pg_namespace WHERE nspname = 'engram');
    memory_schema record;
    other_owners text := (SELECT string_agg(format('%s (%s)', nspname, pg_get_userbyid(nspowner)), ', ') FROM pg_namespace
        WHERE nspname IN ('engram', 'engram_admin', 'engram_host') AND pg_get_userbyid(nspowner) NOT IN ('pgengram_owner', current_user));
BEGIN
    IF schema_comment IS DISTINCT FROM mydba_comment AND EXISTS (
        SELECT FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'engram' AND c.relname = 'schema_migration'
    ) THEN
        RAISE EXCEPTION 'STOP: the schema engram belongs to a memory component that MyDBA did not install. Nothing was deleted.'
            USING HINT = 'Restore into another database, or remove that component first if nothing uses it.';
    END IF;
    IF schema_comment = mydba_comment AND other_owners IS NOT NULL THEN
        RAISE EXCEPTION 'STOP: schemas of shared memory belong to another role: %. Nothing was deleted.', other_owners
            USING HINT = 'Run for each, as a superuser or as that role: DROP SCHEMA <schema> CASCADE; then run this step again.';
    END IF;
    -- Shared memory's schemas belong to a role of its own, or to this one after a restore.
    FOR memory_schema IN
        SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner_name FROM pg_namespace
        WHERE schema_comment = mydba_comment AND nspname IN ('engram', 'engram_admin', 'engram_host')
        ORDER BY nspname DESC
    LOOP
        EXECUTE format('SET LOCAL ROLE %I', memory_schema.owner_name);
        EXECUTE format('DROP SCHEMA %I CASCADE', memory_schema.name);
        RESET ROLE;
    END LOOP;
END
$memory$;
DROP OWNED BY CURRENT_USER;
CREATE SCHEMA IF NOT EXISTS public;
\if :has_installation
DO $restore$
BEGIN
    IF EXISTS (
        SELECT FROM pg_catalog.pg_roles AS login_role
        WHERE login_role.rolname = 'mydba_auth'
          AND pg_catalog.shobj_description(login_role.oid, 'pg_authid') =
              format('mydba-auth-v1:%s:%s', current_user::regrole::oid, login_role.oid)
    ) THEN
        REVOKE USAGE ON SCHEMA public FROM mydba_auth;
    END IF;
END
$restore$;
\endif
COMMIT;
\echo emptied: :target_identity
\else
\echo STOP: the target is not the database the check checked. Nothing was deleted.
\echo Checked: :checked_target
\echo Now: :target_identity
DO $$ BEGIN RAISE EXCEPTION 'the target changed after the check'; END $$;
\endif
SQL
fi
# expect: emptied:
```

The preparation start: MyDBA once against the empty database, with a throwaway first
administrator (generated, never shown; the restore replaces it) and
`MYDBA_ADOPT_EXISTING_ROLES=true`, both from a Secret of their own, `mydba-restore`:

```bash doctest group=k8s-backup
(
  secret_directory="$(mktemp -d)"
  chmod 700 "$secret_directory"
  trap 'rm -rf "$secret_directory"' EXIT
  openssl rand -hex 24 | tr -d '\n' > "$secret_directory/ADMIN_PASSWORD"
  printf 'true' > "$secret_directory/MYDBA_ADOPT_EXISTING_ROLES"
  kubectl -n "$MYDBA_NAMESPACE" create secret generic mydba-restore \
    --from-file="$secret_directory/ADMIN_PASSWORD" --from-file="$secret_directory/MYDBA_ADOPT_EXISTING_ROLES"
)
kubectl -n "$MYDBA_NAMESPACE" set env deployment/mydba --from=secret/mydba-restore
kubectl -n "$MYDBA_NAMESPACE" scale deployment/mydba --replicas=1
kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
kubectl -n "$MYDBA_NAMESPACE" scale deployment/mydba --replicas=0
for attempt in $(seq 1 60); do [ -z "$(kubectl -n "$MYDBA_NAMESPACE" get pods -l app.kubernetes.io/name=mydba -o name)" ] && break; sleep 5; done
kubectl -n "$MYDBA_NAMESPACE" get pods -l app.kubernetes.io/name=mydba
# expect: successfully rolled out
# expect: No resources found
```

`ADMIN_EMAIL` must still be in your settings (`config.env`, or `admin.email` with Helm).
Restore the dump over it:

```bash doctest group=k8s-backup
stats_db psql -X -q -v ON_ERROR_STOP=1 -f - <<'SQL' \
    && stats_db pg_restore --clean --if-exists --no-owner --exit-on-error --dbname=postgresql:// < "$backup_directory/mydba-stats.dump"
SELECT format('GRANT pgengram_owner, pgengram_exec TO %I WITH INHERIT TRUE', current_user)
WHERE current_setting('server_version_num')::integer >= 160000 AND to_regrole('pgengram_owner') IS NOT NULL
  AND NOT (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) \gexec
SQL
```

Take the restore's settings away again, start MyDBA and remove the client pod:

```bash doctest group=k8s-backup
kubectl -n "$MYDBA_NAMESPACE" set env deployment/mydba ADMIN_PASSWORD- MYDBA_ADOPT_EXISTING_ROLES-
kubectl -n "$MYDBA_NAMESPACE" delete secret mydba-restore
kubectl -n "$MYDBA_NAMESPACE" scale deployment/mydba --replicas=1
kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
kubectl -n "$MYDBA_NAMESPACE" delete pod mydba-client
# expect: successfully rolled out
```

With Helm, `kubectl set env` changes the Deployment outside Helm; the next `helm upgrade`
puts it back as `my-values.yaml` says, which is what you want here. Check it worked: the
same installation ID as before, and healthy (it asks every 10 seconds, for up to five
minutes):

```bash doctest group=k8s-backup
for attempt in $(seq 1 30); do kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && break; sleep 10; done
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq -r --arg expected "$replace_installation" '"healthy: \(.healthy), same installation: \(.installation_id == $expected)"'
# expect: healthy: true, same installation: true
```

### On Amazon ECS

These commands have not been run: they need an AWS account. They follow the same steps
as the Kubernetes ones above. Run them from a machine in the stats database's VPC with
Docker and the AWS CLI (the stats database is not reachable from outside it). The
helper runs the PostgreSQL client tools of your server's version ([What you
need](#what-you-need)) with the connection settings in your shell;
set them as the task has them (`my-parameters.json`), with the password read from its
secret into the environment, never onto a command line:

```bash manual
export PGHOST=<StatsDatabaseHost> PGPORT=5432 PGDATABASE=<StatsDatabaseName> PGUSER=<StatsDatabaseUser> PGSSLMODE=require
PGPASSWORD="$(aws secretsmanager get-secret-value --secret-id mydba/stats-db-password --query SecretString --output text)"
export PGPASSWORD
stats_db() {
    docker run --rm -i -e PGHOST -e PGPORT -e PGDATABASE -e PGUSER -e PGPASSWORD -e PGSSLMODE \
        "postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" "$@"
}
CLUSTER=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ClusterName'].OutputValue" --output text)
SERVICE=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ServiceName'].OutputValue" --output text)
```

**Back up** with the same `pg_dump` and `pg_restore --list` lines as on Kubernetes, and
keep `my-parameters.json` with the dump:

```bash manual
backup_directory="mydba-backup-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -m 700 "$backup_directory"
stats_db pg_dump --format=custom --enable-row-security > "$backup_directory/mydba-stats.dump"
stats_db pg_restore --list < "$backup_directory/mydba-stats.dump" | grep "Format:"
cp my-parameters.json "$backup_directory/"
```

**Restore.** Stop the service, then run the Kubernetes target check and emptying blocks
above unchanged (they use only `stats_db`), with `replace_installation` set to the
installation ID from `mydba-selfcheck` if you restore over the installation:

```bash manual
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
```

The preparation start: set `AdoptExistingRoles` to `"true"` and
`AdminPasswordSecretArn` to a first-administrator secret (create one as in
[Install on Amazon ECS](install-ecs.md#steps) step 1 if you deleted it) in
`my-parameters.json`, update the stack, and wait for the task:

```bash manual
aws cloudformation update-stack --stack-name mydba \
    --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
    --parameters file://my-parameters.json --capabilities CAPABILITY_IAM
aws cloudformation wait stack-update-complete --stack-name mydba
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 1
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
```

Restore the dump, then set `AdoptExistingRoles` back to `"false"` and
`AdminPasswordSecretArn` to `""`, update the stack the same way, and start the service:

```bash manual
stats_db psql -X -q -v ON_ERROR_STOP=1 -f - <<'SQL' \
    && stats_db pg_restore --clean --if-exists --no-owner --exit-on-error --dbname=postgresql:// < "$backup_directory/mydba-stats.dump"
SELECT format('GRANT pgengram_owner, pgengram_exec TO %I WITH INHERIT TRUE', current_user)
WHERE current_setting('server_version_num')::integer >= 160000 AND to_regrole('pgengram_owner') IS NOT NULL
  AND NOT (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) \gexec
SQL
aws cloudformation update-stack --stack-name mydba \
    --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
    --parameters file://my-parameters.json --capabilities CAPABILITY_IAM
aws cloudformation wait stack-update-complete --stack-name mydba
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 1
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
```

Then check it as [Install on Amazon ECS](install-ecs.md#check-it-worked) says:
`mydba-selfcheck` healthy, with the installation ID you had. The collector's state is in
the task's own storage and is not backed up.

## Check it worked

With Docker Compose (the Kubernetes and ECS sections above end with their own check):

```bash doctest group=restore
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, installation_id, licence: .licence.state}'
# expect: "healthy": true
```

- `installation_id` is the same as before the backup, and the licence's state is the
  same: a licence is bound to the installation ID, which comes back with the database,
  so it is still valid.
- Sign in with your usual password. Sessions signed in before the backup stay signed in
  (the session-signing secret came back too).
- Open a server you monitor: its history from before the backup is there, and within a
  few minutes new data arrives. That needs the server's stored password, so it also
  proves the encryption key came back.

Then remove `ADMIN_PASSWORD` and `MYDBA_ADOPT_EXISTING_ROLES` from `.env` and run
`docker compose up -d --wait`.

## Undo it

A restore replaces the target database. To undo one, restore the backup of that
database: before restoring over a database that still holds data you may want, take a
backup of it first ([Steps](#steps)) and keep it until you are sure.

## Restoring to a different host or database name

The steps above work unchanged for a new server, a new host name and a new database
name: only `.env` changes, and MyDBA reads the stats database's address from it on every
start. Keep the stats role's name: a restore under a different role name has not been
tested, and the dump's default privileges name the original role, so `--exit-on-error`
may stop on them. [Shared memory](shared-memory.md) can then say that it was installed by a
different database role: set `STATS_DB_USER` back to the original name, or run the commands that
**Settings → Shared memory** shows, then restart the container.

MyDBA's monitoring of its own stats database moves to the new server only if the new
`STATS_DB_USER` can grant `pg_monitor` ([Requirements](requirements.md#stats-database)).
If it cannot, the restored installation keeps the entry for its own stats database at the
old server's address. Once the old server is gone or unreachable, that entry shows no
new data; while the old server still answers, the entry may go on reading it instead of
the new one (not tested). Delete it on **Monitoring Targets** (seen when restoring from a superuser
`STATS_DB_USER` onto a role with `CREATEROLE` only, PostgreSQL 18, with the old server
gone).

## Shared memory after a restore

**Restoring an older backup brings back everything that was deleted from [shared
memory](shared-memory.md) since that backup.** It also brings back the settings of that time:
if the recording was on then, it is on again. After the restore:

1. In **Settings**, on the card **Shared memory**, check **Record what assistants ask and what
   MyDBA answers**.
2. Under **What is stored**, delete again what must not be there. The restored list of
   deletions ends at the time of the backup, so keep a note of your own of what you deleted
   because it was confidential.

What was saved or recorded after the backup is lost, like everything else in the stats
database.

## Check that a backup holds shared memory

One table of shared memory always has exactly one row. A backup made by a role that may not see
the rows lacks it. With the helper `stats_db` from [Steps](#steps) and `backup_directory` set
to the directory of the backup (or with any `pg_restore` that is at least as new as the
`pg_dump` that made it):

```bash manual
stats_db pg_restore --data-only --schema=mydba_memory --table=installation_status --file=- \
    < "$backup_directory/mydba-stats.dump" | grep -c '^t'
# expect: 1
```

`1` means that the role that made the backup could see shared memory. `0` means that shared
memory is missing, and most likely rows of other tables too: make a new backup as
`STATS_DB_USER` or a superuser. A backup made before the upgrade to a version with shared
memory gives `0` as well, and nothing is wrong with it.

For a backup in plain SQL, look at the line after the one that is found. It begins with `t`
when shared memory is there, and is `\.` when it is missing:

```bash manual
grep -A1 '^COPY mydba_memory.installation_status ' backup.sql
```

## Reclaiming disk space

MyDBA deletes history older than the retention you set in Settings. PostgreSQL reuses
the space of deleted rows for new rows, but does not give it back to the operating
system by itself. That is usually what you want: the space is needed again within the
retention period.

To see how much space a table could give back, `VACUUM (VERBOSE)` reports its pages and
removable rows. It takes no lock that stops MyDBA, so it can run at any time:

```bash doctest group=reclaim-space
stats_db() {
    MYDBA_IMAGE="postgres:${STATS_DB_MAJOR_VERSION:?set it as described under What you need}" docker compose run --rm --no-deps -T --entrypoint sh mydba -c \
        'export PGHOST="$STATS_DB_HOST" PGPORT="${STATS_DB_PORT:-5432}" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD" PGSSLMODE="${STATS_DB_SSLMODE:-prefer}" PGSSLROOTCERT="${STATS_DB_SSLROOTCERT:-}"; exec "$@"' sh "$@"
}
stats_db psql -X -v ON_ERROR_STOP=1 -c 'VACUUM (VERBOSE) public._health_snapshots'
# expect: _health_snapshots
```

To hand space back to the operating system, a table must be rewritten:

- `VACUUM FULL <table>` rewrites it, but holds an `ACCESS EXCLUSIVE` lock for the whole
  time: nothing can read or write the table, so MyDBA's collection and pages wait on it.
  It also needs free disk space for a full copy of the table and its indexes.
- `pg_repack` (an extension your provider may offer) rewrites a table holding that lock
  only briefly at the start and end.

Either is worth it only after the retention was shortened a lot, or a table is mostly
empty space. Do it with MyDBA stopped, after a backup:

```bash manual
docker compose stop mydba
stats_db psql -X -v ON_ERROR_STOP=1 -c 'VACUUM (FULL, VERBOSE) public._health_snapshots'
docker compose up -d --wait
```

The tables that grow largest are those whose names start with `_` and end with
`_snapshots`; `stats_db psql -X -c '\dt+ public._*'` lists them with their sizes.

## How often

- The stats database: at least daily, and always just before an upgrade. How much
  history you can afford to lose decides how often; one day's collection is lost with a
  daily backup.
- `.env` and mounted files: whenever you change them.
- The collector state: with the backup before an upgrade or a move. It is not needed
  for routine backups.
- Restore a backup onto a spare server now and then, following [Restoring](#restoring),
  so you know it works before you need it.
