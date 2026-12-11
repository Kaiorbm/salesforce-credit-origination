-- Data Cloud Calculated Insight: loan engagement score per Unified Individual.
-- Standalone example. DMOs: UnifiedIndividual__dlm, Loan_Application__dlm (mapped from
-- Loan_Application__c via the Salesforce CRM connector) and EmailEngagement__dlm.
-- Measures must be aggregated; dimensions must be in GROUP BY.
SELECT
    ui.ssot__Id__c                                           AS customer_id__c,
    COUNT(DISTINCT la.loan_application_id__c)                AS applications_last_180d__c,
    SUM(CASE WHEN la.status__c = 'Approved' THEN 1 ELSE 0 END) AS approved_applications__c,
    SUM(CASE WHEN ee.ssot__EngagementChannelActionId__c = 'Open' THEN 1 ELSE 0 END) AS email_opens_last_180d__c,
    MAX(la.submitted_on__c)                                  AS last_submission__c
FROM ssot__UnifiedIndividual__dlm ui
LEFT JOIN Loan_Application__dlm la
    ON la.customer_id__c = ui.ssot__Id__c
   AND la.submitted_on__c >= DATE_ADD(CURRENT_DATE(), -180)
LEFT JOIN ssot__EmailEngagement__dlm ee
    ON ee.ssot__IndividualId__c = ui.ssot__Id__c
   AND ee.ssot__EngagementDateTm__c >= DATE_ADD(CURRENT_DATE(), -180)
GROUP BY ui.ssot__Id__c
