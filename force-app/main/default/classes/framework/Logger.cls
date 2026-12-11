/**
 * @description Structured application logger.
 *
 * Entries are buffered in memory and published as `Log_Event__e`
 * (Publish Immediately) on `flush()`. Because the event is not part of the
 * transaction, the log survives even when the transaction rolls back - which
 * is exactly when you need it. `LogEventHandler` persists them as `Log__c`.
 *
 * PII rule: never pass raw document numbers / payloads; use `mask()`.
 * @group Framework
 */
public inherited sharing class Logger {
  public enum Level {
    ERROR,
    WARN,
    INFO,
    DEBUG
  }

  private static final Integer MESSAGE_LENGTH = 255;
  private static final Integer DETAILS_LENGTH = 131072;
  private static final List<Log_Event__e> BUFFER = new List<Log_Event__e>();

  @TestVisible
  private static final List<Log_Event__e> PUBLISHED = new List<Log_Event__e>();

  /**
   * @description Logs an exception.
   * @param source  Class.method that caught it.
   * @param message Short human message.
   * @param error   Exception (stack trace goes to Details).
   */
  public static void error(String source, String message, Exception error) {
    add(
      Level.ERROR,
      source,
      message,
      error == null ? null : describe(error),
      null,
      null
    );
  }

  /**
   * @description Logs an error related to a record.
   * @param source   Class.method.
   * @param message  Short human message.
   * @param recordId Related record.
   */
  public static void error(String source, String message, Id recordId) {
    add(Level.ERROR, source, message, null, recordId, null);
  }

  /**
   * @description Logs a warning.
   * @param source  Class.method.
   * @param message Message.
   */
  public static void warn(String source, String message) {
    add(Level.WARN, source, message, null, null, null);
  }

  /**
   * @description Logs an informational entry.
   * @param source  Class.method.
   * @param message Message.
   */
  public static void info(String source, String message) {
    add(Level.INFO, source, message, null, null, null);
  }

  /**
   * @description Logs an outbound/inbound HTTP interaction.
   * @param source     Class.method.
   * @param message    Message.
   * @param httpStatus Status code (null on timeout).
   * @param details    Already-masked details.
   */
  public static void http(
    String source,
    String message,
    Integer httpStatus,
    String details
  ) {
    Level level = (httpStatus == null ||
      httpStatus >= 400)
      ? Level.ERROR
      : Level.INFO;
    add(level, source, message, details, null, httpStatus);
  }

  /**
   * @description Publishes buffered entries. Call once at the end of a
   * transaction (or in a `finally`). Safe to call when the buffer is empty.
   */
  public static void flush() {
    if (BUFFER.isEmpty()) {
      return;
    }
    List<Log_Event__e> toPublish = new List<Log_Event__e>(BUFFER);
    BUFFER.clear();
    List<Database.SaveResult> results = EventBus.publish(toPublish);
    PUBLISHED.addAll(toPublish);
    for (Database.SaveResult result : results) {
      if (!result.isSuccess()) {
        // Last resort: logging must never break the business transaction.
        System.debug(
          LoggingLevel.ERROR,
          'Log publish failed: ' + result.getErrors()
        );
      }
    }
  }

  /**
   * @description Number of entries waiting for `flush()`.
   * @return Buffer size.
   */
  public static Integer pendingCount() {
    return BUFFER.size();
  }

  /**
   * @description Request id shared by every log of this transaction.
   * @return Correlation id.
   */
  public static String correlationId() {
    return System.Request.getCurrent().getRequestId();
  }

  /**
   * @description Masks a sensitive value keeping the last 3 characters.
   * @param value Raw value.
   * @return Masked value, e.g. `********901`.
   */
  public static String mask(String value) {
    if (String.isBlank(value)) {
      return value;
    }
    Integer visible = Math.min(3, value.length());
    return '*'.repeat(value.length() - visible) + value.right(visible);
  }

  @SuppressWarnings(
    'PMD.ExcessiveParameterList'
  ) // private builder behind the small public API
  private static void add(
    Level level,
    String source,
    String message,
    String details,
    Id recordId,
    Integer httpStatus
  ) {
    System.debug(
      level == Level.ERROR ? LoggingLevel.ERROR : LoggingLevel.INFO,
      source + ' - ' + message
    );
    BUFFER.add(
      new Log_Event__e(
        Level__c = level.name(),
        Source__c = String.isBlank(source) ? null : source.left(MESSAGE_LENGTH),
        Message__c = String.isBlank(message)
          ? null
          : message.left(MESSAGE_LENGTH),
        Details__c = String.isBlank(details)
          ? null
          : details.left(DETAILS_LENGTH),
        Record_Id__c = recordId,
        Http_Status__c = httpStatus,
        Correlation_Id__c = correlationId(),
        User_Id__c = UserInfo.getUserId()
      )
    );
  }

  private static String describe(Exception error) {
    return error.getTypeName() +
      ': ' +
      error.getMessage() +
      '\n' +
      error.getStackTraceString();
  }
}
