# Services

Use cases and the transaction boundary. Services orchestrate selectors, domain logic and a `UnitOfWork`, and are called from triggers, LWC, REST, Flow and Agentforce.

| Service                    | Use case                                                                                          |
| -------------------------- | ------------------------------------------------------------------------------------------------- |
| `LoanApplicationService`   | Create applications within policy limits, generate installments (idempotent), build status events |
| `CreditPreApprovalService` | Instant rules-based pre-approval from `Credit_Policy__mdt` (no callouts)                          |
| `CreditAnalysisService`    | Bureau-backed analysis: callouts first, DML last, per-record failure isolation                    |

Design notes

- Credit rules live in **Custom Metadata**, so the business can tune score floors, DTI limits and income multiples without code changes.
- `CreditAnalysisService` returns an `Outcome` (analyzed / retryable / failed) instead of throwing, so the async layer decides what to retry.
- Services accept an `AccessLevel` so the same use case can run as the user or as a system process.
