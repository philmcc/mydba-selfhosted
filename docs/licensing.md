# Licensing

What MyDBA does without a licence, how to connect it to a mydba.dev account, how to get
a licence file, and how to install it.

## Without a licence

With no licence installed MyDBA monitors **one database on one server**. The dashboard
works, you can sign in, set it up and add that server and database, and collection starts
within about a minute. **Settings → License** shows `No licence: monitoring one database on one server.`,
and `mydba-selfcheck` reports the `licence` check as `ok`:
`no licence: one database on one server`. The container's start-up log says the same.
MyDBA's own stats database is collected as well and does not count.

The **Add Connection** dialog shows
`1 server can be added — without a licence one database on it is monitored` before the first
server and `1 server added — without a licence one database on it is monitored` after it.
Once you type the host and port of a second server, it shows
`Without a licence one database on one server is monitored. Connect to mydba.dev or install a licence in Settings → License to monitor more.`
and its **Add Connection** button is disabled. Switching on a second database, on the same
server or another, is refused with a message that starts
`Without a licence this installation monitors one database on one server.` Connecting to
a mydba.dev account or installing a licence lets you monitor more; neither needs a
restart. If the one monitored database is paused
for a real fault (MyDBA stops trying a server that keeps failing), nothing is collected
until it recovers, and adding another database is still refused.

## Connecting to mydba.dev

Most installations get their licence by connecting to a mydba.dev account. The
account's plan then decides what the installation monitors, and the installation keeps
its licence renewed by itself once a day.

Routine registrations and licence refreshes run between **02:00 and 02:30 UTC**.
Each installation keeps the same minute. First registration waits up to five
minutes after startup, then runs on the next minute tick. Connecting and **Check now** do not wait for that window.
After downtime the installation catches up once. Failed refreshes retry after
60–75 minutes. An initial or manual check in the hour before the scheduled minute
covers that check. An unconnected air-gapped installation never checks in automatically.

1. An administrator opens **Settings → License** and presses **Connect to mydba.dev**.
2. Within a minute the page shows a code, a link and a 15-minute expiry. Open the link
   yourself. Keep this tab open while you approve the connection.
3. Sign in by email. Confirm the email link in the same browser, then create or select
   your organisation. If the code was not carried over, open **Installations** and enter
   the code from **Settings → License**.
4. Select **Review connection**. Compare the first eight characters of the installation ID
   with **Settings → License**. Check the organisation and plan before selecting
   **Approve connection**. Only an administrator of that organisation can approve.
5. Back in **Settings → License**, wait for the local collector to verify the signed
   licence. Check for **Active**, the expected account and plan, and a recent last check.
   Allow up to a minute after connection. In your MyDBA account, refresh **Installations** to
   see the reported usage. After changing plan, select **Check now** in the installation.

Members see the connection's state on the License page but not the code, and cannot
connect or disconnect. **Check now** asks mydba.dev for the licence at once instead of
waiting for the daily check. **Disconnect** stops the daily check and removes the
installation's connection token; the licence in use stays until it expires, and then
one database on one server is monitored again.

