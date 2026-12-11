/**
 * @description Immutable snapshot of the trigger context variables.
 * Wrapping `Trigger.*` lets handlers be unit tested without DML: a test can
 * build a context by hand and call `handler.run()` directly.
 * @group Trigger Framework
 */
public inherited sharing class TriggerContext {
  public final System.TriggerOperation operation;
  public final List<SObject> newList;
  public final Map<Id, SObject> newMap;
  public final List<SObject> oldList;
  public final Map<Id, SObject> oldMap;
  public final Boolean isExecuting;

  /**
   * @description Captures the real trigger context. Used by every trigger.
   */
  public TriggerContext() {
    this.isExecuting = Trigger.isExecuting;
    this.operation = Trigger.operationType;
    this.newList = Trigger.new;
    this.newMap = Trigger.newMap;
    this.oldList = Trigger.old;
    this.oldMap = Trigger.oldMap;
  }

  /**
   * @description Builds a synthetic context (unit tests, replays).
   * @param operation Trigger operation to simulate.
   * @param newList   Records in `Trigger.new` (null for deletes).
   * @param oldMap    Records in `Trigger.oldMap` (null for inserts).
   */
  public TriggerContext(
    System.TriggerOperation operation,
    List<SObject> newList,
    Map<Id, SObject> oldMap
  ) {
    this.isExecuting = true;
    this.operation = operation;
    this.newList = newList;
    this.oldMap = oldMap;
    this.oldList = oldMap == null ? null : oldMap.values();
    this.newMap = buildMap(newList);
  }

  private static Map<Id, SObject> buildMap(List<SObject> records) {
    if (records == null || records.isEmpty() || records[0].Id == null) {
      return null;
    }
    return new Map<Id, SObject>(records);
  }
}
