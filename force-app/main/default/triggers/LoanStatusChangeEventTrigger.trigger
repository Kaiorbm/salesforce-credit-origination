/**
 * One trigger per object: no logic here, everything lives in LoanStatusChangeEventHandler.
 */
trigger LoanStatusChangeEventTrigger on Loan_Status_Change__e(after insert) {
  new LoanStatusChangeEventHandler().run();
}
