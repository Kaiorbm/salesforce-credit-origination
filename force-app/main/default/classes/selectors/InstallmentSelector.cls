/**
 * @description All SOQL for `Installment__c`.
 * @group Selectors
 */
public inherited sharing class InstallmentSelector {
  private final AccessLevel accessLevel;

  /** @description USER_MODE selector. */
  public InstallmentSelector() {
    this(AccessLevel.USER_MODE);
  }

  /** @description Selector with explicit access level. @param accessLevel Access level. */
  public InstallmentSelector(AccessLevel accessLevel) {
    this.accessLevel = accessLevel;
  }

  /**
   * @description Query locator for open installments due before a date.
   * Selective filter on Status + Due_Date keeps the batch fast at volume.
   * @param referenceDate Installments due strictly before this date.
   * @return Query locator for a batch start method.
   */
  public Database.QueryLocator queryLocatorForOverdue(Date referenceDate) {
    return Database.getQueryLocatorWithBinds(
      'SELECT Id, Status__c, Due_Date__c, Loan_Application__c FROM Installment__c ' +
      'WHERE Status__c = \'Open\' AND Due_Date__c < :referenceDate ORDER BY Loan_Application__c',
      new Map<String, Object>{ 'referenceDate' => referenceDate },
      accessLevel
    );
  }
}