If the code expires before it is approved, press **Connect to mydba.dev** again for a new
one. If mydba.dev itself ends the connection, the page shows `Disconnected by mydba.dev`
and keeps the licence in use until it expires; an administrator can connect again. If
mydba.dev cannot be reached, monitoring continues; see
[mydba.dev cannot be reached](troubleshooting.md#mydbadev-cannot-be-reached).

The page also says when the plan from mydba.dev does not apply yet: when the account's
free plan is already in use by another installation, or while an air-gapped licence or
a licence installed from a file is in force (the plan from mydba.dev applies when that
licence ends).

## Getting a licence

Connect in **Settings → License** and approve the code in your browser.
Free covers all databases on one primary. For Pro, connect and refresh all monitored
servers before purchasing. Pro uses reported primary and replica counts. Connected
Unlimited covers unlimited servers. Manage plans at <https://mydba.dev/account/billing>.

For a fully disconnected installation, follow the [Unlimited air-gapped guide](https://mydba.dev/docs/air-gapped)
before starting. Install the signed file for this installation ID. MyDBA verifies
the file locally. Licence terms are provided with your licence.

By default MyDBA makes one small call a day to mydba.dev.
While it is not connected, that call carries only
its installation ID, its version, whether it is connected and a random secret that
proves it is the same installation; `MYDBA_REGISTRATION=off` switches it off. Once an
administrator connects it, the daily call fetches its licence and carries the
installation's ID and version, a token that identifies the connection, and four counts
(monitored servers, replicas, databases and users). Neither call ever
carries host names, database names, queries, query text, metrics or anything read from
the servers you monitor ([Configuration](configuration.md#the-connection-to-mydbadev)).
With an air-gapped licence installed, MyDBA makes no call on its own; it calls mydba.dev
only if an administrator connects it. An installation that once held an air-gapped
licence stays silent while a licence installed after it fails verification.

## Your installation ID

An air-gapped file is issued for one installation. The installation ID is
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
internet connection is needed, and MyDBA never contacts us to verify a licence file. Install
it either way:

- **Paste it.** Open **Settings → License**, paste the whole file under
  **Install or replace a licence**, and choose **Install**. The collector checks the
  signature within about a minute and only then replaces the current licence. The page
  then shows `The last licence was verified and installed.` or
  `The last licence was refused.` with the reason. A refused licence changes nothing.
  No restart is needed.
- **Mount it.** Mount the file into the container and set `LICENSE_FILE` to its path
  inside the container ([Configuration](configuration.md#optional)). It is checked on
  every start; a file that does not verify, or that was issued for another
  installation, stops the container
  ([The container will not start](troubleshooting.md#the-container-will-not-start)).
  A licence pasted later is used even if an older file is still mounted, and a mounted
  licence file can still govern: it is used for as long as it is the licence in force.

A licence you paste always replaces the current one if it is valid, however long ago it
was issued. While a paid licence that you installed from a file (pasted or mounted) is in
force, the installation does not use a plan from mydba.dev; the plan from mydba.dev applies
once that licence ends. A connected installation is disconnected when you paste an air-gapped
licence.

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

For connected Pro, **Servers** shows the number configured. Pro is priced per server.
Monitoring another database on the same primary does not add another primary. Replicas
are counted separately. Check **Plan and billing** in your account for the current
estimate across installations. Unlimited and Unlimited air-gapped have flat prices.

## Limits, expiry and renewal

A licence has an expiry date and may have a server limit. **Settings → License** shows
its state, the customer it was issued to and the date. Each state:

| State | The License page shows | What MyDBA does |
|---|---|---|
| `free` | `No licence: monitoring one database on one server.` | No licence installed. One database on one server is collected. Connecting to mydba.dev or installing a licence lets you monitor more. |
| `valid` | `Active`, or `Free licence` for a free licence | Collects from as many servers as the licence covers. |
| `expiring` | `Expiring soon`, or `Free licence — expiring soon` | Less than 14 days before expiry. Collects normally; `mydba-selfcheck` warns, and so does the start-up log for a mounted licence file. For Free, connect the installation to your account. |
| `grace` | `Expired — grace period`, or `Free licence expired — grace period` | Up to 7 days after expiry. Collects normally; `mydba-selfcheck` warns that only one database on one server is collected when the grace period ends. |
| `expired` | `Expired`, or `Free licence expired` | As with no licence, one database on one server is collected; the others stop. Your existing data stays readable and the container still starts. Installing a renewed licence resumes collection. For Free, connect the installation to your account. |
| `invalid` | `Not valid` | The licence does not verify, or was issued for another installation. Collection stops. A mounted file in this state stops the container. |

Connected licences refresh automatically. Use **Check now** after changing your plan.
For an air-gapped renewal, obtain a new file for the same installation ID from
your account and transfer it using your approved offline process before expiry.
For older files contact support@mydba.dev before they expire.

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
