/**
 * @description Use cases of the loan origination process. Services are the
 * transaction boundary: they orchestrate selectors, domain logic and a
 * Unit of Work, and are called by triggers, LWC, REST, Flow and Agentforce.
 * @group Services
 */
public inherited sharing class LoanApplicationService {
  private final AccessLevel accessLevel;

  /** @description USER_MODE service (user-facing entry points). */
  public LoanApplicationService() {
    this(AccessLevel.USER_MODE);
  }

  /** @description Service with explicit access level. @param accessLevel Access level. */
  public LoanApplicationService(AccessLevel accessLevel) {
    this.accessLevel = accessLevel;
  }

  /** @description Input of `createApplication`. */
  public class ApplicationInput {
    public Id customerId;
    public Decimal requestedAmount;
    public Integer termMonths;
    public Decimal monthlyInterestRate;
    public String amortizationMethod;
    public String purpose;
    public String channel;
    public String externalReference;
    public Boolean submit = false;
  }

  /**
   * @description Creates an application after checking it against the
   * active credit policy (product limits).
   * @param input Application data.
   * @return Inserted record.
   * @throws LoanApplicationService.ServiceException when outside policy limits.
   */
  public Loan_Application__c createApplication(ApplicationInput input) {
    Credit_Policy__mdt policy = CreditPolicySelector.getActive();
    List<String> errors = validateAgainstPolicy(
      input.requestedAmount,
      input.termMonths,
      policy
    );
    if (!errors.isEmpty()) {
      throw new ServiceException(String.join(errors, ' '));
    }
    Loan_Application__c application = new Loan_Application__c(
      Customer__c = input.customerId,
      Requested_Amount__c = input.requestedAmount,
      Term_Months__c = input.termMonths,
      Monthly_Interest_Rate__c = input.monthlyInterestRate,
      Amortization_Method__c = input.amortizationMethod,
      Purpose__c = input.purpose,
      Channel__c = input.channel,
      External_Reference__c = input.externalReference,
      Status__c = input.submit == true
        ? LoanApplications.STATUS_SUBMITTED
        : LoanApplications.STATUS_DRAFT
    );
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{ Loan_Application__c.SObjectType },
      accessLevel
    );
    uow.registerNew(application);
    uow.commitWork();
    return application;
  }

  /**
   * @description Product limits from the credit policy.
   * @param amount Requested amount.
   * @param term   Term in months.
   * @param policy Active policy.
   * @return Error messages (empty when valid).
   */
  public static List<String> validateAgainstPolicy(
    Decimal amount,
    Integer term,
    Credit_Policy__mdt policy
  ) {
    List<String> errors = new List<String>();
    if (
      amount == null ||
      amount < policy.Min_Amount__c ||
      amount > policy.Max_Amount__c
    ) {
      errors.add(
        'Amount must be between ' +
          policy.Min_Amount__c +
          ' and ' +
          policy.Max_Amount__c +
          '.'
      );
    }
    if (
      term == null ||
      term < policy.Min_Term_Months__c ||
      term > policy.Max_Term_Months__c
    ) {
      errors.add(
        'Term must be between ' +
          policy.Min_Term_Months__c +
          ' and ' +
          policy.Max_Term_Months__c +
          ' months.'
      );
    }
    return errors;
  }

  /**
   * @description Generates the installment schedule of disbursed loans.
   * Idempotent: loans that already have installments are skipped.
   * @param loanIds Disbursed application ids.
   * @return Number of installments created.
   */
  public Integer generateInstallments(Set<Id> loanIds) {
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{ Installment__c.SObjectType },
      accessLevel
    );
    Integer created = 0;
    for (
      Loan_Application__c loan : new LoanApplicationSelector(accessLevel)
        .selectWithInstallmentsByIds(loanIds)
    ) {
      if (
        loan.Status__c != LoanApplications.STATUS_DISBURSED ||
        !loan.Installments__r.isEmpty()
      ) {
        continue;
      }
      Decimal principal = loan.Approved_Amount__c != null
        ? loan.Approved_Amount__c
        : loan.Requested_Amount__c;
      AmortizationCalculator.Schedule schedule = AmortizationCalculator.calculate(
        principal,
        loan.Term_Months__c.intValue(),
        loan.Monthly_Interest_Rate__c == null
          ? 0
          : loan.Monthly_Interest_Rate__c,
        loan.Amortization_Method__c
      );
      Date firstDueDate = (loan.Disbursed_On__c == null
          ? System.today()
          : loan.Disbursed_On__c)
        .addMonths(1);
      for (AmortizationCalculator.Row row : schedule.rows) {
        uow.registerNew(
          new Installment__c(
            Loan_Application__c = loan.Id,
            Installment_Number__c = row.installmentNumber,
            Due_Date__c = firstDueDate.addMonths(row.installmentNumber - 1),
            Principal__c = row.principal,
            Interest__c = row.interest,
            Amount__c = row.payment,
            Outstanding_Balance__c = row.balance,
            Status__c = 'Open'
          )
        );
        created++;
      }
    }
    uow.commitWork();
    return created;
  }

  /**
   * @description Builds the platform events for status changes.
   * @param changes Status changes detected by the domain.
   * @return Events ready to publish.
   */
  public static List<Loan_Status_Change__e> buildStatusEvents(
    List<LoanApplications.StatusChange> changes
  ) {
    List<Loan_Status_Change__e> events = new List<Loan_Status_Change__e>();
    String correlationId = Logger.correlationId();
    for (LoanApplications.StatusChange change : changes) {
      events.add(
        new Loan_Status_Change__e(
          Loan_Application_Id__c = change.record.Id,
          Customer_Id__c = change.record.Customer__c,
          Old_Status__c = change.oldStatus,
          New_Status__c = change.newStatus,
          Correlation_Id__c = correlationId
        )
      );
    }
    return events;
  }

  /** @description Business rule violation. */
  public class ServiceException extends Exception {
  }
}
