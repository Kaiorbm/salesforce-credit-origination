/**
 * @description Reads `Trigger_Setting__mdt` (one record per handler, keyed by
 * DeveloperName = handler class name). Custom Metadata `getInstance` is cached
 * by the platform and does not consume SOQL queries.
 * @group Trigger Framework
 */
public inherited sharing class TriggerSettings {
  @TestVisible
  private static final Map<String, Trigger_Setting__mdt> OVERRIDES = new Map<String, Trigger_Setting__mdt>();

  /**
   * @description A handler without a settings record is considered active
   * (fail-open), so forgetting a record never silently disables logic.
   * @param handlerName Handler class name.
   * @return True when the handler should run.
   */
  public static Boolean isActive(String handlerName) {
    Trigger_Setting__mdt setting = find(handlerName);
    return setting == null || setting.Is_Active__c;
  }

  /**
   * @description Maximum re-entries for a handler in one transaction.
   * @param handlerName  Handler class name.
   * @param defaultValue Used when no record / no value exists.
   * @return Max loop count.
   */
  public static Integer maxLoopCount(String handlerName, Integer defaultValue) {
    Trigger_Setting__mdt setting = find(handlerName);
    if (setting == null || setting.Max_Loop_Count__c == null) {
      return defaultValue;
    }
    return setting.Max_Loop_Count__c.intValue();
  }

  /**
   * @description Test seam: replaces the deployed record for one handler.
   * @param handlerName Handler class name.
   * @param setting     In-memory record to use instead.
   */
  @TestVisible
  private static void setOverride(
    String handlerName,
    Trigger_Setting__mdt setting
  ) {
    OVERRIDES.put(handlerName, setting);
  }

  private static Trigger_Setting__mdt find(String handlerName) {
    if (OVERRIDES.containsKey(handlerName)) {
      return OVERRIDES.get(handlerName);
    }
    return Trigger_Setting__mdt.getInstance(handlerName);
  }
}
