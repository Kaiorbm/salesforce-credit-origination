/* Hard-bounced subscribers in the last 90 days, de-duplicated (latest bounce wins).
   Target DE: Loan_Suppression_HardBounce (Overwrite), PK = SubscriberKey. */
SELECT SubscriberKey, EmailName, BounceCategory, SMTPBounceReason, EventDate
FROM (
    SELECT
        b.SubscriberKey,
        j.EmailName,
        b.BounceCategory,
        b.SMTPBounceReason,
        b.EventDate,
        ROW_NUMBER() OVER (PARTITION BY b.SubscriberKey ORDER BY b.EventDate DESC) AS rn
    FROM _Bounce b
    INNER JOIN _Job j ON j.JobID = b.JobID
    WHERE b.BounceCategory = 'Hard bounce'
      AND b.EventDate >= DATEADD(DAY, -90, GETDATE())
) latest
WHERE rn = 1
