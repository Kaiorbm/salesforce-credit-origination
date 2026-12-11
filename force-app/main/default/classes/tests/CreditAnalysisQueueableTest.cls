/**
 * @description Async credit analysis: decisions, retry with backoff,
 * finalizer recovery and chunking.
 */
@IsTest
@SuppressWarnings('PMD.ApexDoc')
private class CreditAnalysisQueueableTest {
  /** Fake finalizer context: lets us exercise the failure path deterministically. */
  private class FailedJobContext implements FinalizerContext {
    public Id getAsyncApexJobId() {
      return null;
    }
    public Exception getException() {
      return new DmlException('UNABLE_TO_LOCK_ROW');
    }
    public String getRequestId() {
      return 'test-request';
    }
    public ParentJobResult getResult() {
      return ParentJobResult.UNHANDLED_EXCEPTION;
    }
  }

  private class SuccessfulJobContext implements FinalizerContext {
    public Id getAsyncApexJobId() {
      return null;
    }
    public Exception getException() {
      return null;
    }
    public String getRequestId() {
      return 'test-request';
    }
    public ParentJobResult getResult() {
      return ParentJobResult.SUCCESS;
    }
  }

  private static Set<Id> submittedApplications(Integer count) {
    List<Customer__c> customers = TestDataFactory.createCustomers(5);
    List<Loan_Application__c> applications = TestDataFactory.createApplications(
      customers,
      count
    );
    TriggerHandler.bypass('LoanApplicationTriggerHandler');
    for (Loan_Application__c application : applications) {
      application.Status__c = 'Submitted';
    }
    update applications;
    TriggerHandler.clearBypass('LoanApplicationTriggerHandler');
    return new Map<Id, Loan_Application__c>(applications).keySet();
  }

  @IsTest
  static void goodScoreApprovesAndRecordsAnalysis() {
    Set<Id> ids = submittedApplications(10);
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(820));
    Test.startTest();
    System.enqueueJob(new CreditAnalysisQueueable(ids));
    Test.stopTest();

