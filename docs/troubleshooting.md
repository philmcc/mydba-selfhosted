# Troubleshooting

What to do when MyDBA does not start, does not show data, does not send alerts or
does not let you in, starting with the one command that checks everything.

## Start here: mydba-selfcheck

`mydba-selfcheck` runs inside the container and prints one JSON report: `healthy` is
`true` only when no check has failed. The command below formats it with `jq`, which must
be installed on the machine you run it from (the image has none); without `jq`, run
`docker compose exec -T mydba mydba-selfcheck` and read the JSON as it is. With the
Docker Compose install, in the directory holding `compose.yml`:

```bash doctest group=troubleshooting-selfcheck
docker compose exec -T mydba mydba-selfcheck | jq -r '.checks[] | "\(.name) \(.status): \(.detail)"'
# expect: stats_database_reachable ok
```

On Kubernetes run `kubectl -n <namespace> exec deploy/<name> -- mydba-selfcheck`; on
Amazon ECS see [Check it worked](install-ecs.md#check-it-worked). Each check is `ok`,
`warning` or `failed`, with a sentence in `detail`:

`healthy` stays `true` when a check only warns. **No licence installed is `ok`**: one
database on one server is collected; an expired licence is a warning, with the same
allowance.
If you alert on the self-check, alert on the `licence` check's `status` (anything but
`ok`), or on `.licence.state` (anything but `valid`, `expiring` or `grace`), not only on
`healthy: false`.

