/**
 * One trigger per object: no logic here, everything lives in InstallmentTriggerHandler.
 */
trigger InstallmentTrigger on Installment__c(before insert, before update) {
  new InstallmentTriggerHandler().run();
}
