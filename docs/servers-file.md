# Manage servers from a file

Keep the list of PostgreSQL servers MyDBA monitors in a file in your own Git repository,
and let MyDBA follow it. You change the file and redeploy; you do not click through the
web interface. It also lets you tell an AI assistant "start monitoring all my databases
with MyDBA" and have it edit one file.

## What this is

You write a YAML file, the servers file, and mount it into the container. You set
`MYDBA_SERVERS_FILE` to its path inside the container, for example
`/etc/mydba/servers.yaml`. MyDBA reads the file when it starts and again every minute.
It adds, updates and archives servers and databases so that they match the file.

To apply a change, edit the file and redeploy. On each platform below the redeploy
recreates or restarts the container, because the file is mounted as a single file and a
running container does not see a replaced copy. If your own mount does let an edit reach
the running container, the next pass picks it up within a minute without a restart.

The file decides **which servers and databases are monitored, and how MyDBA connects to
them**. Everything about *how* they are monitored stays in the web interface: alert
rules, thresholds, the cloud provider and its log settings, history length.

The file never holds a password. A password is the name of an environment variable
(`${NAME}`) or the path of a mounted secret file. A literal password is refused.

## The two modes

An installation is in one mode at a time.

| | No servers file (the default) | `MYDBA_SERVERS_FILE` set |
|---|---|---|
| Who manages servers and databases | You, in the web interface | The file, and only the file |
| Add, edit, delete or archive a server in the web interface | Available | Not available: the controls are gone and the page explains why |
| Changing servers through the API | Allowed for administrators | Refused with the message `Databases on this installation are managed by the config file <path>. Edit that file and redeploy.` |
| Switch a database's monitoring on or off | Available | Not available: the file decides which databases are monitored |
| Alert rules, thresholds, cloud provider and log settings | Available | Still available |

