# First steps

What to do after MyDBA has started: sign in, add the first server to monitor, invite
the people who will use it, and set up alerts and how long history is kept.

After sign-in, [connect Claude Code or Codex](ai-assistant.md) to try a morning briefing, weekly review or Phantom Incident investigation. You can preview examples before history accumulates.

## Sign in

Open MyDBA's address in a browser (with the Docker Compose install, <http://127.0.0.1:8080>
on the Docker host, or the port you set in `MYDBA_PORT`). Sign in with the `ADMIN_EMAIL`
and `ADMIN_PASSWORD` the container was first started with.

Then:

1. Change the temporary password when prompted and sign in again. Use 12–128
   characters. Set up an authenticator in [Authentication](security.md#users-and-sessions).
2. Remove `ADMIN_PASSWORD` from the container's settings. It is read only on the first
   start, while no user exists; a restart never resets a password
   ([Configuration](configuration.md#first-start-only)).

Until a server has been added, the Dashboard shows **Welcome to MyDBA**. With no licence
installed it asks for one server and the database to monitor on it, with an **Add your
server** button: without a licence MyDBA monitors one database on one server
([Without a licence](licensing.md#without-a-licence)). Its
**Connect to mydba.dev or install a licence** button opens **Settings → License**. With a
licence installed the buttons are **Add your first server** and **Paste your licence**.

You can start without a licence and decide later. To monitor more than one database,
an administrator connects the installation to a mydba.dev account:

1. On **Settings → License**, press **Connect to mydba.dev**.
2. Open the link, sign in by email and create or select your organisation.
3. Select **Review connection**, check the installation ID and choose **Approve connection**.
4. Return to **Settings → License**. Check for **Active** and the expected account and plan.

The steps, and what the installation sends once connected, are in
[Connecting to mydba.dev](licensing.md#connecting-to-mydbadev). An installation that
cannot reach mydba.dev installs a licence file instead
([Getting a licence](licensing.md#getting-a-licence)).

## Add your first server

Prefer to keep your servers in a file in Git, or have an AI assistant add them? Skip this
section and use [Manage servers from a file](servers-file.md) instead. Once you use a
servers file, servers can no longer be added in the web interface.

Choose **Add your first server** on the Dashboard, or **Monitoring Targets** in the
sidebar and then **Add Connection**.

1. Create a database user for MyDBA on the PostgreSQL server you want to monitor. The
   dialog's **Database user for monitoring** section has the SQL and a **Copy** button.
   Run it as a superuser on that server, with your own password in place of
   `CHOOSE_A_STRONG_PASSWORD`:

   ```sql
   -- Run as a superuser on each PostgreSQL instance you want to monitor.
   CREATE ROLE mydba_collector LOGIN PASSWORD 'CHOOSE_A_STRONG_PASSWORD';

   -- Grant the built-in monitoring role (PostgreSQL 10+).
   -- Read access to pg_stat_* views, settings, and statistics.
   GRANT pg_monitor TO mydba_collector;

   -- Allow the user to connect to each database you want to monitor.
   -- Repeat the GRANT CONNECT for every database you will monitor.
   GRANT CONNECT ON DATABASE postgres TO mydba_collector;
   -- GRANT CONNECT ON DATABASE app_db  TO mydba_collector;

   -- Self-check — run this last; every row should say PASS.
   SELECT 'role exists' AS check,
          CASE WHEN EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mydba_collector')
               THEN 'PASS' ELSE 'FAIL - run the CREATE ROLE above' END AS result
   UNION ALL
   SELECT 'pg_monitor granted',
          CASE WHEN EXISTS (
                 SELECT 1 FROM pg_auth_members m
                 JOIN pg_roles granted ON granted.oid = m.roleid
                 JOIN pg_roles grantee ON grantee.oid = m.member
                 WHERE granted.rolname = 'pg_monitor' AND grantee.rolname = 'mydba_collector')
               THEN 'PASS' ELSE 'FAIL - run GRANT pg_monitor above' END
   UNION ALL
   SELECT 'pg_stat_statements loaded',
          CASE WHEN current_setting('shared_preload_libraries') LIKE '%pg_stat_statements%'
               THEN 'PASS' ELSE 'FAIL - add to shared_preload_libraries + restart PostgreSQL (query stats stay empty until then)' END
   UNION ALL
   SELECT 'pg_stat_statements extension in this database',
          CASE WHEN EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_stat_statements')
               THEN 'PASS' ELSE 'FAIL - CREATE EXTENSION pg_stat_statements in each monitored database' END;
   ```

   This is the dialog's text exactly. Grant `CONNECT` on each database you add in the
   dialog, or list in the servers file if you use one ([servers-file.md](servers-file.md)).
2. In the dialog, fill in **Connection Name**, **Host**, **Port**, **Database**,
   **Username**, **Password** and **SSL Mode**, or paste a connection string under
   **Quick Connect**. **Instance Display Name (optional)** names the PostgreSQL server
   itself, separately from this database connection (for example `Orders primary`).
   Leave it empty and the server is shown by the name MyDBA reads from it; you can name
   it, and its cluster, later ([Name your clusters and servers](#name-your-clusters-and-servers)).
3. Choose **Test Connection**. It runs from the MyDBA container, the same place MyDBA
   collects from, so a pass means collection will work. On success it shows
   `Connected` and the server's PostgreSQL version.
4. Choose **Add Connection**.

With no licence installed you can add one server; the dialog shows
`1 server can be added — without a licence one database on it is monitored`. Your stats
database, listed as **MyDBA stats database**, does not count. What more servers need is in
[Licensing](licensing.md#getting-a-licence).

### Other databases on the same server

After you choose **Add Connection**, an administrator is offered the other databases
MyDBA finds on the server, with their sizes. You did not add them, so none is ticked.
For each one you choose **Monitor** or **Not now**; **Not now** is the default, and you
can leave the step with every database on **Not now**.

- **Which login:** a database you choose to monitor can use the server's username and
  password, or its own. MyDBA tests each login before it saves anything, and says which
  database failed and why. The monitoring user must be allowed to connect to that
  database.
- **Switch one on later:** **Monitoring Targets**, open the server, then the **Databases
  (what's monitored)** tab, and turn the database on. The same choice of login is
  offered. The server's badge reads, for example, `1/7 databases monitored`.
- **Stop listing them:** in **Edit Connection**, clear **List the other databases on this
  server**. MyDBA then adds no more databases for that server and hides the ones that were
  listed but never switched on. Databases you are monitoring keep being monitored.
  Only an administrator can change this setting.
- **They do not use up your licence.** A licence counts servers, not databases.

## What you will see and when

After **Add Connection** the dialog says
`Monitoring connection saved` and `Close this window and check Monitoring Targets in about a minute.` On the image
this guide was checked against, the first data for a new server was stored 11 seconds
after it was added. With no licence this is the same for your one database. If the
licence is not valid, the dialog says the connection is saved but MyDBA is not
collecting.

- **Within minutes:** the Dashboard lists the server with its health grade, and the
  pages under **Investigate** and **Database Health** show it once you choose it in the
  connection picker in the top bar. The Health Check is scored continuously as data
  arrives; there is nothing to run. Query statistics need `pg_stat_statements` on the
  monitored server (the self-check rows above).
- **Within about five minutes:** the server appears under its own name in the
  **AI Analysis** server picker (AI must be set up first: [AI](ai.md)).
- **After days of history:** the rightsizing and configuration questions on the AI
  Analysis page need 7 days of system-metric history and the capacity question 14
  (before that they say there is not enough history, and nothing is sent); trend, drift
  and runway insights compare against about 30 days of history.

## Name your clusters and servers

Until you name them, a cluster and each server (PostgreSQL instance) in it are shown by
the name MyDBA reads from the server, which is usually its host and port. An
administrator can give each one a name of its own. A name is a label only: it does not
change how MyDBA connects to the server or collects from it, and the history stays where
it is.

1. Open **Monitoring Targets**.
2. Next to a cluster's name, or a server's name, choose the pencil (**Edit cluster
   name** or **Edit instance name**). The host and port stay shown next to a server's
   name.
3. Type the name (up to 255 characters) and choose **Save**.

The same pencil is next to the title of a cluster's overview page and a server's overview
page. The name you save is used across the interface, including the connection picker in
the top bar, the overview pages and the AI Analysis server picker.

- **Back to the original name:** clear the field and choose **Save**. The editor says
  which name it falls back to.
- **A server on its own** (no replicas) is shown by the server's name, so name the
  server. A cluster heading has a pencil once MyDBA has recorded the server as part of a
  cluster.
- **Only administrators** see the pencil. A member sees the names but cannot change them.
- **Config-file mode:** the `name` key in the servers file names the database connection,
  not the server or the cluster. Server and cluster names are still set here, in the
  interface ([Manage servers from a file](servers-file.md#what-the-screen-shows)).

## Add people

Open **Settings → Team Members** (the page is headed **Members**). Under **Add a member**
enter the email address, an optional name and an initial password of at least 12
characters, choose a **Role**, then choose **Create member**.

- An **Administrator** manages the installation; a **Member** sees every page and the
  current settings, but not the controls that change the licence, users, servers, alert
  channels, AI or retention settings: only administrators see those.
  An administrator can change a user's role on their row. Existing users retain their roles
  during the Better Auth upgrade.
- MyDBA does not send email, so give the person their initial password yourself. They
  must change it at first login.
- Changing or resetting a password ends that user's sessions and API tokens: they sign
  in again with the new password.
- **Disable** on a member's row stops them signing in. MyDBA always keeps at least one
  active administrator.

If nobody can sign in, see [Locked out](troubleshooting.md#locked-out).

## Set up alerts

Alerts always appear in MyDBA, under **Alerts** in the sidebar (tabs **Rules**,
**History** and **Channels**). To be told outside MyDBA, add a channel on the
**Channels** tab: **Add Channel**, then Slack, Microsoft Teams or PagerDuty. A rule
reaches nobody until it has a channel.

Each channel needs one outbound connection from the container; the form names the host
and port as you type the address. The complete list of outbound connections is in
[Security](security.md#outbound-connections). Use **Test** on a channel to check it;
what each result means is in
[Alerts are not arriving](troubleshooting.md#alerts-are-not-arriving).

## Set how long history is kept

Open **Settings → Data retention**.

- **Detailed history**: the per-snapshot data behind the charts and tables. Default 30
  days; choices from 7 days to 1 year.
- **Long-term summaries**: hourly summaries used for longer time ranges. Default 90
  days; choices from 30 days to 2 years, never shorter than detailed history.
- PostgreSQL log lines and a few high-volume snapshot types are kept for 7 days whatever
  you choose (listed below).

These periods are fixed: the two settings do not change them.

| Data | Kept for (fixed) |
|---|---|
| PostgreSQL log lines, settings, replication slot, schema, SSL and vacuum worker snapshots, 15-minute query latency | 7 days |
| Minute-by-minute summaries used to detect incidents | 14 days |
| Sign-in attempts | 14 days |
| Collector and API-key attempt logs, EXPLAIN skip counters | 30 days |
| Alert notification log, phantom-incident candidates, vector recall probes | 90 days |
| Audit logs, failover events, action-item and playbook activity, daily storage history | 1 year |

Choose **Save retention**. Clean-up runs every hour; lowering a period deletes the older
rows over the following hours, a little at a time. The card shows the stats database's
size and its largest tables. Deleted rows free space for PostgreSQL to reuse but do not
shrink the database on disk: [Disk space](troubleshooting.md#disk-space).

## Replicas

Replicas are not added automatically. MyDBA monitors a replica only when you add it as a
server with **Add Connection**, the same way as the primary, and each replica you add
counts as a server for the licence
([What counts as a server](licensing.md#what-counts-as-a-server)). For a primary it
monitors, MyDBA shows the replication status that primary reports about its standbys.
