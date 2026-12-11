# Domain

Business rules that work on in-memory records only (no SOQL, no DML).

- `LoanApplications`: defaults, the **status state machine** (`Draft → Submitted → Under Analysis → Approved/Rejected → Disbursed`, plus `Cancelled`) and lifecycle stamps. Errors are attached to the field with `addError(field, message)` so the UI highlights the right input.
- `AmortizationCalculator`: Price (fixed installment) and SAC (constant amortization) math. Rounding is explicit (`HALF_UP` to cents) and the last row absorbs the residual so the balance closes at exactly zero.

Why pure classes: they can be called from before-triggers, services, Flow actions and controllers, and their tests run fast without data setup. The LWC `amortization` module implements the same algorithm in JavaScript; both test suites assert the same reference numbers, so the simulator and the generated installments never disagree.
