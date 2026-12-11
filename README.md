# Credit Origination on Salesforce: a senior developer reference implementation

![CI](https://github.com/YOUR-GITHUB-USER/salesforce-credit-origination/actions/workflows/ci.yml/badge.svg)

A small but complete **loan origination product** built on the Salesforce Platform: customers apply for credit, an instant policy pre-approval runs, a credit bureau is queried asynchronously, decisions are recorded, and disbursed loans get an amortization schedule that is monitored nightly for overdue installments.

It is written the way I build production systems: a layered Apex architecture, a trigger framework, secure-by-default data access, resilient integrations, tested LWC, and CI with static analysis.

> **Author:** YOUR NAME · [GitHub](https://github.com/YOUR-GITHUB-USER) · [LinkedIn](https://www.linkedin.com/in/YOUR-LINKEDIN/)
> Senior Salesforce Developer since 2013 · 12x Salesforce Certified
> All code is original and generic, written for this portfolio. It contains no client code or data.

---

## What this demonstrates

| Senior competency                                                     | Where to look                                                                                                                            |
| --------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| Trigger framework (one trigger per object, bypass, recursion control) | `classes/framework/TriggerHandler.cls`, `triggers/`, `Trigger_Setting__mdt`                                                              |
| Layered architecture (Selector / Domain / Service / Unit of Work)     | `classes/selectors`, `classes/domain`, `classes/services`, `classes/framework/UnitOfWork.cls`                                            |
| Security: CRUD/FLS/sharing                                            | `USER_MODE` / `AccessLevel`, `Security.stripInaccessible`, `with/inherited sharing`, least-privilege permission sets, custom permissions |
| Async processing                                                      | Queueable + **Transaction Finalizer** + backoff, Batch + Schedulable, **Platform Events** pub/sub                                        |
| Integration: outbound                                                 | `CreditBureauClient`: Named + External Credential, timeout, retry/backoff, PII masking, `HttpCalloutMock`                                |
| Integration: inbound                                                  | `LoanApplicationRestResource`: strict contract, validation, idempotency, proper status codes                                             |
| Flow + Apex + AI                                                      | Record-triggered Flow calling `@InvocableMethod`, written to be an **Agentforce agent action**                                           |
| LWC                                                                   | `loanSimulator`: `@wire` + imperative Apex, SLDS, accessibility, error handling, **Jest tests**                                          |
| Testing discipline                                                    | `TestDataFactory`, `Assert` class, 200-record bulk tests, negative paths, mocks, `runAs`                                                 |
| Observability                                                         | Structured logger on `Log_Event__e` (Publish Immediately) so logs survive rollbacks, correlation ids                                     |
| Configuration over code                                               | Credit rules in `Credit_Policy__mdt`, kill switches in `Trigger_Setting__mdt`                                                            |
| Tech-debt prevention                                                  | Flow instead of Workflow/Process Builder, ESLint, Prettier (Apex), PMD ruleset, GitHub Actions                                           |
| Marketing Cloud / Data Cloud                                          | `marketing-cloud/`: AMPscript, SSJS, data view SQL, a Calculated Insight (standalone snippets)                                           |

## Architecture

```mermaid
flowchart LR
    subgraph Entry points
        UI[LWC loanSimulator]
        API[REST /loan-applications/v1]
        FLOW[Record-triggered Flow]
        AGENT[Agentforce action]
        TRG[Triggers]
    end
    subgraph Apex
        CTRL[Controllers / REST resource / Invocable]
        HND[Trigger handlers]
        SVC[Services]
        DOM[Domain<br/>state machine, amortization]
        SEL[Selectors<br/>AccessLevel]
        UOW[Unit of Work]
        LOG[Logger]
    end
    subgraph Async
        PE((Loan_Status_Change__e))
        SUB[Event subscriber]
        Q[CreditAnalysisQueueable<br/>+ Finalizer]
        BATCH[OverdueInstallmentsBatch]
    end
    BUREAU[(Credit bureau<br/>Named Credential)]
    LOGOBJ[(Log__c)]

    UI --> CTRL
    API --> CTRL
    FLOW --> CTRL
    AGENT --> CTRL
    TRG --> HND
    CTRL --> SVC
    HND --> DOM
    HND --> SVC
    SVC --> DOM
    SVC --> SEL
    SVC --> UOW
    HND -- publish after commit --> PE
    PE --> SUB --> Q
    Q --> SVC
    Q -- callout --> BUREAU
    BATCH --> SEL
    LOG -- Log_Event__e --> LOGOBJ
```

Lifecycle of an application: `Draft → Submitted → Under Analysis → Approved / Rejected → Disbursed` (or `Cancelled`), enforced by `LoanApplications` (domain) and protected by validation rules.

## Design decisions and trade-offs

| Decision                                              | Why                                                                                                  | Trade-off                                                                         |
| ----------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Custom trigger framework instead of a managed package | Small, readable, with exactly the controls we need (3 bypass levels, depth-based recursion guard)    | Fewer features than larger frameworks                                             |
| Recursion guard by **depth** with a loud failure      | "Run once" flags silently skip legitimate re-entries (e.g. a Flow updating the same record)          | A real loop throws instead of quietly passing                                     |
| `AccessLevel` passed into selectors/UoW               | User-facing code runs in `USER_MODE`; system processes opt into `SYSTEM_MODE` explicitly and visibly | Dynamic SOQL (`queryWithBinds`) loses compile-time field checks; tests compensate |
| Platform Event between the save and the bureau        | The user's save never waits for, or is rolled back by, an external system                            | Eventual consistency: the decision arrives a few seconds later                    |
| Retry via async re-enqueue with backoff               | Apex cannot sleep; `System.enqueueJob(job, delay)` gives real backoff                                | Up to ~15 minutes to exhaust retries (by design)                                  |
| Logs through a Publish Immediately event              | Logs survive the rollback of the failing transaction                                                 | One event publish per transaction (buffered)                                      |
| Rules in Custom Metadata                              | Business tunes the credit policy without a deployment, and it is deployable/versioned                | Policy changes still need the right Setup permission                              |
| Client-side amortization in LWC that mirrors Apex     | Instant UX; parity guaranteed by shared reference tests                                              | The algorithm exists twice (by intent, kept small)                                |
| Pre-approval in Flow + Apex invocable                 | Admins own orchestration; developers own a tested rule engine; Agentforce reuses the same action     | Two artifacts to review instead of one                                            |

## Folder map

```
.
├── force-app/main/default
│   ├── classes
│   │   ├── framework     TriggerHandler, TriggerContext, TriggerSettings, UnitOfWork, Logger
│   │   ├── handlers      One handler per object
│   │   ├── domain        LoanApplications (state machine), AmortizationCalculator
│   │   ├── selectors     SOQL with explicit AccessLevel
│   │   ├── services      Use cases / transaction boundary
│   │   ├── integration   Credit bureau client, inbound REST resource
│   │   ├── async         Queueable + Finalizer, Batch + Schedulable, event subscriber
│   │   ├── invocable     Flow / Agentforce action
│   │   ├── controllers   LWC controller
│   │   └── tests         Test classes, TestDataFactory, HTTP mock
│   ├── triggers          One trigger per object (no logic)
│   ├── lwc               loanSimulator, amortization (+ Jest tests)
│   ├── flows             Record-triggered pre-approval Flow
│   ├── objects           Custom objects, fields, validation rules, events, CMDT types
│   ├── customMetadata    Trigger settings, default credit policy
│   ├── permissionsets    Loan_Officer, Credit_Integration, Loan_Operations_Admin, Data_Migration
│   ├── customPermissions Bypass_Triggers, Bypass_Validation_Rules
│   ├── namedCredentials / externalCredentials   Credit bureau (placeholders, no secrets)
│   └── tabs
├── marketing-cloud       AMPscript, SSJS, SFMC SQL, Data Cloud SQL (standalone snippets)
├── pmd                   Apex PMD ruleset
├── scripts               Demo data, job scheduling, REST examples
└── .github/workflows     CI: ESLint, Prettier, LWC Jest, PMD, optional deploy validation
```

Each folder has its own README explaining its reasoning.

## Run it

### Local checks (no org needed)

```bash
npm install
npm run lint               # ESLint for LWC
npm run prettier:verify    # Prettier for Apex, LWC and metadata
npm run test:unit:coverage # LWC Jest with coverage thresholds
pmd check --dir force-app --rulesets pmd/apex-ruleset.xml   # requires PMD 7 + Java
```

### Deploy to a scratch org

```bash
sf org login web --set-default-dev-hub --alias devhub
sf org create scratch --definition-file config/project-scratch-def.json --alias credit --set-default --duration-days 7
sf project deploy start --source-dir force-app
sf org assign permset --name Loan_Operations_Admin
sf apex run --file scripts/apex/seed-demo-data.apex
sf apex run --file scripts/apex/schedule-jobs.apex
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 20
sf org open
```

After deploying, set the bureau API key in **Setup › Named Credentials › External Credentials › Credit Bureau › Principals** (and point the Named Credential URL to a real or mock endpoint). Add the **Loan Simulator** component to the Customer record page with Lightning App Builder.

### CI

`.github/workflows/ci.yml` runs lint, Prettier, Jest and PMD on every push and PR. The `validate-deploy` job (check-only deploy plus `RunLocalTests`) is **disabled by default**. To turn it on, set the repository variable `ENABLE_ORG_VALIDATION=true` and the secret `SFDX_AUTH_URL`.

## Verification status

| Check                                                                                          | Status                                                                                                                               |
| ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| ESLint (LWC)                                                                                   | passing                                                                                                                              |
| Prettier, incl. `prettier-plugin-apex` (parses every Apex class/trigger with the Apex grammar) | passing                                                                                                                              |
| LWC Jest (12 tests, coverage thresholds)                                                       | passing                                                                                                                              |
| PMD 7 with `pmd/apex-ruleset.xml`                                                              | 0 violations                                                                                                                         |
| `sf project convert source` (metadata well-formed)                                             | passing                                                                                                                              |
| Apex compile and Apex tests                                                                    | **Need an org.** Run the scratch org steps above. The Apex was parsed and statically analysed but not compiled against an org schema |

---

## Resumo em português

Implementação de referência de um **produto de originação de crédito** em Salesforce: cliente, proposta de empréstimo, pré-aprovação instantânea por política (Flow + Apex invocável, pronto para Agentforce), consulta assíncrona a um bureau de crédito via Named Credential (Platform Event → Queueable com Finalizer e retry com backoff), geração de parcelas Price/SAC no desembolso e batch noturno de parcelas em atraso. Inclui framework de triggers (uma trigger por objeto, bypass por Custom Metadata ou Custom Permission, controle de recursão), arquitetura em camadas (Selector/Domain/Service/Unit of Work), segurança com `USER_MODE` e `stripInaccessible`, API REST inbound idempotente, LWC simulador com testes Jest, testes Apex em massa (200 registros) com mocks, snippets de Marketing Cloud/Data Cloud e CI com ESLint, Prettier e PMD. Todo o código é original e genérico, sem código ou dados de clientes.

## License

MIT. See `LICENSE`.
