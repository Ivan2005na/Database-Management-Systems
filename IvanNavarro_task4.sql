-- 1
SELECT personID, firstName, lastName, email,
       CASE WHEN email LIKE '%_@_%._%' AND email NOT LIKE '% %'
            THEN 'Correct' ELSE 'Incorrect' END AS EmailFormat
FROM dbo.Person;
GO

-- 2
WITH Providers AS
(
    SELECT SUBSTRING(email, CHARINDEX('@', email) + 1, LEN(email)) AS Provider
    FROM dbo.Person
    WHERE email LIKE '%_@_%._%'
)
SELECT Provider, COUNT(*) AS NumPersons
FROM Providers
GROUP BY Provider
ORDER BY NumPersons DESC;
GO

-- 3
CREATE OR ALTER VIEW dbo.vTotalCallDuration
AS
SELECT c.subscriberID,
       SUM(DATEDIFF(SECOND, c.connectionStart, c.connectionEnd)) AS TotalSeconds
FROM dbo.P2PConnection c
JOIN dbo.Service s ON s.serviceID = c.serviceID
WHERE s.serviceName = 'Call'
GROUP BY c.subscriberID;
GO

-- 4
CREATE OR ALTER VIEW dbo.vLongestCall
AS
WITH Calls AS
(
    SELECT p.personID, p.firstName, p.lastName, c.recipientNumber,
           DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) AS DurationSec,
           ROW_NUMBER() OVER (PARTITION BY p.personID
                              ORDER BY DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) DESC) AS rn
    FROM dbo.P2PConnection c
    JOIN dbo.Service s     ON s.serviceID = c.serviceID
    JOIN dbo.Subscriber sb ON sb.subscriberID = c.subscriberID
    JOIN dbo.Person p      ON p.personID = sb.personID
    WHERE s.serviceName = 'Call'
)
SELECT C.personID, C.firstName, C.lastName, C.DurationSec,
       C.recipientNumber,
       rp.firstName AS RecipientFirstName,
       rp.lastName  AS RecipientLastName
FROM Calls C
LEFT JOIN dbo.Subscriber rs ON rs.phoneNumber = C.recipientNumber
LEFT JOIN dbo.Person rp     ON rp.personID = rs.personID
WHERE C.rn = 1;
GO

-- 5
CREATE OR ALTER VIEW dbo.vTopDataSubscriberPerOperator
AS
WITH Totals AS
(
    SELECT pl.operatorID, ic.subscriberID, SUM(ic.amountMB) AS TotalMB
    FROM dbo.InternetConnection ic
    JOIN dbo.Subscriber s ON s.subscriberID = ic.subscriberID
    JOIN dbo.Plan pl      ON pl.planID = s.planID
    GROUP BY pl.operatorID, ic.subscriberID
),
Ranked AS
(
    SELECT *, ROW_NUMBER() OVER (PARTITION BY operatorID ORDER BY TotalMB DESC) AS rn
    FROM Totals
)
SELECT m.operatorName, r.subscriberID, r.TotalMB
FROM Ranked r
JOIN dbo.MobileNetworkOperator m ON m.operatorID = r.operatorID
WHERE r.rn = 1;
GO

-- 6
CREATE OR ALTER FUNCTION dbo.fnLocalCallsAmount
    (@subscriberID INT, @year INT, @month INT)
RETURNS DECIMAL(10,2)
AS
BEGIN
    DECLARE @total DECIMAL(10,2);

    SELECT @total = SUM(CEILING(DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) / 60.0) * spz.price)
    FROM dbo.P2PConnection c
    JOIN dbo.Service s     ON s.serviceID = c.serviceID
    JOIN dbo.Subscriber sb ON sb.subscriberID = c.subscriberID
    JOIN dbo.Plan pl       ON pl.planID = sb.planID
    JOIN dbo.Country co    ON co.countryCode = c.recipientCountry
    JOIN dbo.ServicePriceInZone spz ON spz.operatorID = pl.operatorID
                                   AND spz.serviceID  = c.serviceID
                                   AND spz.zoneID     = co.zoneID
    WHERE c.subscriberID = @subscriberID
      AND s.serviceName = 'Call'
      AND c.recipientCountry = 'LT'
      AND YEAR(c.connectionStart) = @year
      AND MONTH(c.connectionStart) = @month;

    RETURN ISNULL(@total, 0);
