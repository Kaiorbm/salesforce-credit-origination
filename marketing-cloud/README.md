# Marketing Cloud & Data Cloud snippets

> **Standalone snippets.** Nothing in this folder is deployed by `sf project deploy`;
> it is excluded from the SFDX package and shown here to document Marketing Cloud
> Engagement and Data Cloud skills in the same credit domain.

| File | What it shows |
| --- | --- |
| `ampscript/loan-offer-email.html` | Personalization with fallbacks, `Lookup`/`LookupOrderedRows`, locale-aware `FormatCurrency`/`FormatDate`, send-time suppression with `RaiseError`, tracked CTA with `RedirectTo` + UTM |
| `ssjs/upsert-loan-events.ssjs.html` | SSJS endpoint: JSON parsing, input validation, batch size guard, upsert into a Data Extension, structured response |
| `sql/01_email_engagement_last_30_days.sql` | `_Sent` + `_Job` + `_Open` + `_Bounce` joined on the full send key (JobID, ListID, BatchID, SubscriberID) |
| `sql/02_hard_bounce_suppression.sql` | De-duplication with `ROW_NUMBER()` for a suppression list |
| `sql/03_open_rate_by_email.sql` | KPI aggregation with `NULLIF` divide-by-zero protection |
| `data-cloud/calculated-insight-loan-engagement.sql` | Calculated Insight joining Unified Individual, a custom loan DMO and email engagement |

Notes
- Data views keep roughly six months of data; long-term reporting should snapshot into DEs.
- `_Subscribers` only exists in the parent business unit; this is why the queries use `SubscriberKey` from the event views.
- DE names and DMO field names are illustrative.
