# Integration

## Outbound: `CreditBureauClient`

- Endpoint and auth come from the **`Credit_Bureau` Named Credential + External Credential** (`namedCredentials/`, `externalCredentials/`). The API key is a placeholder you set in Setup after deploy; no secrets are in source control.
- PII goes in a POST body, never in the URL, and is masked in logs (`Logger.mask`).
- Explicit 10-second timeout. Transient errors (timeouts, 408/429/5xx) are retried immediately inside the transaction; if they persist the exception is marked `retryable` and the Queueable reschedules with **exponential backoff** (Apex cannot sleep, so backoff happens between async jobs).
- 4xx and contract violations are permanent failures: logged, not retried.
- Tests use `CreditBureauCalloutMock`, which can serve a sequence of responses and simulate timeouts.

## Inbound: `LoanApplicationRestResource`

`POST /services/apexrest/loan-applications/v1` and `GET .../v1/{externalReference}`

- Strict contract (`JSON.deserializeStrict`): unknown fields are rejected.
- All validation errors are returned at once (400), with a `correlationId` for support.
- **Idempotent POST** using `externalReference` (unique external Id): retries from the partner never create duplicates.
- Status codes: 201 created, 200 existing, 400 invalid, 404 not found, 422 business rule (unknown customer, outside policy), 500 unexpected (logged, no stack trace leaked).
- Runs in `USER_MODE` as the integration user (`Credit_Integration` permission set) and responses go through `Security.stripInaccessible`.
