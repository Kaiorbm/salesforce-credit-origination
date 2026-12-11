/**
 * @description Trigger handler for `Installment__c`: defaults `Paid_On__c`
 * when an installment is paid (runs before validation rules in the order of
 * execution, so the `Paid_Requires_Paid_On` rule only catches API loads that
 * bypass this handler).
 * @group Trigger Handlers
 */
public inherited sharing class InstallmentTriggerHandler extends TriggerHandler {
  /** @description Real trigger context. */
  public InstallmentTriggerHandler() {
    super();
  }

  /** @description Injected context. @param context Trigger context. */
  public InstallmentTriggerHandler(TriggerContext context) {
    super(context);
  }

  protected override void beforeInsert(List<SObject> newRecords) {
    defaultPaidOn((List<Installment__c>) newRecords);
  }

  protected override void beforeUpdate(
    List<SObject> newRecords,
    Map<Id, SObject> oldMap
  ) {
    defaultPaidOn((List<Installment__c>) newRecords);
  }

  private static void defaultPaidOn(List<Installment__c> installments) {
    for (Installment__c installment : installments) {
      if (installment.Status__c == 'Paid' && installment.Paid_On__c == null) {
        installment.Paid_On__c = System.today();
      }
    }
  }
}
