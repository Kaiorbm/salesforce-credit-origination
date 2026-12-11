/**
 * @description Unit of Work, Logger and log persistence.
 */
@IsTest
private class FrameworkTest {
  @IsTest
  static void unitOfWorkResolvesParentChildAndPublishes() {
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{
        Customer__c.SObjectType,
        Loan_Application__c.SObjectType
      },
      AccessLevel.SYSTEM_MODE
    );
    Customer__c customer = TestDataFactory.buildCustomer();
    uow.registerNew(customer);
    uow.registerNew(
      TestDataFactory.buildApplication(null),
      Loan_Application__c.Customer__c,
      customer
    );
    uow.commitWork();
    Assert.areEqual(
      customer.Id,
      [SELECT Customer__c FROM Loan_Application__c].Customer__c,
      'Lookup resolved after parent insert'
    );

    customer.Credit_Score__c = 650;
    uow = new UnitOfWork(
      new List<Schema.SObjectType>{ Customer__c.SObjectType }
    );
    uow.registerDirty(new Customer__c(Id = customer.Id, Credit_Score__c = 650));
    uow.registerDirty(new Customer__c(Id = customer.Id, Monthly_Debt__c = 900));
    uow.commitWork();
    Customer__c saved = [
      SELECT Credit_Score__c, Monthly_Debt__c
      FROM Customer__c
    ];
    Assert.areEqual(
      650,
      saved.Credit_Score__c,
      'First dirty registration kept'
    );
    Assert.areEqual(900, saved.Monthly_Debt__c, 'Second registration merged');
  }

  @IsTest
  static void unitOfWorkRollsBackEverythingOnFailure() {
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{
        Customer__c.SObjectType,
        Loan_Application__c.SObjectType
      }
    );
    Customer__c customer = TestDataFactory.buildCustomer();
    uow.registerNew(customer);
    Loan_Application__c invalid = TestDataFactory.buildApplication(null);
    invalid.Requested_Amount__c = -1; // fails validation rule
    uow.registerNew(invalid, Loan_Application__c.Customer__c, customer);
    try {
      uow.commitWork();
      Assert.fail('Expected DmlException');
    } catch (DmlException e) {
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM Customer__c],
        'Parent rolled back too'
      );
    }
  }

  @IsTest
  static void unitOfWorkRejectsMisuse() {
    UnitOfWork uow = new UnitOfWork(
      new List<Schema.SObjectType>{ Customer__c.SObjectType }
    );
    try {
      uow.registerDirty(new Customer__c());
      Assert.fail('Expected UnitOfWorkException');
    } catch (UnitOfWork.UnitOfWorkException e) {
      Assert.isTrue(e.getMessage().contains('with Id'), e.getMessage());
    }
    try {
      uow.registerNew(new Installment__c());
      Assert.fail('Expected UnitOfWorkException');
    } catch (UnitOfWork.UnitOfWorkException e) {
      Assert.isTrue(e.getMessage().contains('not registered'), e.getMessage());
    }
  }

  @IsTest
  static void loggerPersistsThroughPlatformEvent() {
    Test.startTest();
    Logger.info('FrameworkTest', 'hello');
    Logger.error('FrameworkTest', 'boom', new DmlException('detail'));
    Logger.http('FrameworkTest', 'callout', 503, 'body');
    Assert.areEqual(3, Logger.pendingCount(), 'Buffered');
    Logger.flush();
    Assert.areEqual(0, Logger.pendingCount(), 'Buffer cleared');
    Test.stopTest(); // delivers Log_Event__e

    Assert.areEqual(
      3,
      [SELECT COUNT() FROM Log__c],
      'Persisted by LogEventHandler'
    );
    Log__c error = [
      SELECT Details__c, Correlation_Id__c, Running_User__c
      FROM Log__c
      WHERE Message__c = 'boom'
    ];
    Assert.isTrue(
      error.Details__c.contains('detail'),
      'Exception details stored'
    );
    Assert.isNotNull(error.Correlation_Id__c, 'Correlation id');
    Assert.areEqual(
      UserInfo.getUserId(),
      error.Running_User__c,
      'User captured'
    );
    Assert.areEqual(
      503,
      [SELECT Http_Status__c FROM Log__c WHERE Message__c = 'callout']
      .Http_Status__c,
      'HTTP status'
    );
  }

  @IsTest
  static void maskKeepsLastThreeCharacters() {
    Assert.areEqual('********901', Logger.mask('12345678901'), 'Masked');
    Assert.areEqual('ab', Logger.mask('ab'), 'Short values stay visible');
    Assert.isNull(Logger.mask(null), 'Null safe');
  }

  @IsTest
  static void invalidUserIdIsIgnored() {
    Log__c log = LogEventHandler.toLog(
      new Log_Event__e(User_Id__c = 'not-an-id', Message__c = 'x')
    );
    Assert.isNull(log.Running_User__c, 'Invalid id tolerated');
  }
}
