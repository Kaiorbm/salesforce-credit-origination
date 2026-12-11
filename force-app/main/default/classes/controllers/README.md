# Controllers

`LoanSimulatorController` backs the `loanSimulator` LWC.

- `getSimulationParameters` is `cacheable=true` and used with `@wire` (cached by Lightning Data Service).
- `createDraftApplication` is imperative because DML is never cacheable.
- Errors become `AuraHandledException` with `setMessage` so the component shows a meaningful message; technical details are logged. Cacheable methods cannot publish events, so that method doesn't log.
- `with sharing` + `USER_MODE` in the service: the component can never do more than the user could in the standard UI (asserted with a user who has no permission set).
