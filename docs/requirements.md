# Requirements

What MyDBA needs before you install it: a PostgreSQL database of its own for the
statistics it keeps, a machine or cluster that runs containers, the network paths
between them, and a browser.

MyDBA is one container. It holds the web interface, its API, the collector that reads
the servers you monitor, alert delivery and its scheduled jobs. It does not contain
PostgreSQL: everything it stores goes into a database you provide, called the
**stats database** in these guides.

## Stats database

| Requirement | Detail |
|---|---|
| PostgreSQL version | **14, 15, 16, 17 or 18.** The container refuses to start on 13 or older and says so in its log. |
| What it holds | **Nothing but MyDBA's data.** Use a database created for MyDBA alone. MyDBA creates its tables, functions and roles in it and removes old rows from it on its own schedule. |
| Role | A role that **owns the stats database** and has **CREATEROLE**. It does not need to be a superuser: a managed provider's administrator user (for example the Amazon RDS master user) is enough. |
| Extension | **`pgcrypto`**, which MyDBA creates on first start. It ships with PostgreSQL and is a trusted extension, so the database owner can create it. It is the only extension MyDBA uses. |
| TimescaleDB | **Must not be installed in the stats database.** One of MyDBA's database migrations fails when it is (`invalid continuous aggregate view`), and the container then stops at that migration. This is recorded in MyDBA's known-gaps list. TimescaleDB elsewhere on the same server, in another database, does not matter. |
| One installation | **One MyDBA container per stats database**, and **one MyDBA installation per PostgreSQL server.** Two containers on the same stats database are not supported. The roles MyDBA creates are shared by every database on a server, so the first start of a second installation on the same server, even with its own database and role, stops with `this PostgreSQL server already has roles MyDBA would take over` and names them. |

Create the role and the database as a superuser, or as your provider's administrator
user, for example:

```sql
CREATE ROLE mydba_stats LOGIN CREATEROLE PASSWORD 'choose-a-password';
CREATE DATABASE mydba_stats OWNER mydba_stats;
```