    for (Loan_Application__c application : [
      SELECT
        Status__c,
        Approved_Amount__c,
        Requested_Amount__c,
        (SELECT Decision__c, Score__c FROM Credit_Analyses__r)
      FROM Loan_Application__c
    ]) {
      Assert.areEqual('Approved', application.Status__c, 'Approved by policy');
      Assert.areEqual(
        application.Requested_Amount__c,
        application.Approved_Amount__c,
        'Full amount approved'
      );
      Assert.areEqual(
        1,
        application.Credit_Analyses__r.size(),
        'One analysis per application'
      );
      Assert.areEqual(
        820,
        application.Credit_Analyses__r[0].Score__c,
        'Bureau score stored'
      );
    }
    Assert.areEqual(
      5,
      [SELECT COUNT() FROM Customer__c WHERE Last_Bureau_Check__c != NULL],
      'Customers refreshed'
    );
  }

  @IsTest
  static void lowScoreRejects() {
    Set<Id> ids = submittedApplications(3);
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(400));
    Test.startTest();
    System.enqueueJob(new CreditAnalysisQueueable(ids));
    Test.stopTest();
    Assert.areEqual(
      3,
      [SELECT COUNT() FROM Loan_Application__c WHERE Status__c = 'Rejected'],
      'Rejected by policy'
    );
  }

  @IsTest
  static void transientFailureSchedulesRetryWithBackoff() {
    Set<Id> ids = submittedApplications(2);
    Test.setMock(
      HttpCalloutMock.class,
      new CreditBureauCalloutMock(
        new List<Integer>{ 503 },
        new List<String>{ '{}' }
      )
    );
    Test.startTest();
    System.enqueueJob(new CreditAnalysisQueueable(ids));
    Test.stopTest();

    Assert.isNotNull(
      CreditAnalysisQueueable.lastChainedJob,
      'Retry job prepared'
    );
    Assert.areEqual(
      ids,
      CreditAnalysisQueueable.lastChainedJob.attemptsById.keySet(),
      'Same ids retried'
    );
    Assert.areEqual(
      2,
      CreditAnalysisQueueable.lastChainedJob.attemptsById.values()[0],
      'Attempt incremented'
    );
    Assert.areEqual(
      2,
      CreditAnalysisQueueable.lastChainedDelay,
      'Backoff 2 minutes'
    );
    Assert.areEqual(
      2,
      [SELECT COUNT() FROM Loan_Application__c WHERE Status__c = 'Submitted'],
      'Untouched'
    );
  }

  @IsTest
  static void backoffIsExponentialAndCapped() {
    Id fakeId = TestDataFactory.fakeId(Loan_Application__c.SObjectType);
    Assert.areEqual(
      0,
      CreditAnalysisQueueable.backoffMinutes(
        new Map<Id, Integer>{ fakeId => 1 }
      ),
      'First run immediate'
    );
    Assert.areEqual(
      2,
      CreditAnalysisQueueable.backoffMinutes(
        new Map<Id, Integer>{ fakeId => 2 }
      ),
      '2 min'
    );
    Assert.areEqual(
      4,
      CreditAnalysisQueueable.backoffMinutes(
        new Map<Id, Integer>{ fakeId => 3 }
      ),
      '4 min'
    );
    Assert.areEqual(
      10,
      CreditAnalysisQueueable.backoffMinutes(
        new Map<Id, Integer>{ fakeId => 9 }
      ),
      'Capped at 10'
    );
  }

  @IsTest
  static void givesUpAfterMaxAttempts() {
    Id fakeId = TestDataFactory.fakeId(Loan_Application__c.SObjectType);
    Map<Id, Integer> next = CreditAnalysisQueueable.nextAttempts(
      new Map<Id, Integer>{ fakeId => CreditAnalysisQueueable.MAX_ATTEMPTS },
      new Set<Id>{ fakeId }
    );
    Assert.isTrue(next.isEmpty(), 'Dropped after max attempts');
    Assert.areEqual(1, Logger.pendingCount(), 'Give-up is logged');
  }

  @IsTest
  static void finalizerReEnqueuesOnUnhandledFailure() {
    Id fakeId = TestDataFactory.fakeId(Loan_Application__c.SObjectType);
    new CreditAnalysisFinalizer(new Map<Id, Integer>{ fakeId => 1 })
      .execute(new FailedJobContext());
    Assert.isNotNull(
      CreditAnalysisQueueable.lastChainedJob,
      'Recovery job prepared'
    );
    Assert.areEqual(
      2,
      CreditAnalysisQueueable.lastChainedJob.attemptsById.get(fakeId),
      'Attempt incremented'
    );
    Assert.areEqual(
      2,
      CreditAnalysisQueueable.lastChainedDelay,
      'With backoff'
    );
  }

  @IsTest
  static void finalizerDoesNothingOnSuccess() {
    Id fakeId = TestDataFactory.fakeId(Loan_Application__c.SObjectType);
    new CreditAnalysisFinalizer(new Map<Id, Integer>{ fakeId => 1 })
      .execute(new SuccessfulJobContext());
    Assert.isNull(
      CreditAnalysisQueueable.lastChainedJob,
      'No retry on success'
    );
  }

  @IsTest
  static void largeVolumeIsChunked() {
    Set<Id> ids = submittedApplications(CreditAnalysisQueueable.CHUNK_SIZE + 5);
    Test.setMock(HttpCalloutMock.class, CreditBureauCalloutMock.success(820));
    Test.startTest();
    System.enqueueJob(new CreditAnalysisQueueable(ids));
    Test.stopTest();
    Assert.areEqual(
      CreditAnalysisQueueable.CHUNK_SIZE,
      [SELECT COUNT() FROM Credit_Analysis__c],
      'First chunk processed'
    );
    Assert.areEqual(
      5,
      CreditAnalysisQueueable.lastChainedJob.attemptsById.size(),
      'Remainder chained'
    );
    Assert.areEqual(
      0,
      CreditAnalysisQueueable.lastChainedDelay,
      'No delay for new work'
    );
  }
}
