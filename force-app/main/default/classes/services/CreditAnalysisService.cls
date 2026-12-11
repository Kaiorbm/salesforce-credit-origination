/**
 * @description Bureau-backed credit analysis. For each application: call the
 * bureau, apply the credit policy, record a `Credit_Analysis__c`, update the
 * application status and refresh the customer's score.
 *
 * All callouts happen first and all DML last (callouts are not allowed after
 * uncommitted DML). Failures are isolated per application: one bad record
 * never blocks the rest of the chunk.
 * @group Services
 */
public inherited sharing class CreditAnalysisService {
  private final AccessLevel accessLevel;
  private final CreditBureauClient bureau;

  /** @description Service with explicit access level. @param accessLevel Access level. */
  public CreditAnalysisService(AccessLevel accessLevel) {
    this(accessLevel, new CreditBureauClient());
  }

  /** @description Injectable client. @param accessLevel Access level. @param bureau Client. */
  public CreditAnalysisService(
    AccessLevel accessLevel,
    CreditBureauClient bureau
  ) {
    this.accessLevel = accessLevel;
    this.bureau = bureau;
  }

  /** @description Per-chunk outcome, so the caller can decide retries. */
  public class Outcome {
    public Set<Id> analyzedIds = new Set<Id>();
    public Set<Id> retryableIds = new Set<Id>();
    public Set<Id> failedIds = new Set<Id>();
  }

  /**
   * @description Analyzes applications that are still Submitted/Under Analysis.
   * @param loanIds Applications (max ~50 per call: 1 callout + retries each).
   * @return Outcome.
   */
  public Outcome analyze(Set<Id> loanIds) {
    Outcome outcome = new Outcome();
    Credit_Policy__mdt policy = CreditPolicySelector.getActive();
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{
        Customer__c.SObjectType,
        Loan_Application__c.SObjectType,
        Credit_Analysis__c.SObjectType
      },
      accessLevel
    );
    String correlationId = Logger.correlationId();

    for (
      Loan_Application__c loan : new LoanApplicationSelector(accessLevel)
        .selectByIds(loanIds)
    ) {
      if (
        loan.Status__c != LoanApplications.STATUS_SUBMITTED &&
        loan.Status__c != LoanApplications.STATUS_UNDER_ANALYSIS
      ) {
        continue; // already decided or cancelled: idempotent re-runs are safe
      }
      try {
        CreditBureauClient.BureauScore score = bureau.fetchScore(
          loan.Customer__r.Document_Number__c,
          correlationId
        );
        registerDecision(uow, loan, score, policy);
        outcome.analyzedIds.add(loan.Id);
      } catch (CreditBureauClient.CreditBureauException bureauError) {
        if (bureauError.retryable == true) {
          outcome.retryableIds.add(loan.Id);
        } else {
          outcome.failedIds.add(loan.Id);
          Logger.error(
            'CreditAnalysisService.analyze',
            bureauError.getMessage(),
            loan.Id
          );
        }
      }
    }
    uow.commitWork();
    return outcome;
  }

  private void registerDecision(
    UnitOfWork uow,
    Loan_Application__c loan,
    CreditBureauClient.BureauScore score,
    Credit_Policy__mdt policy
  ) {
    Customer__c customer = new Customer__c(
      Id = loan.Customer__c,
      Credit_Score__c = score.score,
      Risk_Tier__c = score.riskTier,
      Monthly_Income__c = loan.Customer__r.Monthly_Income__c,
      Monthly_Debt__c = score.reportedMonthlyDebt != null
        ? score.reportedMonthlyDebt
        : loan.Customer__r.Monthly_Debt__c
    );
    CreditPreApprovalService.Evaluation evaluation = new CreditPreApprovalService(
        policy
      )
      .evaluate(
        customer,
        loan.Requested_Amount__c,
        loan.Term_Months__c.intValue(),
        loan.Monthly_Interest_Rate__c
      );

    String decision = toAnalysisDecision(evaluation.decision);
    String newStatus = decision == 'Approved'
      ? LoanApplications.STATUS_APPROVED
      : decision == 'Rejected'
          ? LoanApplications.STATUS_REJECTED
          : LoanApplications.STATUS_UNDER_ANALYSIS;

    uow.registerDirty(
      new Customer__c(
        Id = customer.Id,
        Credit_Score__c = customer.Credit_Score__c,
        Risk_Tier__c = customer.Risk_Tier__c,
        Monthly_Debt__c = customer.Monthly_Debt__c,
        Last_Bureau_Check__c = System.now()
      )
    );
    Loan_Application__c loanUpdate = new Loan_Application__c(
      Id = loan.Id,
      Status__c = newStatus,
      Decision_Reason__c = evaluation.reason
    );
    if (newStatus == LoanApplications.STATUS_APPROVED) {
      loanUpdate.Approved_Amount__c = loan.Requested_Amount__c;
    }
    uow.registerDirty(loanUpdate);
    uow.registerNew(
      new Credit_Analysis__c(
        Loan_Application__c = loan.Id,
        Score__c = score.score,
        Debt_To_Income__c = evaluation.debtToIncomePercent,
        Decision__c = decision,
        Source__c = 'Bureau',
        Bureau_Reference__c = score.reference,
        Analyzed_On__c = System.now(),
        Notes__c = evaluation.reason
      )
    );
  }

  @TestVisible
  private static String toAnalysisDecision(String preApprovalDecision) {
    if (preApprovalDecision == CreditPreApprovalService.PRE_APPROVED) {
      return 'Approved';
    }
    if (preApprovalDecision == CreditPreApprovalService.DECLINED) {
      return 'Rejected';
    }
    return 'Manual Review';
  }
}
