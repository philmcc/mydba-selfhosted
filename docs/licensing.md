# Licensing

What MyDBA does without a licence, how to get a free licence or a paid one, and how to
install it.

## Without a licence

MyDBA needs a licence to collect data. With no licence installed the dashboard works,
you can sign in, set it up and add **one** server, but nothing is collected. Every page
shows `MyDBA needs a licence to collect data. Get a free licence, then paste it in Settings → License.`,
**Settings → License** shows `No licence — not collecting`, and `mydba-selfcheck` warns:
`No licence is installed, so nothing is collected. One server can be added before a licence is installed. Get a free licence at https://mydba.dev/self-hosted/licence and paste it in Settings → License.`
The container's start-up log says the same. This is a warning, not a failure: the
installation itself is healthy, so `healthy` stays `true` while nothing is collected. If
you alert on `mydba-selfcheck`, alert on the `licence` check's status or on
`.licence.state` as well
([Start here: mydba-selfcheck](troubleshooting.md#start-here-mydba-selfcheck)).

The **Add Connection** dialog shows
`1 server can be added — collection is off until you install a licence` before the first
server and `1 server added — collection is off until you install a licence` after it,
with `You can still add another database on the server MyDBA already monitors.` Once you
type the host and port of a second server, it shows
`With no licence one server can be added and nothing is collected. Install a licence in Settings → License.`
and its **Add Connection** button is disabled. If an add reaches the database some other
way, it is refused with
`this installation has no licence; one server can be added before a licence is installed (servers added: 1). Get a free licence at https://mydba.dev/self-hosted/licence and paste it in Settings → License.`

So the first run is: install, add your server, paste the licence. Collection starts
within about a minute of the licence being installed, for the server you added before
it too: there is nothing to restart or resume.

## Getting a licence

**A free licence**, for one server, takes a minute: sign up at
<https://mydba.dev/self-hosted/licence> and download it (it is also emailed to you). It
costs nothing, is valid for a year, and you renew it the same way at no cost. It is not
tied to an installation, so you do not need your installation ID for it.
**Settings → License** shows it as `Free licence`.

**A paid licence** covers more servers, every server you monitor including the first.
Ask for a quote with **Need more servers?** on <https://mydba.dev/self-hosted/licence>, or
contact us at support@mydba.dev. Include your installation ID and the number of servers
you want to monitor. Licence terms are provided with your licence.

Either way a licence is a file. MyDBA checks it offline, inside the container: it never
contacts us or anyone else to check a licence, and it sends no usage data.

## Your installation ID

A paid licence is issued for one installation, identified by its installation ID (a
free licence is not tied to one). The installation ID is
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
| `free` | `No licence — not collecting` | No licence installed. Nothing is collected; one server can be added. Installing a licence starts collection. |
| `valid` | `Active`, or `Free licence` for a free licence | Collects from as many servers as the licence covers. |
| `expiring` | `Expiring soon`, or `Free licence — expiring soon` | Less than 14 days before expiry. Collects normally; `mydba-selfcheck` warns, and so does the start-up log for a mounted licence file. For a free licence, the page and the banner link to the free licence page for a new one. |
| `grace` | `Expired — grace period`, or `Free licence expired — grace period` | Up to 7 days after expiry. Collects normally; `mydba-selfcheck` warns that collection stops when the grace period ends. |
| `expired` | `Expired`, or `Free licence expired` | Collection stops. Your existing data stays readable and the container still starts. Installing a renewed licence resumes collection; for a free licence, get a new one at <https://mydba.dev/self-hosted/licence> (the page, the banner and `mydba-selfcheck` say so). |
| `invalid` | `Not valid` | The licence does not verify, or was issued for another installation. Collection stops. A mounted file in this state stops the container. |

To renew a free licence, get a new one at <https://mydba.dev/self-hosted/licence> before
the expiry date; it costs nothing. To renew a paid licence, contact us at
support@mydba.dev with your installation ID before the expiry date. Install the new
licence the same way as the first. Collection resumes on its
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
