# Framework

Cross-cutting building blocks used by every other layer.

| Class                        | Responsibility                                                                         |
| ---------------------------- | -------------------------------------------------------------------------------------- |
| `TriggerHandler`             | Base class: dispatch per context, 3 bypass levels, recursion guard                     |
| `TriggerContext`             | Snapshot of `Trigger.*` so handlers are testable without DML                           |
| `TriggerSettings`            | Reads `Trigger_Setting__mdt` (SOQL-free, cached)                                       |
| `UnitOfWork`                 | Collects DML, orders parents/children, one savepoint, `AccessLevel` aware              |
| `Logger` / `LogEventHandler` | Buffered logs published as `Log_Event__e` (Publish Immediately), persisted to `Log__c` |

## Why it looks like this

- **One trigger per object, no logic in triggers.** Order of execution between several triggers on one object is not guaranteed; a single entry point makes it predictable.
- **Bypass levels serve different people:** the `Bypass_Triggers` custom permission is for data migration users; `Trigger_Setting__mdt.Is_Active__c` is a production kill switch that ops can flip without a deploy; `TriggerHandler.bypass()` is for code that knows a nested DML must not re-run a handler.
- **Recursion is limited by depth, not "run once".** "Run once" flags silently drop legitimate second passes (e.g. a Flow updating the same record). Here a handler may re-enter up to `Max_Loop_Count__c` times; beyond that it throws, so a real infinite loop fails loudly with a clear message.
- **Logging survives rollbacks.** Inserting `Log__c` directly would be rolled back together with the failing transaction. Publishing an event with _Publish Immediately_ behaviour decouples the log from the transaction. Trade-off: one extra event per flush (logs are buffered, so it is one publish call per transaction).
- **Unit of Work-lite rather than fflib.** It covers inserts, updates, relationships and events, which is everything this product needs, and stays readable in one file.
