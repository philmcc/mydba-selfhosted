# AI

How MyDBA's AI features work with a provider key you supply, what is sent to the
provider and what is not, and how to connect your own AI assistant.

## What it is

MyDBA can use a language model to explain query plans, suggest tuning changes, review a
database's configuration and health, investigate incidents, answer the questions on the
AI Analysis page and explain a query in the Query Analyzer. These features stay hidden
until an administrator sets AI up.

**MyDBA contains no AI key of its own.** You choose the provider and supply the key. No
environment variable turns AI on ([Configuration](configuration.md#no-longer-read)).

AI Analysis works for a single server as well as a cluster: within about five minutes of
a server being added it appears under its own name in the AI Analysis picker
(`Select a server or cluster…`). MyDBA's own stats database is not offered there.

### Not included

| Not included | What you see |
|---|---|
| Automatic AI analysis of phantom incidents | Phantom detection works; **Run full analysis** is not shown. |
| Fix query | Not offered. |
| Questions without enough history | The rightsizing and configuration questions need 7 days of system-metric history from at least one server in the cluster, the capacity question 14, and the pgvector questions need pgvector data. Until then the question says so and nothing is sent. |

## Setting it up

Open **Settings → AI** (administrators only).

1. Choose a **Provider**. The **Model** is filled in for you where the provider has a
   default; you can change it.
2. Paste the **API key**. It is stored encrypted in the stats database and is never
   shown again: after a save the card says `A key is stored.`
3. Choose **Save**, then **Test connection**.

| Provider | Requests go to | Model filled in | Key |
|---|---|---|---|
| OpenAI | `https://api.openai.com/v1` | `gpt-5.4` | your OpenAI key |
| Anthropic | `https://api.anthropic.com/v1` | `claude-sonnet-5-5` | your Anthropic key |
| OpenRouter | `https://openrouter.ai/api/v1` | `openai/gpt-5.6-luna` | your OpenRouter key |
| Custom OpenAI-compatible endpoint | the **Base URL** you enter | none | optional |

Once saved, the card names the one host requests go to, for example
`Requests go to api.openai.com and nowhere else.` That host, on port 443 or your custom
endpoint's port, is the only outbound connection AI needs; open a route to it if your
network blocks outbound traffic ([Security](security.md#outbound-connections)). The AI
service does not use `HTTPS_PROXY`: the provider must be reachable directly.

Changing the provider, or the custom base URL, deletes the stored key: a key never
follows the setup to a new address.

### The custom endpoint

- MyDBA calls `<base URL>/chat/completions` in the OpenAI format, for example a model
  gateway or an inference server inside your own network.
- The base URL starts with `http://` or `https://`, names a host and contains no user
  name, password, query string or fragment. Port 0 and ports above 65535 are refused.
- Plan explanation, query tuning and database analysis need JSON mode
  (`response_format`); incident analysis needs streaming. **Test connection** sends one
  small request of each kind and warns if either is missing. On success it says
  `Connected to your custom endpoint. The model answered.`
- Redirects are never followed. MyDBA sends only the model you configured.
- If the endpoint uses a certificate from your own certificate authority, mount the CA
  bundle (PEM) into the container and set `NODE_EXTRA_CA_CERTS` to its path.

### If something goes wrong

| What you see | What it means |
|---|---|
| `AI is not set up on this installation. An administrator can set it up in Settings → AI.` | No provider is stored, or it was removed. |
| `The AI provider returned an error (HTTP <n>). The details are in the MyDBA container log.` | The provider answered with an error, often a wrong key or model. The container log has `ai_provider_error_response`. |
| `MyDBA did not send the AI request because it named a model other than the one set in Settings → AI. The details are in the MyDBA container log.` | A feature asked for another model than the one you set (MyDBA sends only that one). The container log has `ai_provider_model_substitution_refused`, and the provider error logged just before it is the real failure. |
| `The AI provider answered with a redirect, which MyDBA does not follow. Enter the final address in Settings → AI.` | Usually a base URL missing `/v1`, or `http` where the server redirects to `https`. |
| `MyDBA could not reach the AI provider at <host>. Check the address in Settings → AI and that the MyDBA container can connect to it.` | DNS, a firewall, or a stopped endpoint. |
| `AI service is not running. Check the MyDBA container log.` | The AI service stopped or could not start, for example because the stats database's `pg_hba.conf` refuses the `ai_service` login. Fix the cause, then restart the container. |
| `The AI request took too long. Try again.` | No answer within the time limit. |
| `MyDBA could not check your session. Try again in a moment.` | The stats database could not be asked whether you are still allowed in. You stay signed in. |
| `Your session has ended. Sign in again.` (`session_rejected`) | Your session is over: it is more than 24 hours old, your account was disabled, or your password was changed or reset. Sign in again. |

## What is sent to the provider

Nothing is sent until AI is set up, and nothing is sent in the background: a request
goes to the provider only when someone uses an AI feature, and only to the provider set
in **Settings → AI**. "Normalised" SQL has its literal values replaced by `$1`, `$2`, ….

| Feature | Where | Sent |
|---|---|---|
| Plan explanation | Query detail → Advice → **Explain This Plan** | The query text (normalised); the EXPLAIN plan (a plan captured with EXPLAIN ANALYZE or auto_explain can contain literal values); MyDBA's plan findings; PostgreSQL version, the database name and the connection's cloud provider label (`self-hosted` when none is set); the query's statistics; definitions of the tables and indexes it uses; PostgreSQL settings. |
| Query tuning | Query detail → Advice → **AI Tuning Recommendations** | Everything plan explanation sends, plus captured samples of the query **with literal values**. |
| AI SQL analysis | Query detail → Advice → **AI SQL analysis** | The query text (normalised), its statistics, table, index and constraint definitions, table sizes, PostgreSQL settings, PostgreSQL version, whether the server is a replica, the connection's name in MyDBA and the database name. |
| Database analysis | Health Check → **Run AI Analysis** | Health scores and findings; PostgreSQL version, the database name and the cloud provider label; the busiest queries (normalised, first 200 characters) and their statistics; plan summaries; index and table statistics; settings; installed extensions; pgvector index and setting summaries when present; for a cluster, its name, members and their **host names**. |
| Incident analysis | **Incidents** → Investigate an Incident | The description and time ranges you type; metrics over those ranges; **live session query text with literal values** and application names; query samples **with literal values**; captured plans; **PostgreSQL log lines** (message, detail and hint); **pg_cron job commands** and their messages; database role names of sessions holding back cleanup; alerts, earlier incidents, findings and settings; database and cluster names. |
| AI Analysis questions and "What's happening now?" | **AI Analysis**, **What's happening now?** | The evidence the question gathers for the chosen server or cluster: metrics, settings, findings, alerts, names, and for workload questions **query text, with literal values for live sessions**. Every report keeps the exact data sent under **Data the AI saw**. |
| Query Analyzer explainer | **Query Analyzer** | The SQL you paste, exactly as typed (literal values included); the analyzer's findings; definitions of the tables and columns it references (CHECK constraint literals masked); workload statistics for matching queries; column statistics (`n_distinct`, `null_frac`) only if "Share column statistics with AI" is on in **Settings → Analyzer preferences** (off by default). `most_common_vals` and `most_common_freqs` are never sent. |
| Test connection | **Settings → AI** | A fixed prompt and the model name. No data from your databases. |

Every request carries your key, sent only to that provider (a custom endpoint saved
without a key is sent the placeholder `not-needed`), and the model name.

## What is never sent

- The passwords MyDBA stores to connect to the servers you monitor. MyDBA does not put
  them into any request to the provider.
- Your AI key, to anyone but the provider it belongs to.
- Anything to us: MyDBA does not contact us for AI or for anything else.

**What can carry a secret.** Query text with literal values, query samples, PostgreSQL
log lines and pg_cron job commands are sent as MyDBA collected them; nothing scrubs
them. If your own SQL, logs or scheduled jobs contain a secret (for example an
`ALTER ROLE … PASSWORD '…'` statement caught in a live session, or a connection string
with a password in a pg_cron command), it can be among what is sent. The features that
send these are marked above.

## Turning it off

**Settings → AI** → **Remove AI setup**, then **Remove**. The stored key is deleted and
the AI features are hidden for everyone. Saved reports and analyses stay in the stats
database. Removing the setup is the only off switch.

## Connect your AI assistant (MCP)

MyDBA includes an MCP (Model Context Protocol) server, so an AI assistant you already use
(Claude Code, Cursor, Claude desktop or another MCP client) can read the monitoring data
MyDBA has collected. It is read-only: MyDBA never runs anything on your databases, and it
runs no model of its own here. It answers at `/mcp` on the web interface's address and
port.

It works in free mode and with any licence except one that is not valid (and not in the
first moments of a first start, before the licence has been checked). With a licence
in the `expired` state it keeps working, as the dashboards do
([Licensing](licensing.md#limits-expiry-and-renewal)).

1. Set `PUBLIC_BASE_URL` to the address your users type into the browser and restart
   the container ([Configuration](configuration.md#optional)). MyDBA refuses browser
   requests to `/mcp` from any other address and builds the links it gives your
   assistant from it.
2. Open **Settings → AI assistant access (MCP)**. Under **Create a token**, enter a
   **Token name**, choose a **Scope** and how long it lasts (**Expires after** 30, 90,
   180 or 365 days), then **Create token**:
   - `restricted_read`: metrics, health, incidents and normalised query text. Raw query
     samples and plan literals are withheld.
   - `read`: everything, including raw query samples and literal values from plans.

   The token (`dbt_pat_…`) is shown once, with ready-made snippets for Claude Code,
   Cursor and Claude desktop. Copy it then.
3. Add it to your client. For Claude Code, with your own address and token:

   ```bash manual
   claude mcp add --transport http mydba https://mydba.example.com/mcp \
     --header "Authorization: Bearer dbt_pat_…"
   ```

4. Ask it something, for example "Use MyDBA: what is wrong with my database right now?"

**Tokens and users.** Revoke a token from **Your tokens** on the same card. An
administrator can untick **Allow MCP access for this organisation** to stop every token.
When a user is disabled, or their password is changed or reset, their tokens are revoked
for good; enabling the user again does not bring them back. An assistant acts as the
person whose token it uses, and an administrator-only change cannot be made through it,
even with an administrator's token.

**Check it is running.** From the Docker host:

```bash manual
curl -s http://127.0.0.1:8080/mcp/healthz
```

answers `{"status":"ok"}`. A request to `/mcp` with no token, or a revoked or expired
one, answers HTTP 401. To see whether the endpoint's program is running inside the
container, with the Docker Compose install, in the directory holding `compose.yml`:

```bash manual
docker compose exec -T mydba supervisorctl -c /etc/dbtuner/supervisord.conf status mcp-server
```

It should say `RUNNING`; other answers are in
[The AI assistant endpoint does not answer](troubleshooting.md#the-ai-assistant-endpoint-does-not-answer). The token travels in the `Authorization` header, so serve MyDBA
over HTTPS, as you would for signing in.
