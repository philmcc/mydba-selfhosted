# MyDBA

MyDBA monitors PostgreSQL from inside your own network. It runs as one container that
collects statistics from the servers you add, scores their health continuously, shows
their queries, waits, locks and vacuum activity, and sends alerts to the channels you
choose. Everything it collects is stored in a PostgreSQL database you provide, and nothing
read from your databases leaves your network unless you set up an alert channel, AI
with your own provider key, or Amazon RDS log collection. MyDBA does make one small
call a day to mydba.dev: while it is not connected, that call carries only its
installation ID, its version, whether it is connected and a random secret that proves
it is the same installation (`MYDBA_REGISTRATION=off` switches it off); once an
administrator connects it, the daily call fetches its licence and carries the
installation's ID and version, a token that identifies the connection, and four counts
(monitored servers, replicas, databases and users); never host names, database names,
queries, query text or metrics. With an
air-gapped licence installed it makes no call on its own. Without a licence MyDBA
monitors one database on one server; to monitor more, connect the installation to a
mydba.dev account or install a licence. See the daily connection settings
([Configuration](docs/configuration.md#the-connection-to-mydbadev)).

## Try it in five minutes

You need Docker with Docker Compose, and `jq` for the check. The trial file starts
MyDBA together with a throwaway PostgreSQL container for its data, on port 8080 of this
machine only. It is for trying MyDBA, not for real monitoring: that database is not
backed up and its password is in the file. Everything the trial stores is removed by
`docker compose down --volumes`, run in the `mydba-trial` directory.

From the top of this repository:

```bash doctest group=readme-trial
mkdir -p mydba-trial
cp deploy/docker-compose/compose.eval.yml mydba-trial/compose.yml
cd mydba-trial
echo 'MYDBA_IMAGE=ghcr.io/philmcc/mydba:1.7.0' > .env
docker compose up -d --wait
# expect: Healthy
```

```bash doctest group=readme-trial
docker compose exec -T mydba mydba-selfcheck | jq '{healthy, installation_id}'
# expect: "healthy": true
```

Open <http://127.0.0.1:8080> and sign in as `admin@example.com` with the password
`change-me-trial-password`. Change the initial password when prompted. Add a server and follow [Licences](#licences) to connect the installation.

## Install it properly

Install against a stats database you run and back up, following one of these:

- [Install with Docker Compose](docs/install-docker-compose.md)
- [Install on Kubernetes](docs/install-kubernetes.md) (plain manifests or Helm)
- [Install on Amazon ECS](docs/install-ecs.md) (CloudFormation)

## Requirements

- A PostgreSQL 14 to 18 database for MyDBA's own data, holding nothing else, owned by a
  role with `CREATEROLE`.
- Somewhere to run one container: Docker, Kubernetes or Amazon ECS.
- A network path from the container to that database and to the servers you monitor.

The details are in [Requirements](docs/requirements.md).

## Licences

Without a licence, MyDBA monitors one database on one server. For all databases on
one primary, open **Settings → License → Connect to mydba.dev** and approve the
installation with your Free account. Keep the browser code private. For more servers
choose Pro or Unlimited in [account billing](https://mydba.dev/account/billing).
For a disconnected deployment use [Unlimited air-gapped setup](https://mydba.dev/docs/air-gapped).

How licences, the installation ID and licence files work is in
[Licensing](docs/licensing.md).

## Documentation

- [Requirements](docs/requirements.md)
- [Install with Docker Compose](docs/install-docker-compose.md)
- [Install on Kubernetes](docs/install-kubernetes.md)
- [Install on Amazon ECS](docs/install-ecs.md)
- [Configuration](docs/configuration.md)
- [First steps](docs/first-steps.md)
- [Manage servers from a file](docs/servers-file.md)
- [Connect your AI assistant](docs/ai-assistant.md)
- [Shared memory](docs/shared-memory.md)
- [Licensing](docs/licensing.md)
- [Upgrading](docs/upgrading.md)
- [Backup and restore](docs/backup-and-restore.md)
- [Security](docs/security.md)
- [AI](docs/ai.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Release notes](docs/release-notes.md)

## Installing with an AI agent

If an AI agent with shell access is installing MyDBA for you, point it at
[AGENTS.md](AGENTS.md). It asks you four questions (the install method, the stats
database, how people will reach MyDBA, and where to keep the secrets), runs the
pre-flight checks in `deploy/preflight.sh`, follows the same steps as the install
guides, and hands over the address, where each secret was stored and the
installation ID.

## Support

Write to support@mydba.dev, with the output of `mydba-selfcheck`
([Getting help](docs/troubleshooting.md#getting-help)). Open an issue in this repository
for a problem with the documentation or the deployment files.

## What this repository is

Documentation, deployment files and release notes. It does not contain the product's source code.

## Licence

Licence terms are provided with your licence.

MyDBA includes open-source software. Their licences are in the image:

```bash manual
docker compose exec mydba cat /usr/share/mydba/THIRD-PARTY-NOTICES.md
```
