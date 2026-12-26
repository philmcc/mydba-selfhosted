# Install with Docker Compose

How to run MyDBA with Docker Compose against a PostgreSQL database you provide, how
to check that it is working, and how to remove it again.

To look around first, without preparing a database, see
[Trying it in five minutes](#trying-it-in-five-minutes) at the end.

## What you need

- **A stats database** that meets the [requirements](requirements.md#stats-database):
  PostgreSQL 14 to 18, a database used by MyDBA alone, and a role that owns it and
  has CREATEROLE. Have its host name, port, database name, role name and password to
  hand.
- **Docker Engine with Docker Compose version 2** (the `docker compose` command) on
  the machine that will run MyDBA, and **`jq`** on the machine you type commands on.
- **This folder**: the MyDBA documentation and deployment files. The commands below
  are typed from the folder that holds `docs/` and `deploy/`.
- About ten minutes.

Before you start, know the limits this installation has:

- **One MyDBA container per stats database.** Do not run two, and do not scale the
  service.
- **The stats database holds nothing else.**
- **Never expose MyDBA's port to the internet.** The Compose file publishes it on
  127.0.0.1 only; reach it through a TLS reverse proxy or an SSH tunnel.
- **Without a licence MyDBA monitors one database on one server.** On an image with connected licensing, open **Settings → License** and
  [connect your installation](licensing.md#connecting-to-mydbadev) to monitor all databases on one server for free.
  To monitor additional servers, connect a licence that covers them. A licence is a signed file checked offline. Nothing read from your
  databases is sent to mydba.dev: an installation that is not connected makes one small
  call a day carrying its installation ID, version, whether it is connected and a random
  secret (`MYDBA_REGISTRATION=off` switches it off), and a connected one fetches its
  licence once a day, carrying its installation ID and version, a token that identifies
  the connection, and four counts (monitored servers, replicas, databases and users);
  never host names, database names, queries, query text or metrics
  ([Configuration](configuration.md#the-connection-to-mydbadev)).
- **AI works only with your own provider key**, entered in Settings, AI
  ([AI](ai.md#setting-it-up)).

## Steps

1. Make a directory for this installation and copy the Compose file and the example
   settings into it. `.env` will hold the stats database password, so only you may
   read it. Run again, this step keeps the `compose.yml` and `.env` already there, so
   it never replaces your settings or passwords.

   ```bash doctest group=compose-install fills=.env
   mkdir -p mydba
   [ -e mydba/compose.yml ] || cp deploy/docker-compose/compose.yml mydba/compose.yml
   [ -e mydba/.env ] || cp deploy/docker-compose/.env.example mydba/.env
   chmod 600 mydba/.env
   cd mydba
   ```

2. Edit `.env` in that directory and change these lines:

   - `STATS_DB_HOST`: the stats database server's host name or address, **as the
     container sees it**. `localhost` inside the container is the container itself:
     for a database on the same machine, use the machine's own address.
   - `STATS_DB_NAME`, `STATS_DB_USER`, `STATS_DB_PASSWORD`: the database, the role
     and its password.
   - `ADMIN_EMAIL` and `ADMIN_PASSWORD`: the first administrator, used only on the
     first start. The password must be at least 12 characters.

   Change these too if they apply:

   - `STATS_DB_PORT` if the server does not listen on 5432.
   - When the connection leaves this machine: `STATS_DB_SSLMODE=verify-full` and
     `STATS_DB_SSLROOTCERT=/etc/mydba/tls/stats-ca.pem`, and uncomment the volume line
     for that file in `compose.yml` ([TLS to the stats database](configuration.md#tls-to-the-stats-database)). With a
     private CA, also set `SELF_MONITOR_STATS_DB=false`: MyDBA's monitoring of its own
     stats database cannot use your CA and would show that server as failing.
   - `MYDBA_PORT` if port 8080 is already in use on this machine.

   Leave `MYDBA_IMAGE` as it is. Every other setting is described in
   [Configuration](configuration.md). Docker Compose reads `$` in `.env` as the start
   of a variable: if a value contains `$`, put it in single quotes, for example
   `STATS_DB_PASSWORD='pa$word'`.

3. Start MyDBA and wait until it reports healthy. The first start creates MyDBA's
   tables in the stats database and takes a minute or two.

   ```bash doctest group=compose-install
   docker compose up -d --wait
   # expect: Healthy
   ```

   If the command reports the container unhealthy or exited, read the reason with
   `docker compose logs mydba`: the last line containing `FATAL:` says what to change
   ([The container will not start](troubleshooting.md#the-container-will-not-start)).

4. Sign in (see [Check it worked](#check-it-worked)), then remove the
   `ADMIN_PASSWORD` line from `.env` and run `docker compose up -d --wait` again.
   The password is stored in the stats database; `.env` no longer needs it.

## Check it worked

Ask MyDBA for its health report. Right after the first start the collector has not
reported yet, so the first line waits for the report to turn healthy (up to two minutes)
before the second prints it:

```bash doctest group=compose-install
for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do docker compose exec -T mydba mydba-selfcheck > /dev/null 2>&1 && break; sleep 10; done
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, installation_id, image_version, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
```

`"healthy": true` means the stats database, the migrations, every program in the
container, the web interface and the collector all answered. `not_ok` lists any check
that is not `ok`, with what to do: a `warning` there (for example a licence that covers
fewer servers than are configured, or a failing scheduled job) leaves MyDBA healthy, so
read it even when `healthy` is `true`. With no licence installed the `licence` check is
`ok`: one database on one server is collected ([Without a licence](licensing.md#without-a-licence)).
`installation_id` is
this installation's ID: a paid licence is issued for it
([Your installation ID](licensing.md#your-installation-id)). The container also
prints it in its log on every start:

```bash doctest group=compose-install
docker compose logs mydba | grep 'installation ID'
# expect: installation ID:
```

Then open <http://127.0.0.1:8080> in a browser on this machine (or the port you set
in `MYDBA_PORT`) and sign in with `ADMIN_EMAIL` and `ADMIN_PASSWORD`. From another
machine, use an SSH tunnel to this one:

```bash manual
ssh -L 8080:127.0.0.1:8080 you@the-docker-host
```

and open <http://127.0.0.1:8080> on your own machine. Continue with
[First steps](first-steps.md#add-your-first-server).

## Undo it

**Stop MyDBA and keep its data.** From the directory holding `compose.yml`:

```bash doctest group=compose-install
docker compose down
```

Everything MyDBA stores stays where it was: its history, users, settings and stored
passwords in the stats database, and the collector's last counters in the Docker
volume `mydba-collector-state` (named after this directory, for example
`mydba_mydba-collector-state`). `docker compose up -d --wait` starts it again with
the same installation ID, the same users and the same servers.

**Remove MyDBA completely. This deletes all of MyDBA's data and cannot be undone.**
Back up the stats database first if you may want it again
([Backup and restore](backup-and-restore.md#steps)). Then remove the container and
its volume:

```bash doctest group=compose-install
docker compose down --volumes
```

and, connected with `psql` as the stats database's role (set `PGHOST`, `PGPORT`,
`PGUSER` and `PGPASSWORD` for your server), delete the stats database and the roles
MyDBA created. Replace `mydba_stats` with your stats database's name, and drop the
roles only if nothing else on that PostgreSQL server uses these names:

```bash doctest group=compose-install
psql -d postgres -v ON_ERROR_STOP=1 -c 'DROP DATABASE mydba_stats'
psql -d postgres -v ON_ERROR_STOP=1 -c 'DROP ROLE IF EXISTS authenticator, authenticated, web_anon, collector_role, collector_writer, webhook_service, mcp_service, ai_service, executor_api, mydba_servers_file, mydba_statsdb_monitor'
```

The role you created for MyDBA is left for you to remove. Delete this installation's
directory too: its `.env` still holds the stats database password.

## Trying it in five minutes

For a trial only: the database in this file is not backed up and its password is in the file.

`compose.eval.yml` starts MyDBA together with a PostgreSQL container that holds its
stats database, so you need nothing but Docker. Do not use it for real monitoring:
install with the steps above instead.

```bash doctest group=compose-eval
mkdir -p mydba-trial
cp deploy/docker-compose/compose.eval.yml mydba-trial/compose.yml
cd mydba-trial
echo 'MYDBA_IMAGE=ghcr.io/philmcc/mydba:1.7.0' > .env
docker compose up -d --wait
# expect: Healthy
```

```bash doctest group=compose-eval
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, installation_id}'
# expect: "healthy": true
```

Open <http://127.0.0.1:8080> and sign in as `admin@example.com` with the `ADMIN_PASSWORD` you set
(default `change-me-trial-password`). Change the default immediately in Settings.
[Add a server](first-steps.md#add-your-first-server). The trial monitors one database on one server.

For connected activation, open **Settings → License → Connect to mydba.dev**.
Follow the link, sign in by email, create or select your organisation and approve the matching installation.
Return to **Settings → License** and check the account, plan and last successful check.
If the Connect button is missing, check that your image supports [connected licensing](licensing.md).

When you have finished, remove the trial and everything it stored:

```bash doctest group=compose-eval
docker compose down --volumes
```
