# Flows

`Loan_Application_Pre_Approval`: record-triggered, **after save**, on `Loan_Application__c` when `Status__c` changes to `Submitted`.

1. Calls the Apex invocable `CreditPreApprovalAction` (the same action Agentforce uses).
2. If `isSuccess`, writes `Pre_Approval_Decision__c` and `Decision_Reason__c`.
3. Otherwise, or on a fault, routes to **Manual Review** instead of blocking the user's save.

Why Flow + Apex: admins own the orchestration (when to run, what to write back), while Apex owns the rule engine and stays unit tested. "Only when the record is updated to meet the criteria" keeps the Flow from re-running on unrelated edits. This replaces the Workflow Rule / Process Builder style of automation; both of those are retired.
