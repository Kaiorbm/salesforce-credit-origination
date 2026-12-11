/**
 * One trigger per object: no logic here, everything lives in LogEventHandler.
 */
trigger LogEventTrigger on Log_Event__e(after insert) {
  new LogEventHandler().run();
}
