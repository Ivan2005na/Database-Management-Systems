
-- 1. Write a query to check whether the email addresses of all persons in the Person table are correctly formatted.
-- Explanation: I check each email with LIKE: it needs some text, an @, some text, a dot, and some text, with no spaces. CASE returns 'Correct' or 'Incorrect' (NULL emails automatically go to 'Incorrect').
SELECT personID, firstName, lastName, email,
    CASE 
        WHEN email LIKE '%_@_%._%' AND email NOT LIKE '% %' THEN 'Correct'
        ELSE 'Incorrect' 
    END AS emailFormat
FROM Person;


-- 2. Write a query that generates a summary showing the popularity of different email service providers among persons in the Person table.
-- Explanation: I extract everything after the @ using SUBSTRING and CHARINDEX, ignore NULL emails, group by that provider, and count how many people use each one.
SELECT SUBSTRING(email, CHARINDEX('@', email) + 1, 50) AS provider,
       COUNT(*) AS numberOfPersons
FROM Person
WHERE email IS NOT NULL
GROUP BY SUBSTRING(email, CHARINDEX('@', email) + 1, 50)
ORDER BY numberOfPersons DESC;


-- 3. Create a view that displays the total call duration for each subscriber.
-- Explanation: I filter only calls (service 1 = local, service 4 = abroad), calculate each call's duration in seconds with DATEDIFF, and sum them up per subscriber.
CREATE OR ALTER VIEW vTotalCallDuration AS
SELECT subscriberID,
       SUM(DATEDIFF(SECOND, connectionStart, connectionEnd)) AS totalSeconds
FROM P2PConnection
WHERE serviceID IN (1, 4)
GROUP BY subscriberID;


-- 4. Create a view that displays the duration of the longest call made by each person and identifies the recipient of that call.
-- Explanation: I rank each person's calls from longest to shortest using ROW_NUMBER() and keep number 1. Then I use LEFT JOIN to match the recipient's phone number with a subscriber, keeping the call even if the recipient isn't in our database.
CREATE OR ALTER VIEW vLongestCall AS
WITH Calls AS (
    SELECT s.personID, c.recipientNumber,
           DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) AS durationSeconds,
           ROW_NUMBER() OVER (PARTITION BY s.personID
                              ORDER BY DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) DESC) AS rn
    FROM P2PConnection c
    JOIN Subscriber s ON s.subscriberID = c.subscriberID
    WHERE c.serviceID IN (1, 4)
)
SELECT p.firstName, p.lastName, c.durationSeconds, c.recipientNumber,
       rp.firstName AS recipientFirstName, rp.lastName AS recipientLastName
FROM Calls c
JOIN Person p ON p.personID = c.personID
LEFT JOIN Subscriber rs ON rs.phoneNumber = c.recipientNumber
LEFT JOIN Person rp ON rp.personID = rs.personID
WHERE c.rn = 1;


-- 5. Create a view that displays the subscribers who have transferred the largest amount of internet data (uploaded and downloaded). Display one subscriber for each mobile network operator.
-- Explanation: I sum the MB used by each subscriber, rank them from highest to lowest inside each operator using ROW_NUMBER() with PARTITION BY operatorID, and keep number 1 so we get one top subscriber per operator.
CREATE OR ALTER VIEW vTopDataSubscriber AS
WITH Totals AS (
    SELECT p.operatorID, ic.subscriberID, SUM(ic.amountMB) AS totalMB,
           ROW_NUMBER() OVER (PARTITION BY p.operatorID ORDER BY SUM(ic.amountMB) DESC) AS rn
    FROM InternetConnection ic
    JOIN Subscriber s ON s.subscriberID = ic.subscriberID
    JOIN [Plan] p ON p.planID = s.planID
    GROUP BY p.operatorID, ic.subscriberID
)
SELECT o.operatorName, t.subscriberID, t.totalMB
FROM Totals t
JOIN MobileNetworkOperator o ON o.operatorID = t.operatorID
WHERE t.rn = 1;