| Check | When it fails or warns | What to do |
|---|---|---|
| `stats_database_reachable` | The container cannot connect to the stats database, or a `STATS_DB_*` setting is missing. | Check `STATS_DB_HOST`, `STATS_DB_PORT`, the credentials and the network path ([Configuration](configuration.md#required)). |
| `stats_database_version` | The stats database is older than PostgreSQL 14, or was not reachable. | Use PostgreSQL 14 or later ([Requirements](requirements.md#stats-database)). |
| `migrations_applied` | Migrations are not all applied, the ledger could not be read (for example while a migration is still running), or a newer MyDBA image migrated this database. | Restart the container to apply pending migrations. For a newer database, start that newer image again ([Upgrading](upgrading.md#going-back)). |
| `services_running` | A program inside the container is stopped (`failed`), or still starting (`warning`, normal in the first three minutes after the container starts). Once the container has run for three minutes, a program that restarted less than a minute ago also counts as `failed` ("probably restarting repeatedly"), including one you restarted yourself. | Read the container log. If it stays failed for more than a minute, restart the container. |
| `web_responding` | The web interface did not answer on its own port inside the container. | Read the container log; check `PORT`, and `TLS_CERT_FILE`/`TLS_KEY_FILE` if set. |
| `collector_reporting` | The built-in collector has not reported for more than 5 minutes (`failed`), or not yet since the container started (`warning`). | Read the container log for the collector; restart the container if it stays failed. |
| `licence` | The licence is not valid, so collection is stopped, or the collector has not recorded a licence state yet (`failed`); or it has expired, so one database on one server is collected, or it expires soon, is in its grace period, or more servers are configured than it covers (`warning`). No licence installed is `ok`: one database on one server is collected. | Connect in **Settings → License** for Free or manage your plan in account billing. For an offline installation, obtain a signed air-gapped file ([Licensing](licensing.md#getting-a-licence)). |
| `retention` | A history table has failed clean-up three or more times in a row, so its old rows are not being removed (`warning`). | Read the `last_error` the detail points to and the container log ([Disk space](#disk-space)). |
| `scheduled_jobs` | Some scheduled job runs in the last hour failed (`warning`); the detail names the jobs. | Read their output in `/var/log/dbtuner/cron.log` ([Scheduled jobs](#scheduled-jobs)). |
| `executor_runner` | The built-in SQL runner has not reported within the expected time, is not configured on this start, or has not reported yet since the container started (`warning`, never `failed`: monitoring carries on, only approved changes wait). | Read the detail, then `supervisorctl status executor` and the container log (search for `executor_runner_not_configured`). Approved changes are applied again once it reports ([Security: the built-in SQL runner](security.md#what-the-built-in-sql-runner-can-do)). |
| `mydba_connection` | The installation is connected to a mydba.dev account and its licence check has been failing for 3 days or more, or its last successful check is more than 3 days old (`warning`, never `failed`: monitoring continues with the licence it has). Not connected, a new connection whose first check is still due, and a check failing for less than 3 days are `ok`. | See [mydba.dev cannot be reached](#mydbadev-cannot-be-reached). |
| `servers_file` | Only with `MYDBA_SERVERS_FILE`: the last change to the servers file was not applied (`failed`; the detail names the first problem, and the configuration applied before stays in effect), servers in the file are waiting for a licence, over the licence's limit or beyond the one server collected without a licence, or the file has not been applied yet (`warning`). Without the setting it is `ok`: "Not used: servers are managed in the web interface." | Run `mydba-admin servers check` ([Checking a servers file](#checking-a-servers-file)), fix the file and redeploy; for held servers, connect to mydba.dev or install a licence in **Settings → License**. |

**Health endpoints.** For a load balancer or an orchestrator: `/healthz` answers HTTP
200 only when the web server, the API and the stats database all answer; `/livez` is
answered by the web server alone, so a stats database that is briefly away never gets
the container restarted. The Kubernetes files use `/livez` for liveness and `/healthz`
for readiness; the Amazon ECS files use `/livez` for the container health check and the
load balancer's health check, because ECS replaces a task that fails either.

## The container will not start

When the container stops during start-up, the last line of its log containing `FATAL:`
says why (`docker compose logs mydba` with the Docker Compose install). Each message is
printed after `[entrypoint] FATAL: `; a message from the migration runner may also
appear after `[mydba-migrate] FATAL: `. Below, `<…>` stands for a value from your
settings or from the database.

**A setting is missing or wrong.** Correct it in your settings
([Configuration](configuration.md)) and start the container again.

```text
<variable> is required. See the Configuration guide (docs/configuration.md; inside the container: /usr/share/mydba/docs/docs/configuration.md).
STATS_DB_PORT must be a number, got '<value>'.
STATS_DB_SSLMODE must be one of disable, allow, prefer, require, verify-ca or verify-full, got '<value>'.
PUBLIC_BASE_URL must be an http:// or https:// URL such as https://dbtuner.example.com, got '<value>'.
```

**HTTPS on the container's own port.** `TLS_CERT_FILE` and `TLS_KEY_FILE` are set
together, and each names a file mounted into the container that it can read.

```text
TLS_CERT_FILE and TLS_KEY_FILE must be set together (one without the other is almost certainly a mistake).
TLS_CERT_FILE is set to '<path>' but that path is not readable inside the container — check the volume mount.
TLS_KEY_FILE is set to '<path>' but that path is not readable inside the container — check the volume mount.
```

**The first administrator is missing.** On the first start, while no user exists, both
`ADMIN_EMAIL` and `ADMIN_PASSWORD` are needed.

```text
this is a first boot and there is no admin user yet, so ADMIN_EMAIL and ADMIN_PASSWORD are required. Set both, start once, then remove them — they are only read when no user exists.
ADMIN_PASSWORD must be at least 12 characters.
```

**Reinstalling after removing a previous installation.** If you requested role adoption
and see this message, check that the same installer owns the marked, unused login.
Do not drop the role or remove dependencies to force the upgrade. Use a separate
PostgreSQL server if another installation still needs that role.

```text
cannot reclaim mydba_auth. Verify the installer, role marker, memberships, sessions and dependencies. Use a separate server for another installation.
```

**MyDBA's roles already exist on the server.** On a first start (the stats database is
not yet a MyDBA installation), MyDBA stops when any of its roles already exists on the
PostgreSQL server, because it would take them over: they belong to another MyDBA
installation or to other software ([Requirements](requirements.md#stats-database)).
Use a server without them. If they are left from a MyDBA installation you removed, or
you are doing a restore's preparation start, set `MYDBA_ADOPT_EXISTING_ROLES=true` for
that start ([Configuration](configuration.md#optional)).

```text
'<database>' is not yet a MyDBA installation, but this PostgreSQL server already has roles MyDBA would take over: <roles>. Roles are shared by every database on a server, and this first start would grant to them and set their passwords, breaking whatever uses them (another MyDBA installation, PostgREST, Supabase or other software). Use a PostgreSQL server without these roles. If they are left from a MyDBA installation you removed, or you are restoring a backup (the backup guide's preparation start), set MYDBA_ADOPT_EXISTING_ROLES=true for this start.
MYDBA_ADOPT_EXISTING_ROLES must be true or false, got '<value>'.
could not read this server's roles (pg_roles); the SQL error is above.
could not tell whether '<database>' is already a MyDBA installation (to_regclass('public.self_hosted_config')); the SQL error is above.
could not tell whether '<database>' is already a MyDBA installation: to_regclass answered '<answer>'.
```

The last two lines mean MyDBA could not ask the stats database whether it is already an
installation, so it stops rather than skip the check: the SQL error above them says why
(often the stats role's rights, or the connection dropping during the start).

**The stats database cannot be reached.** The first two lines are a network problem
between the container and the database; the third, the credentials or the server's
`pg_hba.conf` rules.

```text
cannot reach <host>:<port> from this container after 60s — check the network path, firewall and security groups between the container host and the stats database.
cannot reach the stats database '<database>' at <host>:<port> as '<user>'. The connection error is above.
reached <host>:<port> but could not authenticate as '<user>' to database '<database>' — check STATS_DB_USER, STATS_DB_PASSWORD, STATS_DB_NAME and the server's pg_hba rules.
```

**TLS to the stats database.** `STATS_DB_SSLMODE` and `STATS_DB_SSLROOTCERT` do not fit
together, the certificate file cannot be read, or the server's certificate does not
match ([TLS to the stats database](configuration.md#tls-to-the-stats-database)). The
certificate file must be readable by every user in the container: it is public, so
`chmod 644` on the host is safe.

```text
STATS_DB_SSLMODE=<mode> needs STATS_DB_SSLROOTCERT: the path, inside the container, of the CA certificate that signed the stats database server's certificate. Mount the file and set the variable.
STATS_DB_SSLROOTCERT is set but STATS_DB_SSLMODE is '<mode>'. A CA certificate is used only with require, verify-ca or verify-full: set STATS_DB_SSLMODE=verify-full.
STATS_DB_SSLROOTCERT must be an absolute path made of letters, digits, '.', '_', '-' and '/', got '<path>'.
STATS_DB_SSLROOTCERT is set to '<path>' but that file is not readable inside the container — check the volume mount.
STATS_DB_SSLROOTCERT '<path>' must be readable by every user in the container (the AI service runs as mydba-ai). It is a public certificate: make the file readable by all (chmod 644) on the host.
the TLS connection to the stats database failed (STATS_DB_SSLMODE=<mode>): <error>. Check that the server has TLS on, that STATS_DB_SSLROOTCERT is the CA certificate that signed the server's certificate, and that STATS_DB_HOST ('<host>') is a name in that certificate.
```

**The stats database is too old, or the role lacks rights.** Use PostgreSQL 14 or
later, and give the role MyDBA connects as the rights in
[Requirements](requirements.md#stats-database). The role must own MyDBA's tables: use
the same role for every start.

```text
could not determine the PostgreSQL version of the stats database.
the stats database is PostgreSQL <version>; MyDBA requires 14 or newer (it uses date_bin, which arrived in 14). Point STATS_DB_HOST at a PostgreSQL 14+ server.
could not create the pgcrypto extension in '<database>'. It ships with PostgreSQL as a contrib module and is the ONLY extension MyDBA requires. Grant '<user>' the rights to create it, or have a superuser run: CREATE EXTENSION pgcrypto;
'<user>' cannot create roles. MyDBA creates the authenticator/authenticated/web_anon/collector roles its API layer runs as. Grant CREATEROLE: ALTER ROLE <user> CREATEROLE;
could not relax FORCE ROW LEVEL SECURITY on <table>; '<user>' must own MyDBA's tables.
```

**The mounted licence file.** Mount the file you were sent, or remove `LICENSE_FILE` and
paste a licence in **Settings → License** ([Installing a licence](licensing.md#installing-a-licence)). The
`evaluated to` line gives the licence's state and the reason, for example a licence
whose dates or signature do not check out.

```text
LICENSE_FILE is set to '<path>' but that path is not readable inside the container — check the volume mount.
the licence at <path> is empty. Mount the licence file you were sent, or remove LICENSE_FILE and paste a licence in Settings → License.
the licence at <path> is not valid (tampered, wrongly signed, or malformed). Request a replacement from support@mydba.dev.
the licence at <path> evaluated to '<state>': <reason>. Request a replacement from support@mydba.dev.
the licence at <path> is for a different installation. This installation's ID is <id>. Request a licence for this ID, or remove LICENSE_FILE and paste a licence in Settings → License.
```

**A newer image ran on this database.** This image is older than the one that last
migrated the stats database. Nothing was changed: start that newer image again
([Upgrading](upgrading.md#going-back)).

```text
This database was last migrated by a newer MyDBA image (<version>, migration <name>). This image is <version> and ends at migration <number>. <advice> Nothing was changed.
```

**A migration failed.** What was left behind depends on the message:

- These were rolled back: the database is unchanged, or at the previous migration. Fix
  the cause shown in the log above the message, or send it to support@mydba.dev, then
  start the container again.

  ```text
  the baseline schema failed and was rolled back. The database '<database>' is unchanged. The SQL error is above.
  migration <file> failed and was rolled back. The database is at the previous migration (<name>). The SQL error is above. Fix its cause or send it to support@mydba.dev, then start the container again.
  ```

- These may have applied part of the migration. Send the message, the file name and the
  log to support@mydba.dev **before** starting the container again.

  ```text
  the baseline schema ended the runner's transaction itself, so it was not recorded and may be partly applied to '<database>'. Send this message to support@mydba.dev.
  migration <file> ended the runner's transaction itself (a COMMIT, ROLLBACK or \c in the file that the runner does not remove), so it was not recorded. Statements after that point may already be applied. Send this message and the file name to support@mydba.dev before starting the container again.
  migration <file> failed after a COMMIT, ROLLBACK or \c in the file (one the runner does not remove) ended the runner's transaction, so the statements before that point are applied and the migration was not recorded. The SQL error is above. Send this message and the file name to support@mydba.dev before starting the container again.
  ```

- This one cannot run inside a transaction, so some of its statements may already be
  applied; it is written to be run again from the start. Fix the cause shown above and
  start the container again.

  ```text
  migration <file> failed part-way. It cannot run inside a transaction, so some of its statements may already be applied; it is written to be safe to run again from the start. Fix the cause shown above and start the container again.
  ```

**A step inside the container failed.** These come with the database's own error just
above them, or mean the image itself is damaged. Read the lines above; if the cause is
not a setting of yours (for example a permission the stats role lacks), send the log to
support@mydba.dev. For a damaged image, pull it again.

```text
<variable> is not set, so the stats database cannot be reached.
could not read public.schema_migrations in '<database>' (the query error is above), so nothing was changed.
could not read public.schema_migrations in '<database>' (the query error is above), so no migration was applied.
could not read public.schema_migrations in '<database>' (the query error is above).
could not record the skipped migration <file>. The SQL error is above.
could not re-key public.schema_migrations on migration_name; the SQL error is above.
mydba-migrate finished without its 'applied <n>' line; see the output above.
could not apply the self-hosted grant policy (apply_self_hosted_grants()); the SQL error is above.
could not set app.encryption_key on '<database>'.
the encryption key did not reach a new stats-database session. Check for a PGOPTIONS setting in the container environment and report this with the log above.
could not generate or read the encryption key.
could not generate or read the JWT signing secret.
DBTUNER_ROTATE_JWT_SECRET=1 but the JWT secret could not be rotated.
DBTUNER_ROTATE_COLLECTOR_API_KEY=1 but the collector API key could not be rotated.
could not set the authenticator role password.
could not set the collector role password.
could not set the mcp_service role password.
could not set the ai_service role password.
could not store the collector database credentials.
provisioning failed — see the SQL error above.
MIGRATIONS_DIR (<path>) and TMPDIR must not contain spaces.
could not create a temporary directory.
could not write <path> for the AI service.
the operating-system user <user> does not exist in this image; the AI service cannot run without it. Use an unmodified MyDBA image.
the scheduled-job manifest /etc/dbtuner/cron/manifest.yaml is invalid (see the cron_manifest_invalid line above); this image is broken, report it to support@mydba.dev
could not install the scheduled jobs (crontab: <message>); report it to support@mydba.dev
the scheduled jobs were installed but cannot be read back (crontab -l fails); report it to support@mydba.dev
<path> is missing or empty.
the transaction filter <path> is missing from this image.
could not prepare the baseline schema from <path>.
could not prepare <file> for its transaction.
```

**The servers file (`MYDBA_SERVERS_FILE`).** The first start with the setting stops
when the file is missing, empty or has problems, or when it cannot be applied: MyDBA
does not fall back to managing servers in the web interface. Mount the file at the path
you set, fix what the message names (`mydba-admin servers check` lists every problem, see
[Checking a servers file](#checking-a-servers-file)), or unset `MYDBA_SERVERS_FILE`. Once
a servers file has been applied, a later start with the same problems does not stop: it
logs a `WARNING`, keeps the configuration last applied, and `mydba-selfcheck` reports it
(check `servers_file`).

```text
MYDBA_SERVERS_FILE must be the absolute path of the servers file inside the container (for example /etc/mydba/servers.yaml), got '<value>'.
MYDBA_SERVERS_FILE is set to '<path>' but that file <reason>. On the first start with a servers file the file must be there: MyDBA does not fall back to managing databases in the web interface. Mount the file at that path (check the volume, ConfigMap or secret mount), or unset MYDBA_SERVERS_FILE to manage databases in the web interface.
the servers file <path> was not applied because it has problems: <problems>. Fix each problem in the file (mydba-admin servers check <path> lists them) and redeploy; nothing from this file was applied.
could not apply the servers file <path> (the sync exited <code>; its servers_file_sync_failed line in this log says why). Fix what the servers_file_sync_failed line in the container log names, then restart the container; if it repeats, run mydba-selfcheck and report the output to support@mydba.dev.
applying the servers file <path> did not finish within <seconds> seconds. Check that the stats database is answering (a lock held by another session, or a database too slow to answer), then restart the container.
could not tell whether this installation has applied a servers file before (public.self_hosted_servers_file_state); the SQL error is above.
could not store servers_file_path in self_hosted_config; the SQL error is above.
could not clear servers_file_path in self_hosted_config; the SQL error is above. Until it is cleared the web interface refuses database changes.
could not give role mydba_servers_file (the servers-file sync's login, migration 960) its login for this start, so <path> cannot be applied (the SQL error is above). Check that '<role>' may alter role mydba_servers_file (it created it), then restart the container.
could not write <file>, so <path> cannot be applied. Check that <directory> is writable inside the container (it is in an unmodified image).
```

### Authentication startup

If account validation fails, check the administrator email, password byte length
and logged user IDs before retrying. If the migration has started, keep the
application offline. Check the stats role's permissions and the private runtime
directory. Follow [Upgrading](upgrading.md) before rolling back.

```text
Account preflight failed. Check existing profiles or supply a valid ADMIN_EMAIL and ADMIN_PASSWORD (at least 12 characters and fewer than 72 bytes) on first start.
cannot check authentication cutover
Better Auth import failed. Restore the pre-upgrade backup before reverting the image.
cannot generate auth service password
cannot load Better Auth secret
invalid authentication service secrets
cannot configure auth role
cannot record the MyDBA auth role marker
cannot prepare the authentication runtime file <target>
```

## Two containers on one stats database

Run one MyDBA container per stats database. Two containers on one stats database are
not supported: each start changes the passwords MyDBA's internal logins use, which
breaks the other container ([One container at a time](upgrading.md#one-container-at-a-time)).
If a second one was started anyway, these are the signs and the way back:

| Seen at start or soon after | Cause | What to do |
|---|---|---|
| `ERROR: tuple concurrently updated`, then `could not apply the self-hosted grant policy (apply_self_hosted_grants()); the SQL error is above.` | Two containers started together and ran the grant step at the same time. | The container that logged this has stopped; the other one usually finished starting. Keep that one and remove the stopped container. To keep the stopped one instead, stop and remove the other, then start it again. |
| Pages fail to load, and the container log shows `password authentication failed for user "authenticator"` (or `ai_service` for the AI service) after another container started | Each start sets new passwords for the internal logins, so the container started first holds old ones. | Stop and remove the second container, then restart the one you keep: its start sets passwords it can use. |

## Locked out

If one person cannot sign in, another administrator can set a new password for them on
**Settings → Team Members** with **Reset password**. If nobody can sign in, set a new
password from inside the running container with `mydba-admin reset-password`, giving the
user's email address. Enter a temporary password twice (12–128 characters).
Add `--enable` only when intentionally restoring a disabled account. Add
`--reset-factor` for a lost authenticator. This requires fresh enrolment.

Docker Compose, in the directory holding `compose.yml`:

```bash manual
docker compose exec mydba mydba-admin reset-password admin@example.com
```

Kubernetes:

```bash manual
kubectl -n <namespace> exec -it deploy/<name> -- mydba-admin reset-password admin@example.com
```

Amazon ECS: see [Recovering a password](install-ecs.md#recovering-a-password).

Look for `console_recovery_completed` and the following message.

`Sign in once within 15 minutes and change the password. Prior sessions and personal tokens were revoked.`

If the command or confirmation was incorrect, retry after checking these messages.

```text
Usage: mydba-admin reset-password <email> [--enable] [--reset-factor]
The two passwords do not match.
```

Choose console recovery
on the sign-in page if company login is required. Complete the factor check,
repair company sign-in if needed and change the temporary password. If interrupted,
repeat the console command. On `console_recovery_failed`, check the email address,
account status, password length and database connectivity.

## Checking a servers file

If the check cannot open the stats database, verify that the application has
finished starting and review the container logs before retrying.

```text
Could not reach the stats database. Check that the MyDBA container is running normally (docker logs).
```

Before you deploy a servers file, check it from inside the running container. It reads
`MYDBA_SERVERS_FILE` when you give no file, validates it, and dry-runs it against the
installation: it prints what would be added, changed, removed or held for the licence,
and changes nothing. `--offline` only validates the file, without the stats database;
`--json` prints one JSON object on standard output, also when the check fails
(`"valid": false` with `problems` or `error`).

```bash manual
docker compose exec mydba mydba-admin servers check /etc/mydba/servers.yaml
```

To validate a file before anything is deployed, without a running container, run the
offline check with the image itself. Mount the file, and pass the environment variables
its `${VARIABLE}` references name (here from your `.env` file), or the check reports them
as missing:

```bash manual
docker run --rm --env-file .env -v ./servers.yaml:/etc/mydba/servers.yaml:ro ghcr.io/philmcc/mydba:1.7.0 \
    mydba-admin servers check --offline /etc/mydba/servers.yaml
```

That form, with an optional `--json` at the end, is the only one the image runs this way;
the full check needs the running container.

It exits 0 when the file is valid, 2 when it has problems (each printed with its fix),
1 when it could not check, 3 when the stats database cannot be reached, and 64 when the
command itself is wrong (it then prints the usage line below). Besides the file's own
problems it can print:

```text
No servers file to check: name one (mydba-admin servers check FILE) or set MYDBA_SERVERS_FILE.
Could not read the installation's encryption key from the stats database, so the dry run cannot run. Check that the container finished starting (docker logs), or use --offline to validate the file only.
Could not create a temporary directory for the dry run's connection file.
Could not write the temporary connection file for the dry run.
mydba-admin servers check [--offline] [--json] [FILE]
```

## No data for a server

New data normally appears within a minute of adding a server.

1. Open the server's connection on **Monitoring Targets** and run **Test Connection**
   again. It runs from the container, so it shows what the collector sees. The usual
   causes are a firewall or security group between the container and the server, a
   wrong password, a `pg_hba.conf` rule that does not admit the container's address, or
   an **SSL Mode** the server does not accept.
2. Check that collection is not stopped by the licence: with no licence only one
   database on one server is collected ([Without a licence](licensing.md#without-a-licence)).
   See `mydba-selfcheck`'s `licence`
   and `collector_reporting` checks ([Start here](#start-here-mydba-selfcheck)), and
   **Settings → License**, which lists any server
   `Not monitored — over licence limit`.
3. Query statistics are empty until `pg_stat_statements` is loaded and created on the
   monitored server ([Add your first server](first-steps.md#add-your-first-server)).

A server that stops answering is marked offline. It is never archived or removed, and it
returns to active with its next successful collection.

## mydba.dev cannot be reached

A connected installation checks its licence with mydba.dev once a day. When a check
fails, **Settings → License** shows `Last check failed:` with the reason, and MyDBA tries
again within the hour. Monitoring continues with the licence the installation already
has. After 3 days without a successful check, a banner says since when mydba.dev has
not been reachable, and `mydba-selfcheck` reports the `mydba_connection` check as a
warning.

1. Check that the container can open an HTTPS connection to `api.mydba.dev` on port 443
   ([Security: outbound connections](security.md#outbound-connections)). Behind a proxy, set
   `HTTPS_PROXY` ([Using a proxy](security.md#using-a-proxy)).
2. Read the container log for `licence-sync` lines; they name the failure without the
   installation's secret.
3. Press **Check now** on **Settings → License** to try again at once.

If pressing **Connect to mydba.dev** ends with `MyDBA could not reach mydba.dev to start the connection.`,
the same steps apply; press **Connect to mydba.dev** again once the network allows it. If
the page says mydba.dev refused this installation, contact us at support@mydba.dev and
quote your installation ID.

## The AI assistant endpoint does not answer

`/mcp/healthz` on MyDBA's address answers `{"status":"ok"}` while the endpoint AI
assistants connect to is running and can reach the stats database
([Connect your AI assistant](ai-assistant.md#set-it-up)). Other answers:

| Request | Answer | Meaning |
|---|---|---|
| `/mcp/healthz` | HTTP 502 Bad Gateway, from the web server | The endpoint's program is not running. |
| `/mcp/healthz` | HTTP 503, `{"status":"unavailable"}` | The program runs but cannot reach the stats database. |
| `/mcp` | HTTP 503, `"code":"mcp_unavailable"` | The program is not running. |
| `/mcp` | HTTP 401 | The token is missing, revoked or expired. |

Check the program inside the container; with the Docker Compose install, in the
directory holding `compose.yml`:

```bash manual
docker compose exec -T mydba supervisorctl -c /etc/dbtuner/supervisord.conf status mcp-server
```

It should say `RUNNING`. If it does not, read the container log and restart the
container. The `mcp_unavailable` message suggests `supervisorctl status mcp-server`;
inside the container that command needs `-c /etc/dbtuner/supervisord.conf`, as above.

## Alerts are not arriving

- Check that the rule is switched on and has a channel (**Alerts**, **Rules** tab).
- Use **Test** on the channel (**Alerts**, **Channels** tab). It reports one of:

| Test says | What it means |
|---|---|
| `Delivered. <host> answered HTTP <status>.` | The destination accepted the message. If it still does not show, check the channel on the receiving side. |
| `<host> was reached but refused the message (HTTP <status>). Check the webhook address or key.` | The address or key is wrong. |
| `MyDBA could not reach <host> on port <port>. Check that the container is allowed to connect to it, then test again.` | The container is blocked from the host, or has no route to it. The container's own error is shown underneath. |
| `No result after 90 seconds. Check in the container log that the notification service is running, then test again.` | The notification service is not running. |

Each channel needs one outbound connection from the container
([Security](security.md#outbound-connections)). MyDBA never resolves PagerDuty incidents,
including the one **Test** opens: resolve them in PagerDuty.

## Disk space

MyDBA keeps its history in the stats database. **Settings → Data retention** sets how
long it is kept and shows the database's size and its largest tables
([Set how long history is kept](first-steps.md#set-how-long-history-is-kept)). A shorter
period deletes older rows within hours. PostgreSQL reuses the space those rows freed but
does not hand it back to the operating system by itself: reclaiming it is in
[Backup and restore](backup-and-restore.md#reclaiming-disk-space).

## Scheduled jobs

MyDBA runs its own scheduled jobs inside the container. Their output goes to
`/var/log/dbtuner/cron.log`; each run's result goes to `/var/log/dbtuner/cron-exit.log`,
which `mydba-selfcheck`'s `scheduled_jobs` check reads. Each file is rotated when it
passes 10 MiB to a `.1` file beside it, so at most about 20 MiB of each is kept. The files
appear when the first job runs after a start. To read the latest output with the Docker
Compose install:

```bash manual
docker compose exec -T mydba tail -n 50 /var/log/dbtuner/cron.log
```

## Getting help

Write to support@mydba.dev and include:

- the output of `mydba-selfcheck` (it holds the image version and the installation ID);
- the image version you run, if the container does not start;
- the container log lines around the problem, including any line containing `FATAL:`.

`mydba-selfcheck` reports no passwords, keys or licence contents, and MyDBA does not
write the passwords, keys and tokens it holds to its log. One exception to know: when
an AI provider answers with an error, its reply is logged with your key removed only
where the reply repeats the key exactly. Read the log lines before you send them, and
do not send passwords or licence files.
