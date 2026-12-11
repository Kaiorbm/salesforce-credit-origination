# Apex tests

- `TestDataFactory`: one place to build valid data (`build*` in memory, `create*` inserted), a pinned credit policy, fake Ids and users with permission sets.
- `CreditBureauCalloutMock`: sequence-based `HttpCalloutMock` (retries) that can simulate timeouts.
- Modern `Assert` class everywhere, with a message on every assertion.
- **Bulk:** 200-record tests for triggers, installments, the invocable action and the batch.
- **Negative paths:** invalid transitions, validation rules, 4xx/5xx/timeouts/malformed payloads, out-of-policy amounts, users without access.
- **Async:** `Test.getEventBus().deliver()` for platform events, `Test.stopTest()` for Queueables/Batch, a fake `FinalizerContext` to drive the Finalizer failure path deterministically.
- **Security:** `System.runAs` with the `Loan_Officer` permission set and with a user who has none.

| Test class                          | Covers                                                        |
| ----------------------------------- | ------------------------------------------------------------- |
| `TriggerHandlerTest`                | dispatch, bypasses, metadata switch, recursion limit          |
| `LoanApplicationTriggerHandlerTest` | defaults, state machine, Flow, installments, validation rules |
| `AmortizationCalculatorTest`        | Price/SAC reference values (same as Jest)                     |
| `CreditPreApprovalActionTest`       | decision matrix, invocable bulk behaviour                     |
| `CreditBureauClientTest`            | callout success, retry, timeout, 4xx, contract                |
| `CreditAnalysisQueueableTest`       | decisions, backoff, max attempts, Finalizer, chunking         |
| `LoanStatusChangeEventHandlerTest`  | publish → subscribe → queueable end to end                    |
| `OverdueInstallmentsBatchTest`      | batch selectivity, roll-up, scheduling                        |
| `LoanApplicationRestResourceTest`   | REST contract, idempotency, status codes                      |
| `LoanSimulatorControllerTest`       | LWC controller as different users                             |
| `FrameworkTest`                     | Unit of Work, rollback, logger persistence, masking           |
