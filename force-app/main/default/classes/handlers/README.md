# Trigger handlers

One handler per object, extending `TriggerHandler`. Handlers stay thin: they route to the domain (in-memory rules in before-contexts) and services (side effects in after-contexts).

| Handler                         | Contexts                   | What it does                                                                                     |
| ------------------------------- | -------------------------- | ------------------------------------------------------------------------------------------------ |
| `CustomerTriggerHandler`        | before insert/update       | Normalizes document number (digits) and email                                                    |
| `LoanApplicationTriggerHandler` | before/after insert/update | Defaults, state machine, stamps, publishes status events, generates installments on disbursement |
| `InstallmentTriggerHandler`     | before insert/update       | Defaults `Paid_On__c` (runs before validation rules in the order of execution)                   |

The platform-event handlers (`LoanStatusChangeEventHandler`, `LogEventHandler`) use the same base class, so the same bypass and kill switch apply to event subscribers too.