-- 6. Create a function that calculates the total amount payable for local calls made by a subscriber during a specified month. The function must accept the following parameters: subscriber ID, year, and month.
-- Explanation: Local calls are service 1 made from Lithuania (connectionInitializationPlace IS NULL). I divide seconds by 60.0 so CEILING rounds each call up to a full minute, subtract the free minutes from the plan, and multiply the rest by the price per minute.
CREATE OR ALTER FUNCTION fnLocalCallsAmount (@subscriberID INT, @year INT, @month INT)
RETURNS DECIMAL(10,2)
AS
BEGIN
    DECLARE @from DATE = DATEFROMPARTS(@year, @month, 1);
    DECLARE @minutes INT, @freeMinutes INT, @pricePerMinute DECIMAL(10,2);

    SELECT @minutes = ISNULL(SUM(CEILING(DATEDIFF(SECOND, connectionStart, connectionEnd) / 60.0)), 0)
    FROM P2PConnection
    WHERE subscriberID = @subscriberID
      AND serviceID = 1
      AND connectionInitializationPlace IS NULL
      AND connectionStart >= @from AND connectionStart < DATEADD(MONTH, 1, @from);

    SELECT @pricePerMinute = pb.price, @freeMinutes = ISNULL(d.quantity, 0)
    FROM Subscriber s
    JOIN PlanBundle pb ON pb.planID = s.planID AND pb.serviceID = 1
    LEFT JOIN Discount d ON d.bundleID = pb.bundleID
    WHERE s.subscriberID = @subscriberID;

    IF @minutes <= @freeMinutes RETURN 0;
    RETURN (@minutes - @freeMinutes) * @pricePerMinute;
END;


-- 7. Create a function that returns pairs of subscribers who communicated with each other during a specified month. Communication must be bidirectional, meaning that Subscriber 1 called or sent an SMS to Subscriber 2, and Subscriber 2 also called or sent an SMS to Subscriber 1.
-- Explanation: First I list distinct pairs of who called or texted whom that month (services 1 and 2). Then I join that list with itself in reverse so only mutual contacts remain. Using fromID < toID prevents duplicate reversed pairs.
CREATE OR ALTER FUNCTION fnMutualContacts (@year INT, @month INT)
RETURNS TABLE
AS
RETURN
WITH Contacts AS (
    SELECT DISTINCT c.subscriberID AS fromID, r.subscriberID AS toID
    FROM P2PConnection c
    JOIN Subscriber r ON r.phoneNumber = c.recipientNumber
    WHERE c.serviceID IN (1, 2)
      AND YEAR(c.connectionStart) = @year
      AND MONTH(c.connectionStart) = @month
)
SELECT a.fromID AS subscriber1, a.toID AS subscriber2
FROM Contacts a
JOIN Contacts b ON b.fromID = a.toID AND b.toID = a.fromID
WHERE a.fromID < a.toID;


-- 8. Create a stored procedure that automatically renews a subscriber's contract under the same conditions as the previous contract, including contract duration, additional services, and other applicable terms.
-- Explanation: The new contract starts when the old one ends and lasts the same number of days (using DATEDIFF and DATEADD). Because the plan and extras are linked to subscriberID, they stay the same automatically. Open-ended contracts (NULL end date) are skipped.
CREATE OR ALTER PROCEDURE spRenewContract @subscriberID INT
AS
BEGIN
    UPDATE Subscriber
    SET contractStartDate = contractEndDate,
        contractEndDate = DATEADD(DAY, DATEDIFF(DAY, contractStartDate, contractEndDate), contractEndDate)
    WHERE subscriberID = @subscriberID
      AND contractEndDate IS NOT NULL;
END;


