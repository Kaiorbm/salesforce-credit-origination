/**
 * @description Base class of the trigger framework.
 *
 * Rules enforced by the framework:
 * - One trigger per object; the trigger only does `new XTriggerHandler().run();`
 * - Handlers override only the contexts they need.
 * - Three bypass levels: Custom Permission `Bypass_Triggers` (migration users),
 *   `Trigger_Setting__mdt.Is_Active__c` (ops kill switch, no deploy needed) and
 *   programmatic `TriggerHandler.bypass('Name')` (inside a transaction).
 * - Recursion control: each handler/context pair may re-enter at most
 *   `Max_Loop_Count__c` times per transaction; beyond that a
 *   `TriggerHandlerException` is thrown so infinite loops fail loudly
 *   instead of burning governor limits.
 *
 * @group Trigger Framework
 */
@SuppressWarnings(
  'PMD.EmptyStatementBlock'
) // context hooks are intentionally no-op by default
public inherited sharing virtual class TriggerHandler {
  @TestVisible
  private static final String BYPASS_PERMISSION = 'Bypass_Triggers';
  private static final Integer DEFAULT_MAX_LOOPS = 5;
  private static final Set<String> BYPASSED_HANDLERS = new Set<String>();
  private static final Map<String, Integer> LOOP_COUNTS = new Map<String, Integer>();

  @TestVisible
  private static Boolean permissionBypassEnabled = true;

  protected final TriggerContext context;

  /**
   * @description Uses the real trigger context.
   */
  public TriggerHandler() {
    this(new TriggerContext());
  }

  /**
   * @description Uses an injected context (unit tests).
   * @param context Trigger context to process.
   */
  public TriggerHandler(TriggerContext context) {
    this.context = context;
  }

  /**
   * @description Entry point called by the trigger. Dispatches to the
   * overridden context method when the handler is allowed to run.
   */
  public void run() {
    if (!shouldRun()) {
      return;
    }
    String loopKey = getHandlerName() + ':' + context.operation;
    incrementLoopCount(loopKey);
    try {
      dispatch();
    } finally {
      decrementLoopCount(loopKey);
    }
  }

  private void dispatch() {
    switch on context.operation {
      when BEFORE_INSERT {
        beforeInsert(context.newList);
      }
      when BEFORE_UPDATE {
        beforeUpdate(context.newList, context.oldMap);
      }
      when BEFORE_DELETE {
        beforeDelete(context.oldMap);
      }
      when AFTER_INSERT {
        afterInsert(context.newList);
      }
      when AFTER_UPDATE {
        afterUpdate(context.newList, context.oldMap);
      }
      when AFTER_DELETE {
        afterDelete(context.oldMap);
      }
      when AFTER_UNDELETE {
        afterUndelete(context.newList);
      }
    }
  }

  // ---------------------------------------------------------------- bypass API

  /**
   * @description Skips a handler for the rest of the transaction.
   * @param handlerName Handler class name.
   */
  public static void bypass(String handlerName) {
    BYPASSED_HANDLERS.add(handlerName);
  }

  /**
   * @description Re-enables a handler previously bypassed.
   * @param handlerName Handler class name.
   */
  public static void clearBypass(String handlerName) {
    BYPASSED_HANDLERS.remove(handlerName);
  }

  /**
   * @description Re-enables every bypassed handler.
   */
  public static void clearAllBypasses() {
    BYPASSED_HANDLERS.clear();
  }

  /**
   * @description Whether a handler is programmatically bypassed.
   * @param handlerName Handler class name.
   * @return True when bypassed.
   */
  public static Boolean isBypassed(String handlerName) {
    return BYPASSED_HANDLERS.contains(handlerName);
  }

  // ------------------------------------------------------------- overridables

  /** @description Override to handle before insert. @param newRecords Trigger.new */
  protected virtual void beforeInsert(List<SObject> newRecords) {
  }
  /** @description Override to handle before update. @param newRecords Trigger.new @param oldMap Trigger.oldMap */
  protected virtual void beforeUpdate(
    List<SObject> newRecords,
    Map<Id, SObject> oldMap
  ) {
  }
  /** @description Override to handle before delete. @param oldMap Trigger.oldMap */
  protected virtual void beforeDelete(Map<Id, SObject> oldMap) {
  }
  /** @description Override to handle after insert. @param newRecords Trigger.new */
  protected virtual void afterInsert(List<SObject> newRecords) {
  }
  /** @description Override to handle after update. @param newRecords Trigger.new @param oldMap Trigger.oldMap */
  protected virtual void afterUpdate(
    List<SObject> newRecords,
    Map<Id, SObject> oldMap
  ) {
  }
  /** @description Override to handle after delete. @param oldMap Trigger.oldMap */
  protected virtual void afterDelete(Map<Id, SObject> oldMap) {
  }
  /** @description Override to handle after undelete. @param newRecords Trigger.new */
  protected virtual void afterUndelete(List<SObject> newRecords) {
  }

  /**
   * @description Name used for bypass, settings and recursion keys.
   * Derived from the runtime type so subclasses get it for free.
   * @return Handler class name.
   */
  @TestVisible
  protected virtual String getHandlerName() {
    String description = String.valueOf(this);
    Integer separator = description.indexOf(':');
    return separator > 0 ? description.substring(0, separator) : description;
  }

  // ----------------------------------------------------------------- internals

  @TestVisible
  private Boolean shouldRun() {
    if (
      context == null ||
      context.isExecuting != true ||
      context.operation == null
    ) {
      throw new TriggerHandlerException(
        'TriggerHandler must run inside a trigger or with an explicit TriggerContext.'
      );
    }
    String handlerName = getHandlerName();
    if (
      permissionBypassEnabled &&
      FeatureManagement.checkPermission(BYPASS_PERMISSION)
    ) {
      return false;
    }
    return !isBypassed(handlerName) && TriggerSettings.isActive(handlerName);
  }

  private void incrementLoopCount(String loopKey) {
    Integer current = LOOP_COUNTS.containsKey(loopKey)
      ? LOOP_COUNTS.get(loopKey)
      : 0;
    Integer max = TriggerSettings.maxLoopCount(
      getHandlerName(),
      DEFAULT_MAX_LOOPS
    );
    if (current >= max) {
      throw new TriggerHandlerException(
        'Maximum recursion depth (' + max + ') reached for ' + loopKey
      );
    }
    LOOP_COUNTS.put(loopKey, current + 1);
  }

  private void decrementLoopCount(String loopKey) {
    Integer current = LOOP_COUNTS.get(loopKey);
    if (current == null || current <= 1) {
      LOOP_COUNTS.remove(loopKey);
    } else {
      LOOP_COUNTS.put(loopKey, current - 1);
    }
  }

  /**
   * @description Current depth for a handler/context pair (tests, debugging).
   * @param loopKey `HandlerName:OPERATION`.
   * @return Current depth (0 when not running).
   */
  @TestVisible
  private static Integer getLoopCount(String loopKey) {
    return LOOP_COUNTS.containsKey(loopKey) ? LOOP_COUNTS.get(loopKey) : 0;
  }

  /**
   * @description Raised on misuse or runaway recursion.
   */
  public class TriggerHandlerException extends Exception {
  }
}
