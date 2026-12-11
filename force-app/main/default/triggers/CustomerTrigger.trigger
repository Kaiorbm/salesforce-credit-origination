/**
 * One trigger per object: no logic here, everything lives in CustomerTriggerHandler.
 */
trigger CustomerTrigger on Customer__c(before insert, before update) {
  new CustomerTriggerHandler().run();
}
