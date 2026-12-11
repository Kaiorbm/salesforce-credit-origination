/**
 * One trigger per object: no logic here, everything lives in LoanApplicationTriggerHandler.
 */
trigger LoanApplicationTrigger on Loan_Application__c(
  before insert,
  before update,
  after insert,
  after update
) {
  new LoanApplicationTriggerHandler().run();
}
