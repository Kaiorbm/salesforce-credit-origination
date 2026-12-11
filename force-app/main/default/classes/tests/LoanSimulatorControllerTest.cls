/**
 * @description LWC controller, executed as a Loan Officer (USER_MODE matters).
 */
@IsTest
private class LoanSimulatorControllerTest {
  @IsTest
  static void parametersComeFromPolicy() {
    TestDataFactory.usePolicy();
    LoanSimulatorController.SimulationParameters parameters = LoanSimulatorController.getSimulationParameters();
    Assert.areEqual(1000, parameters.minAmount, 'Min amount');
    Assert.areEqual(120, parameters.maxTermMonths, 'Max term');
    Assert.areEqual(1.99, parameters.defaultMonthlyRate, 'Default rate');
  }

  @IsTest
  static void loanOfficerCreatesDraft() {
    User officer = TestDataFactory.createUser('Loan_Officer');
    Customer__c customer;
    System.runAs(officer) {
      customer = TestDataFactory.createCustomers(1)[0];
      Test.startTest();
      Id applicationId = LoanSimulatorController.createDraftApplication(
        customer.Id,
        15000,
        24,
        1.5,
        'SAC'
      );
      Test.stopTest();
      Loan_Application__c saved = [
        SELECT Status__c, Amortization_Method__c
        FROM Loan_Application__c
        WHERE Id = :applicationId
      ];
      Assert.areEqual('Draft', saved.Status__c, 'Draft created');
      Assert.areEqual('SAC', saved.Amortization_Method__c, 'Method kept');
    }
  }

  @IsTest
  static void outOfPolicyAmountReturnsFriendlyError() {
    Customer__c customer = TestDataFactory.createCustomers(1)[0];
    try {
      LoanSimulatorController.createDraftApplication(
        customer.Id,
        10,
        24,
        1.5,
        'PRICE'
      );
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().startsWith('Amount must be between'),
        e.getMessage()
      );
    }
  }

  @IsTest
  static void userWithoutAccessCannotCreate() {
    Customer__c customer = TestDataFactory.createCustomers(1)[0];
    User noAccess = TestDataFactory.createUser(null); // no permission set at all
    System.runAs(noAccess) {
      try {
        LoanSimulatorController.createDraftApplication(
          customer.Id,
          15000,
          24,
          1.5,
          'PRICE'
        );
        Assert.fail('Expected AuraHandledException');
      } catch (AuraHandledException e) {
        Assert.isNotNull(e.getMessage(), 'USER_MODE blocked the insert');
      }
    }
  }
}