-- 9. Create a function that calculates a subscriber's total monthly bill for all services provided during a specified month. The calculation must take into account all applicable subscribed discounts and benefits valid during that period. If a discount was valid for only half or one quarter of the month, only the corresponding proportion of the discount must be applied. The function must return not only the final amount payable but also a breakdown of the individual charges, including calls, SMS messages, internet usage, and other services.
-- Explanation: This function builds a small table (@bill) with one row per charge: plan fee, local calls (reusing task 6), calls abroad, other services (SMS, MMS, video calls), internet plans, additional services, and discount packages. Active discount packages are prorated by active days divided by days in the month. The last row sums everything as TOTAL.
CREATE OR ALTER FUNCTION fnMonthlyBill (@subscriberID INT, @year INT, @month INT)
RETURNS @bill TABLE (charge VARCHAR(60), amount DECIMAL(10,2))
AS
BEGIN
    DECLARE @from DATE = DATEFROMPARTS(@year, @month, 1);
    DECLARE @to DATE = DATEADD(MONTH, 1, @from);
    DECLARE @daysInMonth DECIMAL(5,2) = DAY(EOMONTH(@from));
    DECLARE @planID INT, @operatorID INT;

    SELECT @planID = s.planID, @operatorID = p.operatorID
    FROM Subscriber s
    JOIN [Plan] p ON p.planID = s.planID
    WHERE s.subscriberID = @subscriberID;

    -- Discount packages active this month (prorated by active days / days in month)
    DECLARE @packages TABLE (serviceID INT, freeUnits DECIMAL(10,2), price DECIMAL(10,2));
    INSERT INTO @packages
    SELECT pb.serviceID,
           dp.quantity * (DATEDIFF(DAY,
               CASE WHEN o.orderDate > @from THEN o.orderDate ELSE @from END,
               CASE WHEN o.cancellationDate IS NULL OR o.cancellationDate > @to THEN @to ELSE o.cancellationDate END) / @daysInMonth),
           dp.price * (DATEDIFF(DAY,
               CASE WHEN o.orderDate > @from THEN o.orderDate ELSE @from END,
               CASE WHEN o.cancellationDate IS NULL OR o.cancellationDate > @to THEN @to ELSE o.cancellationDate END) / @daysInMonth)
    FROM OrderedDiscount o
    JOIN DiscountPackage dp ON dp.packageID = o.packageID
    JOIN PlanBundle pb ON pb.bundleID = dp.bundleID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    -- Plan
    INSERT INTO @bill
    SELECT 'Plan', price FROM [Plan] WHERE planID = @planID;

    -- Local calls (task 6)
    INSERT INTO @bill
    VALUES ('Local calls', dbo.fnLocalCallsAmount(@subscriberID, @year, @month));

    -- Calls abroad
    INSERT INTO @bill
    SELECT 'Calls abroad',
           ISNULL(SUM(CEILING(DATEDIFF(SECOND, c.connectionStart, c.connectionEnd) / 60.0) * spz.price), 0)
    FROM P2PConnection c
    JOIN Country co ON co.countryCode = c.recipientCountry
    JOIN ServicePriceInZone spz ON spz.operatorID = @operatorID
                               AND spz.serviceID = c.serviceID
                               AND spz.zoneID = co.zoneID
    WHERE c.subscriberID = @subscriberID
      AND c.serviceID = 4
      AND c.connectionStart >= @from AND c.connectionStart < @to;

    -- SMS, MMS and video calls
    INSERT INTO @bill
    SELECT sv.serviceName,
           CASE WHEN u.units > ISNULL(d.quantity, 0) + ISNULL(pk.freeUnits, 0)
                THEN (u.units - ISNULL(d.quantity, 0) - ISNULL(pk.freeUnits, 0)) * pb.price
                ELSE 0 END
    FROM (SELECT serviceID,
                 SUM(CASE WHEN serviceID = 6
                          THEN CEILING(DATEDIFF(SECOND, connectionStart, connectionEnd) / 60.0)
                          ELSE 1 END) AS units
          FROM P2PConnection
          WHERE subscriberID = @subscriberID
            AND serviceID IN (2, 3, 5, 6)
            AND connectionStart >= @from AND connectionStart < @to
          GROUP BY serviceID) u
    JOIN Service sv ON sv.serviceID = u.serviceID
    JOIN PlanBundle pb ON pb.planID = @planID AND pb.serviceID = u.serviceID
    LEFT JOIN Discount d ON d.bundleID = pb.bundleID
    LEFT JOIN (SELECT serviceID, SUM(freeUnits) AS freeUnits FROM @packages GROUP BY serviceID) pk
           ON pk.serviceID = u.serviceID;

    -- Internet data plans
    INSERT INTO @bill
    SELECT 'Internet data plans', ISNULL(SUM(idp.price), 0)
    FROM OrderedInternetDataPlan o
    JOIN InternetDataPlan idp ON idp.internetDataPlanID = o.internetDataPlanID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    -- Additional services
    INSERT INTO @bill
    SELECT 'Additional services', ISNULL(SUM(oas.price), 0)
    FROM OrderedAdditionalService o
    JOIN OperatorAdditionalService oas ON oas.operatorAdditionalServiceID = o.operatorAdditionalServiceID
    WHERE o.subscriberID = @subscriberID
      AND o.orderDate < @to
      AND (o.cancellationDate IS NULL OR o.cancellationDate > @from);

    -- Discount packages
    INSERT INTO @bill
    SELECT 'Discount packages', ISNULL(SUM(price), 0) FROM @packages;

    -- Total
    INSERT INTO @bill
    SELECT 'TOTAL', SUM(amount) FROM @bill;

    RETURN;
END;
