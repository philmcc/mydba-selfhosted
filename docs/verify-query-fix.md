# Verify a PostgreSQL query fix

**Self-hosted preview.** Start with a [query trial](silent-query-alerts.md) that has recorded a breach. The same check works on a promoted watch. You need an active watch, an administrator and fresh query data. You can verify a fix without enabling a permanent warning.

## Record the change

1. Open **Alerts → Silent trials**. Check the database, template ID, fix target and latest run. Save the change ticket and deployment time in your handover.
2. Apply the change through your normal database release process. MyDBA does not apply SQL for you. If the change gives the query a different template ID, investigate that new template separately.
3. As soon as the change is complete, choose **Mark fix applied and verify**. This records the server time. The reference is the interval with the highest mean in the latest run.
4. Allow comparable work to run. The first interval after the marker may contain old work, so MyDBA skips it. Then it requires two consecutive qualifying intervals at or below target, each with 50% to 200% of the reference calls.

## Read the result

| Result | What to do |
| --- | --- |
| Pending | Check the last sample time and wait for fresh, complete intervals. |
| Inconclusive | Check volume, resets and gaps. Let comparable activity return. |
| Missed | A comparable interval exceeded the target. Recheck the plan, parameters and workload before trying another change. |
| Met | Record both checks and the call counts. Look for a later recurrence before closing the ticket. |

A verified investigation can reopen. Check its current state alongside the last fix result. Comparable call counts alone cannot show whether the same customers or parameter values were involved.

## Billing test

On 19 December 2026 we ran a controlled test with synthetic PostgreSQL invoices. A customer lookup averaged 0.0292 ms over 108 calls. We removed the customer index and added unrelated invoices to cross our chosen threshold. A separate invoice lookup on the same table stayed below 0.02 ms throughout.

| UTC | Mean | Calls | Interpretation |
| --- | --- | --- | --- |
| 23:29 | 52.9992 ms | 138 | First breach reopened the acknowledged test incident silently |
| 23:30 | 105.1551 ms | 102 | Collector sample waiting for evaluation at approval |
| 23:31 | 109.4921 ms | 78 | Reference interval and one warning in History |
| 23:32 | 102.3878 ms | 78 | Interval spanning the change, excluded from verification |
| 23:33 | 0.0231 ms | 90 | First complete check |
| 23:34 | 0.0274 ms | 90 | Second complete check |

The test used a 50 ms threshold, 10 call minimum and 1 ms recovery target. The administrator approved the rule without an external channel. We restored the customer index on the larger table and confirmed an index scan. Both checks met the target inside the accepted range of 39 to 156 calls.

The original preview skipped the queued 23:30 interval during promotion. The table includes it from the collector. We corrected the processing position for active trials and verified that change in a rollback test. The original trial history still has the gap.

## Hand over the evidence

With a [connected assistant](ai-assistant.md), try this request or use the same checklist yourself.

> Read the silent trial for this database and query template. Give me the change time, the reference mean and calls, the skipped interval, both fresh checks and the current investigation state. Call out any gaps or later breaches. Draft a short ticket update and keep identifiers in separate private notes. Make no changes.

Recheck at the next billing run. A short test can establish recovery for the observed work, while the next busy period tests whether it lasts.
