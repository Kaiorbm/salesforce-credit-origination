# Async

| Class                          | Pattern                                                             |
| ------------------------------ | ------------------------------------------------------------------- |
| `LoanStatusChangeEventHandler` | Platform Event subscriber (Apex trigger on `Loan_Status_Change__e`) |
| `CreditAnalysisQueueable`      | Queueable + `Database.AllowsCallouts`, chunking, retry with backoff |
| `CreditAnalysisFinalizer`      | Transaction Finalizer: recovers from unhandled failures             |
| `OverdueInstallmentsBatch`     | Batchable + Stateful + Schedulable nightly job                      |

## Flow of a submitted application

```mermaid
sequenceDiagram
    participant U as User / API
    participant T as LoanApplicationTrigger
    participant F as Pre-Approval Flow
    participant E as Loan_Status_Change__e
    participant S as Event subscriber
    participant Q as CreditAnalysisQueueable
    participant B as Credit bureau
    U->>T: Status = Submitted
    T->>E: publish (after commit)
    F->>F: CreditPreApprovalAction (instant, no callout)
    E-->>S: delivered asynchronously
    S->>Q: enqueue (chunked)
    Q->>B: callout via Named Credential
    alt transient failure
        Q->>Q: re-enqueue with backoff (2, 4, 8 min)
    else unhandled exception
        Q-->>Q: Finalizer re-enqueues the chunk
    end
    Q->>U: Credit_Analysis__c + status Approved / Rejected / Under Analysis
```

## Decisions

- **Why a platform event between the save and the callout?** The user's save is never slowed down by the bureau, and a bureau outage cannot roll back the user's transaction. `PublishAfterCommit` guarantees we never analyze an application that was rolled back.
- **Two retry paths.** Business retries (bureau said 503) are handled in `execute`; crashes (limits, row locks) are handled by the Finalizer, which runs even when the job fails.
- **Attempts are tracked per record**, so a job mixing new and retried ids handles both correctly. Only one child job is enqueued per execution (platform limit).
- **Batch uses `allOrNone = false`** so one locked row never fails a 200-record chunk; failures are logged with the record id. It runs in `SYSTEM_MODE` because it is a system process.
- In tests, chained Queueables cannot run; the job records the would-be child (`lastChainedJob`, `lastChainedDelay`) so retry/backoff is still asserted.
