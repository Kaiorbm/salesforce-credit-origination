/**
 * @description Behaviour of the Loan Application trigger: defaults, state
 * machine, lifecycle stamps, events and installment generation. Bulk (200).
 */
@IsTest
private class LoanApplicationTriggerHandlerTest {
  private static final Integer BULK_SIZE = 200;

  @TestSetup
  static void setup() {
    TestDataFactory.createCustomers(20);
  }

  private static List<Customer__c> customers() {
    return [SELECT Id FROM Customer__c LIMIT 200];
  }

  @IsTest
  static void bulkInsertAppliesDefaults() {
    List<Loan_Application__c> applications = new List<Loan_Application__c>();
    for (Customer__c customer : customers()) {
      for (Integer i = 0; i < BULK_SIZE / 20; i++) {
        Loan_Application__c application = TestDataFactory.buildApplication(
          customer.Id
        );
        application.Status__c = null;
        application.Monthly_Interest_Rate__c = null;
        application.Amortization_Method__c = null;
        applications.add(application);
      }
    }
    Test.startTest();
    insert applications;
    Test.stopTest();

    Decimal defaultRate = CreditPolicySelector.getActive()
      .Default_Monthly_Rate__c;
    for (Loan_Application__c saved : [
      SELECT Status__c, Monthly_Interest_Rate__c, Amortization_Method__c
      FROM Loan_Application__c
    ]) {
      Assert.areEqual('Draft', saved.Status__c, 'Default status');
      Assert.areEqual('PRICE', saved.Amortization_Method__c, 'Default method');
      Assert.areEqual(
        defaultRate,
        saved.Monthly_Interest_Rate__c,
        'Default rate from policy'
      );
    }
    Assert.areEqual(
      BULK_SIZE,
      [SELECT COUNT() FROM Loan_Application__c],
      'All records inserted'
    );
  }

  @IsTest
  static void invalidTransitionIsBlocked() {
    Loan_Application__c application = TestDataFactory.createApplications(
      customers(),
      1
    )[0];
    application.Status__c = 'Disbursed';
    Database.SaveResult result = Database.update(application, false);
    Assert.isFalse(result.isSuccess(), 'Draft -> Disbursed must fail');
    Assert.isTrue(
      result.getErrors()[0].getMessage().contains('Invalid status transition'),
      'Clear error message'
    );
  }

  @IsTest
  static void cannotInsertInFinalStatus() {
    Loan_Application__c application = TestDataFactory.buildApplication(
      customers()[0].Id
    );
    application.Status__c = 'Approved';
    Database.SaveResult result = Database.insert(application, false);
    Assert.isFalse(
      result.isSuccess(),
      'New applications cannot start Approved'
    );
  }

  @IsTest
  static void submitStampsDateAndPublishesEvent() {
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(800));
    List<Loan_Application__c> applications = TestDataFactory.createApplications(
      customers(),
      BULK_SIZE
    );

    Test.startTest();
    TestDataFactory.advance(applications, new List<String>{ 'Submitted' });
    Test.stopTest();