On first start MyDBA creates these roles with the role you give it: `authenticator`,
`authenticated`, `web_anon`, `collector_role`, `collector_writer`, `webhook_service`,
`mcp_service` and `ai_service`, and, when it can, `mydba_statsdb_monitor` (the role it uses to
monitor the stats database itself). For [shared memory](shared-memory.md) it also creates
`pgengram_owner`, `pgengram_exec`, `pgengram_admin`, `pgengram_host` and `pgengram_runtime`;
nobody can sign in with these. If it cannot create or use them, MyDBA works without shared
memory and shows an administrator the reason in Settings. Role names are shared by every
database on a PostgreSQL server, so do not use a server where other software already uses these
names: a server that already runs PostgREST, Supabase or anything else with roles of those
names must not be used, because MyDBA would grant to those roles and set their passwords,
breaking the software that uses them. When any of these roles already exists, MyDBA's first
start stops and names them instead. If they are left on the server by a MyDBA installation you
removed, set `MYDBA_ADOPT_EXISTING_ROLES=true` for the first start of the new one
([Configuration](configuration.md#optional)).

The stats database must be reached directly, not through a connection pooler such as
PgBouncer or Amazon RDS Proxy: MyDBA's connections pass a setting in the connection
request itself (`options=-c app.encryption_key=…`). A pooler may refuse such a request
or not carry the setting to the server (MyDBA has not been tested behind one).

To monitor the stats database itself, MyDBA grants `pg_monitor` to
`mydba_statsdb_monitor`. On PostgreSQL 16 and later a role with CREATEROLE alone
cannot grant `pg_monitor`; it also needs `pg_monitor` `WITH ADMIN OPTION` (as a
managed provider's administrator user usually has) or to be a superuser. Without
that, MyDBA logs "skipping stats-DB self-monitoring", does not create
`mydba_statsdb_monitor`, and everything else works (seen on PostgreSQL 18 with a role
that has CREATEROLE only). Set `SELF_MONITOR_STATS_DB=false` to skip it on purpose
([Configuration](configuration.md#optional)).

### Sizing

How much the stats database grows depends on how many servers you monitor and how
busy they are. These figures are a starting point, not a measurement: start with
100 GB of disk and watch the trend. When MyDBA monitors its own stats database (see
above), it shows you the growth; otherwise watch it with your usual tools.

| Servers monitored | Approximate stats database growth |
|---|---|
| 1 to 5 | 2 to 5 GB a month |
| 10 to 25 | 10 to 25 GB a month |
| 50 or more | 50 GB a month or more |

History is kept for a fixed time and older rows are removed every hour, so growth
levels off once the oldest data reaches that age
([First steps](first-steps.md#set-how-long-history-is-kept)).

## Container host

- Something that runs Linux containers: Docker Engine with Docker Compose version 2
  (the `docker compose` command), Kubernetes, or Amazon ECS. The image is built for
  64-bit Linux on x86 (`amd64`) and ARM (`arm64`).
- The guides were run with Docker Compose 5.0 and use `docker compose up --wait`,
  which older Compose releases do not have.
- Memory and CPU: MyDBA runs several programs in its one container (a web server,
  the API, the collector, alert delivery, the AI service and scheduled jobs). In the
  tests for these guides it used between 130 and 220 MB of memory while monitoring
  one server. As a starting point give it 1 CPU and 1 GB of memory, and more when
  you monitor many servers.
- One port published for the web interface (8080 inside the container).
- **`jq`** on the machine you type commands on. The guides pipe the output of
  `mydba-selfcheck` through it; it is not in the image.

## Network

| From | To | Why |
|---|---|---|
| The MyDBA container | The stats database (port 5432 by default) | Everything MyDBA stores. |
| The MyDBA container | Each PostgreSQL server you monitor | The collector reads its statistics. |
| Your users' browsers | The MyDBA container's published port, through your reverse proxy | The web interface. |
| The MyDBA container | Alert channels, an AI provider, the AWS APIs | Only for the features you set up; see [Outbound connections](security.md#outbound-connections). |

Publish the web interface on a private network only. **Never expose MyDBA's port to
the internet.** For access from other machines put a TLS reverse proxy in front of
it, or have the container serve HTTPS itself with `TLS_CERT_FILE` and `TLS_KEY_FILE`
([Configuration](configuration.md#optional)).

When the connection to the stats database leaves the container host, use TLS with
the server's certificate checked: `STATS_DB_SSLMODE=verify-full` and the CA
certificate that signed it in `STATS_DB_SSLROOTCERT`
([TLS to the stats database](configuration.md#tls-to-the-stats-database)).

## Browsers

MyDBA's interface is a web application served by the container. Use a current
version of Chrome, Edge, Firefox or Safari with JavaScript enabled. The pages load
nothing from outside the container: no fonts, scripts, images or analytics from
another host.

## What MyDBA does not need

- **No extension other than `pgcrypto`** in the stats database, and no extension at
  all on the servers you monitor beyond what you choose to install
  (`pg_stat_statements` gives query statistics).
- **No internet access.** MyDBA runs on a network with no route out. It connects
  only to your stats database, the servers you monitor, the alert channels, AI
  provider and AWS APIs you set up yourself, and once a day to mydba.dev (which it
  can do without: if mydba.dev cannot be reached, collection carries on;
  `MYDBA_REGISTRATION=off` stops the call, and an air-gapped licence makes no call on
  its own; see [Configuration](configuration.md#the-connection-to-mydbadev)).
- **No inbound connection from MyDBA's makers.** Nothing read from your databases is
  sent to them, and a licence is a file MyDBA checks offline.
- **No superuser** on the stats database or on the servers you monitor.
- **No TimescaleDB.**
