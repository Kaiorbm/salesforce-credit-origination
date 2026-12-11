/**
 * @description Subscriber for `Log_Event__e`: persists entries as `Log__c`.
 * Runs as the Automated Process user, so it writes in SYSTEM_MODE on purpose
 * (logs must be stored regardless of who produced them).
 * @group Framework
 */
public inherited sharing class LogEventHandler extends TriggerHandler {
  /** @description Real trigger context. */
  public LogEventHandler() {
    super();
  }

  /** @description Injected context. @param context Trigger context. */
  public LogEventHandler(TriggerContext context) {
    super(context);
  }

  protected override void afterInsert(List<SObject> newRecords) {
    List<Log__c> logs = new List<Log__c>();
    for (Log_Event__e event : (List<Log_Event__e>) newRecords) {
      logs.add(toLog(event));
    }
    Database.insert(logs, false, AccessLevel.SYSTEM_MODE);
  }

  @TestVisible
  private static Log__c toLog(Log_Event__e event) {
    Id userId = null;
    try {
      userId = String.isBlank(event.User_Id__c)
        ? null
        : Id.valueOf(event.User_Id__c);
    } catch (StringException invalidId) {
      userId = null;
    }
    return new Log__c(
      Level__c = event.Level__c,
      Source__c = event.Source__c,
      Message__c = event.Message__c,
      Details__c = event.Details__c,
      Correlation_Id__c = event.Correlation_Id__c,
      Record_Id__c = event.Record_Id__c,
      Http_Status__c = event.Http_Status__c,
      Running_User__c = userId
    );
  }
}
