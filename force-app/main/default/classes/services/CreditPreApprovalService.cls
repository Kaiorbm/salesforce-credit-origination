/**
 * @description Instant, rules-based pre-approval (no external calls). Used by
 * the record-triggered Flow, the Agentforce action and the simulator.
 * Rules come from `Credit_Policy__mdt`, so the business tunes them without code.
 *
 * Decision order (first match wins):
 * 1. no income or no score            -> Manual Review
 * 2. score below manual-review floor  -> Declined
 * 3. debt-to-income above maximum     -> Declined
 * 4. amount above income multiple     -> Manual Review (with max eligible)
 * 5. score below auto-approval score  -> Manual Review
 * 6. otherwise                        -> Pre-Approved
 * @group Services
 */
public inherited sharing class CreditPreApprovalService {
  public static final String PRE_APPROVED = 'Pre-Approved';
  public static final String MANUAL_REVIEW = 'Manual Review';
  public static final String DECLINED = 'Declined';

  private final Credit_Policy__mdt policy;

  /** @description Uses the active policy. */
  public CreditPreApprovalService() {
    this(CreditPolicySelector.getActive());
  }

  /** @description Uses an explicit policy. @param policy Policy. */
  public CreditPreApprovalService(Credit_Policy__mdt policy) {
    this.policy = policy;
  }

  /** @description Result of an evaluation. */
  public class Evaluation {
    public String decision;
    public String reason;
    public Decimal estimatedInstallment;
    public Decimal debtToIncomePercent;
    public Decimal maxEligibleAmount;
  }

  /**
   * @description Evaluates a credit request for a customer.
   * @param customer    Customer with income, debt and score populated.
   * @param amount      Requested principal.
   * @param termMonths  Term in months.
   * @param monthlyRate Monthly rate in percent (null = policy default).
   * @return Evaluation.
   */
  public Evaluation evaluate(
    Customer__c customer,
    Decimal amount,
    Integer termMonths,
    Decimal monthlyRate
  ) {
    Evaluation result = new Evaluation();
    Decimal rate = monthlyRate == null
      ? policy.Default_Monthly_Rate__c
      : monthlyRate;
    result.estimatedInstallment = AmortizationCalculator.pricePayment(
      amount,
      termMonths,
      rate
    );

    Decimal income = customer.Monthly_Income__c;
    Decimal currentDebt = customer.Monthly_Debt__c == null
      ? 0
      : customer.Monthly_Debt__c;
    if (income == null || income <= 0 || customer.Credit_Score__c == null) {
      return decide(
        result,
        MANUAL_REVIEW,
        'Income or credit score not available; an analyst must review.'
      );
    }
    result.maxEligibleAmount = (income * policy.Max_Income_Multiple__c)
      .setScale(2);
    result.debtToIncomePercent = ((currentDebt + result.estimatedInstallment) *
      100)
      .divide(income, 2, RoundingMode.HALF_UP);

    if (customer.Credit_Score__c < policy.Manual_Review_Min_Score__c) {
      return decide(
        result,
        DECLINED,
        'Credit score below the minimum accepted by the policy.'
      );
    }
    if (result.debtToIncomePercent > policy.Max_Debt_To_Income__c) {
      return decide(
        result,
        DECLINED,
        'Debt-to-income of ' +
          result.debtToIncomePercent +
          '% exceeds the ' +
          policy.Max_Debt_To_Income__c +
          '% limit.'
      );
    }
    if (amount > result.maxEligibleAmount) {
      return decide(
        result,
        MANUAL_REVIEW,
        'Requested amount is above the automatic limit of ' +
          result.maxEligibleAmount +
          '.'
      );
    }
    if (customer.Credit_Score__c < policy.Min_Score__c) {
      return decide(
        result,
        MANUAL_REVIEW,
        'Credit score requires analyst review.'
      );
    }
    return decide(
      result,
      PRE_APPROVED,
      'Within policy: score, debt-to-income and amount limits met.'
    );
  }

  private static Evaluation decide(
    Evaluation result,
    String decision,
    String reason
  ) {
    result.decision = decision;
    result.reason = reason;
    return result;
  }
}
