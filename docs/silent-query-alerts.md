# Test a query alert without paging

**Self-hosted preview.** Use a build with **Alerts → Silent trials** and the **Query mean execution time** option. These controls may be missing in the public trial image. An administrator sets up the watch. Members can review evidence. No AI account is required.

Suppose your weekly review flags an invoice lookup. You want to know if it slows down again during the next billing run. Start with a silent trial. It uses the query statistics MyDBA already collects and creates no alert events or notifications.

## Choose the right query

1. Open **Queries**, select the billing database and inspect the lookup. Check that it has recent call counts and execution times. If those are missing, check collector coverage and query statistics before starting.
2. Compare the mean time per call with the number of calls. A busy query can use more total time even when each call is still fast. Use this trial when the question is about time per call.
3. Choose **Monitor query**. Confirm the database and template ID on the form. If you came from an incident, open **Review recurrences or start a linked trial** on the Phantom Incident instead. Check the prefilled incident ID, choose the query metric and enter the template ID from the same database.

Link only an incident you want to revisit. A new run after that incident ended and was acknowledged makes it unread and unacknowledged again, even during a silent trial. Its original time window stays intact. A repeated symptom can have a different cause.

## Set a testable threshold

Here are the values we used in a synthetic billing exercise. Choose your own from normal activity and the point at which someone would take action.

| Field | Example | Decision |
| --- | --- | --- |
| Above (ms) | 50 | Investigate a mean strictly above this value |
| Min calls | 10 | Ignore intervals with too little work |
| Fix target (ms) | 1 | Decide what recovery should look like before changing anything |
| Days | 7 | Include the next billing run, within the 1 to 14 day limit |

Choose **Start silent trial**. MyDBA checks new data every minute. It divides total execution time by calls in each collector interval. A single very slow request can hide in that mean. For a report of one bad request, keep the request timestamp and check the application trace too.

## Review before you approve

Open the trial after the busy period. Compare the runs with the billing schedule. Consecutive high samples count as one run. Expand it for the peak interval and call count. Resets, too few calls and gaps longer than 120 seconds interrupt continuity. If no samples arrived, investigate coverage before drawing a conclusion.

After a measured breach, choose **Preview permanent alert**. Check the database, threshold and delivery destination. Confirm only if somebody has a reason to act. A fresh sample from the same ongoing run can trigger a warning after approval. Old samples do not generate retrospective warnings.

With no default destination, warnings appear in **History** only. Adding a default channel later can change delivery. The permanent query rule has a 30 minute cooldown. Disable it to suspend warnings while observations continue. Deleting it stops the watch.

Next, [verify a query fix](verify-query-fix.md) or [connect an assistant](ai-assistant.md) to compare the evidence in a review.
