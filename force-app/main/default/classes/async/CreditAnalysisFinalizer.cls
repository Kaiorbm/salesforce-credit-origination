/**
 * @description Transaction Finalizer for `CreditAnalysisQueueable`. Runs after
 * the job, even when it failed with an unhandled exception, and re-enqueues
 * the chunk with backoff. The failure is logged (the finalizer is a separate
 * transaction, so the log is not lost with the failed job's rollback).
 * @group Async
 */
public inherited sharing class CreditAnalysisFinalizer implements Finalizer {
  @TestVisible
  private final Map<Id, Integer> attemptsById;

  /** @description Constructor. @param attemptsById Chunk processed by the job. */
  public CreditAnalysisFinalizer(Map<Id, Integer> attemptsById) {
    this.attemptsById = attemptsById;
  }

  /**
   * @description Re-enqueues on failure; no-op on success.
   * @param context Finalizer context.
   */
  public void execute(FinalizerContext context) {
    if (context.getResult() == ParentJobResult.SUCCESS) {
      return;
    }
    Logger.error(
      'CreditAnalysisFinalizer',
      'Credit analysis job ' +
        context.getAsyncApexJobId() +
        ' failed; scheduling retry.',
      context.getException()
    );
    Map<Id, Integer> next = CreditAnalysisQueueable.nextAttempts(
      attemptsById,
      attemptsById.keySet()
    );
    CreditAnalysisQueueable.enqueue(
      next,
      CreditAnalysisQueueable.backoffMinutes(next)
    );
    Logger.flush();
  }
}
