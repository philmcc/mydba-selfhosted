# Security

What runs inside the MyDBA container, every connection it makes and accepts, where
its secrets live, and what it stores.

## What runs in the container

One container runs thirteen programs under a process supervisor (`supervisord`, as
root). `supervisorctl status` inside the container lists the same thirteen.

| Program | What it does | Listens on | Runs as |
|---|---|---|---|
| `nginx` | The web server: serves the interface and passes requests to the programs below. The only listener reachable from outside the container. | `0.0.0.0:8080` (the `PORT` setting) | `root` (its worker processes too) |
| `installation-auth` | Better Auth checks passwords, company sign-in, MFA and browser sessions against the stats database. | `127.0.0.1:3102` | `mydba-auth` |
| `postgrest` | The API. Every page's data comes from the stats database through it. | `127.0.0.1:3000` | `root` |
| `collector` | Connects to the servers you monitor, reads their statistics and writes them to the stats database. | nothing | `root` |
| `notification-dispatcher` | Delivers alerts to the Slack, Microsoft Teams and PagerDuty channels you add. | nothing | `root` |
| `connection-tester` | Backs **Test connection** when you add a server: it connects from the container to the server you entered. | `127.0.0.1:3210` | `root` |
| `mcp-server` | The endpoint AI assistants connect to (`/mcp`). | `127.0.0.1:3500` | `root` |
| `cron` | Scheduled jobs: alert evaluation, health scoring, summaries and removing old history. | nothing | `root` |
| `servers-file-sync` | Applies the servers file (`MYDBA_SERVERS_FILE`) every minute, with a login of its own, `mydba_servers_file`, whose password changes on every start. Without the setting it does nothing. | nothing | `root` |
| `licence-sync` | Keeps this installation's connection to mydba.dev: the daily registration (unless `MYDBA_REGISTRATION=off`), **Connect**, the daily licence refresh while connected, and **Disconnect**. With an air-gapped licence installed it makes no call on its own, only the ones that follow an administrator's **Connect** ([Configuration](configuration.md#the-connection-to-mydbadev)). | nothing | `root` |
| `ai-server` | The AI features. It answers "AI is not set up" until an administrator sets up a provider. | `127.0.0.1:3100` | `mydba-ai` |
| `executor` | The built-in SQL runner: applies the changes an administrator approves to the server they are for, with the write login stored for that server. | nothing | `mydba-runner` |
| `executor-api` | Receives **Apply SQL** submissions from the interface and passes them to the API with your session. | `127.0.0.1:3300` | `mydba-executor-api` |

Every listener except the web server is bound to the loopback address, so it cannot
be reached from outside the container even when the container's port is published
broadly. Inside the container, only the web port listens on any other address.

The AI service runs as the operating-system user `mydba-ai` (no shell, no home
directory). As that user it cannot read the root-only files beside its own (the
scheduled jobs' table with the stats-database password, the API's and the web
server's configuration) or the environment of the other programs, and it cannot
change its own code. It holds no provider key of ours: it uses only the key an
administrator enters in Settings, AI, which is stored encrypted. It does hold the
installation encryption key, because it decrypts that provider key with it, and
with it the service could decrypt the other credentials the stats database keeps
encrypted (see [Secrets](#secrets)).

The built-in SQL runner runs as `mydba-runner` and the submission service as
`mydba-executor-api`, each with no shell and no home directory, and each started with
an empty environment rather than the one the other programs share. The runner logs
in to the stats database with a login of its own, `executor_api`, whose password
changes on every start and is kept in a file only `mydba-runner` can read; it holds
the installation encryption key too, because it decrypts the write logins with it.
The submission service holds no secret. The other eight programs run as root.

## Outbound connections

Alerts always appear in MyDBA. Apart from one small daily registration call to
mydba.dev (described below, and switched off with `MYDBA_REGISTRATION=off`), nothing
is sent outside your network unless you add an alert channel, set up AI, connect the
installation to mydba.dev, or set up log collection for an Amazon RDS or Aurora
server. The full list of connections the container opens, other than to your stats
database and the servers you monitor:

| Feature | Destination | Port | When |
|---|---|---|---|
| The connection to mydba.dev (`licence-sync`) | `api.mydba.dev` | 443 | once a day to register, unless `MYDBA_REGISTRATION=off`; while connected, once a day to refresh the licence; and when an administrator presses **Connect**, **Check now** or **Disconnect**. With an air-gapped licence installed, no registration and no call on its own unless an administrator has connected the installation. What each call carries: [Configuration](configuration.md#the-connection-to-mydbadev) |
| Slack alerts | `hooks.slack.com`, or the host in the webhook address you enter | 443 (or the port in the address) | only if a Slack channel exists |
| Microsoft Teams alerts | the host in your Teams webhook address | 443 (or the port in the address) | only if a Teams channel exists |
| PagerDuty alerts | `events.pagerduty.com`, or `events.eu.pagerduty.com` for the EU region | 443 | only if a PagerDuty channel exists |
| AI | the provider an administrator chooses: `api.openai.com`, `api.anthropic.com`, `openrouter.ai`, or the host of a custom endpoint's base URL (which can be inside your network) | 443, or the custom endpoint's port | only after Settings, AI is set up, and only when someone uses an AI feature ([AI](ai.md#what-is-sent-to-the-provider)) |
| RDS and Aurora logs | the Amazon RDS API for the server's region, `rds.<region>.amazonaws.com` | 443 | only for a server whose RDS or Aurora log collection is set up |
| RDS and Aurora metrics | Amazon CloudWatch for the server's region, `monitoring.<region>.amazonaws.com` | 443 | only for a server with an access key entered for its RDS or Aurora settings, or set up to use the container's role: no access key entered, or an `aws` block in the servers file (with `log_collection` on or off) |
| AWS credentials: web identity role | AWS STS for the region, `sts.<region>.amazonaws.com` | 443 | only for RDS or Aurora logs or metrics with no access key entered, when the container has a web identity role (an EKS service-account role, `AWS_WEB_IDENTITY_TOKEN_FILE`) |
| AWS credentials: container role | the ECS task-role endpoint `169.254.170.2`, or the address in `AWS_CONTAINER_CREDENTIALS_FULL_URI` (EKS Pod Identity: `169.254.170.23`) | 80 | only for RDS or Aurora logs or metrics with no access key entered, when ECS or EKS sets those variables |
| AWS credentials: instance role | the EC2 instance metadata endpoint `169.254.169.254` | 80 | only for RDS or Aurora logs or metrics with no access key entered and no other credentials found (an EC2 instance profile) |

With `MYDBA_REGISTRATION=off`, no connection to mydba.dev, no alert channel, no AI
setup and no RDS or Aurora log collection, MyDBA makes no outbound connection other
than to your stats database and the servers you monitor. With an air-gapped licence
installed, the registration is not sent either, whatever `MYDBA_REGISTRATION` says.

Name lookups for those hosts go to the DNS resolver the container is given (with
Docker, its embedded resolver, which forwards to the host's). Your users' browsers
load nothing from outside the container either: the interface brings no analytics,
fonts or scripts from another host.

The AWS rows follow the order in which the AWS SDK the collector uses looks for
credentials when no access key is entered for the server: the `AWS_*` access-key
variables, a web identity token, a container credentials endpoint, then the instance
metadata endpoint ([Configuration](configuration.md#read-by-the-aws-and-proxy-libraries)).

The channel form shows the exact host and port as you type the address, and
**Test** on a channel reports what happened: delivered (with the HTTP status the
destination answered), refused (the destination answered with an error status,
usually a wrong address or key), could not reach the host (blocked or no route; the
container's own error is shown underneath), or no result after 90 seconds (the
notification service is not running: check the container log). MyDBA opens
PagerDuty incidents but never resolves them, including the one Test opens; resolve
them in PagerDuty.

### Using a proxy

If outbound traffic must go through a proxy, set `HTTPS_PROXY` (and `HTTP_PROXY` for
a plain `http://` webhook address) on the MyDBA container. Set `NO_PROXY` to a
comma-separated list of hosts that must be reached directly. The alert notification
service honours these variables: its tests check that delivery to an `https://`
address goes through `HTTPS_PROXY` as a `CONNECT` to the destination host and port,
and that a host listed in `NO_PROXY` is reached directly. Alert delivery is the path
tested with a proxy. The stats database and the servers you monitor are reached over
the PostgreSQL protocol and never through it, and the AI features do not use it in
this version: the AI provider must be reachable directly. RDS and Aurora collection
has not been tested through a proxy.

## What the built-in SQL runner can do

**Apply SQL** (on an action item or a playbook step) hands a change to the built-in
runner, the `executor` program in the container. It is deliberately narrow.

- **It acts only on runs an administrator approves.** A member cannot submit one, and
  a submitted run waits for approval before the runner touches the server.
- **A change that modifies a server needs a write credential.** MyDBA monitors with a
  read-only login and never uses it to make changes. An administrator adds a separate
  login for a server in **Edit database**, under "Write credential (for approved
  changes)". Without it the server is monitoring only (the connection card says so) and
  an approved change to it is refused, not run with the monitoring login. The write
  password is stored encrypted with the installation encryption key, is never shown
  again, and is readable only by the runner at the moment it connects. Removing the
  credential makes the server monitoring only again.
- **It never changes MyDBA's own stats database.** That connection has no write
  credential and a run aimed at it is refused.
- **Read-only runs are read-only because the target database says so.** A run marked
  read-only connects with the monitoring login, with the session set read-only, and its
  statements run one at a time inside a read-only transaction. A statement that tries
  to end that transaction (`COMMIT`, for example) stops the run, and nothing after it
  runs. One limit remains: a read-only transaction still allows some functions with
  effects outside it, such as `pg_terminate_backend`, so the monitoring login's own
  privileges are what bounds a read-only run.
- **Nothing is left half-started.** If a run cannot start (no credential, the
  connection removed or switched off) it ends as failed with the reason in its
  message. If the container stops while a run is applying, the run is marked failed
  with `runner_restarted_during_run` the next time it starts; check the target server
  before running the change again, because statements already executed are not undone.

The runner runs as its own operating-system user and logs in to the stats database
with a login that can call only the functions it needs; the submission service
holds no secret ([What runs in the container](#what-runs-in-the-container)). If the
installation cannot set that login up at start, it logs a warning, the runner stays
idle, and `mydba-selfcheck` reports `executor_runner`.

## Inbound

The container accepts connections on one port, the web port (8080 unless you change
`PORT`). Everything a browser, an AI assistant or the health check uses goes through
it.

- **Never expose this port to the internet.** Publish it only to the network your
  users are on, or put it behind a reverse proxy or load balancer you control. The
  Docker Compose file publishes it on the host's loopback address only
  ([Install with Docker Compose](install-docker-compose.md)).
- **Use TLS when the port leaves the host.** Either mount a certificate and its key
  and set `TLS_CERT_FILE` and `TLS_KEY_FILE` (the same port then serves HTTPS), or
  terminate TLS in a proxy in front of the container
  ([Configuration](configuration.md#optional)). Without TLS, sign-in passwords and
  session tokens cross the network in clear text.

### Routes and sessions

Most routes need a signed-in session. A few answer without one, by design.
The table assumes a same-origin browser request with no session cookie; the test that
checks this guide calls each one against a running container.

| Route | Method | Without a session | Why |
|---|---|---|---|
| `/api/rpc/get_self_hosted_info` | `GET` | 401, refused | The API: every data function needs a session. |
| `/api/ai/explain-plan` | `POST` | 401, refused | The AI features need a session (`session_required`). |
| `/api/test-connection` | `POST` | 401, refused | **Test connection** needs a session, so nobody who can reach the port can make the container probe hosts of their choosing. The web server checks the session before the tester is reached. Before 1.3.0 this check could be passed without a session once someone had signed in (see the [release notes](release-notes.md)). |
| `/api/list-databases` | `POST` | 401, refused | Lists the other databases on a server when you add one. The same session check as Test connection. |
| `/mcp` | `POST` | 401, refused | AI assistants authenticate with a personal access token. |
| `/api/executor/v1/actions` | `POST` | 401, refused | **Apply SQL** needs a session. The web server checks it before the submission service is reached. |
| `/api/executor/v1/runs/next` | `GET` | 404, not served | The routes a separately installed executor would use are not served; the built-in runner reads its work from the stats database. |
| `/healthz` | `GET` | 200, public | The container's health check: proves the web server, the API and the stats database answer. Returns no data. |
| `/livez` | `GET` | 200, public | The liveness check: answered by the web server alone, without the API or the stats database. Returns `ok` and no data. |
| `/mcp/healthz` | `GET` | 200, public | The AI-assistant endpoint's health check. Returns no data. |
| `/api/ai/health` | `GET` | 401, refused | The AI proxy requires a live session. |
| `/login` | `GET` | 200, public | The sign-in page (the interface's static files are public; the data behind them is not). |
| `/api/auth/session` | `GET` | 200, public | Reports anonymous status and available login methods. |
| `/api/rpc/login` | `POST` | 401, refused | Retired. Use browser sign-in. |
| `/api/rpc/get_collector_write_credentials` | `POST` | 200, public | Used by the built-in collector. Answers nothing without the collector's API key; two other collector functions (`report_collector_heartbeat`, `report_collector_diagnostics`) are guarded the same way. |
| `/api/rpc/report_collection_status` | `POST` | 401, refused | Collection results cannot be recorded through the web port, with or without a session: the built-in collector records them through its own database login. `validate_collector_api_key` is refused the same way. |

## What MyDBA sends to mydba.dev

Licences are verified offline, inside the container. MyDBA makes one small call a day
to mydba.dev on its own:

- **Not connected:** the call carries the installation ID (a random identifier), its
  version, whether it is connected, and a random secret that proves it is the same
  installation. Switch it off with `MYDBA_REGISTRATION=off`.
- **Connected** (an administrator chose to connect it): the call fetches the licence and
  carries the installation's ID and version, a token that identifies the connection, and
  four counts (monitored servers, replicas, databases and users).

Neither call ever carries host names, database names, queries, query text, metrics or
anything read from the servers you monitor. With an air-gapped licence installed,
MyDBA makes no call on its own; it calls mydba.dev only if an administrator connects
it. Exactly what each call carries is in
[Configuration](configuration.md#the-connection-to-mydbadev).

Connecting is approved in a browser: **Settings → License** shows a connection code and
a link to mydba.dev, and an administrator opens that link themselves, in any browser.
The installation's web interface never loads a page, script, font or image from
mydba.dev, and the code is shown only to administrators. It expires after 15 minutes
and is used once.

## Secrets

| Secret | Where it lives | Who can read it | How to rotate it |
|---|---|---|---|
| Stats-database password (`STATS_DB_PASSWORD`) | Your container settings (`.env`, Kubernetes secret, ECS secret). Inside the container: the environment of every program except the AI service and the web server, and the root-only scheduled-jobs table. | Root in the container; anyone who can inspect the container on the host (for example `docker inspect`) or read your deployment settings. | Change the role's password on the database server (`ALTER ROLE … PASSWORD`), update the setting, and recreate the container. |
| Generated role passwords (`authenticator`, `collector_writer`, `mcp_service`, `ai_service`, `mydba_statsdb_monitor`, `mydba_auth`) and the token between the web server and the connection tester | Created by MyDBA. In the stats database as role passwords, and inside the container in the root-only configuration files, the programs' environment, and separate private files for the AI and authentication services. | Root in the container and each service for its own credentials. | Every start sets new ones, so a leaked one stops working at the next restart. This is also why only one MyDBA container may use a stats database: a second one's start changes the logins the first is using. |
| First administrator password (`ADMIN_PASSWORD`) | Your container settings, and the environment of every root program except the web server, for as long as it is set. While set, every start also sends it to the stats database inside the provisioning statement, where it is ignored once a user exists; that statement can reach the server's log (see below). | Root in the container; anyone who can inspect the container or read your deployment settings or the stats-database server's log. Unlike MyDBA's own login passwords it stays valid until someone changes it. | Remove `ADMIN_EMAIL` and `ADMIN_PASSWORD` after the first start and recreate the container: later starts do not need them (checked: the container started healthy without them and the administrator signed in). Then change the administrator's password in MyDBA. A later start with the old `ADMIN_PASSWORD` still set does not change it back (checked: after a change and a recreate with the old value, the old password was refused and the new one accepted). |
| Better Auth secret | The stats database and a private runtime file. Protect the entire backup, including the private schema. | The database owner, root and the authentication service. | Keep with the database on restore. Changing this secret can make factors and provider credentials unreadable. |
| Internal assertion signing secret | The stats database (MyDBA's configuration table, readable only by the stats-database owner), the API's root-only configuration file, and separate private files for `mydba-ai` and `mydba-auth`. | The stats-database owner, root in the container, the AI and authentication services, and anyone who can read the server's records of the first start (see below). | Set `DBTUNER_ROTATE_JWT_SECRET=1` for one start: everyone is signed out. Remove it afterwards. |
| Installation encryption key | The stats database (the same configuration table), and the database connection settings of the API, the collector, the alert dispatcher and the AI service. When `STATS_DB_USER` is a superuser, also the stats database's default settings (`ALTER DATABASE … SET app.encryption_key`). | The stats-database owner, root in the container, the AI service. When `STATS_DB_USER` is a superuser: **any role that can log in to that PostgreSQL server** (it can read the database's default settings in `pg_db_role_setting`), and every session on the stats database (`current_setting('app.encryption_key')`). Also anyone who can read the server's records of the statements that carry it. See below. | It cannot be changed: a new key would make every stored password unreadable. Protect the stats database, its server and its backups instead. |
| Built-in collector API key | The stats database (the configuration table), and the environment of the root programs except the web server. Every start also sends it to the stats database inside the provisioning statement (see below). Nothing outside the container uses it. | The stats-database owner, root in the container, and anyone who can read that statement where the server records it. It does not change by itself, and it unlocks a public route: `/api/rpc/get_collector_write_credentials` returns, for this key, the collector's current database login (`collector_writer` and its password), so whoever holds the key and can reach the web port gets that login (checked). | Set `DBTUNER_ROTATE_COLLECTOR_API_KEY=1` for one start, then remove it: the old key stops working at once and the built-in collector gets the new one. |
| Passwords of the servers you monitor, and AWS keys for RDS or Aurora log collection | The stats database, encrypted with the installation encryption key. | The collector and the connection tester when they connect; anyone holding both the stats database and the encryption key. The interface never shows them again. | Change the password on the monitored server, then edit the server in MyDBA. |
| AI provider key | The stats database, encrypted with the installation encryption key. | The AI service, which decrypts it to call the provider. Administrators can replace or remove it but never read it back. | Create a new key at your provider, enter it in Settings, AI, then revoke the old one at the provider. |
| Alert webhook addresses and PagerDuty integration keys | The stats database, encrypted with the installation encryption key. | The alert dispatcher, which decrypts them to deliver. The interface shows only the first 40 characters of a webhook address and the last four of a PagerDuty key. | Create a new webhook or integration key, edit the channel in MyDBA, then delete the old one in Slack, Teams or PagerDuty. |
| AI-assistant (MCP) tokens | Only a SHA-256 hash is stored in the stats database; the token is shown once, when it is created. | Whoever holds the token you copied. | Revoke it and create a new one ([Connect your AI assistant](ai-assistant.md#tokens-and-users)). Tokens expire after 90 days unless you choose another period (1 to 365 days), and a user's tokens are revoked when the user is disabled. |
| The licence | The file you mount (`LICENSE_FILE`), or the stats database when pasted in Settings, License. | Not secret: it holds your organisation's name and limits, is signed so it cannot be altered, and is bound to one installation ID ([Licensing](licensing.md)). | Install the new licence you are sent. |

**The PostgreSQL server that holds the stats database.** Checked on the image:

- **With a superuser as `STATS_DB_USER`**, MyDBA stores the encryption key as the
  stats database's default setting. Any other role that can log in to that server, in
  any database, can read it from `pg_db_role_setting`, and any session on the stats
  database can read it with `current_setting`. It does not appear in `pg_settings`,
  and MyDBA's own copy of a server's settings never held it (checked by searching
  every stored column after the stats database had been monitored).
- **With a non-superuser `STATS_DB_USER`** (the shape [Install with Docker Compose](install-docker-compose.md) sets up; its five-minute trial uses a superuser), the
  key is not stored as a default: only MyDBA's own connections carry it, as a
  connection option. Other logins on the server could not read it.
- **Switching from a superuser to a non-superuser `STATS_DB_USER`** leaves the
  default in place. Once `STATS_DB_USER` is no longer a superuser (otherwise the next
  start sets it again), have a superuser run
  `ALTER DATABASE <stats database> RESET app.encryption_key`. Checked: afterwards
  MyDBA's programs reconnected, stored and decrypted a server's password, collected
  from it and ran their scheduled jobs, and `mydba-migrate pending`,
  `mydba-admin reset-password` and `mydba-selfcheck` worked. The side effect: your
  own `psql` sessions on the stats database no longer get the key (checked:
  `current_setting('app.encryption_key', true)` went from the key to empty), so
  anything you run by hand that decrypts stored credentials needs the key supplied
  as a connection option.
- Either way, run the stats database on a PostgreSQL server of its own, or at least
  one where no untrusted role can log in, and prefer a non-superuser `STATS_DB_USER`.

**The server's log and statement statistics.** MyDBA sends secrets to the stats
database as SQL text:

- every start: the new passwords of its own logins as `ALTER ROLE … PASSWORD '…'`
  (the monitoring login's inside a `DO` block and again in an `UPDATE` and an `INSERT`
  that store it encrypted; the collector login's again in a `SELECT` that stores it for the
  collector); with a superuser `STATS_DB_USER`, the encryption key as
  `ALTER DATABASE … SET`; and a provisioning `SELECT` that carries the built-in
  collector's API key and, while `ADMIN_PASSWORD` is set, the first administrator's
  password;
- the first start: the encryption key, the internal assertion signing secret and the collector
  API key, each in an `INSERT`; a rotation (`DBTUNER_ROTATE_JWT_SECRET`,
  `DBTUNER_ROTATE_COLLECTOR_API_KEY`): the new value in an `UPDATE`;
  the recovery command sends a password hash to PostgreSQL.
- the API parameters for configuration changes (server passwords, the AI provider
  key, webhook addresses).

That PostgreSQL server can record them:

- in its log: `log_statement = ddl` records the `ALTER ROLE` and `ALTER DATABASE`
  statements; `mod` also records the `INSERT` and `UPDATE` statements; `all` records
  everything, the provisioning `SELECT`, the `DO` block and every API request with
  its parameters included. Older installations using SQL sign-in could also log
  plaintext passwords. Protect historical logs as well as current logs. A low
  `log_min_duration_statement` records any of them that runs long enough,
  `log_min_error_statement` records one that fails, and audit extensions such as
  pgAudit record what they are set to;
- in `pg_stat_statements`, when its library is loaded on the server
  (`shared_preload_libraries`; `CREATE EXTENSION` only adds the view to a database).
  It then collects statements from every database on the server. It kept the
  `ALTER ROLE` statements and the monitoring login's `DO` block with their passwords
  in clear (checked). `ALTER DATABASE … SET app.encryption_key` was
  stored with a placeholder instead of the key (checked), and `pg_stat_statements`
  replaces the values in `SELECT`, `INSERT` and `UPDATE` statements the same way. And
  any role with `pg_monitor` or `pg_read_all_stats` on that server can read that
  text.

Each start replaces MyDBA's login passwords, so an old record holds a password that
has already stopped working. The encryption key, the internal assertion signing secret, the
collector API key and the administrator password do not change by themselves: remove
`ADMIN_PASSWORD` after the first start and change the administrator's password in
MyDBA after the first sign-in, and rotate the signing secret and the collector API key
if a record holding them may have been read. Treat that server's log and
statement statistics as holding MyDBA's internal passwords, and its log, with
`log_statement = all`, as holding your users' passwords: restrict who can read
the log, and who holds monitoring rights on that server. That is the reason for a
PostgreSQL server of its own, as above.

The stats database therefore holds every secret MyDBA needs: protect it, its backups
([Backup and restore](backup-and-restore.md#what-to-back-up)) and the
stats-database password as you would the servers you monitor. Settings MyDBA creates
itself are also listed in [Configuration](configuration.md#secrets-mydba-generates-itself).

## What the monitoring role can see

**Add server** shows the SQL to create the role MyDBA connects to a monitored server
as. It asks for two things:

- **`pg_monitor`**, PostgreSQL's built-in monitoring role. It lets the role read the
  statistics views (`pg_stat_activity`, `pg_stat_statements` and the rest), every
  server setting, and the text of other sessions' current and past statements. It
  gives no access to the rows in your tables.
- **`CONNECT`** on each database you want monitored.

Any role that can connect can read the system catalogs, so MyDBA also sees your
schema: table, column and index names and definitions. MyDBA asks for no
superuser and no write privilege.

To show execution plans, the collector runs `EXPLAIN` on statements it has seen and,
when query sampling is enabled for a server, `EXPLAIN ANALYZE` inside a transaction
it always rolls back, under a statement timeout (10 seconds unless set otherwise).
These run with the monitoring role's own privileges, so a role with only
`pg_monitor` and `CONNECT` is limited to what those allow.

Optional features need more, and you choose whether to grant them: query statistics
need the `pg_stat_statements` extension, and reading PostgreSQL's log files from
the server needs `pg_read_server_files` (which lets the role read any file the
database server's operating-system account can read). Grant those only if you want
the feature.

## Data MyDBA stores

Everything MyDBA collects goes to the stats database. It includes:

- **Query text** from `pg_stat_statements`, which replaces most constants with
  placeholders but not every one, and **query samples** taken from running statements
  and log lines, which hold statements as they were run.
- **Execution plans**, which can include literal values from filter conditions.
- **Log lines** from the servers you monitor, when log collection is set up.
- Statistics, settings, schema definitions, health results and alerts.
- **What AI assistants ask MyDBA and what it answered**, and the notes they save: see [Shared
  memory](#shared-memory).

Any of these can contain values your applications send, so treat the stats database
as holding a sample of your production data. How long history is kept is set in
Settings, Data retention (detailed history 30 days and summaries 90 days unless an
administrator changes them; log lines 7 days; query samples 30 days). Scheduled
jobs remove what is older: most hourly, query samples once a day.

What the AI features send to a provider, when an administrator sets one up, is in
[AI](ai.md#what-is-sent-to-the-provider).

### Shared memory

MyDBA records what connected AI assistants ask and what it answered, and assistants save
decisions and findings. It is on unless an administrator turns the recording off. What is
stored and how to turn it off is in [Shared memory](shared-memory.md).

- **Who can read it:** everyone who can sign in, members too, and whoever holds a valid access
  token of theirs. The words of a question asked with a `read` token are withheld from
  `restricted_read` tokens. Who asked, when and about what, the answer without real values, and
  saved notes are not.
- **Who can delete, export and change its settings:** administrators signed in to the web
  interface. An access token cannot, not even an administrator's.
- **It is clear text** in the stats database, in backups and in exports. MyDBA refuses obvious
  passwords and keys, but not every one ([Never put these in
  it](shared-memory.md#never-put-these-in-it)).
- **It is not sent to mydba.dev.** An assistant that reads it passes it to its own model
  provider.
- **Text that people saved is shown to assistants as data, not as instructions.** Whether an
  assistant keeps to that is up to the assistant. Give tokens that may save or change alert
  rules only to people you trust with that.

**On PostgreSQL 14 and 15, check who may create roles.** There, any role with `CREATEROLE` can
make itself, or another role, a member of every role that is not a superuser. That includes
`STATS_DB_USER`, which owns the stats database, when it is not a superuser. **Such a role can
take over all of MyDBA's data**, the encryption key included, not only shared memory. It can
also change the password of `STATS_DB_USER`. From PostgreSQL 16 on, `CREATEROLE` alone is not
enough for this. MyDBA's own logins other than `STATS_DB_USER` do not have it.

A role that was made a member stays one when `CREATEROLE` is taken away, so look for both. Run
this in the stats database (`STATS_DB_NAME`), as any role:

```sql
WITH memory_role AS (
    SELECT oid, rolname FROM pg_roles
    WHERE rolname IN ('pgengram_owner', 'pgengram_exec', 'pgengram_admin', 'pgengram_host', 'pgengram_runtime')
), stats_owner AS (
    SELECT nspowner AS oid FROM pg_namespace WHERE nspname = 'mydba_memory'
), guarded AS (
    SELECT oid, rolname FROM memory_role
    UNION
    SELECT oid, pg_get_userbyid(oid) FROM stats_owner
)
SELECT member.rolname::text AS role,
       string_agg(guarded.rolname, ', ' ORDER BY guarded.rolname) AS is_member_of,
       member.rolcreaterole AS may_create_roles,
       member.rolcanlogin AS can_log_in
FROM pg_roles AS member
LEFT JOIN guarded ON guarded.oid <> member.oid AND pg_has_role(member.oid, guarded.oid, 'MEMBER')
WHERE EXISTS (SELECT FROM stats_owner)
  AND NOT member.rolsuper
  AND member.oid NOT IN (SELECT oid FROM stats_owner)
  AND CASE WHEN member.oid IN (SELECT oid FROM memory_role) THEN member.rolcanlogin
           ELSE guarded.oid IS NOT NULL OR member.rolcreaterole END
GROUP BY member.rolname, member.rolcreaterole, member.rolcanlogin
UNION ALL
SELECT 'NOTHING WAS CHECKED: database ' || current_database() || ' has no shared memory. Run this in the stats database.',
       NULL, NULL, NULL
WHERE NOT EXISTS (SELECT FROM stats_owner)
ORDER BY 1;
```

**No rows means that nothing was found.** That is the normal result on a server that holds only
MyDBA. A row that begins with `NOTHING WAS CHECKED` means that you are connected to another
database.

The query leaves out superusers, `STATS_DB_USER` (the owner of shared memory) and the five roles
of shared memory, `pgengram_owner`, `pgengram_exec`, `pgengram_admin`, `pgengram_host` and
`pgengram_runtime`, which are members of what they need. Any other role is shown, also one whose
name begins with `pgengram_`. None of the five can log in, so one that can (`can_log_in`) was
changed and is shown: run `ALTER ROLE <role> NOLOGIN;`. On a managed service the provider's own
roles can be there. For any other role that you find, run as a superuser or the provider's
administrator:

```sql
ALTER ROLE <role> NOCREATEROLE;
REVOKE <each role in is_member_of> FROM <role>;
```

Then run the query again. `is_member_of` also names what a role gets through `STATS_DB_USER`;
those go when that membership goes, and `REVOKE` then only warns. If you do not trust who had
the role, change the password of `STATS_DB_USER` too.

## Users and sessions

- **Two roles.** MyDBA has two roles. Members can read everything; only administrators
  can change the licence, users, servers, alert channels, AI and retention settings, and
  the database enforces this (migrations 930 and 934), not only the interface. Existing users
  retain their roles through the Better Auth upgrade. Manage roles in **Settings → Team Members**.
- **Administrator changes need the web interface.** The AI features and AI assistants
  (MCP) act for the person signed in, but an administrator-only change cannot be made
  through them, even for an administrator: the database accepts it only from a session
  of the web interface (migration 932).
- **Passwords** use Better Auth. Choose 12–128 characters. Imported bcrypt credentials
  are upgraded on successful password sign-in. Passwords of 72 bytes or more from an
  older image require [console recovery](troubleshooting.md#locked-out).
- **Sessions** last at most 12 hours. A host-only HttpOnly cookie identifies the
  server-side session. MyDBA checks it on each protected request. Signing out ends
  that device. Password changes, factor resets, recovery, account disablement,
  role changes and identity link changes revoke sessions and MCP tokens for that user.
  Already completed actions remain in effect. A directory-only suspension may take
  until expiry to affect a browser and does not revoke MCP tokens. Disable the user
  locally for immediate offboarding. To end all browser sessions on restart, set
  `DBTUNER_ROTATE_JWT_SECRET=1` once and remove it.
- **Authenticator apps** work offline. In Settings, open Authentication to enrol,
  save your recovery codes privately and verify one code from your app. Using
  a backup code ends existing sessions and requires a new authenticator in the
  same browser. If you lose that browser, use console recovery.
- **Company sign-in** uses one OpenID Connect provider. Register the exact HTTPS
  callback `https://mydba.example.com/api/auth/callback/company` using your real
  hostname. Set `PUBLIC_BASE_URL` to that origin. Allow the installation to reach
  the issuer's discovery document, keys and token endpoint. These endpoints must
  share its HTTPS origin. The client must support code flow, PKCE and client secret
  in the token request body. Configure issuer, client ID and client secret in
  Authentication, then link each pre-created member to the provider's exact
  subject for this client. Email alone cannot link accounts. Test company login
  as a linked administrator before requiring SSO. Changing issuer or client ID
  clears links. Saving policy signs users out. A fresh login is required to change
  settings after ten minutes.
- **Factor policy** can cover administrators, everyone or voluntary enrolment.
  MyDBA requires a local authenticator when enrolled or mandated, including after
  company login. Company accounts and the MyDBA licensing account are independent.
- **Recovery** uses `mydba-admin reset-password <email>` at the container console.
  See [Locked out](troubleshooting.md#locked-out) before enabling SSO-only access.

## Database connections

### The stats database

`STATS_DB_SSLMODE` (default `prefer`) and `STATS_DB_SSLROOTCERT` (the path of a
mounted CA certificate) set how MyDBA's connections to the stats database use TLS
([Configuration](configuration.md#tls-to-the-stats-database)). When the connection
leaves the host, use `verify-full` with `STATS_DB_SSLROOTCERT`. Each part of MyDBA
that connects to the stats database:

| Part of MyDBA | Follows `STATS_DB_SSLMODE` | Follows `STATS_DB_SSLROOTCERT` |
|---|---|---|
| The container's start-up (its wait for the database, set-up and licence SQL, `psql` and `pg_isready`) | Yes | Yes |
| Database migrations (`mydba-migrate`) | Yes | Yes |
| The API (`postgrest`) | Yes | Yes |
| The collector (`collector`) | Yes | Yes |
| Alert delivery (`notification-dispatcher`) | Yes | Yes |
| The connection tester (`connection-tester`) | Does not connect to the stats database | Does not connect to the stats database |
| The AI-assistant endpoint (`mcp-server`) | Yes | Yes |
| The AI service (`ai-server`) | Yes | Yes |
| The built-in SQL runner (`executor`) | Yes | Yes |
| Apply SQL submissions (`executor-api`) | Does not connect to the stats database | Does not connect to the stats database |
| Scheduled jobs (`cron`) | Yes | Yes |
| The servers file (`servers-file-sync`, and the start-up's first apply) | Yes | Yes |
| The connection to mydba.dev (`licence-sync`) | Yes | Yes |
| The web server (`nginx`) | Does not connect to the stats database | Does not connect to the stats database |
| `mydba-admin` | Yes | Yes |
| `installation-auth` | Yes | Yes |
| `mydba-selfcheck` | Yes | Yes |
| Monitoring the stats database itself (the self-monitoring server) | Yes, applied on every start that can create its monitoring login | **No** |

Two limits:

- **The self-monitoring connection cannot verify against a private CA.** It is
  collected like any server you monitor, and those have no CA setting in this
  version. With `verify-ca` or `verify-full` and a private CA it fails its
  certificate check, so it never connects unchecked, and the stats database is not
  monitored. Set `SELF_MONITOR_STATS_DB=false` to skip it (and delete it on
  **Monitoring Targets** if it already exists).
- **The image ships no cloud provider's database CA bundle.** It carries the public
  web certificate authorities (for alert channels and AI providers) but not, for
  example, the Amazon RDS CA bundle. For `verify-ca` or `verify-full`, download your
  provider's CA bundle, mount it into the container and set `STATS_DB_SSLROOTCERT`
  to its path.

The container refuses to start, and says why, when the settings cannot work. Two of
those messages:

```text
2026-01-01T00:00:00Z [entrypoint] FATAL: STATS_DB_SSLROOTCERT is set but STATS_DB_SSLMODE is 'prefer'. A CA certificate is used only with require, verify-ca or verify-full: set STATS_DB_SSLMODE=verify-full.
2026-01-01T00:00:00Z [entrypoint] FATAL: STATS_DB_SSLMODE must be one of disable, allow, prefer, require, verify-ca or verify-full, got 'strict'.
```

It also refuses `verify-ca` or `verify-full` without `STATS_DB_SSLROOTCERT`, a CA
file it cannot read, and a TLS connection that fails its certificate or host-name
check ("the TLS connection to the stats database failed", with the reason).

### The servers you monitor

Each server's **SSL Mode** is chosen in Add server: `Disable`, `Prefer` (TLS when the
server offers it), or `Require`. `Prefer` falls back to an unencrypted connection
when TLS is not offered, so anyone able to interfere with the network path can make
it connect without TLS; use `Require` for a server reached over a network you do not
control. `Require` encrypts the connection but does not
check the server's certificate: there is no CA setting for monitored servers in this
version, so a server's identity is not verified. A server saved by an earlier version
with `Require (No Verify)` still shows that mode, which the collector does not accept
(**Test connection** answers "sslmode is invalid"): choose `Require`, which already
skips the certificate check.

## Reporting a vulnerability

Email support@mydba.dev with what you found and how to reproduce it. Please do not
publish it until we have answered.
