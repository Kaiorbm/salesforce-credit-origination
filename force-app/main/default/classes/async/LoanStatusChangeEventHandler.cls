/**
 * @description Apex subscriber of `Loan_Status_Change__e`. When applications
 * are Submitted it starts the bureau analysis asynchronously. Decoupling via
 * a platform event means the user's save is never slowed down by (or rolled
 * back because of) the external system.
 *
 * Uses `setResumeCheckpoint` so that, if a later event in the batch fails,
 * the platform resumes after the last successfully processed event.
 * @group Async
 */
public inherited sharing class LoanStatusChangeEventHandler extends TriggerHandler {
  /** @description Real trigger context. */
  public LoanStatusChangeEventHandler() {
    super();
  }

  /** @description Injected context. @param context Trigger context. */
  public LoanStatusChangeEventHandler(TriggerContext context) {
    super(context);
  }

  protected override void afterInsert(List<SObject> newRecords) {
    Set<Id> submitted = new Set<Id>();
    String lastReplayId;
    for (
      Loan_Status_Change__e event : (List<Loan_Status_Change__e>) newRecords
    ) {
      if (
        event.New_Status__c == LoanApplications.STATUS_SUBMITTED &&
        String.isNotBlank(event.Loan_Application_Id__c)
      ) {
        submitted.add(Id.valueOf(event.Loan_Application_Id__c));
      }
      lastReplayId = event.ReplayId;
    }
    if (!submitted.isEmpty()) {
      System.enqueueJob(new CreditAnalysisQueueable(submitted));
    }
    if (
      lastReplayId != null &&
      EventBus.TriggerContext.currentContext() != null
    ) {
      EventBus.TriggerContext.currentContext()
        .setResumeCheckpoint(lastReplayId);
    }
  }
}
