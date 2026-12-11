/**
 * @description Runs `CreditAnalysisService` asynchronously (callouts allowed)
 * in chunks, with two complementary retry mechanisms:
 *
 * 1. Business retry - records that failed with a retryable bureau error are
 *    re-enqueued with exponential backoff (`System.enqueueJob(job, delay)`,
 *    2, 4, 8 minutes, capped at 10) up to `MAX_ATTEMPTS`.
 * 2. Crash retry - a `CreditAnalysisFinalizer` is attached; if the job dies
 *    with an unhandled exception (limits, lock errors...) the finalizer
 *    re-enqueues the whole chunk with the same backoff.
 *
 * Attempts are tracked per record id, so a chunk mixing new and retried
 * records is handled correctly. Only one child job is enqueued per execution
 * (platform limit for chained Queueables).
 * @group Async
 */
public inherited sharing class CreditAnalysisQueueable implements Queueable, Database.AllowsCallouts {
  @TestVisible
  private static final Integer MAX_ATTEMPTS = 4;
  @TestVisible
  private static final Integer CHUNK_SIZE = 40;
  private static final Integer MAX_DELAY_MINUTES = 10;

  /** @description In tests chained jobs cannot run; we capture them instead. */
  @TestVisible
  private static Boolean chainingEnabled = !Test.isRunningTest();
  @TestVisible
  private static CreditAnalysisQueueable lastChainedJob;
  @TestVisible
  private static Integer lastChainedDelay;

  @TestVisible
  private final Map<Id, Integer> attemptsById;

  /** @description First attempt for every id. @param loanIds Applications. */
  public CreditAnalysisQueueable(Set<Id> loanIds) {
    this.attemptsById = new Map<Id, Integer>();
    for (Id loanId : loanIds) {
      attemptsById.put(loanId, 1);
    }
  }

  /** @description Resume with known attempts. @param attemptsById Attempt per id. */
  public CreditAnalysisQueueable(Map<Id, Integer> attemptsById) {
    this.attemptsById = attemptsById;
  }

  /**
   * @description Processes one chunk, then chains the rest (and retries).
   * @param context Queueable context.
   */
  public void execute(QueueableContext context) {
    Map<Id, Integer> chunk = new Map<Id, Integer>();
    Map<Id, Integer> remaining = new Map<Id, Integer>();
    for (Id loanId : attemptsById.keySet()) {
      if (chunk.size() < CHUNK_SIZE) {
        chunk.put(loanId, attemptsById.get(loanId));
      } else {
        remaining.put(loanId, attemptsById.get(loanId));
      }
    }
    System.attachFinalizer(new CreditAnalysisFinalizer(chunk));

    CreditAnalysisService.Outcome outcome = new CreditAnalysisService(
        AccessLevel.SYSTEM_MODE
      )
      .analyze(chunk.keySet());

    Map<Id, Integer> retries = nextAttempts(chunk, outcome.retryableIds);
    Integer delay = remaining.isEmpty() ? backoffMinutes(retries) : 0;
    remaining.putAll(retries);
    enqueue(remaining, delay);
    Logger.flush();
  }

  /**
   * @description Increments attempts for the given ids and drops (and logs)
   * those that exhausted `MAX_ATTEMPTS`.
   * @param attempts Current attempts.
   * @param ids      Ids to retry.
   * @return Ids still eligible with their next attempt number.
   */
  public static Map<Id, Integer> nextAttempts(
    Map<Id, Integer> attempts,
    Set<Id> ids
  ) {
    Map<Id, Integer> next = new Map<Id, Integer>();
    for (Id loanId : ids) {
      Integer attempt = attempts.containsKey(loanId) ? attempts.get(loanId) : 1;
      if (attempt >= MAX_ATTEMPTS) {
        Logger.error(
          'CreditAnalysisQueueable',
          'Giving up after ' + attempt + ' attempts.',
          loanId
        );
      } else {
        next.put(loanId, attempt + 1);
      }
    }
    return next;
  }

  /**
   * @description Exponential backoff in minutes: 2^attempt, capped at 10.
   * @param attempts Next attempts per id.
   * @return Delay in minutes (0 when nothing to retry).
   */
  public static Integer backoffMinutes(Map<Id, Integer> attempts) {
    Integer highest = 0;
    for (Integer attempt : attempts.values()) {
      highest = Math.max(highest, attempt);
    }
    if (highest <= 1) {
      return 0;
    }
    return Math.min(MAX_DELAY_MINUTES, Math.pow(2, highest - 1).intValue());
  }

  /**
   * @description Enqueues the next job if there is work left.
   * @param attempts Ids and attempts for the next job.
   * @param delayMinutes Delay before the job starts.
   * @return Job id (null when nothing enqueued or in tests).
   */
  public static Id enqueue(Map<Id, Integer> attempts, Integer delayMinutes) {
    if (attempts.isEmpty()) {
      return null;
    }
    CreditAnalysisQueueable job = new CreditAnalysisQueueable(attempts);
    lastChainedJob = job;
    lastChainedDelay = delayMinutes;
    if (!chainingEnabled) {
      return null;
    }
    return System.enqueueJob(job, delayMinutes);
  }
}
