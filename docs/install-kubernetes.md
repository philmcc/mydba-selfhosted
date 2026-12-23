# Install on Kubernetes

How to run MyDBA on Kubernetes, either from the plain manifests or with the Helm
chart, against a PostgreSQL database you provide, how to check that it is working,
and how to remove it again. Tested on Kubernetes 1.35.0 with a single-node cluster.

## What you need

- **A cluster and `kubectl` access** to it, allowed to create a namespace and,
  in it, a Deployment, a Service, a ConfigMap, a Secret and a PersistentVolumeClaim.
- **For the Helm method, Helm** (tested with Helm 4.1).
- **A default storage class**, for a 1 GiB volume that keeps the built-in
  collector's previous counters. With Helm you can do without it:
  `persistence.enabled: false` loses only the per-query statistics since the last
  collection each time the pod is replaced.
- **A stats database** that meets the [requirements](requirements.md#stats-database),
  reachable from the cluster's pods: PostgreSQL 14 to 18, a database used by MyDBA
  alone, and a role that owns it and has CREATEROLE. Have its host name (as a pod
  sees it), port, database name, role name and password to hand.
- **The MyDBA image** where the cluster's nodes can pull it. If your registry
  needs credentials, create an image pull Secret (with Helm, list it in
  `imagePullSecrets`; with the manifests, add `imagePullSecrets` to
  `deployment.yaml`).
- **`jq`** on the machine you type commands on.
- **This folder**: the MyDBA documentation and deployment files. The commands below
  are typed from the folder that holds `docs/` and `deploy/`.

What was tested is exactly what the first paragraph says. No cloud provider's
Kubernetes, no ingress controller and no storage class other than the test
cluster's default were tested. The chart's optional Ingress (off by default) was
rendered and validated, not served through a controller.

Before you start, know the limits this installation has:

- **One MyDBA container per stats database.** Never two at once, including during
  an update: every start sets new passwords for the logins MyDBA's own programs use
  inside the stats database, so a second container breaks the first. The manifests
  and the chart run one replica with the `Recreate` strategy, which stops the old
  pod before the new one starts. Do not change either, do not scale the Deployment
  and do not add a HorizontalPodAutoscaler. The chart refuses `replicaCount`.
  A Deployment does not promise at most one pod when a node is lost: Kubernetes
  can start a replacement while the old pod may still be running on a node it
  cannot reach. If that happens, stop the old pod on that node, or shut the node
  down, before the new one starts. Do not force-delete the old pod
  (`kubectl delete pod --force`) while its node may still be running it.
- **One MyDBA installation per PostgreSQL server**, not only per database. The
  roles MyDBA creates are shared by every database on a server, so the first start
  of a second installation on the same server stops and names the roles that already
  exist (`this PostgreSQL server already has roles MyDBA would take over`); two
  installations would break each other's logins. Give each installation (each environment, for example) its own server.
- **The stats database holds nothing else.**
- **Never expose MyDBA to the internet.** The Service is `ClusterIP`: reach MyDBA
  with `kubectl port-forward`, or through an Ingress with TLS that only your
  network can reach.
- **Without a licence MyDBA monitors one database on one server.** The dashboard
  works and collection starts; an invalid licence collects nothing. On an image with connected licensing, open **Settings → License** and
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

Every command takes the namespace from `MYDBA_NAMESPACE`. Set it in your shell
first, then follow one of the two methods:

```bash manual
export MYDBA_NAMESPACE=mydba
```

The first start, and every upgrade, applies MyDBA's database migrations before
the web port answers: usually a minute or two, longer on a large or slow stats
database. Kubernetes allows 30 minutes for this before it restarts the container.
To allow more, raise `failureThreshold` of the `startupProbe` in `deployment.yaml`
(minutes x 6), or set `startupProbe.allowanceMinutes` with Helm. While the
container is migrating, its log says `applying migrations` and names each one;
if instead it ends with a line containing `FATAL:`, it is stuck, and that line says
why (`kubectl -n "$MYDBA_NAMESPACE" logs deployment/mydba`, and `--previous` for a
container that was restarted).

### With plain manifests

The Secret takes the two passwords from `STATS_DB_PASSWORD` and `ADMIN_PASSWORD`
in your shell. Set them first: `read -rs` asks for a value without showing it, so
the passwords are not written to your shell history (step 2 puts them in files in a
private temporary directory only while it runs). The commands work in bash and zsh.
`ADMIN_PASSWORD` is the first administrator's password, at least 12 characters,
used only on the first start.

```bash manual
printf 'Stats database password: '; read -rs STATS_DB_PASSWORD; echo; export STATS_DB_PASSWORD
printf 'First administrator password: '; read -rs ADMIN_PASSWORD; echo; export ADMIN_PASSWORD
```

1. Create the namespace:

   ```bash doctest group=k8s-manifests
   kubectl create namespace "$MYDBA_NAMESPACE"
   ```

2. Create the Secret `mydba` from the two passwords in your shell.
   `secret.example.yaml` shows its shape; it is not applied by the steps below, so
   applying the manifests never replaces your Secret with example values. Each
   password goes into a file in a temporary directory only you can open, which is
   removed when the step ends, also if a command fails, so no password is ever an
   argument of `kubectl` (visible to other users in the process list). The commands
   run in a subshell (the parentheses), so the clean-up does not replace anything
   your own shell does on exit.

   ```bash doctest group=k8s-manifests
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

3. Copy the manifests into a directory of your own:

   ```bash doctest group=k8s-manifests fills=mydba-k8s/config.env
   cp -R deploy/kubernetes/manifests mydba-k8s
   ```

4. Edit `mydba-k8s/config.env` and change these lines:

   - `STATS_DB_HOST`: the stats database server's host name **as a pod sees it**
     (for a PostgreSQL in the same cluster, its Service's name, for example
     `postgres.databases.svc.cluster.local`).
   - `STATS_DB_NAME`, `STATS_DB_USER`: the database and the role.
   - `STATS_DB_PORT` if the server does not listen on 5432.
   - `ADMIN_EMAIL`: the first administrator's email address, used to sign in.

   When the connection leaves the cluster, use TLS with your CA's certificate: put
   it in a Secret, uncomment the `stats-ca` volume and mount in
   `mydba-k8s/deployment.yaml`, and uncomment `STATS_DB_SSLMODE=verify-full` and
   `STATS_DB_SSLROOTCERT` in `config.env`
   ([TLS to the stats database](configuration.md#tls-to-the-stats-database)). With a
   private CA, also set `SELF_MONITOR_STATS_DB=false` (Helm: an `extraEnv` entry):
   MyDBA's monitoring of its own stats database does not use this CA file, so that
   connection would fail its certificate check:

   ```bash manual
   kubectl -n "$MYDBA_NAMESPACE" create secret generic mydba-stats-ca --from-file=ca.crt=./stats-ca.pem
   ```

   A licence file and the container's own TLS certificate are mounted the same
   way; `deployment.yaml` shows both. Every other setting is described in
   [Configuration](configuration.md): add it to `config.env`.

5. Apply the manifests and wait until MyDBA is ready. The first start creates
   MyDBA's tables in the stats database, usually in a minute or two:

   ```bash doctest group=k8s-manifests
   kubectl apply -n "$MYDBA_NAMESPACE" -k mydba-k8s
   kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
   # expect: successfully rolled out
   ```

   If it does not roll out, read the reason with
   `kubectl -n "$MYDBA_NAMESPACE" logs deployment/mydba`: the last line containing
   `FATAL:` says what to change
   ([The container will not start](troubleshooting.md#the-container-will-not-start)).

6. Sign in (see [Check it worked](#check-it-worked)), then remove the first
   administrator's password from the Secret. It is stored in the stats database;
   the Secret no longer needs it:

   ```bash manual
   kubectl -n "$MYDBA_NAMESPACE" patch secret mydba --type=json -p='[{"op": "remove", "path": "/data/ADMIN_PASSWORD"}]'
   ```

To change a setting later, edit `config.env`, apply again, and restart the pod:
MyDBA reads its settings when the container starts.

```bash manual
kubectl apply -n "$MYDBA_NAMESPACE" -k mydba-k8s
kubectl -n "$MYDBA_NAMESPACE" rollout restart deployment/mydba
```

### With Helm

1. Create the namespace:

   ```bash doctest group=k8s-helm
   kubectl create namespace "$MYDBA_NAMESPACE"
   ```

2. Write your settings to `my-values.yaml`. It will hold the passwords, so only you
   may read it, and it stays out of version control:

   ```bash doctest group=k8s-helm fills=my-values.yaml
   touch my-values.yaml
   chmod 600 my-values.yaml
   cat > my-values.yaml <<'VALUES'
   image:
     reference: ghcr.io/philmcc/mydba:1.6.0
   statsDatabase:
     host: change-me-stats-database-host
     port: 5432
     name: change-me-stats-database-name
     user: change-me-stats-database-role
     password: change-me-stats-database-password
   admin:
     email: change-me@example.com
     password: change-me-at-least-12-characters
   VALUES
   ```

3. Edit `my-values.yaml`: `statsDatabase` is the stats database, with `host` as a
   pod sees it; `admin` is the first administrator, used only on the first start.
   Leave `image.reference` as it is.

   To keep the passwords out of the file, create a Secret holding
   `STATS_DB_PASSWORD` (and `ADMIN_PASSWORD`) and give its name as
   `statsDatabase.existingSecret` (and `admin.existingSecret`) instead of
   `password`. For TLS to the stats database, set `statsDatabase.sslMode:
   verify-full` and `statsDatabase.sslRootCert.existingSecret` to a Secret holding
   your CA's certificate under the key `ca.crt`; with a private CA, also add
   `SELF_MONITOR_STATS_DB` with the value `"false"` under `extraEnv` (see the
   manifests' step 4 for why). `deploy/kubernetes/helm/mydba/values.yaml`
   lists every value; the chart refuses any value it does not know.

4. Install the chart and wait until MyDBA is ready. The first start creates MyDBA's
   tables and takes a minute or two:

   ```bash doctest group=k8s-helm
   helm install mydba deploy/kubernetes/helm/mydba -n "$MYDBA_NAMESPACE" -f my-values.yaml
   kubectl -n "$MYDBA_NAMESPACE" rollout status deployment/mydba --timeout=30m
   # expect: successfully rolled out
   ```

5. Sign in (see [Check it worked](#check-it-worked)), then delete the `password`
   line under `admin` in `my-values.yaml` and apply the change. A changed setting
   replaces the pod, so MyDBA is away for the short time a restart takes:

   ```bash manual
   helm upgrade mydba deploy/kubernetes/helm/mydba -n "$MYDBA_NAMESPACE" -f my-values.yaml
   ```

## Check it worked

Ask MyDBA for its health report, then open it from your machine. The commands are
the same for both methods. Ready is not yet healthy: the pod is ready as soon as
the web interface answers, and the programs inside it settle over the next minute,
so the first command below asks every 10 seconds, for up to five minutes, until
the report says healthy, and the second shows the report.

### With plain manifests

```bash doctest group=k8s-manifests
for attempt in $(seq 1 30); do kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && break; sleep 10; done
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq '{healthy, installation_id, image_version, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
```

`"healthy": true` means the stats database, the migrations, every program in the
container, the web interface and the collector all answered. `not_ok` lists any
check that is not `ok`, with what to do; in the first minutes after a start a
program that is still starting shows there as a `warning`, which does not make
MyDBA unhealthy. Without a licence the `licence` check is `ok` and says
`no licence: one database on one server` ([Without a licence](licensing.md#without-a-licence)).
`installation_id` is
this installation's ID: a paid licence is issued for it
([Your installation ID](licensing.md#your-installation-id)).

Forward a port on your machine to MyDBA, and leave the command running:

```bash manual
kubectl -n "$MYDBA_NAMESPACE" port-forward svc/mydba 8080:80
```

Open <http://127.0.0.1:8080> and sign in with the first administrator's email
address and password. Continue with
[First steps](first-steps.md#add-your-first-server).

### With Helm

```bash doctest group=k8s-helm
for attempt in $(seq 1 30); do kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck > /dev/null && break; sleep 10; done
kubectl -n "$MYDBA_NAMESPACE" exec deploy/mydba -- mydba-selfcheck | jq '{healthy, installation_id, image_version, not_ok: [.checks[] | select(.status != "ok")]}'
# expect: "healthy": true
```

```bash manual
kubectl -n "$MYDBA_NAMESPACE" port-forward svc/mydba 8080:80
```

Open <http://127.0.0.1:8080> and sign in. `helm status mydba -n "$MYDBA_NAMESPACE"`
prints both commands again.

## Undo it

Removing MyDBA from the cluster keeps everything it stored: its history, users,
settings and stored passwords are in the stats database, and installing again
against the same database brings back the same installation ID, users and servers.
The 1 GiB volume is removed with the rest; it held only the collector's previous
counters.

### With plain manifests

```bash doctest group=k8s-manifests
kubectl delete -n "$MYDBA_NAMESPACE" -k mydba-k8s
kubectl -n "$MYDBA_NAMESPACE" delete secret mydba
kubectl -n "$MYDBA_NAMESPACE" get pvc,deployment,secret,configmap -l app.kubernetes.io/name=mydba
# expect: No resources found
```

### With Helm

```bash doctest group=k8s-helm
helm uninstall mydba -n "$MYDBA_NAMESPACE" --wait
kubectl -n "$MYDBA_NAMESPACE" get pvc,deployment,secret,configmap -l app.kubernetes.io/name=mydba
# expect: No resources found
```

Left behind with either method: the namespace, any Secret you created yourself
(for example `mydba-stats-ca`), and the stats database. Delete the namespace once
nothing else is in it, and delete `mydba-k8s` or `my-values.yaml`: they describe
your stats database, and `my-values.yaml` may hold its password.

```bash manual
kubectl delete namespace "$MYDBA_NAMESPACE"
```

**To remove MyDBA's data too. This cannot be undone.** Back up the stats database
first if you may want it again ([Backup and restore](backup-and-restore.md#steps)).
Then, connected with `psql` as the stats database's role, delete the stats database
and the roles MyDBA created. Replace `mydba_stats` with your stats database's name,
and drop the roles only if nothing else on that PostgreSQL server uses these names:

```bash manual
psql -d postgres -v ON_ERROR_STOP=1 -c 'DROP DATABASE mydba_stats'
psql -d postgres -v ON_ERROR_STOP=1 -c 'DROP ROLE IF EXISTS authenticator, authenticated, web_anon, collector_role, collector_writer, webhook_service, mcp_service, ai_service, executor_api, mydba_servers_file, mydba_statsdb_monitor'
```

The role you created for MyDBA is left for you to remove.

## Upgrading on Kubernetes

Change the image to the new version — `image.reference` in `my-values.yaml` and
`helm upgrade`, or the `image:` line in `mydba-k8s/deployment.yaml` and `kubectl
apply -k` — and Kubernetes replaces the pod rather than rolling it: the old pod
stops before the new one starts, so expect a short gap while the new one applies
its migrations. Read [Upgrading](upgrading.md) before you start.

## Recovering a password

If nobody can sign in, set a new password for an administrator from inside the
running container. It asks for the new password twice, without showing it:

```bash manual
kubectl -n "$MYDBA_NAMESPACE" exec -it deploy/mydba -- mydba-admin reset-password you@example.com
```

See [Locked out](troubleshooting.md#locked-out).
