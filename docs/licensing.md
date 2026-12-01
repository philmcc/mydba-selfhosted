# Licensing

How MyDBA runs without a licence, what a licence changes, and how to get and install
one.

## Free mode

With no licence, MyDBA is a free trial: it monitors one PostgreSQL server, with no time
limit. Nothing needs installing and nothing expires. A licence covers every server you
monitor, including the first. **Settings → License** shows
`Free — 1 server, no licence needed`, and `mydba-selfcheck` reports
`Free mode: 1 server, no licence.`

When that server is in use, the **Add Connection** dialog shows
`Free mode: 1 server, in use` and
`You can still add another database on the server MyDBA already monitors.` Once you type
the host and port of a server that is not monitored yet, it shows
`Free mode covers one server. To monitor more, install a licence in Settings → License.`
instead, and its **Add Connection** button is disabled. A database on the server already
monitored can still be added. If an add reaches the database some other way, it is
refused with
`this installation is in free mode, which covers 1 server, and is already monitoring 1. Install a licence that covers more servers in Settings → License.`

Everything else works in free mode, including connecting an AI assistant
([Connect your AI assistant](ai-assistant.md)).

## Your installation ID

A licence is issued for one installation, identified by its installation ID. It is
created on the first start and stays the same across restarts and upgrades. Find it:

- on **Settings → License**, under **Installation ID**, with a **Copy** button;
- in the container log, on every start: `installation ID: <id>`;
- from `mydba-selfcheck`. With the Docker Compose install, in the directory holding
  `compose.yml` (the command uses `jq`, which must be installed on the machine you run it
  from; without it, run `docker compose exec -T mydba mydba-selfcheck` and read
  `installation_id` in the JSON):

```bash doctest group=licensing-installation-id
docker compose exec -T mydba mydba-selfcheck | jq -r .installation_id
# expect: -
```

## Getting a licence

Contact us at support@mydba.dev for a licence. Include your installation ID and the
number of servers you want to monitor. Licence terms are provided with your licence.

## Installing a licence

A licence is a signed file. MyDBA checks the signature itself, inside the container: no
internet connection is needed, and MyDBA never contacts us to check a licence. Install
it either way:

- **Paste it.** Open **Settings → License**, paste the whole file under
  **Install or replace a licence**, and choose **Install**. The collector checks the
  signature within about a minute and only then replaces the current licence. The page
  then shows `Last pasted licence was verified and installed.` or
  `Last pasted licence was refused.` with the reason. A refused licence changes nothing.
  No restart is needed.
- **Mount it.** Mount the file into the container and set `LICENSE_FILE` to its path
  inside the container ([Configuration](configuration.md#optional)). It is checked on
  every start; a file that does not verify, or that was issued for another
  installation, stops the container
  ([The container will not start](troubleshooting.md#the-container-will-not-start)).
  A licence pasted later is used even if an older file is still mounted.

## What counts as a server

A server is one PostgreSQL host and port.

- Several databases on one server count once.
- Each replica you add is a server of its own.
- MyDBA's own stats database, listed as **MyDBA stats database**, does not count.
- An archived connection does not count.

**Settings → License** shows **Servers** as used against the limit (for example
`1 of 1`). If more servers are configured than the licence covers, it lists them under
`Not monitored — over licence limit`: the oldest servers stay monitored and the rest
are not collected until you remove a server or install a licence that covers more.

## Limits, expiry and renewal

A licence has an expiry date and may have a server limit. **Settings → License** shows
its state, the customer it was issued to and the date. Each state:

| State | The License page shows | What MyDBA does |
|---|---|---|
| `free` | `Free — 1 server, no licence needed` | No licence installed. Collects from one server. |
| `valid` | `Active` | Collects from as many servers as the licence covers. |
| `expiring` | `Expiring soon` | Less than 14 days before expiry. Collects normally; `mydba-selfcheck` warns, and so does the start-up log for a mounted licence file. |
| `grace` | `Expired — grace period` | Up to 7 days after expiry. Collects normally; `mydba-selfcheck` warns that collection stops when the grace period ends. |
| `expired` | `Expired` | Collection stops. Your existing data stays readable and the container still starts. Installing a renewed licence resumes collection. |
| `invalid` | `Not valid` | The licence does not verify, or was issued for another installation. Collection stops. A mounted file in this state stops the container. |

To renew, contact us at support@mydba.dev with your installation ID before the expiry
date, and install the new licence the same way as the first. Collection resumes on its
own when a valid licence is installed after an expiry: there is nothing to restart.

## Moving or rebuilding an installation

The installation ID is kept in the stats database, so it moves with it. Restoring a
backup of the stats database, onto the same PostgreSQL server or a new one, under the
same database name or another, brings back the same installation ID and the licence
installed in it: the licence stays valid and nothing needs re-issuing
([Backup and restore](backup-and-restore.md#restoring)). A licence you mount with
`LICENSE_FILE` must be copied to the new machine too, or the container does not start.

A new installation into an empty database gets a new installation ID, and a licence
issued for the old one is refused there as issued for another installation. To move
MyDBA, restore a backup rather than installing again; if the old stats database is
lost and there is no backup, contact us at support@mydba.dev with both installation IDs
for a licence for the new one.

Going back to an older image after an upgrade can change what your licence file means
to MyDBA: see [Licence files across versions](upgrading.md#licence-files-across-versions).
