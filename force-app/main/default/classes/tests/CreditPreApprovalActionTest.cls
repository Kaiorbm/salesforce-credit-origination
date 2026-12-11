/**
 * @description Pre-approval rules (service) and the invocable/Agentforce action.
 */
@IsTest
private class CreditPreApprovalActionTest {
  private static Customer__c customer(
    Decimal income,
    Decimal debt,
    Decimal score
  ) {
    return new Customer__c(
      Monthly_Income__c = income,
      Monthly_Debt__c = debt,
      Credit_Score__c = score
    );
  }

  private static CreditPreApprovalService service() {
    return new CreditPreApprovalService(TestDataFactory.policy());
  }

  @IsTest
  static void decisionMatrix() {
    Assert.areEqual(
      'Pre-Approved',
      service().evaluate(customer(10000, 500, 800), 20000, 24, 1.5).decision,
      'Good profile'
    );
    Assert.areEqual(
      'Declined',
      service().evaluate(customer(10000, 500, 500), 20000, 24, 1.5).decision,
      'Score below floor'
    );
    Assert.areEqual(
      'Declined',
      service().evaluate(customer(3000, 1500, 800), 20000, 24, 1.5).decision,
      'DTI too high'
    );
    Assert.areEqual(
      'Manual Review',
      service().evaluate(customer(10000, 0, 800), 210000, 120, 1.0).decision,
      'Above income multiple'
    );
    Assert.areEqual(
      'Manual Review',
      service().evaluate(customer(10000, 500, 600), 20000, 24, 1.5).decision,
      'Score needs review'
    );
    Assert.areEqual(
      'Manual Review',
      service().evaluate(customer(null, 0, 800), 20000, 24, 1.5).decision,
      'No income'
    );
  }

  @IsTest
  static void evaluationExposesNumbers() {
    CreditPreApprovalService.Evaluation evaluation = service()
      .evaluate(customer(10000, 500, 800), 10000, 12, 2);
    Assert.areEqual(
      945.60,
      evaluation.estimatedInstallment,
      'PRICE installment'
    );
    Assert.areEqual(
      14.46,
      evaluation.debtToIncomePercent,
      '(500 + 945.60) / 10000'
    );
    Assert.areEqual(200000, evaluation.maxEligibleAmount, '20x income');
  }

  @IsTest
  static void invocableIsBulkSafeAndNeverThrows() {
    TestDataFactory.usePolicy();
    List<Customer__c> customers = TestDataFactory.createCustomers(1);
    List<CreditPreApprovalAction.Request> requests = new List<CreditPreApprovalAction.Request>();
    for (Integer i = 0; i < 200; i++) {
      CreditPreApprovalAction.Request request = new CreditPreApprovalAction.Request();
      request.customerId = customers[0].Id;
      request.requestedAmount = 20000;
      request.termMonths = 24;
      requests.add(request);
    }
    CreditPreApprovalAction.Request missingCustomer = new CreditPreApprovalAction.Request();
    missingCustomer.requestedAmount = 1000;
    missingCustomer.termMonths = 12;
    requests.add(missingCustomer);
    CreditPreApprovalAction.Request invalidTerm = new CreditPreApprovalAction.Request();
    invalidTerm.customerId = customers[0].Id;
    invalidTerm.requestedAmount = 1000;
    invalidTerm.termMonths = 0;
    requests.add(invalidTerm);

    Test.startTest();
    List<CreditPreApprovalAction.Response> responses = CreditPreApprovalAction.evaluate(
      requests
    );
    Integer queries = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(202, responses.size(), 'One response per request');
    Assert.areEqual(1, queries, 'Single SOQL for 202 requests');
    Assert.isTrue(responses[0].isSuccess, 'Evaluated');
    Assert.areEqual('Pre-Approved', responses[0].decision, 'Decision');
    Assert.isFalse(
      responses[200].isSuccess,
      'Missing customer reported, not thrown'
    );
    Assert.isFalse(
      responses[201].isSuccess,
      'Invalid term reported, not thrown'
    );
  }
}
