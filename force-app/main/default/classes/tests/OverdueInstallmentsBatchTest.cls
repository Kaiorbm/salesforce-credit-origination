/**
 * @description Nightly overdue batch: bulk flagging, selectivity and scheduling.
 */
@IsTest
private class OverdueInstallmentsBatchTest {
  @TestSetup
  static void setup() {
    List<Customer__c> customers = TestDataFactory.createCustomers(1);
    Loan_Application__c application = TestDataFactory.createApplications(
      customers,
      1
    )[0];
    TriggerHandler.bypass('LoanApplicationTriggerHandler');
    application.Status__c = 'Disbursed';
    update application;
    List<Installment__c> installments = new List<Installment__c>();
    for (Integer i = 1; i <= 200; i++) {
      installments.add(
        new Installment__c(
          Loan_Application__c = application.Id,
          Installment_Number__c = i,
          Due_Date__c = System.today().addDays(-i),
          Amount__c = 100,
          Status__c = 'Open'
        )
      );
    }
    // Not overdue: due today and a paid one in the past.
    installments.add(
      new Installment__c(
        Loan_Application__c = application.Id,
        Installment_Number__c = 201,
        Due_Date__c = System.today(),
        Amount__c = 100,
        Status__c = 'Open'
      )
    );
    installments.add(
      new Installment__c(
        Loan_Application__c = application.Id,
        Installment_Number__c = 202,
        Due_Date__c = System.today().addDays(-5),
        Amount__c = 100,
        Status__c = 'Paid'
      )
    );
    insert installments;
  }

  @IsTest
  static void flagsOnlyOpenPastDueInstallments() {
    OverdueInstallmentsBatch job = new OverdueInstallmentsBatch();
    Test.startTest();
    Database.executeBatch(job, OverdueInstallmentsBatch.BATCH_SIZE);
    Test.stopTest();

    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Installment__c WHERE Status__c = 'Overdue'],
      'All past-due open rows flagged'
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Installment__c WHERE Status__c = 'Open'],
      'Due today stays open'
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Installment__c WHERE Status__c = 'Paid'],
      'Paid untouched'
    );
    Assert.areEqual(
      200,
      [SELECT Overdue_Installments__c FROM Loan_Application__c LIMIT 1]
      .Overdue_Installments__c,
      'Roll-up updated'
    );
    Assert.isTrue(
      [
        SELECT Days_Overdue__c
        FROM Installment__c
        WHERE Installment_Number__c = 10
      ]
      .Days_Overdue__c == 10,
      'Formula'
    );
  }

  @IsTest
  static void schedulesNightlyJob() {
    Test.startTest();
    Id cronId = OverdueInstallmentsBatch.schedule();
    Test.stopTest();
    CronTrigger cron = [
      SELECT CronExpression, State
      FROM CronTrigger
      WHERE Id = :cronId
    ];
    Assert.areEqual(
      OverdueInstallmentsBatch.DEFAULT_CRON,
      cron.CronExpression,
      'Default cron'
    );
  }

  @IsTest
  static void schedulableExecuteStartsBatch() {
    Test.startTest();
    new OverdueInstallmentsBatch().execute((SchedulableContext) null);
    Test.stopTest();
    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Installment__c WHERE Status__c = 'Overdue'],
      'Batch ran from scheduler'
    );
  }
}
