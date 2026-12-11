/**
 * @description Invocable action used by Flow AND exposed to Agentforce as an
 * agent action. Labels/descriptions are written for an LLM planner: they say
 * when to use the action, what each input means and what comes back.
 *
 * Bulk-safe (one query for all requests) and never throws: each request gets
 * its own success flag and error message, so one bad input doesn't fail a
 * whole Flow interview batch or an agent turn.
 * @group Invocable
 */
public with sharing class CreditPreApprovalAction {
  /** @description Action input. */
  public class Request {
    @InvocableVariable(
      label='Customer Id'
      description='Salesforce record Id of the Customer__c who wants the loan.'
      required=true
    )
    public Id customerId;

    @InvocableVariable(
      label='Requested Amount'
      description='Loan principal the customer is asking for, in the org currency. Must be greater than zero.'
      required=true
    )
    public Decimal requestedAmount;

    @InvocableVariable(
      label='Term in Months'
      description='Number of monthly installments the customer wants, for example 24.'
      required=true
    )
    public Integer termMonths;

    @InvocableVariable(
      label='Monthly Interest Rate (%)'
      description='Optional monthly interest rate in percent, e.g. 1.99. Leave empty to use the current credit policy rate.'
    )
    public Decimal monthlyInterestRate;
  }

  /** @description Action output. */
  public class Response {
    @InvocableVariable(
      label='Success'
      description='True when the evaluation ran. False means see Error Message.'
    )
    public Boolean isSuccess;

    @InvocableVariable(
      label='Decision'
      description='Pre-Approved, Manual Review or Declined. This is a pre-approval, not a final credit decision.'
    )
    public String decision;

    @InvocableVariable(
      label='Message'
      description='Plain-language explanation of the decision, safe to show to the customer.'
    )
    public String message;

    @InvocableVariable(
      label='Estimated Installment'
      description='Estimated fixed monthly installment (Price method).'
    )
    public Decimal estimatedInstallment;

    @InvocableVariable(
      label='Max Eligible Amount'
      description='Highest amount the customer can get automatically, when known.'
    )
    public Decimal maxEligibleAmount;

    @InvocableVariable(
      label='Debt-to-Income (%)'
      description='Monthly debt including the new installment divided by income.'
    )
    public Decimal debtToIncomePercent;

    @InvocableVariable(
      label='Error Message'
      description='Why the evaluation could not run (missing customer, invalid input).'
    )
    public String errorMessage;
  }

  /**
   * @description Evaluates credit pre-approval requests.
   * @param requests One request per Flow interview / agent call.
   * @return One response per request, in the same order.
   */
  @InvocableMethod(
    label='Check Credit Pre-Approval'
    description='Checks if a customer is pre-approved for a loan of a given amount and term, using the bank credit policy (score, debt-to-income and income limits). Use it when a customer asks whether they can get a loan, how much they can borrow, or what the monthly installment would be. Returns the decision, an explanation, the estimated installment and the maximum eligible amount. It does not create or submit an application.'
    category='Credit'
  )
  public static List<Response> evaluate(List<Request> requests) {
    Set<Id> customerIds = new Set<Id>();
    for (Request request : requests) {
      if (request.customerId != null) {
        customerIds.add(request.customerId);
      }
    }
    Map<Id, Customer__c> customers = new CustomerSelector()
      .selectByIds(customerIds);
    CreditPreApprovalService service = new CreditPreApprovalService();

    List<Response> responses = new List<Response>();
    for (Request request : requests) {
      responses.add(
        evaluateOne(service, customers.get(request.customerId), request)
      );
    }
    return responses;
  }

  private static Response evaluateOne(
    CreditPreApprovalService service,
    Customer__c customer,
    Request request
  ) {
    Response response = new Response();
    response.isSuccess = false;
    if (customer == null) {
      response.errorMessage = 'Customer not found or not accessible.';
      return response;
    }
    if (
      request.requestedAmount == null ||
      request.requestedAmount <= 0 ||
      request.termMonths == null ||
      request.termMonths <= 0
    ) {
      response.errorMessage = 'Requested amount and term must be greater than zero.';
      return response;
    }
    try {
      CreditPreApprovalService.Evaluation evaluation = service.evaluate(
        customer,
        request.requestedAmount,
        request.termMonths,
        request.monthlyInterestRate
      );
      response.isSuccess = true;
      response.decision = evaluation.decision;
      response.message = evaluation.reason;
      response.estimatedInstallment = evaluation.estimatedInstallment;
      response.maxEligibleAmount = evaluation.maxEligibleAmount;
      response.debtToIncomePercent = evaluation.debtToIncomePercent;
    } catch (AmortizationCalculator.CalculationException invalidInput) {
      response.errorMessage = invalidInput.getMessage();
    }
    return response;
  }
}
