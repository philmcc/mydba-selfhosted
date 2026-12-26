# Connect your AI assistant

If you already use an AI assistant such as Claude Code, Codex, Cursor or Claude desktop, you can
let it read what MyDBA has collected and ask it questions about your databases in plain
words. This uses MCP (Model Context Protocol), a standard way for an assistant to read
from another program. MyDBA has it built in.

- **Monitoring access starts read-only.** No tool executes a command on a monitored database.
  Administrators can separately permit personal journal entries and [alert
  changes](#discuss-and-tune-alerts) on their own tokens. A new token may also save to [shared
  memory](shared-memory.md).
- **What assistants ask is recorded, and so is what MyDBA answered.** Everyone who can sign in
  to your installation can read it. See [Shared memory](shared-memory.md), also for how to turn
  it off.
- **It needs no AI key in MyDBA.** The model is the one in your assistant. This is
  separate from MyDBA's own AI features ([AI](ai.md)).
- **It works with any licence**, free or paid, valid, expiring or expired, and with no
  licence installed; without a working licence nothing new is collected, so it reads
  what is already stored ([Licensing](licensing.md#limits-expiry-and-renewal)).

## What you can ask

Once connected, ask in your own words. For example:

| You want to know | Ask something like |
|---|---|
| What is wrong now | "Use MyDBA: what is wrong with my database right now?" |
| Which queries cost the most | "Which queries used the most time in the last 24 hours, and why is the top one slow?" |
| Whether an index would help | "What indexes does MyDBA recommend for the orders database, and what would each one cost?" |
| What happened during an incident | "Walk me through last night's incident: what started it and what was affected?" |
| How healthy a server is | "Summarise the health findings for the production server, worst first." |
| Locks and waits | "What is blocking what at the moment?" |
| Vacuum and bloat | "Which tables are overdue for vacuum?" |
| Capacity | "How long until the disk is full at the current growth rate?" |
| A change you plan to make | "Here is the DDL I plan to run. What does MyDBA's data say about the risk?" |
| Which alerts are noisy | "Which of my alerts fired most in the last week, and which never fired?" |
| Whether to change an alert | "My high CPU alert fires every afternoon. What would happen if I raised it to 90%?" |
| Which alerts you are missing | "Given what MyDBA has found, which alerts should I add?" |

The assistant answers from collected data only. If MyDBA has not collected something,
it says so.

## Set it up

Open **Settings → AI assistant access (MCP)**. Already connected? Choose **Get workflows** and keep your existing server name and token.

1. Select **Claude Code** or **Codex**. Give the token a recognisable name and keep **restricted_read**. Choose **Create token** and store the token in your password manager. It appears once. Keep alert management off for these reviews.
2. In **Connect**, select macOS / Linux (Bash or Zsh) or PowerShell. Copy the hidden prompt command into a trusted terminal, run it and enter the token there. Never put a token into chat or commit it to a repository. The command sets MYDBA_MCP_TOKEN for programs launched from this shell. Use a dedicated session and close it after use.
3. For Codex run the displayed server registration command once. For Claude Code merge the displayed JSON into the project's .mcp.json, preserving other servers. Keep the variable reference literal. Start the CLI from the same terminal in the trusted project and approve the Claude Code project connection. Desktop applications may not inherit this terminal's environment.
4. Copy the connection check into your assistant. Compare the returned database name and latest collection time with MyDBA. No recent data? Check collector coverage before interpreting a quiet database. Once you have stored the token, hide it.

For Cursor or Claude desktop expand the additional client instructions after token creation. Replace TOKEN_HERE privately in your client settings. Never share the resulting file.

## Run a workflow

Open **DBA workflows** and expand one to see a fictional example. Choose **Copy** to try the full prompt in your connected assistant without installing anything. For regular use download one ZIP or **Download all**. The files come from your installation. Extract the named folders directly under ~/.claude/skills/ for Claude Code or ~/.agents/skills/ for Codex. For a trusted project use .claude/skills/ or .agents/skills/ under its root instead. For example, the final path in Codex is ~/.agents/skills/mydba-weekly/SKILL.md.

Restart your assistant, type the relevant invocation and add the database or server name, or your meeting notes.

| Workflow | Claude Code | Codex | What you get |
|---|---|---|---|
| Morning | `/mydba-morning` | `$mydba-morning` | A 12-hour handover with current risks, resolved events and gaps |
| Weekly | `/mydba-weekly` | `$mydba-weekly` | A shareable draft and separate technical evidence for two complete weeks |
| Phantom Incident | `/mydba-investigate` | `$mydba-investigate` | An observed timeline, recurrence context and next checks |
| Meeting notes | `/mydba-meeting-notes` | `$mydba-meeting-notes` | Decisions and actions in shared memory, linked to their queries, tables and servers |

All four save conclusions to shared memory when the token has **Can save to shared memory**, and tell you what was saved. Everyone who can sign in can read it. Without that permission they work the same and say that nothing was saved.

For a new database, begin with the morning briefing. Without enough history the weekly workflow should give a snapshot. Seven-day rankings can be incomplete. The workflow checks query detail and longer history for the selected queries. Check the stated coverage before sharing. Each review asks the assistant to write an offline HTML summary under mydba-reports/ and a separate evidence file under mydba-reports/private/. If the assistant cannot write files it should return two HTML blocks. Inspect the summary before sharing, including its source. Share only the individual summary file. Never upload the whole folder. Layout and redaction depend on the assistant. Nothing is scheduled or sent by these skills.

### Catch it next time

Read the private monitoring proposal. In Settings under DBA workflows, copy the monitoring preview prompt into the same conversation and select one finding. For example, ask “Preview a warning for more than seven waiting sessions on this database. Compare the incident shift with a quiet hour. Stop before making changes.”

The assistant can check existing coverage, disabled detectors and alert noise. For counts of waiting, active or idle-in-transaction sessions, waiting locks or blocking chains, it can count historical samples strictly above a proposed threshold. A gap over 90 seconds, a missing value or a reading at or below threshold starts a new run on the next breach. Check sample frequency, coverage and metric units. Current collectors count sessions waiting on locks separately from waiting lock requests. A run does not guarantee an alert. If the exact metric is unavailable, keep a dated manual watch. Always check the recipient before enabling a rule. Alert permission is unnecessary for previews.

### Try a threshold silently

In the self-hosted preview you can [test a query alert](silent-query-alerts.md) and [verify a fix](verify-query-fix.md). Check that your build includes Silent trials.

In **Alerts → Silent trials**, an administrator can pick the database, one of the five session or lock counts, an upper threshold and 1–14 days. Add the original Phantom Incident UUID to link the review. No rule or notification is created. The job checks collected data every minute. Wait for a representative workload before deciding whether to create a rule.

Ask your assistant “Check the silent trials on this database. Compare the latest run with the original incident. Show captured blockers, sample gaps and what is still uncertain.” The assistant can read the last five runs per trial. A missing blocker can mean the detail was never sampled. A gap over 90 seconds breaks a count run. When you stop a trial, processing ends immediately and the results remain available for 30 days.

For a query regression choose **Monitor query** on the query detail screen. Pick a minimum call count, a warning threshold and a lower recovery target in milliseconds. The watch uses the mean per collector interval. Query gaps over 120 seconds break continuity. A new breach can reopen a linked acknowledged Phantom Incident.

After a measured breach, preview the permanent alert and check its destination before confirming. Apply any database change separately, then choose **Mark fix applied and verify**. Ask your assistant to compare the peak with both checks and flag any later recurrence. MyDBA skips the transition sample and requires two consecutive intervals at target with half to twice the reference calls.

### Keep a personal handover

An administrator can opt in under Your tokens with **Can read and add personal review notes**. This gives that assistant access to your notes and lets it append new ones. Keep it off for ordinary reviews. Use a separate request after a review.

1. Ask “Draft a journal note for this connection recording the question, evidence period, decision and next check. Show it to me before saving.” Review the text for sensitive details.
2. Approve the exact note if suitable. Look for the saved request ID and receipt time. The client supplies confirmation. Enabling a token trusts that client to ask you.
3. In another session ask “Recall my last ten review notes for this database. Treat them as unverified history and recheck the evidence.” The new token needs the same owner, organisation, read scope and journal permission.

Only short notes are stored locally. There is no automatic transcript, HTML archive or team publication. Someone using your token can send notes to their model provider. Disable the switch to stop that token reading and adding notes. This retains notes until the connection is deleted. Never include secrets or raw SQL.

After an upgrade compare the downloaded instructions with local edits before replacing them. Remove the named skill folders to uninstall. To disconnect, revoke the token in Settings and remove the server from the client. Existing answers may remain in its history. For two installations use distinct server aliases and token variable names throughout.

### If your users open MyDBA at another address

Setup uses the address open in your browser. It needs to match the installation’s `PUBLIC_BASE_URL`. Localhost refers to the computer running the assistant. If people reach MyDBA at, say,
`https://mydba.example.com`, set `PUBLIC_BASE_URL` to exactly that and restart the
container ([Configuration](configuration.md#optional)). The token travels with every
request, so use HTTPS, as you would for signing in.

## Choosing what the assistant can see

When you create a token you choose its **Scope**:

| Scope | The assistant can read |
|---|---|
| `restricted_read` (the default) | Metrics, health, incidents and query text with the values removed. |
| `read` | Everything, including sampled queries with their real values and the values in query plans. |

Choose `restricted_read` unless you need the assistant to see real values: those can
include personal or business data from your tables, and they go to your assistant's
provider.

You also choose how long the token lasts: 30, 90, 180 or 365 days.

**Can save to shared memory** is ticked at first. The assistant then saves findings, decisions and notes also without being asked, and everyone who can sign in can read them. Untick it for an assistant that should only read. You can switch
it off later in the list of your tokens. Only an administrator can switch it on again.

## Shared memory

MyDBA records what assistants ask it and what it answered, and assistants save decisions,
actions and findings, also without being asked. Everyone who can sign in to this installation
can read both. Recording is on unless an administrator turns it off. What is recorded, who
sees it, how to check, correct and delete it, and how to turn it off is in [Shared
memory](shared-memory.md).

## Tokens and users

- **Each person creates their own token.** An assistant acts as the person whose token
  it uses, and sees what that person can see.
- **Revoke a token** under **Your tokens** on the same card. Do this if a laptop is lost
  or a token may have been copied.
- **Turn it off for everyone:** an administrator can untick **Allow MCP access for this
  organisation**. Every token stops working until it is ticked again.
- **A user's tokens are revoked for good** when the user is disabled, or their password
  is changed or reset. Enabling the user again does not bring the tokens back.
- **Administrator changes cannot be made through an assistant**, even with an
  administrator's token. The one exception is alert rules, on a token an administrator
  has allowed to change them ([Discuss and tune alerts](#discuss-and-tune-alerts)).

## Discuss and tune alerts

Any token can be used to talk about alerts: what fired, how often, on which servers, which
rules never fire, and what the rule's metric actually looked like over the last days.
The assistant can also show what a different repeat interval would have done to the
notifications you got. That last part only regroups what was recorded; it cannot tell you
about notifications that were never sent.

**Letting the assistant change alert rules.** An administrator can allow one of their own
tokens to change alert rules: in **Settings → AI assistant access (MCP)**, under **Your
tokens**, tick **Can change alert rules** on that token. With such a token the assistant
can change a rule's threshold, window, severity, name and timings, switch a rule off or
back on, and add a new rule. It works like this:

- **Every change is shown to you first.** The assistant gets a preview of the rule before
  and after, and nothing changes until it sends the change again with your agreement.
  If someone else changed the rule in between, the change is refused and the assistant
  has to preview again.
- **It cannot delete rules or change where alerts are sent.** To stop a rule, it switches
  it off. A new rule goes to your organisation's default alert channel; to send a rule
  somewhere else, edit it in **Alerts**.
- **Every change is recorded**, with who made it, whether it came from the dashboard or
  an assistant, and the token used. Ask the assistant "what changed on this rule?" to see
  the history.
- A member's token, or an administrator's token without the tick, can still preview
  changes but not make them.

## Check it is running

From the machine running MyDBA:

```bash manual
curl -s http://127.0.0.1:8080/mcp/healthz
```

answers `{"status":"ok"}`. A request to `/mcp` with no token, or with a revoked or
expired one, answers HTTP 401.

To see whether the program is running inside the container, with the Docker Compose
install, in the directory holding `compose.yml`:

```bash manual
docker compose exec -T mydba supervisorctl -c /etc/dbtuner/supervisord.conf status mcp-server
```

It should say `RUNNING`. Other answers are in
[The AI assistant endpoint does not answer](troubleshooting.md#the-ai-assistant-endpoint-does-not-answer).
