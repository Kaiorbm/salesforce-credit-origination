// Schedules the nightly overdue installments batch (02:00 every day).
// sf apex run --file scripts/apex/schedule-jobs.apex
System.debug('Scheduled job id: ' + OverdueInstallmentsBatch.schedule());
