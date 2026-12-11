# Lightning Web Components

| Bundle          | Purpose                                                                                           |
| --------------- | ------------------------------------------------------------------------------------------------- |
| `loanSimulator` | Simulator for Customer record pages: amount, term, rate, Price/SAC, schedule table, save as Draft |
| `amortization`  | Service module (no UI) with the amortization math, shared by components                           |

Decisions

- **@wire + imperative Apex:** product limits come from a cacheable `@wire`; saving uses imperative Apex.
- **Client-side calculation** gives instant feedback without server round trips. It mirrors the Apex `AmortizationCalculator`, and both test suites assert the same numbers.
- **Money in integer cents** in JavaScript avoids floating-point drift.
- **Accessibility:** native labelled `lightning-input`s, `role="alert"` for errors, `aria-live="polite"` on the summary, `aria-label` on the table, and a spinner with alternative text.
- **SLDS only:** utility classes and base components; the CSS is limited to the table's scroll area.
- **Error handling:** `reduceError` normalizes every Apex/LDS error shape into one message.

Tests (`__tests__`): wire emit/error with `createApexTestWireAdapter`, imperative Apex mock resolve/reject, toast event, method switch, range validation and the disabled state. Run them with `npm run test:unit:coverage` (coverage thresholds are enforced in `jest.config.js`).
