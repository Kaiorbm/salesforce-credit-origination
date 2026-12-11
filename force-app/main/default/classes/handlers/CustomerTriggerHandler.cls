/**
 * @description Trigger handler for `Customer__c`: normalizes the document
 * number (digits only) and email so lookups and the unique index behave
 * consistently regardless of the entry channel.
 * @group Trigger Handlers
 */
public inherited sharing class CustomerTriggerHandler extends TriggerHandler {
  private static final Set<Integer> VALID_DOCUMENT_LENGTHS = new Set<Integer>{
    11,
    14
  };

  /** @description Real trigger context. */
  public CustomerTriggerHandler() {
    super();
  }

  /** @description Injected context. @param context Trigger context. */
  public CustomerTriggerHandler(TriggerContext context) {
    super(context);
  }

  protected override void beforeInsert(List<SObject> newRecords) {
    normalize((List<Customer__c>) newRecords);
  }

  protected override void beforeUpdate(
    List<SObject> newRecords,
    Map<Id, SObject> oldMap
  ) {
    normalize((List<Customer__c>) newRecords);
  }

  @TestVisible
  private static void normalize(List<Customer__c> customers) {
    for (Customer__c customer : customers) {
      if (customer.Document_Number__c != null) {
        customer.Document_Number__c = customer.Document_Number__c.replaceAll(
          '[^0-9]',
          ''
        );
        if (
          !VALID_DOCUMENT_LENGTHS.contains(customer.Document_Number__c.length())
        ) {
          customer.addError(
            Customer__c.Document_Number__c,
            'Document number must have 11 or 14 digits.'
          );
        }
      }
      if (customer.Email__c != null) {
        customer.Email__c = customer.Email__c.trim().toLowerCase();
      }
    }
  }
}
