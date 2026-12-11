# Invocable actions (Flow + Agentforce)

`CreditPreApprovalAction` is one action with two consumers:

1. The record-triggered Flow `Loan_Application_Pre_Approval` calls it when an application is submitted.
2. Agentforce can use it as an **agent action** (Setup › Agentforce Assets › New Agent Action › Apex › "Check Credit Pre-Approval").

Agent-ready details

- Labels and descriptions are written for an LLM planner: _when_ to use the action, what each input means, and that it does **not** create or submit anything.
- Inputs are simple types (Id, Decimal, Integer); the rate is optional and defaults to policy.
- It never throws. Each response has `isSuccess` and `errorMessage`, so an agent can explain the problem instead of failing the turn, and one bad Flow record doesn't fail the batch.
- Bulk-safe: one SOQL for any number of requests (asserted in tests with 202 requests).
- `with sharing` and `USER_MODE`: the agent can only see customers the user can see.