END;
GO

-- 7
CREATE OR ALTER FUNCTION dbo.fnMutualContacts (@year INT, @month INT)
RETURNS TABLE
AS
RETURN
WITH Contacts AS
(
    SELECT DISTINCT c.subscriberID AS FromID, r.subscriberID AS ToID
    FROM dbo.P2PConnection c
    JOIN dbo.Service s    ON s.serviceID = c.serviceID
    JOIN dbo.Subscriber r ON r.phoneNumber = c.recipientNumber
    WHERE s.serviceName IN ('Call', 'SMS')
      AND YEAR(c.connectionStart) = @year
      AND MONTH(c.connectionStart) = @month
)
SELECT a.FromID AS Subscriber1, a.ToID AS Subscriber2
FROM Contacts a
JOIN Contacts b ON a.FromID = b.ToID AND a.ToID = b.FromID
WHERE a.FromID < a.ToID;
GO

-- 8
CREATE OR ALTER PROCEDURE dbo.spRenewContract
    @subscriberID INT
AS
BEGIN
    UPDATE dbo.Subscriber
    SET contractStartDate = DATEADD(DAY, 1, contractEndDate),
        contractEndDate   = DATEADD(DAY, DATEDIFF(DAY, contractStartDate, contractEndDate) + 1, contractEndDate)
    WHERE subscriberID = @subscriberID;
END;
GO

-- 9
CREATE OR ALTER FUNCTION dbo.fnMonthlyBill
    (@subscriberID INT, @year INT, @month INT)
RETURNS @Bill TABLE (Concept VARCHAR(60), Amount DECIMAL(10,2))
AS
BEGIN
    DECLARE @from DATE = DATEFROMPARTS(@year, @month, 1);
    DECLARE @to   DATE = DATEADD(MONTH, 1, @from);
    DECLARE @days DECIMAL(5,2) = DAY(EOMONTH(@from));

    INSERT INTO @Bill
    SELECT 'Plan', p.price
    FROM dbo.Subscriber s
    JOIN dbo.Plan p ON p.planID = s.planID
    WHERE s.subscriberID = @subscriberID;

    INSERT INTO @Bill
    SELECT sv.serviceName,
           SUM(CASE WHEN sv.serviceName = 'Call'
                    THEN CEILING(DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) / 60.0)
                    ELSE 1 END * spz.price)
    FROM dbo.P2PConnection c
    JOIN dbo.Service sv    ON sv.serviceID = c.serviceID
    JOIN dbo.Subscriber s  ON s.subscriberID = c.subscriberID
    JOIN dbo.Plan p        ON p.planID = s.planID
    JOIN dbo.Country co    ON co.countryCode = c.recipientCountry
    JOIN dbo.ServicePriceInZone spz ON spz.operatorID = p.operatorID
                                   AND spz.serviceID  = c.serviceID
                                   AND spz.zoneID     = co.zoneID
    WHERE c.subscriberID = @subscriberID
      AND c.connectionStart >= @from AND c.connectionStart < @to
    GROUP BY sv.serviceName;

    INSERT INTO @Bill
    SELECT 'Internet', SUM(idp.price)
    FROM dbo.OrderedInternetDataPlan o
    JOIN dbo.InternetDataPlan idp ON idp.internetDataPlanID = o.internetDataPlanID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    INSERT INTO @Bill
    SELECT 'Additional services', SUM(oas.price)
    FROM dbo.OrderedAdditionalService o
    JOIN dbo.OperatorAdditionalService oas ON oas.operatorAdditionalServiceID = o.operatorAdditionalServiceID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    INSERT INTO @Bill
    SELECT 'Discounts',
           -SUM(dp.price *
                DATEDIFF(DAY,
                    CASE WHEN o.orderDate > @from THEN o.orderDate ELSE @from END,
                    CASE WHEN o.cancellationDate IS NULL OR o.cancellationDate > @to
                         THEN @to ELSE o.cancellationDate END) / @days)
    FROM dbo.OrderedDiscount o
    JOIN dbo.DiscountPackage dp ON dp.packageID = o.packageID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    INSERT INTO @Bill
    SELECT 'TOTAL', SUM(Amount) FROM @Bill;

    RETURN;
END;
GO
