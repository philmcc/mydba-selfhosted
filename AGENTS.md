# Installing MyDBA: instructions for an AI agent

You are an agent with shell access, installing MyDBA for a human. This file and the
`deploy/` folder next to it are all you need. Run every command from the folder that
holds this file, `docs/` and `deploy/`.

## What you are installing

MyDBA monitors PostgreSQL servers and runs as one Docker container with a web interface on port 8080. It keeps everything it stores in a PostgreSQL database of its own, the stats database, which you point it at and which must hold nothing else. It starts without a licence and then monitors one database on one server; to monitor more, the human connects the installation to a mydba.dev account or pastes a licence in Settings → License.

## Ask the human these four questions, and no others

1. Which install method: Docker Compose, Kubernetes or Amazon ECS?
2. Where is the stats database (host as MyDBA will see it, port, database name, role),
   or should one be created for MyDBA? Confirm it holds no other data.
3. How will people reach the web interface: at what address, and who terminates TLS (a
   reverse proxy or load balancer you name, or nobody because it stays on this machine)?
4. Where should the secrets be kept (the stats database password and the first
   administrator's password)?

Before first start, explain the daily registration call in docs/configuration.md. Set MYDBA_REGISTRATION=off in the container environment for an unconnected installation that must remain offline. For Unlimited air-gapped deployments follow https://mydba.dev/docs/air-gapped before startup. Never share connection codes or tokens.

Do not ask for a licence. MyDBA installs and starts without one. The administrator can connect after installation in Settings → License. Free covers all databases on one primary. Until then one database on one server is collected, and `mydba-selfcheck` reports the `licence` check as `ok`.

Take what follows from the answers, without asking again:

- If a stats database is to be created, the human creates it, or tells you which
  superuser to use: a role that owns the database and has CREATEROLE, as in
  [Requirements](docs/requirements.md#stats-database). It must be on a PostgreSQL server
  with no other MyDBA installation.
- For Amazon ECS, the answer to question 3 names the internal load balancer (or the
  security group users connect through); the VPC and the private subnets are the stats
  database's (`aws rds describe-db-instances` shows its subnet group and security groups).
- The first administrator's email address is the human's own if you already know it,
  otherwise `admin@example.com`. Say which in the hand-over.
- For Docker Compose, an answer to question 4 such as `.env` or `./.env` means the
  `.env` in the `mydba` directory that Install step 2 creates (`mydba/.env`, under the
  folder you start in). Give that full path in the hand-over.
- The stats database password comes from where the human keeps it (a file, a password
  manager, a secret store). Never ask for it to be typed into the conversation, and
  never repeat it.

## Pre-flight

Put the answers in your shell first. Use one shell for everything that follows: the
variables and the working directory carry from one step to the next. If each of your
commands runs in a new shell, run all the steps of one method as one script.

```bash manual
export STATS_DB_HOST=db.example.internal STATS_DB_PORT=5432
export STATS_DB_NAME=mydba_stats STATS_DB_USER=mydba_stats
export MYDBA_PORT=8080
export MYDBA_NAMESPACE=mydba
IFS= read -r STATS_DB_PASSWORD < /path/the/human/named; export STATS_DB_PASSWORD
```

`MYDBA_PORT` is the port on this machine (Docker Compose publishes MyDBA on
127.0.0.1 at that port; for Kubernetes it is the local end of a port-forward).
`MYDBA_NAMESPACE` is for Kubernetes only.

Then run every check at once:

```bash manual
deploy/preflight.sh docker-compose
```

Use `kubernetes` or `ecs` in place of `docker-compose` for those methods. For
Kubernetes the namespace must exist first (Install, Kubernetes, step 1): the check
runs a short-lived pod in it, and nowhere else. It prints one line per check,
`ok <name> (...)` or `FAIL <name>: <what to do>`, and never prints the password.
Exit status 0: carry on. Exit status 1: do what each `FAIL` line says, or report it to
the human. Exit status 2: the script printed one or both of

```text
STOP: this database holds other data. Ask the human for an empty database.
STOP: this server already has roles MyDBA would take over. Ask the human for a PostgreSQL server without them.
```

and you must stop: do not install, and do not delete or change anything in that
database or on that server. "Other data" is any table, view, sequence, function,
procedure or type in any schema that is not PostgreSQL's own and does not belong to an
extension. The roles are the ones MyDBA creates, grants to and sets passwords on
(`authenticator`, `authenticated`, `web_anon`, `collector_role`, `collector_writer`,
`webhook_service`, `mcp_service`, `ai_service`, `executor_api`, `mydba_servers_file`, `mydba_statsdb_monitor`): on a server
that already has any of them (another MyDBA, PostgREST, Supabase or other software),
MyDBA's first start would take them over and break what uses them. Both checks pass
for a database that is already MyDBA's.

The same checks one at a time, for agents that prefer single commands:

| Check | Command | Expected |
|---|---|---|
| Container runtime (Docker Compose) | `docker --version` and `docker compose version --short` | Docker, and Compose 2.x |
| Container runtime (Kubernetes) | `kubectl version` | a `Server Version:` line |
| Container runtime (ECS) | `aws --version` and `command -v session-manager-plugin` | `aws-cli/2.`, and a path |
| `jq` on this machine | `jq --version` | `jq-1.` something |
| Kubernetes permissions | `kubectl auth can-i create deployments -n "$MYDBA_NAMESPACE"` | `yes` |
| AWS identity | `aws sts get-caller-identity` | your account and ARN |
| The port is free | `curl -sS "http://127.0.0.1:$MYDBA_PORT/"` | `Failed to connect` (nothing answers there) |

The database checks, with `psql` on a machine that reaches the stats database as MyDBA
will (each prints one value):

```bash manual
export PGHOST="$STATS_DB_HOST" PGPORT="$STATS_DB_PORT" PGDATABASE="$STATS_DB_NAME" PGUSER="$STATS_DB_USER" PGPASSWORD="$STATS_DB_PASSWORD"
psql -XAtc "SELECT current_setting('server_version_num')::int / 10000"
psql -XAtc "SELECT to_regclass('public.self_hosted_config') IS NOT NULL"
psql -XAtc "SELECT (SELECT count(*) FROM pg_class c WHERE c.relkind IN ('r','p','v','m','f','S','c') AND c.relnamespace = n.oid AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e')) + (SELECT count(*) FROM pg_proc p WHERE p.pronamespace = n.oid AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e')) + (SELECT count(*) FROM pg_type t WHERE t.typnamespace = n.oid AND t.typrelid = 0 AND NOT EXISTS (SELECT 1 FROM pg_type e WHERE e.typarray = t.oid) AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_type'::regclass AND d.objid = t.oid AND d.deptype = 'e')) AS objects, n.nspname FROM pg_namespace n WHERE n.nspname NOT IN ('pg_catalog','information_schema') AND n.nspname NOT LIKE 'pg\_toast%' AND n.nspname NOT LIKE 'pg\_temp\_%' AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_namespace'::regclass AND d.objid = n.oid AND d.deptype = 'e')"
psql -XAtc "SELECT rolcreaterole OR rolsuper FROM pg_roles WHERE rolname = current_user"
psql -XAtc "SELECT string_agg(rolname, ',') FROM pg_roles WHERE rolname IN ('ai_service','authenticated','authenticator','collector_role','collector_writer','executor_api','mcp_service','mydba_servers_file','mydba_statsdb_monitor','web_anon','webhook_service')"
unset PGPASSWORD
```

| Line | Expected | Otherwise |
|---|---|---|
| 1, the version | 14, 15, 16, 17 or 18 | not supported: ask for a database on a supported server |
| 2 and 3, empty or already MyDBA's | `t` on line 2 (already a MyDBA database), or `0` on every line 3 prints (one line per schema: nothing but an extension's objects) | `STOP: this database holds other data. Ask the human for an empty database.` |
| 4, the role can create roles | `t` | ask the human to grant CREATEROLE |
| 5, MyDBA's roles | empty (when line 2 is `f`) | `STOP: this server already has roles MyDBA would take over. Ask the human for a PostgreSQL server without them.` |

## Install

Follow the section for the method the human chose. Each step is followed by
`Verify:`, what its output must show. Stop at the first step that does not verify and
go to [If something fails](#if-something-fails).

The pre-flight step of each method starts with `set -e`, so a failing pre-flight ends
the shell before any later step runs. That protects you only while every step runs in
the same, persistent shell. If your commands run in separate shells, check the exit
status yourself: keep the status of the last `deploy/preflight.sh` run
(`deploy/preflight.sh docker-compose; echo "preflight exit status $?"`) and, before
each install step, run it only if that status was 0. After a 1 or a 2, run nothing
else from this section.

### Docker Compose

Step 1. Run the pre-flight checks; the install stops here if any fails (`set -e`).

```bash doctest group=agents-compose
set -e
deploy/preflight.sh docker-compose
# expect: ok stats-database-empty
```

Verify: every line starts `ok`.

Step 2. Copy the Compose file and the settings into a directory of their own. If an
earlier run got this far, the step keeps the `mydba/.env` and `mydba/compose.yml` it
finds: it never replaces them.

```bash doctest group=agents-compose
mkdir -p mydba
[ -e mydba/compose.yml ] || cp deploy/docker-compose/compose.yml mydba/compose.yml
[ -e mydba/.env ] || cp deploy/docker-compose/.env.example mydba/.env
chmod 600 mydba/.env
cd mydba
```

Verify: `ls -l .env` shows `-rw-------`.

Step 3. Write the answers into `.env`, once. The administrator's password is generated
here and never shown; it stays in `.env` for the human. If `.env` already holds an
earlier run's values, they are kept and no new password is generated. If the stats
database is already a MyDBA installation but `.env` is new, the step stops: the
administrator's password from that installation cannot be recovered from here. It
also stops when the pre-flight check cannot reach the stats database, rather than
guessing that it is empty.

```bash doctest group=agents-compose
# Not in the install guide: writes the answers into .env once; a re-run keeps the .env it finds.
if grep -q "=change-me" .env; then
  preflight_output="$(../deploy/preflight.sh docker-compose 2>&1)"
  if ! printf '%s\n' "$preflight_output" | grep -q '^ok stats-database-reachable'; then
    echo "STOP: the stats database could not be checked, so whether it is already a MyDBA installation is unknown. Run Step 1 again and report its output to the human."
    exit 1
  elif printf '%s\n' "$preflight_output" | grep -q "already a MyDBA database"; then
    echo "STOP: the stats database is already a MyDBA installation, but this .env is new, so its administrator password is unknown here. Tell the human; once MyDBA runs they can set a new one with mydba-admin reset-password (docs/install-docker-compose.md)."
    exit 1
  fi
  ADMIN_PASSWORD="$(openssl rand -hex 24)"
  export ADMIN_PASSWORD ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}" STATS_DB_PORT="${STATS_DB_PORT:-5432}" MYDBA_PORT="${MYDBA_PORT:-8080}"
  perl -i -pe 'BEGIN { for (qw(STATS_DB_HOST STATS_DB_PORT STATS_DB_NAME STATS_DB_USER STATS_DB_PASSWORD ADMIN_EMAIL ADMIN_PASSWORD MYDBA_PORT)) { die "$_ is empty or contains a single quote\n" if !length($ENV{$_}) || $ENV{$_} =~ /\x27/ } } for my $k (qw(STATS_DB_HOST STATS_DB_PORT STATS_DB_NAME STATS_DB_USER STATS_DB_PASSWORD ADMIN_EMAIL ADMIN_PASSWORD MYDBA_PORT)) { s/^#?\s*\Q$k\E=.*/$k=\x27$ENV{$k}\x27/ }' .env
else
  echo ".env kept: an earlier run already wrote it"
fi
! grep -q "=change-me" .env && echo ".env ready"
# expect: .env ready
```

Verify: `.env ready`. If perl stops because a value contains a single quote, stop
and report it: do not work around it by quoting differently. If the step printed
`STOP:`, stop and report it to the human: do not delete the database to start again.

If the connection to the stats database leaves this machine, also set
`STATS_DB_SSLMODE=verify-full` and `STATS_DB_SSLROOTCERT` as
[TLS to the stats database](docs/configuration.md#tls-to-the-stats-database) says.
If people reach MyDBA through a reverse proxy, add `PUBLIC_BASE_URL=https://<address>`
to `.env`. Leave `MYDBA_IMAGE` as it is.

Step 4. Start MyDBA. The first start creates its tables and takes a minute or two;
`--wait` waits for it.

```bash doctest group=agents-compose
docker compose up -d --wait
# expect: Healthy
```

Verify: `Healthy`. If it reports the container unhealthy or exited, read
`docker compose logs mydba`:

- If the log has a line containing `FATAL:` (it reads `[entrypoint] FATAL:` after a
  timestamp, so it never starts the line), the last such line says what to change:
  stop and report it.
- If there is no line containing `FATAL:` and the last lines belong to `=== 5/11 applying
  migrations ===` (each migration is named as it is applied), the first start is only
  slow: the container is healthy only after migrations finish, and a large or slow
  stats database can take longer than the healthcheck's first few minutes. This is not
  a failure. Wait until the log moves past that step (`=== 6/11 generating keys ===`
  and later), and at least five minutes after the last new log line before you call
  it stuck. Then run `docker compose up -d --wait` again: repeating it is safe, it
  starts nothing twice.

Step 5. Ask MyDBA for its health report. Right after the first start the collector
has not reported yet, so the first line waits for the report to turn healthy (up to
two minutes) before the second prints it.

```bash doctest group=agents-compose
for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do docker compose exec -T mydba mydba-selfcheck > /dev/null 2>&1 && break; sleep 10; done
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, installation_id, image_version, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
```

Verify: `"healthy": true`.

```bash doctest group=agents-compose
docker compose logs mydba | grep 'installation ID'
# expect: installation ID:
```

Verify: a line with `installation ID:`. Then go to [Success criteria](#success-criteria).

### Kubernetes

These steps use the plain manifests. `MYDBA_NAMESPACE` and `STATS_DB_PASSWORD` must
be set in your shell (see [Pre-flight](#pre-flight)).

Step 1. Create the namespace. The pre-flight check runs its short-lived pod there, so
it comes first. If an earlier run created it, this says `AlreadyExists`: carry on.

```bash doctest group=agents-k8s
kubectl create namespace "$MYDBA_NAMESPACE"
```

Verify: `namespace/... created` (or `AlreadyExists`).

Step 2. Run the pre-flight checks; the install stops here if any fails (`set -e`). If
it stops, the empty namespace from step 1 is all that was created; leave it for the
human.

```bash doctest group=agents-k8s
set -e
deploy/preflight.sh kubernetes
# expect: ok stats-database-empty
```

Verify: every line starts `ok`.

Step 3. Generate the first administrator's password, without showing it.

```bash doctest group=agents-k8s
# Not in the install guide: the first administrator's password, generated, never shown.
ADMIN_PASSWORD="$(openssl rand -hex 24)"
export ADMIN_PASSWORD
```

Step 4. Create the Secret `mydba` from the two passwords in your shell. They pass
through files in a private temporary directory that is removed afterwards, never
through `kubectl`'s arguments. On a re-run the Secret already exists: this fails and,
with `set -e`, ends the shell. Do not delete the Secret: an installation already uses
it; report to the human instead.

```bash doctest group=agents-k8s
(
  secret_directory="$(mktemp -d)"
  chmod 700 "$secret_directory"
  trap 'rm -rf "$secret_directory"' EXIT
  printf '%s' "$STATS_DB_PASSWORD" > "$secret_directory/STATS_DB_PASSWORD"
  printf '%s' "$ADMIN_PASSWORD" > "$secret_directory/ADMIN_PASSWORD"
  kubectl -n "$MYDBA_NAMESPACE" create secret generic mydba \
    --from-file="$secret_directory/STATS_DB_PASSWORD" \
    --from-file="$secret_directory/ADMIN_PASSWORD"
)
```

Verify: `secret/mydba created`.

Step 5. Copy the manifests into a directory of their own, and write the answers into
its `config.env` (no password goes there).

```bash doctest group=agents-k8s
cp -R deploy/kubernetes/manifests mydba-k8s
```

```bash doctest group=agents-k8s
# Not in the install guide: writes the answers into config.env; passwords stay in the Secret.
export ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}" STATS_DB_PORT="${STATS_DB_PORT:-5432}"
perl -i -pe 'for my $k (qw(STATS_DB_HOST STATS_DB_PORT STATS_DB_NAME STATS_DB_USER ADMIN_EMAIL)) { s/^\Q$k\E=.*/$k=$ENV{$k}/ }' mydba-k8s/config.env
! grep -q "=change-me" mydba-k8s/config.env && echo "config.env written"
# expect: config.env written
```

Verify: `config.env written`. For TLS to the stats database, or a reverse proxy's
address (`PUBLIC_BASE_URL`), uncomment those lines in `mydba-k8s/config.env` as
[Install on Kubernetes](docs/install-kubernetes.md#with-plain-manifests) says.

Step 6. Apply the manifests and wait. The first start applies MyDBA's migrations before
the pod is ready: usually a minute or two, and Kubernetes allows up to 30 minutes. Do
not treat a slow first start as a failure while the log says `applying migrations`.

```bash doctest group=agents-k8s
kubectl apply -n "$MYDBA_NAMESPACE" -k mydba-k8s
kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
# expect: successfully rolled out
```

Verify: `successfully rolled out`. Otherwise read
`kubectl -n "$MYDBA_NAMESPACE" logs deployment/mydba`: its last line containing `FATAL:`
says what to change.

Step 7. Ask MyDBA for its health report. Ready is not yet healthy: this asks every 10
seconds, for up to five minutes.

```bash doctest group=agents-k8s
for attempt in $(seq 1 30); do kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && break; sleep 10; done
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq '{healthy, installation_id, image_version, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
```

Verify: `"healthy": true`. Then go to [Success criteria](#success-criteria).

### Amazon ECS

The ECS files have been checked for correct structure but not deployed to AWS by
MyDBA's makers: tell the human to treat the first deployment as a test. No step here
can be run without the human's AWS account. Read
[Install on Amazon ECS](docs/install-ecs.md) before you start.

Step 1. Run the pre-flight checks; the install stops here if any fails (`set -e`).

```bash manual
set -e
deploy/preflight.sh ecs
```

Verify: every line starts `ok`. If only `stats-database-reachable` fails because this
machine cannot reach the database's VPC, run the script from a machine in that VPC.

Step 2. Create the two secrets in Secrets Manager. Nothing is typed or shown: the stats
database password comes from your shell and the administrator's is generated. Both
pass through a private temporary directory (never this folder) that is removed on any
exit, also when a command fails.

```bash manual
# Not in the install guide: creates the two secrets without a prompt; the administrator password is generated, never shown.
(
  secret_directory="$(mktemp -d)"
  chmod 700 "$secret_directory"
  trap 'rm -rf "$secret_directory"' EXIT
  printf '%s' "$STATS_DB_PASSWORD" > "$secret_directory/stats-db-password.txt"
  openssl rand -hex 24 | tr -d '\n' > "$secret_directory/admin-password.txt"
  aws secretsmanager create-secret --name mydba/stats-db-password \
      --secret-string "file://$secret_directory/stats-db-password.txt" --query ARN --output text
  aws secretsmanager create-secret --name mydba/admin-password \
      --secret-string "file://$secret_directory/admin-password.txt" --query ARN --output text
)
```

Verify: two ARNs. Set `STATS_DB_SECRET_ARN` and `ADMIN_SECRET_ARN` to them.

Step 3. Copy the example parameters and fill them in.

```bash manual
cp deploy/ecs/parameters.example.json my-parameters.json
```

```bash manual
# Not in the install guide: fills my-parameters.json from the answers; set each variable first.
jq --arg VpcId "$VPC_ID" --arg PrivateSubnetIds "$PRIVATE_SUBNET_IDS" \
   --arg AllowedIngressSecurityGroupId "$INGRESS_SECURITY_GROUP_ID" --arg PublicBaseUrl "$PUBLIC_BASE_URL" \
   --arg StatsDatabaseHost "$STATS_DB_HOST" --arg StatsDatabasePort "$STATS_DB_PORT" \
   --arg StatsDatabaseName "$STATS_DB_NAME" --arg StatsDatabaseUser "$STATS_DB_USER" \
   --arg StatsDatabasePasswordSecretArn "$STATS_DB_SECRET_ARN" --arg StatsDatabaseSecurityGroupId "$STATS_DB_SECURITY_GROUP_ID" \
   --arg AdminEmail "${ADMIN_EMAIL:-admin@example.com}" --arg AdminPasswordSecretArn "$ADMIN_SECRET_ARN" \
   'map(.ParameterValue = ($ARGS.named[.ParameterKey] // .ParameterValue))' my-parameters.json > my-parameters.json.new
mv my-parameters.json.new my-parameters.json
```

Verify: `jq -r '.[].ParameterValue' my-parameters.json` shows no example value
(`0123456789abcdef`, `example.com` other than an `admin@example.com` you chose).
Leave `Image` and `EnableExecuteCommand` as they are.

Step 4. Create the stack and wait for it, up to ten minutes for the first start.

```bash manual
aws cloudformation create-stack --stack-name mydba \
    --template-body file://deploy/ecs/mydba-ecs.cloudformation.yaml \
    --parameters file://my-parameters.json \
    --capabilities CAPABILITY_IAM
aws cloudformation wait stack-create-complete --stack-name mydba
```

Verify: the wait returns with no error. Otherwise
`aws cloudformation describe-stack-events --stack-name mydba` names what failed.

Step 5. Find the task and ask MyDBA for its health report through ECS Exec.

```bash manual
CLUSTER=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ClusterName'].OutputValue" --output text)
SERVICE=$(aws cloudformation describe-stacks --stack-name mydba \
    --query "Stacks[0].Outputs[?OutputKey=='ServiceName'].OutputValue" --output text)
TASK=$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" \
    --desired-status RUNNING --query 'taskArns[0]' --output text)
aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK" \
    --query 'tasks[0].{status: lastStatus, health: healthStatus}'
```

```bash manual
aws ecs execute-command --cluster "$CLUSTER" --task "$TASK" --container mydba \
    --interactive --command "mydba-selfcheck"
```

Verify: `"health": "HEALTHY"`, then `"healthy": true` and an `installation_id`. The
load balancer in front of the task is the human's
([Reaching MyDBA through a load balancer](docs/install-ecs.md#reaching-mydba-through-a-load-balancer)).

### Where the secrets ended up

The steps above keep the secrets where the install guide keeps them: Docker Compose in
`mydba/.env` (readable by its owner only), Kubernetes in the Secret `mydba`, ECS in
Secrets Manager (`mydba/stats-db-password`, `mydba/admin-password`).

If the human named another place for secrets, move the values there, point the deploy file at it, and delete the copy the steps above wrote.

Do it in this order, so MyDBA is never left without its passwords:

1. Copy each value to the new place (without printing it).
2. Point the deploy file at the new place (Docker Compose: `compose.yml`'s
   `env_file` or a secret; Kubernetes: the Deployment's `envFrom`/`secretKeyRef`;
   ECS: the secret ARNs in `my-parameters.json`).
3. Restart MyDBA (`docker compose up -d --wait`; `kubectl apply -k` and
   `kubectl rollout restart`; an ECS stack update) and check that `mydba-selfcheck`
   says `"healthy": true` again.
4. Only then delete the copy the steps above wrote (the lines in `mydba/.env`, the
   Secret `mydba`, or the Secrets Manager secrets).

## Success criteria

The installation is finished only when all three hold:

1. `mydba-selfcheck` exits 0 and prints `"healthy": true`.
2. `curl -fsS <address>/healthz` succeeds and the sign-in page loads.
3. The installation ID is printed by `mydba-selfcheck | jq -r .installation_id`.

### Docker Compose

```bash doctest group=agents-compose
# Not in the install guide: the three success criteria, each printed.
docker compose exec -T mydba mydba-selfcheck > /dev/null && echo "mydba-selfcheck exit status 0"
curl -fsS "http://127.0.0.1:${MYDBA_PORT:-8080}/healthz" > /dev/null && echo "healthz answered"
curl -fsS "http://127.0.0.1:${MYDBA_PORT:-8080}/login" | grep -q '<div id="root">' && echo "sign-in page loaded"
echo "installation ID: $(docker compose exec -T mydba mydba-selfcheck | jq -r .installation_id)"
# expect: mydba-selfcheck exit status 0
# expect: healthz answered
# expect: sign-in page loaded
```

### Kubernetes

```bash doctest group=agents-k8s
# Not in the install guide: the three success criteria, through a port-forward on 127.0.0.1.
kubectl -n "$MYDBA_NAMESPACE" port-forward svc/mydba "${MYDBA_PORT:-8080}:80" > /dev/null 2>&1 &
port_forward_pid=$!
sleep 5
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && echo "mydba-selfcheck exit status 0"
curl -fsS "http://127.0.0.1:${MYDBA_PORT:-8080}/healthz" > /dev/null && echo "healthz answered"
curl -fsS "http://127.0.0.1:${MYDBA_PORT:-8080}/login" | grep -q '<div id="root">' && echo "sign-in page loaded"
echo "installation ID: $(kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq -r .installation_id)"
kill "$port_forward_pid"
# expect: mydba-selfcheck exit status 0
# expect: healthz answered
# expect: sign-in page loaded
```

### Amazon ECS

Step 5 of the install shows the first and third. For the second, use the address in
`PublicBaseUrl` once the human's load balancer is in place:
`curl -fsS https://<address>/healthz`.

If the human gave an address other than this machine (a reverse proxy, an Ingress, a
load balancer), check that address too, with `curl -fsS https://<address>/healthz` and
`curl -fsS https://<address>/login`. Never skip a certificate error: report it.

## Never

- Never install into a database that holds other data without asking the human. The
  pre-flight STOP is final until the human gives you an empty database.
- Never print or commit a secret: not to the terminal, the conversation, a log, a commit
  or a ticket. Refer to secrets by name and place.
- Never expose MyDBA's port to the internet: keep it on 127.0.0.1, a `ClusterIP`
  Service or an internal load balancer.
- Never delete a volume or a database, even to retry a failed step.
- Never disable TLS verification, for the stats database or for `curl`.
- Never run two MyDBA containers against one stats database (no scaling, no second
  copy to test with), and remember one MyDBA installation per PostgreSQL server: never
  install a second one into another database on the same server, nor onto a server
  whose roles of MyDBA's names (PostgREST's, Supabase's) belong to other software.
- Never run mydba-migrate apply by hand: the container applies migrations when it starts.
- Never pass a password as a command argument. `mydba-admin` reads it from standard
  input; Docker Compose, Kubernetes and ECS read it from a file only you can read.
- Never use latest in a production file: the image is always named with its version.

## Hand over

Fill in this template and give it to the human:

```text
MyDBA is installed.

Address:            <the address people use, e.g. http://127.0.0.1:8080 or https://mydba.example.com>
Sign in as:         <the administrator's email address>
Secrets stored in:  <for each secret, its name and place, never its value:
                     stats database password - e.g. mydba/.env (STATS_DB_PASSWORD), the Kubernetes
                     Secret mydba (STATS_DB_PASSWORD), or Secrets Manager mydba/stats-db-password;
                     administrator password - e.g. mydba/.env (ADMIN_PASSWORD), the Secret mydba
                     (ADMIN_PASSWORD), or Secrets Manager mydba/admin-password>
Installation ID:    <mydba-selfcheck | jq -r .installation_id>
Image version:      <mydba-selfcheck | jq -r .image_version>

Next step: Sign in, add your first server: docs/first-steps.md
Without a licence one database on one server is collected; install one in Settings → License to monitor more.
To keep servers in a file in Git instead of adding them by hand: docs/servers-file.md
Connect for Free in Settings → License → Connect to mydba.dev (docs/licensing.md).
What AI assistants ask MyDBA is recorded, and everyone who can sign in can read it. How to turn it off: docs/shared-memory.md.
After signing in, remove the administrator password from where it is stored
(docs/install-docker-compose.md step 4, docs/install-kubernetes.md step 6, or
docs/install-ecs.md step 5): MyDBA keeps it in the stats database.

Check health later:
  <Docker Compose: cd mydba && docker compose exec -T mydba mydba-selfcheck | jq .healthy>
  <Kubernetes: kubectl -n <namespace> exec deploy/mydba -- mydba-selfcheck | jq .healthy>
  <ECS: aws ecs execute-command --cluster <cluster> --task <task> --container mydba --interactive --command "mydba-selfcheck">

Recover a password (asks for the new one twice, without showing it):
  <Docker Compose: cd mydba && docker compose exec mydba mydba-admin reset-password <email>>
  <Kubernetes: kubectl -n <namespace> exec -it deploy/mydba -- mydba-admin reset-password <email>>
  <ECS: aws ecs execute-command --cluster <cluster> --task <task> --container mydba --interactive --command "mydba-admin reset-password <email>">
```

Keep only the lines for the method you used, and say whether the administrator's email
address is the human's own or `admin@example.com`.

### Adding servers to monitor

Do not add servers through the web interface or the API when the human keeps them in a
servers file (`MYDBA_SERVERS_FILE` is set): both refuse. Follow the steps under
"For your AI assistant" in docs/servers-file.md: append an entry to the file, reference
the password as `${NAME}` or a `password_file` (never write it), run
`mydba-admin servers check --json`, redeploy, then read the `servers_file` check of
`mydba-selfcheck`. Without a licence one database on one server is collected.

## If something fails

1. Run `mydba-selfcheck` (Docker Compose: `docker compose exec -T mydba
   mydba-selfcheck`; Kubernetes: `kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba --
   mydba-selfcheck`) and read the checks that are not `ok`: each says what to do.
2. Read [Troubleshooting](docs/troubleshooting.md): docs/troubleshooting.md, which
   lists the start-up failures by the message in the container's log.
3. Stop and report to the human what failed, the command, and its output with secrets
   removed. Do not retry a step that creates, replaces or deletes something, and never
   delete a volume, a database or a namespace to start again. Running the pre-flight
   checks again is safe; if MyDBA is already running, its port check fails because
   MyDBA itself holds the port.

The `set -e` of each method's first step ends your shell at the first command that
fails. To investigate, start a new shell, set the variables again, and `cd mydba` for
Docker Compose.
