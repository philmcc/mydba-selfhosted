# Connect your AI assistant

If you already use an AI assistant such as Claude Code, Cursor or Claude desktop, you can
let it read what MyDBA has collected and ask it questions about your databases in plain
words. This uses MCP (Model Context Protocol), a standard way for an assistant to read
from another program. MyDBA has it built in.

- **It reads, and can change alert rules only if you allow it.** The assistant sees the
  monitoring data MyDBA has collected. MyDBA never runs anything on your databases for
  it. The one thing it can change is alert rules, and only with a token an administrator
  has allowed to ([Discuss and tune alerts](#discuss-and-tune-alerts)); it cannot change
  any other MyDBA setting.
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

You need MyDBA running, and an assistant that supports MCP.

1. **Create a token.** In MyDBA, open **Settings → AI assistant access (MCP)**. Type a
   name for the token (for example `work laptop`) and choose **Create token**.
2. **Copy the line for your assistant.** MyDBA shows the token once, with a ready-made
   line for Claude Code, Cursor and Claude desktop. Copy the one for your assistant and
   paste it where that assistant keeps its MCP servers. For Claude Code that is a command
   in your terminal, like this one with your own address and token:

   ```bash manual
   claude mcp add --transport http mydba https://mydba.example.com/mcp \
     --header "Authorization: Bearer dbt_pat_…"
   ```

3. **Ask a question.** Start with "Use MyDBA: what is wrong with my database right now?"

That is all for an installation you open at `http://127.0.0.1:8080`, such as the trial.

### If your users open MyDBA at another address

MyDBA builds the line in step 2 from `PUBLIC_BASE_URL`, and refuses assistant requests
that arrive at any other address. If people reach MyDBA at, say,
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
