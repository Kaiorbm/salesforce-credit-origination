/* Unique open rate per email (last 30 days). Target DE: Loan_Email_KPIs (Overwrite). */
SELECT
    j.EmailName,
    COUNT(DISTINCT s.SubscriberKey)                                   AS Sent,
    COUNT(DISTINCT o.SubscriberKey)                                   AS UniqueOpens,
    CAST(COUNT(DISTINCT o.SubscriberKey) * 100.0
         / NULLIF(COUNT(DISTINCT s.SubscriberKey), 0) AS DECIMAL(5, 2)) AS OpenRatePct
FROM _Sent s
INNER JOIN _Job j ON j.JobID = s.JobID
LEFT JOIN _Open o
    ON o.JobID = s.JobID AND o.SubscriberKey = s.SubscriberKey AND o.IsUnique = 1
WHERE s.EventDate >= DATEADD(DAY, -30, GETDATE())
GROUP BY j.EmailName