If `MYDBA_SERVERS_FILE` is set and the file is missing, MyDBA does not quietly go back to
the web interface. See [When something goes wrong](#when-something-goes-wrong).

## Turn it on

1. Write the file ([The file](#the-file); start from the annotated
   `deploy/servers-file/servers.example.yaml`).
2. Check it ([Check a file before you deploy it](#check-a-file-before-you-deploy-it)).
3. Mount it and set `MYDBA_SERVERS_FILE`, as below.
4. Install a licence if you have not ([Licences](#licences-and-waiting-for-licence)).

**Docker Compose.** Uncomment the `servers.yaml` line under `volumes:` in `compose.yml`
(and one line for each secret file the file names), and set `MYDBA_SERVERS_FILE` in
`.env`:

In `.env`:

```text
MYDBA_SERVERS_FILE=/etc/mydba/servers.yaml
```

In `compose.yml`, under `volumes:` (the file is mounted as one file, so an editor or
`git` that replaces it leaves the container on the old copy: always recreate the
container after a change):

```yaml
      - ./servers.yaml:/etc/mydba/servers.yaml:ro
```

Then:

```bash manual
docker compose up -d --force-recreate mydba
```

**Kubernetes with Helm.** Put the file in `serversFile.content` in your values. The
chart makes a ConfigMap, mounts it read-only at `/etc/mydba/servers.yaml` and sets
`MYDBA_SERVERS_FILE` for you:

```yaml
serversFile:
  content: |
    servers:
      - slug: orders-prod
        host: orders.db.internal
        username: mydba_collector
        password: ${ORDERS_MONITOR_PASSWORD}
        databases: all
extraEnv:
  - name: ORDERS_MONITOR_PASSWORD
    valueFrom:
      secretKeyRef:
        name: orders-monitor
        key: password
```

A change to `serversFile.content` replaces the pod on `helm upgrade`. Leave `content`
empty and the chart renders exactly what it did before.

**Kubernetes with plain manifests.** Create a ConfigMap from the file, uncomment the
`servers-file` mount and volume in `deployment.yaml`, set `MYDBA_SERVERS_FILE` in
`config.env`, and restart the Deployment after each change (a ConfigMap mounted as a
single file does not refresh by itself):

```bash manual
kubectl -n "$MYDBA_NAMESPACE" create configmap mydba-servers-file \
  --from-file=servers.yaml=./servers.yaml --dry-run=client -o yaml | kubectl -n "$MYDBA_NAMESPACE" apply -f -
kubectl -n "$MYDBA_NAMESPACE" rollout restart deployment/mydba
```

**Amazon ECS.** The CloudFormation template does not change. Put each password in
Secrets Manager and list it under `secrets` in the task definition, so that it reaches
the container as an environment variable, then name that variable in the file as
`${NAME}`. How the file itself reaches the container is your choice: bake it into your
own image layer, or mount it from an EFS volume. Set `MYDBA_SERVERS_FILE` to where it
lands.

## The file

The top level has one key, `servers`: a list, one entry per PostgreSQL server (one host
and port). The order matters for licences ([Licences](#licences-and-waiting-for-licence)).

### Keys of a server entry

| Key | Required | What it is |
|---|---|---|
| `slug` | yes | The entry's permanent name: 3 to 64 lowercase letters, digits and dashes (`orders-prod`). MyDBA tells entries apart by slug. Change the host, port, name or login later and the history is kept; a new slug is a new server. |
| `name` | no | The name of the database connection shown in the interface. Defaults to the slug. It does not name the server (PostgreSQL instance) or its cluster: an administrator names those in the interface ([Name your clusters and servers](first-steps.md#name-your-clusters-and-servers)). |
| `host` | yes | DNS name or IP address, as the container sees it. Each host and port may appear once in the file. Give the address of one PostgreSQL instance, not an Aurora cluster, reader or custom endpoint or an RDS Proxy ([Amazon RDS and Aurora](#amazon-rds-and-aurora)). |
| `port` | no | Default `5432`. |
| `ssl_mode` | no | `disable`, `allow`, `prefer`, `require`, `verify-ca` or `verify-full`. Default `require`. |
| `username` | yes | The monitoring login for the server. [Add your first server](first-steps.md#add-your-first-server) has the SQL that creates it. |
| `password` | one of the two | `${ENV_VAR}`, exactly that form, with the name in upper-case letters, digits and underscores (`${orders_pw}` is refused). A literal value is refused. |
| `password_file` | one of the two | Path, inside the container, of a file holding the password. A trailing newline is ignored. |
| `database` | no | The database the server's own entry connects to. Default `postgres`. A server's own database is never rewritten once it exists: if you change `database` later, or take over a server whose stored database differs, MyDBA keeps the stored one with its history and monitors the file's database as one more database of the server (`check` says "keeps its stored database"). |
| `databases` | no | Which databases to monitor: the word `all`, or a list ([Databases](#databases)). Left out, only `database` is monitored. |
| `aws` | no | Amazon RDS or Aurora settings: the cloud provider and log collection ([Amazon RDS and Aurora](#amazon-rds-and-aurora)). |
| `exclude` | no | With `databases: all` only: database names to leave out. Do not also give an excluded database an entry under `logins`: the check passes but the apply refuses it. |
| `logins` | no | With `databases: all` only: a different login for named databases ([Databases](#databases)). |
| `write_username`, `write_password` or `write_password_file` | no | A second login with write permission, used only by the built-in SQL runner for changes you approve ([Security](security.md)). Same password rules. |

A username and its password always come as a pair. A secret that resolves to an empty
value is refused. The text `REPLACE_ME` is refused, so a template you forgot to fill in
cannot be applied.

### Databases

- `databases: all` monitors every database on the server, including ones created later,
  with the server's login. System and template databases are skipped. List a name under
  `exclude` to leave it out.
- A list monitors exactly the named databases.
- Left out, only the server's own database (`database`, default `postgres`) is monitored.

### Keys of a database entry

A list item under `databases`, and an entry under `logins` (which is keyed by the
database name instead of having `name`), take these keys. All are optional except `name`
on a list item. Left out, the database uses the server's login.

| Key | What it is |
|---|---|
| `name` | The database name (list items only). |
| `username` | A login for this database. Comes with `password` or `password_file`. |
| `password` or `password_file` | As on the server. |
| `write_username` with `write_password` or `write_password_file` | A write login for this database, used only by the built-in SQL runner. |

### Different logins for different databases

Databases on one server often need different logins. Give a database its own
`username` and password. With a list, put them on the list item. With `all`, use
`logins`, keyed by database name:

```yaml
servers:
  - slug: shared-pg
    host: shared.db.internal
    username: mydba_collector
    password: ${SHARED_PG_MONITOR_PASSWORD}
    databases:
      - name: app                     # uses the server's login
      - name: billing                 # its own login
        username: billing_monitor
        password_file: /run/secrets/billing-monitor

  - slug: orders-prod
    host: orders.db.internal
    username: mydba_collector
    password_file: /run/secrets/orders-monitor
    databases: all                    # every database, with the server's login...
    exclude:
      - scratch
    logins:                           # ...except this one
      reporting:
        username: reporting_monitor
        password_file: /run/secrets/orders-reporting-monitor
```

A database whose login cannot connect shows its usual connection error, as a database
added in the web interface would. A database you gave its own login keeps it; one you
did not uses the server's.

### Amazon RDS and Aurora

**One entry per instance.** Give each entry the address of one PostgreSQL instance: on
Amazon RDS the instance endpoint (`billing.abc123.eu-west-2.rds.amazonaws.com`), on Aurora
each instance's own endpoint, the writer and every reader you want to watch. Do not use the
cluster endpoint (`cluster-`), the reader endpoint (`cluster-ro-`), a custom endpoint
(`cluster-custom-`) or an RDS Proxy: each of them sends you to a different instance over
time, so one entry would mix the history of several instances. `servers check` warns about
such an address, and the file can still be applied.

- List the writer first, then the readers. Servers are admitted to the licence in file
  order ([Licences](#licences-and-waiting-for-licence)).
- **Each instance is one server on the licence.** An Aurora cluster with a writer and two
  readers is three servers.
- The readers can use the writer's login: the monitoring user is replicated to them.
  Give each reader the same `username` and password.

**The `aws` block.** An entry may carry an `aws` block. It sets the server's cloud provider
and turns on log collection from Amazon RDS (slow queries, errors and lock waits from the
PostgreSQL log). The keys are all optional, so `aws: {}` is enough for an RDS instance:

| Key | What it is |
|---|---|
| `provider` | `rds` or `aurora`. Default `aurora` when there is a cluster identifier, otherwise `rds`. |
| `region` | The AWS region, such as `eu-west-2`. Default: read from an RDS host name. Required when the host is not an RDS name. |
| `instance_identifier` | The DB instance identifier, the first part of an instance endpoint. Default: read from the host. |
| `cluster_identifier` | Aurora only: the DB cluster identifier. Default: read from a cluster host name, otherwise none. Entries with the same `cluster_identifier` are one cluster on the **Topology** page ([Replicas and clusters](#replicas-and-clusters)). |
| `log_collection` | `true` or `false`. Default `true`. |
| `credentials` | `iam_role`, the only value and the default. Logs and CloudWatch metrics are read with the AWS credentials the MyDBA container already has (task role, instance profile or IRSA). No access key is ever stored. |

```yaml
servers:
  - slug: billing-rds
    host: billing.abc123.eu-west-2.rds.amazonaws.com
    username: mydba_collector
    password: ${BILLING_RDS_MONITOR_PASSWORD}
    aws: {}                               # RDS, eu-west-2, instance billing, logs on

  - slug: ledger-aurora-writer
    host: ledger-1.abc123.eu-west-2.rds.amazonaws.com
    username: mydba_collector
    password: ${LEDGER_MONITOR_PASSWORD}
    aws:
      provider: aurora
      cluster_identifier: ledger-cluster

  - slug: ledger-aurora-reader
    host: ledger-2.abc123.eu-west-2.rds.amazonaws.com
    username: mydba_collector
    password: ${LEDGER_MONITOR_PASSWORD}
    aws:
      provider: aurora
      cluster_identifier: ledger-cluster
      log_collection: false
```

Each entry reads the PostgreSQL log of its own instance, so a reader's slow queries are
collected from the reader. Turn `log_collection` off on an instance whose logs you do not
want. (An entry whose host is a cluster endpoint, which `check` warns about, reads the logs
of whichever instance is the writer at the time.)

The container's AWS credentials need `rds:DescribeDBLogFiles` and
`rds:DownloadDBLogFilePortion` on the instances, and `rds:DescribeDBClusters` for Aurora.
CloudWatch metrics (CPU, memory, storage, I/O) need `cloudwatch:GetMetricData`; they are
read for every entry with an `aws` block, `log_collection: false` included.
The PostgreSQL parameter group decides what reaches the log: set `log_min_duration_statement`
for slow queries.

**The file owns these settings while the block is there.** A server with an `aws` block
shows its cloud provider and log collection read-only in **Monitoring settings**, under
`These AWS settings come from your config file`. Edit the file and redeploy to change them.
The log thresholds (minimum duration and sample rate) stay editable in the interface.
Remove the block and the settings stay as they were and become editable in the interface
again.

`servers check` refuses a block it cannot use, with the fix: an unknown key, a region or
identifier that is not valid, a host name given as `instance_identifier`, a cluster, reader,
custom or proxy endpoint with no `instance_identifier`, a host that is not an RDS name with
no `region`, `provider: rds` with a `cluster_identifier`, or credentials other than
`iam_role`. For each server with a block it prints what it resolved:

```text
  billing-rds  billing.abc123.eu-west-2.rds.amazonaws.com:5432
      aws: aws_rds, eu-west-2, instance billing, log collection on (IAM role)
```

### Replicas and clusters

The file is the only list of servers MyDBA monitors. Replica discovery never adds a
server to it, never monitors a server you did not list, and never counts towards your
licence. All it does is draw the **Topology** page: which of your listed servers are
the primary and replicas of one cluster.

- **A primary and its streaming replicas, all in the file.** MyDBA puts them in one
  cluster. It matches a replica to its primary by the PostgreSQL system identifier
  (both report the same one), not by address, so a replica that the primary sees at
  an internal address (as Amazon RDS replicas are) is still matched to its own entry
  in the file.
- **A streaming replica that is not in the file.** It is shown in the cluster as
  `Not monitored`, so you can see it exists. Nothing is collected from it. Add it to
  the file to monitor it.
- **Logical replication subscribers, AWS DMS tasks, `pg_basebackup` and WAL archivers
  (`pg_receivewal`, Barman).** These are not replicas and are never shown as servers.
- **Aurora.** A writer and its readers are grouped from `aurora_replica_status()`, the
  same way, when each is in the file with its own instance address. The writer is shown
  as the primary and the readers as its replicas.
- **Aurora entries with the same `cluster_identifier`** (in their `aws` block) are one
  cluster, named after the identifier (a cluster an earlier version named after one of
  its servers is renamed on the next discovery pass; a display name set on the
  **Topology** page is never changed), even when discovery cannot see them together
  (for example, the monitoring login cannot call the `aurora_*` functions). The file says
  which servers belong together; each server still says whether it is the writer or a
  reader. The cluster is formed on the collector's next discovery pass after the file is
  applied. If `aurora_replica_status()` lists a server whose entry names a different
  `cluster_identifier`, the file wins: the server stays in the cluster its entry names,
  and the collector logs `aurora_cluster_declaration_disagrees` with the fix. Remove
  `cluster_identifier` and discovery alone decides again. `servers check` prints the
  clusters the file declares:

  ```text
  Declared clusters: 1 (servers sharing aws.cluster_identifier are grouped; roles come from each server).
    cluster ledger-cluster: ledger-aurora-writer, ledger-aurora-reader
  ```

  If a server declares a cluster but does not answer as Aurora, the collector logs
  `declared_aurora_cluster_not_detected`: the declaration still groups it.
- **Two primaries never share a cluster.** A server cluster keeps its name and its
  members from one sync to the next: an unchanged estate adds no new rows.

Discovery is always on and there is no setting for it: the Topology page, a cluster's
health grade (its worst server) and failover detection all depend on each server
knowing its cluster.

### An editor schema

`deploy/servers-file/servers.schema.json` is a JSON Schema for the file. Point your
editor at it, or hand it to an AI assistant, to catch a wrong key before you deploy. The
check command below is the authority: where the two differ, the command is right.

## Passwords

A password is one of two things:

- **An environment variable**: `password: ${ORDERS_MONITOR_PASSWORD}` (upper-case letters, digits and underscores only). MyDBA reads the
  variable from the container's environment when it applies the file.
- **A mounted file**: `password_file: /run/secrets/orders-monitor`. Keep the file's
  contents to the password alone.

Put the secrets where you keep your other secrets, and never commit one.

| Platform | Environment variable | Password file |
|---|---|---|
| Docker Compose | In `.env` (not committed), or a file listed under `env_file`. | Mount each file read-only under `volumes:` in `compose.yml`. |
| Kubernetes | `extraEnv` (Helm) or the container `env`, with `valueFrom.secretKeyRef`. | Mount a Secret: `serversFile.existingSecretMounts` (Helm), or a Secret volume (plain manifests). |
| Amazon ECS | The task definition's `secrets` list, from Secrets Manager. | Your choice, for example an EFS mount. No change to the template. |

With Helm, each entry of `serversFile.existingSecretMounts` is a Secret mounted as a
directory. This puts the key `password` of the Secret `orders-monitor-password` at
`/run/secrets/orders/password`:

```yaml
serversFile:
  existingSecretMounts:
    - secretName: orders-monitor-password
      mountPath: /run/secrets/orders
```

Then write `password_file: /run/secrets/orders/password` in the file.

A variable the file names that is not set, a file that cannot be read, and a literal
password are all refused, and each message names the entry and says how to fix it.

## Licences and "Waiting for licence"

MyDBA registers **every** server in the file. Whether it **collects** from them depends
on the licence ([Licensing](licensing.md)).

- **With no licence, one database on one server is collected.** The first server
  MyDBA monitors collects one database; the other servers show `No licence` and are not
  collected. Nothing is lost: as soon as a licence is installed (**Settings → License**,
  or `LICENSE_FILE`), the next pass collects the rest, within about a minute, with
  nothing to restart. Connect in **Settings → License** for Free coverage on one primary.
- **A licence covers a number of servers.** Servers are admitted in the order they are
  listed in the file, up to that number. The ones beyond it show `Over licence limit`
  and are not collected until you remove a server or install a licence that covers more.
- **A server that is already collecting keeps its place.** Reordering or inserting
  entries never stops a server that is collecting.
- **Databases do not count, servers do.** Every database on an admitted server is
  collected. Each Amazon RDS or Aurora instance is one server, so an Aurora cluster counts
  once for each instance you list ([Amazon RDS and Aurora](#amazon-rds-and-aurora)).
- **The file is in charge.** There is no pause in file mode. A server in the file whose
  collection was switched off some other way (for example one paused in the web
  interface before you adopted the file) is switched back on by the next pass, within
  the licence, in the same order as above. To stop monitoring a server, remove it from
  the file.

A paid licence is issued for one installation, using the installation ID MyDBA creates
on its first start ([Your installation ID](licensing.md#your-installation-id)). Start
with the file and no licence, or with a free licence, then install the paid licence once
you have the ID.

## Check a file before you deploy it

`mydba-admin servers check` reads a file exactly as MyDBA does and tells you what it
would do. It changes nothing. There are two checks. Use the first on any machine, the
second when an installation is running.

### Check 1: validate the file (offline)

This needs no running installation and no database. It reads the file and **resolves
every secret in it**: each `${NAME}` must be set, and each `password_file` must exist and
not be empty, or the check reports a problem and exits 2. So it needs the secrets, or
stand-ins for them: mount the files at the **same paths the servers file names**, and pass
the variables with `--env-file`. A stand-in can be any text except `REPLACE_ME`, which is
refused. The check never connects to your servers, so a stand-in is enough to prove the
file is valid.

```bash manual
mkdir -p secrets && printf 'stand-in\n' > secrets/orders-prod-monitor
printf 'SHARED_PG_MONITOR_PASSWORD=stand-in\n' > check.env
docker run --rm --env-file check.env \
    -v ./servers.yaml:/etc/mydba/servers.yaml:ro \
    -v ./secrets:/run/secrets:ro ghcr.io/philmcc/mydba:1.6.0 \
    mydba-admin servers check --offline /etc/mydba/servers.yaml
```

Here `./secrets/orders-prod-monitor` appears inside the container as
`/run/secrets/orders-prod-monitor`, the path in the file. Add one file per
`password_file` and one line to `check.env` per `${NAME}`. Without them the check says
`references unset environment variable NAME` or `cannot read password_file PATH`.

With Docker Compose you can point `--env-file` at your real `.env`. On Kubernetes and
Amazon ECS there is no `.env` to point at: run this on a workstation or in your CI
pipeline, with stand-in values, before you deploy. It needs only Docker and the image.

### Check 2: preview against the running installation

This is the check that shows what would change: which servers and databases would be
added, changed, taken over, switched off, archived or brought back, every write login that
would be removed, and which servers would collect and which would wait for a licence.

It checks the file **you name inside the container**. It does not read your Git copy, and
it does not read the file the container already uses unless you name that one. So copy your
edited file in first, and check the copy. This also works before you use a servers file at
all, which is how you preview a move into file mode.

Docker Compose:

```bash manual
docker compose cp ./servers.yaml mydba:/tmp/servers.preview.yaml
docker compose exec mydba mydba-admin servers check /tmp/servers.preview.yaml
```

Kubernetes (this needs no `tar` in the container):

```bash manual
kubectl -n "$MYDBA_NAMESPACE" exec -i deploy/mydba -- sh -c 'cat > /tmp/servers.preview.yaml' < servers.yaml
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-admin servers check /tmp/servers.preview.yaml
```

Amazon ECS cannot copy a file into a running task, so the preview is not available there
unless you put the candidate file on a volume the task mounts. Use Check 1, then read the
log of the first apply.

The check resolves `${NAME}` and `password_file` from the **container's current
environment and mounts**. A secret you are adding in the same change is not in the
container yet, so the preview reports it as missing. Two ways round that:

- Add the secret to the deployment first (the environment variable or the mounted file),
  redeploy, then preview. Nothing uses it until the file does.
- Or preview with stand-ins: Compose `docker compose exec -e NAME=stand-in mydba ...`,
  Kubernetes `kubectl exec deploy/mydba -- env NAME=stand-in mydba-admin ...`. For a new
  `password_file`, point it at a file that exists in the container in the copy you
  preview.

Add `--json` to either check to get one JSON object on standard output, for a script or
an AI assistant, whatever the outcome: `"valid": true` with the servers (and, for Check 2,
what would change), or `"valid": false` with either `problems` (each with its fix) or
`error` (`sqlstate`, `message` and `hint`; `sqlstate` and `hint` are `null` when the
failure did not come from the database).
Exit status: `0` the file is valid; `2` it has problems (each printed with its fix);
`1` the check could not run (for example the installation's encryption key could not be
read); `3` the stats database cannot be reached (Check 2 only); `64` the command was used
wrongly. More in [Checking a servers file](troubleshooting.md#checking-a-servers-file).

## What the screen shows

Open **Monitoring Targets**. In file mode:

- A banner at the top says `Servers on this installation are managed by your config file`,
  names the file, says to edit it and redeploy, and when it was last applied and how many
  databases on how many servers it holds.
- If servers are held, the banner says how many: that they are over your licence's
  limit, or, with no licence, `1 of 2 servers is not collected: without a licence one
  database on one server is collected.`
- **Add Connection** and the Edit, Delete and Archive controls are not there. They are
  removed, not greyed out.
- Each database card has a `Managed by config file` badge and its slug. A held server
  shows `Waiting for licence`, `Over licence limit` or `No licence`, and under it the next step
  (install a licence in **Settings → License**, or remove a server from the file) in
  place of the usual collection status.
- A **Monitoring settings** button on each card opens what stays in the interface for
  that server: its cloud provider and, for Amazon RDS or Aurora, the CloudWatch and log
  settings, and **Test Connection**, which tests the login stored from the file. A server
  with an `aws` block shows its cloud provider and log collection read-only instead
  ([Amazon RDS and Aurora](#amazon-rds-and-aurora)). Host,
  port, username and password are not there. Alert rules and thresholds are on the
  **Alerts** pages.
- The `Monitor this database` switches on the **Databases (what's monitored)** tab are
  not there either: the file decides which databases are monitored.
- The pencil next to a cluster's or a server's name is still there: the file does not
  name servers or clusters, so an administrator names them in the interface
  ([Name your clusters and servers](first-steps.md#name-your-clusters-and-servers)).
- On a server's write login, the page says that write logins are managed by your config
  file.
- If the last pass could not apply the file, the banner turns into an error: it lists
  each problem with its fix and says `The previous configuration is still in effect.`
- The Dashboard's first-run page points to the file instead of the Add Connection
  dialog.

`mydba-selfcheck` reports the same in its `servers_file` check
([Start here: mydba-selfcheck](troubleshooting.md#start-here-mydba-selfcheck)).

## How the file is applied

- **When.** Once while the container starts (after the migrations, before the collector),
  then every 60 seconds. A pass that finds nothing to change is cheap. It runs even when
  the file is unchanged: with `databases: all`, databases the collector finds later are
  picked up, and a licence installed later is noticed.
- **All or nothing.** If anything in the file is wrong, nothing from that pass is applied
  and what was applied before stays in effect. A half-applied file would be worse than a
  stale one.
- **Adding.** A new slug creates the server and its databases, with passwords stored
  encrypted exactly as the web interface stores them. So everything that works for a
  server added in the web interface works for these: Test Connection (in **Monitoring
  settings**), the built-in SQL runner and AI features.
- **Changing.** Changing a server's host, port, name or login updates it in place and
  keeps its history. A database you stop selecting goes back to listed but not
  monitored, with its history.
- **Removing.** Removing a slug from the file **archives** the server and its databases.
  Nothing is deleted. Put the slug back and it comes back, with its history.
- **The container log.** A pass that changed something writes one `servers_file_applied`
  line with the counts (servers, databases, collecting, held, archived). A pass that found
  nothing to change writes only a debug line. Every problem gets its own line, with a
  `fix_suggestion`.

## Moving an installation into file mode

An installation that already has servers added in the web interface keeps its history
when you adopt a file. When the file is first applied:

- A server entry that matches an existing server on **host and port** (the host compared
  without regard to case) **takes it over**: it gets the slug, keeps its history and its
  settings from the interface, and its login becomes the one in the file. The username
  is not part of the match, so you can move to a dedicated monitoring login as you adopt
  the file.
- Each database you select that matches an existing database on that server by **name**
  is taken over the same way.
- A database that was added in the web interface as a server of its own, on the same
  host and port (a second database of a server added as a connection of its own), becomes
  one of that server's databases. It is monitored when the file selects it
  (`databases: all` selects it), and otherwise listed but not monitored. It is not
  archived.
- A server that was paused in the web interface is switched back on, within the
  licence: the file decides what is monitored.
- A server that matches no entry is **archived**, with its databases. Its history stays.
- On a server that is in the file, a database the file does not select is not archived:
  it goes back to listed but not monitored.
- Write logins are managed by the file as well. An entry without one has none, and the
  sync removes a stored one. `check` lists each one that would be removed.
- MyDBA's own stats database is never touched.

Preview it first with Check 2 ([Check a file before you deploy it](#check-2-preview-against-the-running-installation)):
copy your file into the running container and check the copy. It shows every takeover,
archive and change by name, so nothing in the first pass is a surprise. Do this before
you set `MYDBA_SERVERS_FILE`: once it is set and the file is mounted, the first boot has
already applied it.

## Leaving file mode

Stop telling MyDBA about the file, then redeploy:

- **Docker Compose and plain manifests:** remove `MYDBA_SERVERS_FILE` (from `.env` or
  `config.env`), and the file's mount if you like.
- **Helm:** set `serversFile.content` to empty, or remove it. The chart sets
  `MYDBA_SERVERS_FILE` only while `content` is given, so there is no variable to unset.

The servers and databases the file added stay as they are, nothing is archived, and they
become editable in the web interface again.

One thing does not come back by itself. A server that was held, with `Waiting for licence`
or `Over licence limit`, is switched off, and nothing admits it once the file is no longer
applied. Its labels disappear and its card shows `Monitoring off` and `Monitoring is
turned off for this connection`. Installing a licence will not start it. An administrator
resumes it in **Monitoring Targets**:

1. Open the server's **Databases (what's monitored)** tab. Its databases show
   `Not monitored` and their `Monitor this database` switches are off.
2. Switch `Monitor this database` on.
3. In the `Monitor <database>` dialog that opens, choose **Monitor**.

Only as many servers as the licence covers will collect. If the licence is full, the
dialog refuses with `this installation is licensed for N server(s) and is already
monitoring N`, and the database stays at `Not monitored`: switch another server's
databases off first, then try again.

## For your AI assistant

Give an AI assistant this section and your repository. The sequence below adds a server
without ever handling a password.

1. Open the servers file in the repository (the one mounted at the path in
   `MYDBA_SERVERS_FILE`). Do not create a second file.
2. Append one entry to `servers`. Use a new `slug`. Set `host`, `port`, `ssl_mode` and
   `username`. Use `databases: all`, or a list of names.
3. For the password, reference a secret that already exists: `password: ${NAME}` or a
   `password_file` path. Never write a password into the file, a commit, a log or a
   message. If no secret exists, ask the human to create one and tell you its name.
4. If one database needs a different login, give it its own `username` and a password
   reference, in the list item or under `logins`.
5. Validate the file offline. Mount the secret files at the paths the file names and pass
   the variables with `--env-file`; stand-in values are fine (not `REPLACE_ME`). Without
   them the check reports each missing one:

   ```bash manual
   docker run --rm --env-file check.env -v ./servers.yaml:/etc/mydba/servers.yaml:ro \
       -v ./secrets:/run/secrets:ro ghcr.io/philmcc/mydba:1.6.0 \
       mydba-admin servers check --offline /etc/mydba/servers.yaml --json
   ```

   Exit `0` is good. Exit `2` means problems: each has a `fix_suggestion`; fix them and
   run it again. If the only problems are secrets that are not in the deployment yet, add
   stand-ins (do not loop): ask the human to create the real secret, and carry on with
   stand-ins for the checks.
6. Preview what would change. Copy the edited file into the running container and check
   the copy (Compose shown; Kubernetes is in [Check 2](#check-2-preview-against-the-running-installation)).
   The check resolves secrets from the container's current environment, so for a secret
   that is not deployed yet, pass a stand-in:

   ```bash manual
   docker compose cp ./servers.yaml mydba:/tmp/servers.preview.yaml
   docker compose exec -e NAME=stand-in mydba mydba-admin servers check /tmp/servers.preview.yaml --json
   ```

   Exit `1` means the check could not run, and `3` that the stats database is
   unreachable: report either to the human. Read the result. Report any server it would
   archive, and any write login it would remove, to the human, and wait for a yes before
   you go on.
7. Redeploy the way the deployment documents it (Compose: `docker compose up -d
   --force-recreate mydba`, because a replaced file is not seen by a single-file mount;
   Helm: `helm upgrade`; plain manifests: apply, then `kubectl rollout restart
   deployment/mydba`).
8. Wait about a minute, then read `mydba-selfcheck` and look at the check named
   `servers_file`:
   - `ok`: the file was applied.
   - `warning` that says servers are not monitored, waiting for a licence, or over the
     licence's limit: nothing is collected from them. Tell the human to install a licence, or one
     that covers more servers ([Licensing](licensing.md)).
   - `warning` that says the file has not been applied yet: wait a minute and read it
     again, then read the container log (search for `servers_file`).
   - `failed`: the detail names the first problem and says the previous configuration is
     still in effect. Fix the file (step 5) and redeploy.

   ```bash manual
   docker compose exec -T mydba mydba-selfcheck | jq '.checks[] | select(.name == "servers_file")'
   ```

Do not add servers through the web interface or the API in this mode: they are refused.
Never print or commit a password.

## When something goes wrong

| What you see | What it means |
|---|---|
| The container stops at start with a servers-file message | The file is missing, empty or invalid, and no file has been applied yet on this installation (the first start with `MYDBA_SERVERS_FILE`, including an existing installation adopting a file). MyDBA does not fall back to the web interface. Fix the file, or unset `MYDBA_SERVERS_FILE`. |
| A banner says the previous configuration is still in effect | The last pass found a problem. Nothing was applied. Run `mydba-admin servers check`, fix each problem, redeploy. |
| `No licence` on every server but one | No licence is installed, so one database on one server is collected. Install one in **Settings → License**. |
| `Waiting for licence` on every server | The licence is not valid. Install one in **Settings → License**. |
| `Over licence limit` on some servers | The licence covers fewer servers than the file lists. |
| A server is listed but shows a connection error | The file was applied. The login or the network is wrong, as for any server. Open **Monitoring settings** on its card and use **Test Connection**. |
| You cannot add a server in the web interface | By design in this mode. Edit the file. |

Once a file has been applied, a later start with a file that has become invalid does not stop the container: the last
applied state stays in effect and `mydba-selfcheck` reports the problem. The full list
of messages is in [Troubleshooting](troubleshooting.md#the-container-will-not-start).
