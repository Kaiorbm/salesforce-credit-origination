/**
 * @description Nightly job that flags open installments past their due date
 * as Overdue. Batchable (scales to millions of rows), Stateful (keeps totals
 * across chunks for the final log) and Schedulable (self-scheduling).
 *
 * Partial success (`allOrNone = false`): one locked/invalid row never fails
 * the whole chunk; failures are logged with the record id.
 * Runs in SYSTEM_MODE deliberately: it is a system process, not a user action.
 *
 * Schedule: `OverdueInstallmentsBatch.schedule();` (02:00 every day).
 * @group Async
 */
public inherited sharing class OverdueInstallmentsBatch implements Database.Batchable<SObject>, Database.Stateful, Schedulable {
  public static final String DEFAULT_JOB_NAME = 'Overdue Installments (nightly)';
  public static final String DEFAULT_CRON = '0 0 2 * * ?';
  public static final Integer BATCH_SIZE = 200;

  private final Date referenceDate;
  @TestVisible
  private Integer updatedCount = 0;
  @TestVisible
  private Integer failedCount = 0;

  /** @description Uses today as reference. */
  public OverdueInstallmentsBatch() {
    this(System.today());
  }

  /** @description Explicit reference date (tests, reprocessing). @param referenceDate Date. */
  public OverdueInstallmentsBatch(Date referenceDate) {
    this.referenceDate = referenceDate;
  }

  /** @description Batch start. @param context Context. @return Locator. */
  public Database.QueryLocator start(Database.BatchableContext context) {
    return new InstallmentSelector(AccessLevel.SYSTEM_MODE)
      .queryLocatorForOverdue(referenceDate);
  }

  /** @description Flags a chunk. @param context Context. @param scope Installments. */
  public void execute(
    Database.BatchableContext context,
    List<Installment__c> scope
  ) {
    for (Installment__c installment : scope) {
      installment.Status__c = 'Overdue';
    }
    List<Database.SaveResult> results = Database.update(
      scope,
      false,
      AccessLevel.SYSTEM_MODE
    );
    for (Integer i = 0; i < results.size(); i++) {
      if (results[i].isSuccess()) {
        updatedCount++;
      } else {
        failedCount++;
        Logger.error(
          'OverdueInstallmentsBatch.execute',
          results[i].getErrors()[0].getMessage(),
          scope[i].Id
        );
      }
    }
    Logger.flush();
  }

  /** @description Summary log. @param context Context. */
  public void finish(Database.BatchableContext context) {
    Logger.info(
      'OverdueInstallmentsBatch.finish',
      'Flagged ' +
        updatedCount +
        ' installments as overdue; ' +
        failedCount +
        ' failures.'
    );
    Logger.flush();
  }

  /** @description Schedulable entry point. @param context Context. */
  public void execute(SchedulableContext context) {
    Database.executeBatch(new OverdueInstallmentsBatch(), BATCH_SIZE);
  }

  /** @description Schedules with the default name and cron. @return CronTrigger id. */
  public static Id schedule() {
    return System.schedule(
      DEFAULT_JOB_NAME,
      DEFAULT_CRON,
      new OverdueInstallmentsBatch()
    );
  }
}
