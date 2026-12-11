# Selectors

All SOQL lives here: one class per object.

- Field lists are defined once, so every caller gets the same shape.
- **Access level is an explicit constructor argument.** User-facing entry points (LWC, REST, Flow, Agentforce) use the default `USER_MODE`, which enforces CRUD, FLS and sharing. System processes (event subscribers, queueables, the nightly batch) pass `SYSTEM_MODE` and say why in a comment.
- Queries use `Database.queryWithBinds(query, binds, accessLevel)`. Trade-off: we lose compile-time checking of static SOQL in exchange for a configurable access level with safe bind variables (no string concatenation of user input). Tests cover every selector method, which catches field typos at test time.
- `CreditPolicySelector` reads Custom Metadata through `getInstance` (no SOQL, cached by the platform) and lets tests inject a policy.
