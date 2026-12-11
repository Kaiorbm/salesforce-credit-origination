/**
 * @description Platform event publish/subscribe end to end.
 */
@IsTest
private class LoanStatusChangeEventHandlerTest {
  @IsTest
  static void submittedEventStartsCreditAnalysis() {
    List<Customer__c> customers = TestDataFactory.createCustomers(2);
    List<Loan_Application__c> applications = TestDataFactory.createApplications(
      customers,
      4
    );
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(810));

    Test.startTest();
    TestDataFactory.advance(applications, new List<String>{ 'Submitted' }); // publishes Loan_Status_Change__e
    Test.getEventBus().deliver(); // runs the subscriber, which enqueues the Queueable
    Test.stopTest(); // runs the Queueable

    Assert.areEqual(
      4,
      [SELECT COUNT() FROM Credit_Analysis__c],
      'Analysis created for every submitted application'
    );
    Assert.areEqual(
      4,
      [SELECT COUNT() FROM Loan_Application__c WHERE Status__c = 'Approved'],
      'Approved asynchronously'
    );
  }

  @IsTest
  static void otherStatusesAreIgnored() {
    Loan_Status_Change__e event = new Loan_Status_Change__e(
      Loan_Application_Id__c = TestDataFactory.fakeId(
        Loan_Application__c.SObjectType
      ),
      Old_Status__c = 'Draft',
      New_Status__c = 'Cancelled'
    );
    Test.startTest();
    EventBus.publish(event);
    Test.getEventBus().deliver();
    Test.stopTest();
    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM AsyncApexJob
        WHERE ApexClass.Name = 'CreditAnalysisQueueable'
      ],
      'No job enqueued'
    );
  }
}
