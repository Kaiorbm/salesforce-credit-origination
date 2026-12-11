/* Email engagement per send (last 30 days) for the loan pre-approval program.
   Data views: _Sent, _Open, _Bounce joined to _Job for email metadata.
   Target DE: Loan_Email_Engagement (Overwrite). Data views keep ~6 months of data. */
SELECT
    s.JobID,
    j.EmailName,
    s.SubscriberKey,
    s.EventDate                                 AS SentDate,
    MIN(o.EventDate)                            AS FirstOpenDate,
    CASE WHEN COUNT(o.SubscriberKey) > 0 THEN 1 ELSE 0 END AS Opened,
    CASE WHEN MAX(b.SubscriberKey) IS NOT NULL THEN 1 ELSE 0 END AS Bounced,
    MAX(b.BounceCategory)                       AS BounceCategory
FROM _Sent s
INNER JOIN _Job j
    ON j.JobID = s.JobID
LEFT JOIN _Open o
    ON  o.JobID = s.JobID
    AND o.ListID = s.ListID
    AND o.BatchID = s.BatchID
    AND o.SubscriberID = s.SubscriberID
    AND o.IsUnique = 1
LEFT JOIN _Bounce b
    ON  b.JobID = s.JobID
    AND b.ListID = s.ListID
    AND b.BatchID = s.BatchID
    AND b.SubscriberID = s.SubscriberID
WHERE s.EventDate >= DATEADD(DAY, -30, GETDATE())
  AND j.EmailName LIKE 'LOAN_PREAPPROVAL%'
GROUP BY s.JobID, j.EmailName, s.SubscriberKey, s.EventDate
