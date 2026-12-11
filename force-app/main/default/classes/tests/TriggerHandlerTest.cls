/**
 * @description Unit tests of the trigger framework using synthetic contexts
 * (no DML), plus one integration test through a real trigger.
 */
@IsTest
private class TriggerHandlerTest {
  /** Spy handler that records which context methods ran. */
  private class SpyHandler extends TriggerHandler {
    public List<String> calls = new List<String>();
    public Boolean recurse = false;

    SpyHandler(TriggerContext context) {
      super(context);
    }
    protected override void beforeInsert(List<SObject> records) {
      calls.add('beforeInsert');
      if (recurse) {
        run(); // simulates a DML in the handler that re-fires the same trigger
      }
    }
    protected override void afterUpdate(
      List<SObject> records,
      Map<Id, SObject> oldMap
    ) {
      calls.add('afterUpdate');
    }
    protected override String getHandlerName() {
      return 'SpyHandler';
    }
  }

  private static TriggerContext insertContext() {
    return new TriggerContext(
      System.TriggerOperation.BEFORE_INSERT,
      new List<SObject>{ new Customer__c() },
      null
    );
  }

  @IsTest
  static void dispatchesToTheOverriddenContext() {
    SpyHandler handler = new SpyHandler(insertContext());
    handler.run();
    Assert.areEqual(
      new List<String>{ 'beforeInsert' },
      handler.calls,
      'Only beforeInsert should run'
    );
  }

  @IsTest
  static void programmaticBypassSkipsHandler() {
    SpyHandler handler = new SpyHandler(insertContext());
    TriggerHandler.bypass('SpyHandler');
    handler.run();
    Assert.isTrue(handler.calls.isEmpty(), 'Bypassed handler must not run');
    Assert.isTrue(
      TriggerHandler.isBypassed('SpyHandler'),
      'Bypass should be reported'
    );

    TriggerHandler.clearBypass('SpyHandler');
    handler.run();
    Assert.areEqual(
      1,
      handler.calls.size(),
      'Handler runs again after clearBypass'
    );

    TriggerHandler.bypass('SpyHandler');
    TriggerHandler.clearAllBypasses();
    Assert.isFalse(
      TriggerHandler.isBypassed('SpyHandler'),
      'clearAllBypasses resets everything'
    );
  }

  @IsTest
  static void customMetadataSwitchDisablesHandler() {
    TriggerSettings.setOverride(
      'SpyHandler',
      new Trigger_Setting__mdt(Is_Active__c = false)
    );
    SpyHandler handler = new SpyHandler(insertContext());
    handler.run();
    Assert.isTrue(
      handler.calls.isEmpty(),
      'Inactive setting must disable the handler'
    );
  }

  @IsTest
  static void recursionBeyondLimitFailsLoudly() {
    TriggerSettings.setOverride(
      'SpyHandler',
      new Trigger_Setting__mdt(Is_Active__c = true, Max_Loop_Count__c = 3)
    );
    SpyHandler handler = new SpyHandler(insertContext());
    handler.recurse = true;
    try {
      handler.run();
      Assert.fail('Expected TriggerHandlerException');
    } catch (TriggerHandler.TriggerHandlerException e) {
      Assert.isTrue(
        e.getMessage().contains('Maximum recursion depth (3)'),
        e.getMessage()
      );
    }
    Assert.areEqual(
      3,
      handler.calls.size(),
      'Handler should run exactly up to the limit'
    );
    Assert.areEqual(
      0,
      TriggerHandler.getLoopCount('SpyHandler:BEFORE_INSERT'),
      'Depth is released in finally'
    );
  }

  @IsTest
  static void runningOutsideTriggerIsRejected() {
    SpyHandler handler = new SpyHandler(new TriggerContext());
    try {
      handler.run();
      Assert.fail('Expected TriggerHandlerException');
    } catch (TriggerHandler.TriggerHandlerException e) {
      Assert.isTrue(
        e.getMessage().contains('inside a trigger'),
        e.getMessage()
      );
    }
  }

  @IsTest
  static void defaultHandlerNameIsTheClassName() {
    LoanApplicationTriggerHandler handler = new LoanApplicationTriggerHandler(
      insertContext()
    );
    Assert.areEqual(
      'LoanApplicationTriggerHandler',
      handler.getHandlerName(),
      'Name derived from runtime type'
    );
  }

  @IsTest
  static void bypassThroughRealTrigger() {
    TriggerHandler.bypass('CustomerTriggerHandler');
    Customer__c customer = TestDataFactory.buildCustomer();
    customer.Email__c = 'UPPER@EXAMPLE.COM';
    insert customer;
    Assert.areEqual(
      'UPPER@EXAMPLE.COM',
      [SELECT Email__c FROM Customer__c WHERE Id = :customer.Id].Email__c,
      'Bypassed handler must not normalize email'
    );
  }
}
