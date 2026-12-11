# Data model

```mermaid
erDiagram
    Customer__c ||--o{ Loan_Application__c : "applies for (Lookup, Restrict delete)"
    Loan_Application__c ||--o{ Credit_Analysis__c : "analyzed by (Master-Detail)"
    Loan_Application__c ||--o{ Installment__c : "repaid by (Master-Detail)"
```

| Object                  | Notes                                                                                                                                                              |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `Customer__c`           | `Document_Number__c` is a unique external Id (integration key). Field history on income, debt, score and tier                                                      |
| `Loan_Application__c`   | Status picklist driven by a state machine in Apex. Roll-ups: `Total_Scheduled_Amount__c`, `Overdue_Installments__c`. `External_Reference__c` gives API idempotency |
| `Credit_Analysis__c`    | Audit trail of each bureau decision                                                                                                                                |
| `Installment__c`        | `Days_Overdue__c` formula; status set nightly by the batch                                                                                                         |
| `Log__c`                | Persistent application log                                                                                                                                         |
| `Loan_Status_Change__e` | Platform event, Publish After Commit                                                                                                                               |
| `Log_Event__e`          | Platform event, Publish Immediately (survives rollback)                                                                                                            |
| `Trigger_Setting__mdt`  | Per-handler kill switch and recursion limit                                                                                                                        |
| `Credit_Policy__mdt`    | Credit rules as configuration                                                                                                                                      |

**Validation rules** guard data from every channel (UI, API, data loads): amount and term ranges, approved ≤ requested, financial terms locked after disbursement, and score ranges. Each one has `NOT($Permission.Bypass_Validation_Rules)` so data migrations can be run under the `Data_Migration` permission set instead of deactivating rules in production.

**Permission sets** (`permissionsets/`): `Loan_Officer`, `Credit_Integration` (API user plus the bureau's External Credential principal), `Loan_Operations_Admin` and `Data_Migration`. Least privilege: nobody gets Modify All, and only the admin set can delete.
