# Configuration

Every setting MyDBA reads from its environment: what each one does, its default, and
whether changing it needs a restart.

With Docker Compose the settings live in the `.env` file next to `compose.yml`
([Install with Docker Compose](install-docker-compose.md)); on Kubernetes in the
manifests' `config.env` and Secret, or the Helm chart's values
([Install on Kubernetes](install-kubernetes.md)); on Amazon ECS they are the
container's environment. Settings made in the web interface (alert
channels, AI, users, how long history is kept) are stored in the stats database and
are not listed here.

"Takes effect" says when a new value is used. MyDBA reads its environment when the
container starts, so nearly every change needs the container to be **recreated**, not
only restarted: with Compose, `docker compose up -d` after editing `.env`
([Changing a setting](#changing-a-setting)).

## Required

MyDBA does not start without these.

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `STATS_DB_HOST` | none | Host name or address of the PostgreSQL server holding the stats database, as the container sees it. | Recreate |
| `STATS_DB_NAME` | none | The stats database. It must hold nothing but MyDBA's data ([Requirements](requirements.md#stats-database)). | Recreate |
| `STATS_DB_USER` | none | The role MyDBA connects as: it owns the stats database and has CREATEROLE. | Recreate |
| `STATS_DB_PASSWORD` | none | That role's password. | Recreate |

## First start only

Read only while the stats database has no user yet, which is the first start.

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `ADMIN_EMAIL` | none | The first administrator's email address, used to sign in. | First start only; ignored once a user exists |
| `ADMIN_PASSWORD` | none | The first administrator's password, at least 12 characters and fewer than 72 bytes. Used once, on first start: remove it from your settings after you have signed in. A restart never resets a password. | First start only; ignored once a user exists |

## Optional

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `STATS_DB_PORT` | `5432` | Port of the stats database server. | Recreate |
| `STATS_DB_SSLMODE` | `prefer` | How MyDBA's connections to the stats database use TLS: `disable`, `allow`, `prefer`, `require`, `verify-ca` or `verify-full`, as in PostgreSQL. When the connection leaves the host, use `verify-full` with `STATS_DB_SSLROOTCERT`: TLS, the server's certificate checked against your CA, and its host name checked against `STATS_DB_HOST`. `require` encrypts without checking who answers. See [TLS to the stats database](#tls-to-the-stats-database). | Recreate |
| `STATS_DB_SSLROOTCERT` | none | Path, inside the container, of the CA certificate (PEM) that signed the stats database server's certificate. Mount the file, readable by every user in the container (it is a public certificate: `chmod 644`). Needed for `verify-ca` and `verify-full`; with `require` it makes MyDBA check the certificate chain as `verify-ca` does; not allowed with `disable`, `allow` or `prefer`. | Recreate |
| `PUBLIC_BASE_URL` | `http://127.0.0.1:8080` (`https://` with `TLS_CERT_FILE`) | The address your users type to reach MyDBA, for example `https://mydba.example.com`. Required outside loopback. Set the exact HTTPS origin, including a nonstandard port, without a path. Better Auth checks this origin on browser writes. MyDBA builds the links it gives AI assistants from it and refuses browser requests to its AI-assistant endpoint that come from another address ([AI](ai.md#connect-your-ai-assistant-mcp)). | Recreate |
| `ORGANIZATION_NAME` | `MyDBA` | The name shown in the header, given to the organization MyDBA creates on its first start. | First start only |
| `LICENSE_FILE` | none | Path, inside the container, of a licence file you mount. Without it MyDBA uses the licence installed in Settings, License, or, with none, monitors one database on one server ([Licensing](licensing.md#installing-a-licence)). | Recreate |
| `TLS_CERT_FILE` | none | Path, inside the container, of a PEM certificate you mount. With `TLS_KEY_FILE`, the container serves HTTPS on its port instead of HTTP. Set both or neither: one without the other stops the container. | Recreate |
| `TLS_KEY_FILE` | none | Path, inside the container, of the certificate's private key. | Recreate |
| `MYDBA_ADOPT_EXISTING_ROLES` | `false` | MyDBA's roles (`authenticator`, `web_anon`, `collector_writer` and the others listed in [Requirements](requirements.md#stats-database)) are shared by every database on the PostgreSQL server. When one of them already exists, the first start stops and names them, instead of taking them over and breaking whatever uses them. `true` lets the first start take them over (it sets their passwords and memberships). Set it only when the roles are MyDBA's own: left on the server by a MyDBA installation you removed, or for the preparation start of a restore ([Backup and restore](backup-and-restore.md#restoring)). Never set it for a server that hosts another MyDBA installation or other software using these names. Anything but `true` or `false` stops the container. The auth login must also pass the [reinstall checks](backup-and-restore.md). | First start only; ignored once the stats database is a MyDBA installation |
| `MYDBA_SERVERS_FILE` | none | Path, inside the container, of a servers file you mount: the servers and databases MyDBA monitors, kept in a file instead of added in the web interface. Set, the start applies it (step 9) and the container re-reads it every minute; servers and databases can then not be added, changed or removed in the web interface. On the first start with the setting a missing, empty or invalid file stops the container; on a later start the last applied configuration stays in effect and `mydba-selfcheck` reports the problem (check `servers_file`). Check a file before deploying it with `mydba-admin servers check FILE` ([Troubleshooting](troubleshooting.md#checking-a-servers-file)). Removing the setting returns server management to the web interface and keeps the servers the file added. The whole story, the file format and passwords are in [Manage servers from a file](servers-file.md). | Recreate |
| `MYDBA_REGISTRATION` | `on` | `on` lets an installation that is not connected to mydba.dev register itself once a day; `off` stops it, so an unconnected installation makes no call to mydba.dev at all. Any other value is treated as `off` and logged. A connected installation keeps refreshing its licence whatever this says. With an air-gapped licence installed no call is made on its own, whatever this says; mydba.dev is called only if an administrator connects the installation. See [The connection to mydba.dev](#the-connection-to-mydbadev). | Recreate |
| `MYDBA_LICENCE_SERVICE_URL` | Set by the image | Shipyard releases use `https://mydba.dev/api/licence` for registration, connection and refresh. Older builds may use `https://api.mydba.dev/api/licence`. Keep the service URL supplied with your image. Each service issues licences for a specific signing key. | Recreate |
| `SELF_MONITOR_STATS_DB` | `true` | `true` registers the stats database as a server MyDBA monitors (it does not count towards a licence's server limit). `false` skips it. | Recreate |
| `PORT` | `8080` | The port the web server listens on inside the container. The Compose file and the guides expect 8080: change the container side of your port mapping too if you change it. | Recreate |
| `DBTUNER_ROTATE_JWT_SECRET` | none | `1` makes the next start replace the secret that signs sign-in sessions, which signs everyone out. Remove it after one start, or every start does it again. | Recreate, once |
| `DBTUNER_ROTATE_COLLECTOR_API_KEY` | none | `1` makes the next start give the built-in collector a new API key. Nothing outside the container uses this key. Remove it after one start. | Recreate, once |
| `MCP_RATE_LIMIT` | `600` | How many AI-assistant tool calls the installation answers in each `MCP_RATE_WINDOW`. | Recreate |
| `MCP_RATE_WINDOW` | `10m` | The window for `MCP_RATE_LIMIT`, as a duration such as `10m` or `1h`. | Recreate |
| `MCP_DB_MAX_CONNS` | `10` | The most AI-assistant tool calls run at the same time (database connections the AI-assistant endpoint opens). | Recreate |
| `NODE_EXTRA_CA_CERTS` | none | Path, inside the container, of a PEM file of extra certificate authorities the AI service trusts, for an AI endpoint behind a private certificate authority. Mount the file too. | Recreate |
| `DBTUNER_MONITORED_STATEMENT_TIMEOUT_SECONDS` | `60` | The longest, in whole seconds, any statement the collector runs on a server you monitor may take before PostgreSQL cancels it. `1` to `3600`; `0` or anything else is ignored with a warning in the log, so the limit can be changed but not turned off. A tighter limit set on the monitoring role or its database still wins. | Recreate |
| `DBTUNER_MONITORED_LOCK_TIMEOUT_SECONDS` | `5` | The longest, in whole seconds, the collector waits for a lock on a server you monitor before giving up. `1` to `3600`; `0` or anything else is ignored with a warning in the log. | Recreate |

### The connection to mydba.dev

A program in the container, `licence-sync`, is the only part of MyDBA that calls
mydba.dev, always over HTTPS to `MYDBA_LICENCE_SERVICE_URL`, and it never follows a
redirect. An installation that is not connected registers once a day (the first time
a few minutes after the container starts), sending exactly four things: its
installation ID (a random identifier made on the first start), the image version, the
fact that it is not connected, and a random secret it made for itself. When an
administrator connects the installation (Settings, License, **Connect**), it sends the
installation ID and that secret to get a connection code, then checks every few
seconds whether the code was approved; each check names the code by a random poll
secret in the address it asks. Once approved, mydba.dev gives the installation a
random installation token, which it sends as a bearer token with every licence refresh
and with **Disconnect**. While connected it refreshes its licence once a day (and when
an administrator presses **Check now**), sending the installation ID, the image
version and four counts: monitored primary servers, replicas, databases and active
users. **Disconnect** sends the installation ID. It never sends a host name, a
database name, a query or its text, metrics, anything read from the servers you
monitor, an e-mail address, a password or its licence. Set
`MYDBA_REGISTRATION=off` and recreate the container to stop the daily registration.
With an air-gapped licence installed, whatever its state, MyDBA makes no call on its
own. Even a connected installation pauses refresh while the air-gapped file
is mounted. Explicit connection and disconnection requests still work.
An unreadable or unverifiable mounted file also pauses automatic calls.
If mydba.dev
cannot be reached, collection carries on, the licence in use is kept, and the
container log has a line saying why with what to check. Behind a proxy, set
`HTTPS_PROXY`.

### No longer read

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `AI_API_KEY`, `AI_PROVIDER` | none | No longer used, and ignored: AI is set up in Settings, AI ([AI](ai.md#setting-it-up)). When either is set, the container says so once in its log and removes them from the environment of everything it starts. | Never |

### TLS to the stats database

`STATS_DB_SSLMODE` and `STATS_DB_SSLROOTCERT` apply to every connection MyDBA opens to
the stats database:

| Part of MyDBA | Follows `STATS_DB_SSLMODE` and `STATS_DB_SSLROOTCERT` |
|---|---|
| Start-up checks and set-up (the container's own SQL, its wait for the database) | Yes |
| Database migrations (`mydba-migrate`) | Yes |
| The API (PostgREST) | Yes |
| The collector's and alert delivery's connections to the stats database | Yes |
| The AI service | Yes |
| The AI-assistant endpoint (MCP server) | Yes |
| Scheduled jobs | Yes |
| `mydba-selfcheck` and `mydba-admin` | Yes |
| Monitoring the stats database itself | `STATS_DB_SSLMODE` and the host, port and database are applied on every start on which MyDBA can create its monitoring login ([Requirements](requirements.md#stats-database)); on a start that skips it, the entry keeps its earlier settings. `STATS_DB_SSLROOTCERT` is not: servers you monitor have no CA setting in this version, so with `verify-ca` or `verify-full` and a private CA this connection fails its certificate check (it never connects unchecked). To skip it, set `SELF_MONITOR_STATS_DB=false` and, if it already exists, delete it on **Monitoring Targets**. |

Tested with a stats database whose certificate is signed by a private CA. With
`verify-full` and the right CA, MyDBA started healthy and every part above
connected with TLS. With the wrong CA, or with `STATS_DB_HOST` set to a name that is
not in the server's certificate, the container stopped at start-up with "the TLS
connection to the stats database failed" and the reason, and no part of MyDBA
connected. Giving the running container the wrong CA and restarting each part made
each one refuse to connect, migrations and scheduled jobs included.

The container also refuses to start, saying what to change, when `STATS_DB_SSLMODE`
is `verify-ca` or `verify-full` without `STATS_DB_SSLROOTCERT`, when
`STATS_DB_SSLROOTCERT` is set with `disable`, `allow` or `prefer`, when the file is
not readable, and with `require` against a server that does not offer TLS.

## Read by the AWS and proxy libraries

MyDBA's own code does not read these; the libraries it uses do. Set them only for
the feature named.

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `AWS_REGION` | none | The AWS SDK's default region, for collecting an RDS or Aurora server's logs and metrics. | Recreate |
| `AWS_DEFAULT_REGION` | none | The same, older spelling. | Recreate |
| `AWS_ACCESS_KEY_ID` | none | An access key for RDS and CloudWatch, when the container has no role. Prefer a role: an EC2 instance profile, an ECS task role or an EKS service-account role. | Recreate |
| `AWS_SECRET_ACCESS_KEY` | none | The secret for `AWS_ACCESS_KEY_ID`. | Recreate |
| `AWS_SESSION_TOKEN` | none | A session token for temporary credentials. | Recreate |
| `AWS_ROLE_ARN` | none | The role to assume with a web identity token (set by EKS for a service-account role). | Recreate |
| `AWS_WEB_IDENTITY_TOKEN_FILE` | none | The web identity token file (set by EKS for a service-account role). | Recreate |
| `AWS_CONTAINER_CREDENTIALS_RELATIVE_URI` | none | Where an ECS task's role credentials come from (set by ECS). | Recreate |
| `AWS_CONTAINER_CREDENTIALS_FULL_URI` | none | A container credentials endpoint (set by EKS Pod Identity). | Recreate |
| `AWS_CONTAINER_AUTHORIZATION_TOKEN` | none | The token for that endpoint. | Recreate |
| `AWS_CONTAINER_AUTHORIZATION_TOKEN_FILE` | none | A file holding that token (set by EKS Pod Identity). | Recreate |
| `HTTPS_PROXY` | none | A proxy for alert delivery to `https://` addresses (Slack, Microsoft Teams, PagerDuty) and for the connection to mydba.dev. | Recreate |
| `HTTP_PROXY` | none | A proxy for alert delivery to plain `http://` addresses. | Recreate |
| `NO_PROXY` | none | Comma-separated hosts reached directly, not through the proxy. | Recreate |
| `https_proxy` | none | Lower-case spelling of `HTTPS_PROXY`, also honoured. | Recreate |
| `http_proxy` | none | Lower-case spelling of `HTTP_PROXY`, also honoured. | Recreate |
| `no_proxy` | none | Lower-case spelling of `NO_PROXY`, also honoured. | Recreate |

The stats database and the servers you monitor are reached over the PostgreSQL
protocol and never through a proxy. The AI service does not use a proxy in this
version: the AI provider must be reachable directly
([Using a proxy](security.md#using-a-proxy)).

## Docker Compose file variables

Read by Docker Compose to fill in the Compose files. MyDBA does not read them.

| Variable | Default | What it does | Takes effect |
|---|---|---|---|
| `MYDBA_IMAGE` | none | The MyDBA image with its version, for example `ghcr.io/philmcc/mydba:1.7.0`. Change it to upgrade ([Upgrading](upgrading.md#steps)). | `docker compose up -d` |
| `MYDBA_PORT` | `8080` | The port on the container host's loopback address (127.0.0.1) where MyDBA answers. | `docker compose up -d` |
| `MYDBA_EVAL_POSTGRES_IMAGE` | `postgres:18` | In `compose.eval.yml` only: the PostgreSQL image of the trial's stats database. | `docker compose up -d` |

## Secrets MyDBA generates itself

You never set these. MyDBA creates them and keeps them in the stats database, in
its own configuration table, so a backup of the stats database holds them and a
restored database brings them back ([Backup and restore](backup-and-restore.md#what-to-back-up)).

| Secret | Created | Changed |
|---|---|---|
| The encryption key for stored passwords (servers you monitor, alert channels, the AI provider key, AWS keys) | On the first start | Never. A new key would make every stored password unreadable. |
| The secret that signs sign-in sessions | On the first start | With `DBTUNER_ROTATE_JWT_SECRET=1`, which signs everyone out. |
| The built-in collector's API key | On the first start | With `DBTUNER_ROTATE_COLLECTOR_API_KEY=1`. |
| Passwords of the roles MyDBA's own programs log in as (`authenticator`, `collector_writer`, `mcp_service`, `ai_service`, `mydba_statsdb_monitor`) | On every start | On every start, so a leaked one stops working at the next restart. |
| The token between the web server and the connection tester | On every start | On every start. |

See also [Secrets](security.md#secrets).

## Changing a setting

1. Edit the value: in `.env` with Docker Compose, or the container's environment on
   Kubernetes or ECS.
2. Recreate the container so it starts with the new environment. With Docker
   Compose, from the directory holding `compose.yml`:

   ```bash manual
   docker compose up -d --wait
   ```

   `docker compose restart` is not enough: it restarts the same container with the
   environment it already had.
3. Check that MyDBA is healthy:

   ```bash manual
   docker compose exec mydba mydba-selfcheck | jq .healthy
   ```

Recreating the container keeps everything MyDBA stores: it is in the stats database
and in the `mydba-collector-state` volume.
