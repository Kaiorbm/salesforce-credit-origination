/**
 * @description All SOQL for `Customer__c`.
 * @group Selectors
 */
public inherited sharing class CustomerSelector {
  private static final String BASE_FIELDS =
    'Id, Name, Document_Number__c, Email__c, Monthly_Income__c, Monthly_Debt__c, ' +
    'Credit_Score__c, Risk_Tier__c, Last_Bureau_Check__c';

  private final AccessLevel accessLevel;

  /** @description USER_MODE selector. */
  public CustomerSelector() {
    this(AccessLevel.USER_MODE);
  }

  /** @description Selector with explicit access level. @param accessLevel Access level. */
  public CustomerSelector(AccessLevel accessLevel) {
    this.accessLevel = accessLevel;
  }

  /**
   * @description Customers by Id.
   * @param ids Customer ids.
   * @return Map keyed by Id.
   */
  public Map<Id, Customer__c> selectByIds(Set<Id> ids) {
    return new Map<Id, Customer__c>(
      (List<Customer__c>) Database.queryWithBinds(
        'SELECT ' + BASE_FIELDS + ' FROM Customer__c WHERE Id IN :ids',
        new Map<String, Object>{ 'ids' => ids },
        accessLevel
      )
    );
  }

  /**
   * @description Customers by normalized document number.
   * @param documents Digits-only document numbers.
   * @return Map keyed by document number.
   */
  public Map<String, Customer__c> selectByDocumentNumbers(
    Set<String> documents
  ) {
    Map<String, Customer__c> byDocument = new Map<String, Customer__c>();
    for (
      Customer__c customer : (List<Customer__c>) Database.queryWithBinds(
        'SELECT ' +
          BASE_FIELDS +
          ' FROM Customer__c WHERE Document_Number__c IN :docs',
        new Map<String, Object>{ 'docs' => documents },
        accessLevel
      )
    ) {
      byDocument.put(customer.Document_Number__c, customer);
    }
    return byDocument;
  }
}
