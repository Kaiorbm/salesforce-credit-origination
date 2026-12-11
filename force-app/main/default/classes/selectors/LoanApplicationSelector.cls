/**
 * @description All SOQL for `Loan_Application__c`. Centralizing queries keeps
 * field lists consistent and makes the access level an explicit decision of
 * the caller: user-facing code uses USER_MODE (default), system processes
 * pass SYSTEM_MODE.
 * @group Selectors
 */
public inherited sharing class LoanApplicationSelector {
  private static final String BASE_FIELDS =
    'Id, Name, Customer__c, Requested_Amount__c, Approved_Amount__c, Term_Months__c, ' +
    'Monthly_Interest_Rate__c, Amortization_Method__c, Status__c, Purpose__c, Channel__c, ' +
    'Pre_Approval_Decision__c, Submitted_On__c, Disbursed_On__c, External_Reference__c, ' +
    'Customer__r.Document_Number__c, Customer__r.Monthly_Income__c, Customer__r.Monthly_Debt__c, ' +
    'Customer__r.Credit_Score__c';

  private final AccessLevel accessLevel;

  /** @description Selector that enforces the running user's permissions. */
  public LoanApplicationSelector() {
    this(AccessLevel.USER_MODE);
  }

  /** @description Selector with explicit access level. @param accessLevel USER_MODE or SYSTEM_MODE. */
  public LoanApplicationSelector(AccessLevel accessLevel) {
    this.accessLevel = accessLevel;
  }

  /**
   * @description Applications by Id, including the customer fields used by
   * credit decisions.
   * @param ids Application ids.
   * @return Matching applications.
   */
  public List<Loan_Application__c> selectByIds(Set<Id> ids) {
    return (List<Loan_Application__c>) Database.queryWithBinds(
      'SELECT ' + BASE_FIELDS + ' FROM Loan_Application__c WHERE Id IN :ids',
      new Map<String, Object>{ 'ids' => ids },
      accessLevel
    );
  }

  /**
   * @description Applications with the number of installments already
   * generated, to keep installment generation idempotent.
   * @param ids Application ids.
   * @return Applications with child installments (Id only).
   */
  public List<Loan_Application__c> selectWithInstallmentsByIds(Set<Id> ids) {
    return (List<Loan_Application__c>) Database.queryWithBinds(
      'SELECT ' +
        BASE_FIELDS +
        ', (SELECT Id FROM Installments__r) FROM Loan_Application__c WHERE Id IN :ids',
      new Map<String, Object>{ 'ids' => ids },
      accessLevel
    );
  }

  /**
   * @description Looks up applications by API idempotency key.
   * @param externalReferences Keys.
   * @return Matching applications.
   */
  public List<Loan_Application__c> selectByExternalReferences(
    Set<String> externalReferences
  ) {
    return (List<Loan_Application__c>) Database.queryWithBinds(
      'SELECT ' +
        BASE_FIELDS +
        ' FROM Loan_Application__c WHERE External_Reference__c IN :refs',
      new Map<String, Object>{ 'refs' => externalReferences },
      accessLevel
    );
  }
}