    for (Loan_Application__c saved : [
      SELECT Submitted_On__c, Pre_Approval_Decision__c
      FROM Loan_Application__c
    ]) {
      Assert.isNotNull(saved.Submitted_On__c, 'Submitted_On__c stamped');
      Assert.areEqual(
        'Pre-Approved',
        saved.Pre_Approval_Decision__c,
        'Flow ran the pre-approval action'
      );
    }
  }

  @IsTest
  static void disbursementGeneratesInstallmentsOnce() {
    List<Loan_Application__c> applications = TestDataFactory.createApplications(
      customers(),
      BULK_SIZE
    );
    for (Loan_Application__c application : applications) {
      application.Term_Months__c = 6;
    }
    update applications;

    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(800));
    TriggerHandler.bypass('LoanStatusChangeEventHandler'); // keep the test focused on installments
    Test.startTest();
    TestDataFactory.advance(
      applications,
      new List<String>{ 'Submitted', 'Approved', 'Disbursed' }
    );
    Test.stopTest();

    Assert.areEqual(
      BULK_SIZE * 6,
      [SELECT COUNT() FROM Installment__c],
      'Six installments per loan'
    );
    Loan_Application__c sample = [
      SELECT
        Disbursed_On__c,
        Total_Scheduled_Amount__c,
        (SELECT Due_Date__c FROM Installments__r ORDER BY Installment_Number__c)
      FROM Loan_Application__c
      LIMIT 1
    ];
    Assert.areEqual(
      System.today(),
      sample.Disbursed_On__c,
      'Disbursed_On__c stamped'
    );
    Assert.areEqual(
      System.today().addMonths(1),
      sample.Installments__r[0].Due_Date__c,
      'First due date one month later'
    );
    Assert.isTrue(
      sample.Total_Scheduled_Amount__c > 20000,
      'Roll-up includes interest'
    );

    // Idempotency: re-running generation does not duplicate rows.
    Integer created = new LoanApplicationService(AccessLevel.SYSTEM_MODE)
      .generateInstallments(
        new Map<Id, Loan_Application__c>(applications).keySet()
      );
    Assert.areEqual(0, created, 'No duplicates');
  }

  @IsTest
  static void financialTermsLockedAfterDisbursement() {
    Loan_Application__c application = TestDataFactory.createApplications(
      customers(),
      1
    )[0];
    TriggerHandler.bypass('LoanStatusChangeEventHandler');
    TestDataFactory.advance(
      new List<Loan_Application__c>{ application },
      new List<String>{ 'Submitted', 'Approved', 'Disbursed' }
    );
    application.Requested_Amount__c = 99999;
    Database.SaveResult result = Database.update(application, false);
    Assert.isFalse(
      result.isSuccess(),
      'Validation rule Locked_After_Disbursement'
    );
  }

  @IsTest
  static void domainStateMachine() {
    Assert.isTrue(
      LoanApplications.isTransitionAllowed('Draft', 'Submitted'),
      'Draft -> Submitted'
    );
    Assert.isTrue(
      LoanApplications.isTransitionAllowed('Approved', 'Disbursed'),
      'Approved -> Disbursed'
    );
    Assert.isFalse(
      LoanApplications.isTransitionAllowed('Rejected', 'Approved'),
      'Rejected is final'
    );
    Assert.isFalse(
      LoanApplications.isTransitionAllowed('Unknown', 'Draft'),
      'Unknown status'
    );
  }

  @IsTest
  static void customerDocumentIsNormalizedAndValidated() {
    Customer__c valid = TestDataFactory.buildCustomer();
    valid.Document_Number__c = '123.456.789-01';
    valid.Email__c = '  Mixed@Example.COM ';
    insert valid;
    Customer__c saved = [
      SELECT Document_Number__c, Email__c
      FROM Customer__c
      WHERE Id = :valid.Id
    ];
    Assert.areEqual('12345678901', saved.Document_Number__c, 'Digits only');
    Assert.areEqual('mixed@example.com', saved.Email__c, 'Trimmed, lower case');

    Customer__c invalid = TestDataFactory.buildCustomer();
    invalid.Document_Number__c = '123';
    Assert.isFalse(
      Database.insert(invalid, false).isSuccess(),
      'Short document rejected'
    );
  }

  @IsTest
  static void paidInstallmentGetsPaidOnDate() {
    Loan_Application__c application = TestDataFactory.createApplications(
      customers(),
      1
    )[0];
    TriggerHandler.bypass('LoanStatusChangeEventHandler');
    TestDataFactory.advance(
      new List<Loan_Application__c>{ application },
      new List<String>{ 'Submitted', 'Approved', 'Disbursed' }
    );
    Installment__c installment = [SELECT Id FROM Installment__c LIMIT 1];
    installment.Status__c = 'Paid';
    update installment;
    Assert.areEqual(
      System.today(),
      [SELECT Paid_On__c FROM Installment__c WHERE Id = :installment.Id]
      .Paid_On__c,
      'Defaulted'
    );
  }
}
