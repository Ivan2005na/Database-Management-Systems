-- 1. Write a query that determines which additional services are provided by the mobile network operator TELE2. The query must return the additional service name and price.
-- Explanation: I join MobileNetworkOperator, OperatorAdditionalService, and AdditionalService and filter by 'TELE2' to get its extra services and prices.
SELECT a.additionalServiceName, oas.price
FROM MobileNetworkOperator m
JOIN OperatorAdditionalService oas ON m.operatorID = oas.operatorID
JOIN AdditionalService a ON oas.additionalServiceID = a.additionalServiceID
WHERE m.operatorName = 'TELE2';

-- 2. Write a query that returns the additional services offered by all mobile network operators. The query must return the operator name, additional service name, and price.
-- Explanation: I join the same three tables without any WHERE filter so every additional service from every operator is returned.
SELECT m.operatorName, a.additionalServiceName, oas.price
FROM MobileNetworkOperator m
JOIN OperatorAdditionalService oas ON m.operatorID = oas.operatorID
JOIN AdditionalService a ON oas.additionalServiceID = a.additionalServiceID;

-- 3. Write a query that returns the number of countries belonging to each zone.
-- Explanation: I use a LEFT JOIN between Zone and Country and group by zone so all zones appear with their country count, even if it is zero.
SELECT z.zoneName, COUNT(c.countryCode) AS numberOfCountries
FROM Zone z
LEFT JOIN Country c ON z.zoneID = c.zoneID
GROUP BY z.zoneID, z.zoneName;

-- 4. Write a query that returns the name of the operator offering the most expensive calls to Mexico.
-- Explanation: I join the operator, zone price, service, and country tables for calls to Mexico, and match the price with the MAX() rate from a subquery (including ties).
SELECT DISTINCT o.operatorName
FROM MobileNetworkOperator o
JOIN ServicePriceInZone spz ON o.operatorID = spz.operatorID
JOIN Service s ON spz.serviceID = s.serviceID
JOIN Country c ON spz.zoneID = c.zoneID
WHERE c.countryName = 'Mexico'
  AND s.serviceName LIKE '%Call%'
  AND spz.price = (
      SELECT MAX(spz2.price)
      FROM ServicePriceInZone spz2
      JOIN Service s2 ON spz2.serviceID = s2.serviceID
      JOIN Country c2 ON spz2.zoneID = c2.zoneID
      WHERE c2.countryName = 'Mexico'
        AND s2.serviceName LIKE '%Call%'
  );

-- 5. Write a query that finds the internet data plan that is not included in any mobile plan and has the lowest price per 1 MB. The query must return the operator name, internet data plan name, and price per 1 MB.
-- Explanation: I use a LEFT JOIN to Plan with planID IS NULL to find standalone data plans, sort by price per MB ascending, and take the first one.
SELECT 
    o.operatorName, 
    d.internetDataPlanName, 
    (d.price * 1.0 / d.dataAllowanceMB) AS pricePerMB
FROM InternetDataPlan d
JOIN MobileNetworkOperator o ON d.operatorID = o.operatorID
LEFT JOIN Plan p ON d.internetDataPlanID = p.internetDataPlanID
WHERE p.planID IS NULL
ORDER BY pricePerMB ASC
LIMIT 1;

-- 6. Write a query that returns the percentage distribution of subscribers among mobile network operators.
-- Explanation: I count subscribers per operator using LEFT JOINs so operators with zero subscribers still show up, and divide by the total subscriber count times 100.
SELECT 
    o.operatorName, 
    COUNT(s.subscriberID) * 100.0 / (SELECT COUNT(*) FROM Subscriber) AS subscriberPercentage
FROM MobileNetworkOperator o
LEFT JOIN Plan p ON o.operatorID = p.operatorID
LEFT JOIN Subscriber s ON p.planID = s.planID
GROUP BY o.operatorID, o.operatorName;

-- 7. Write a query that returns the three most popular mobile plans among subscribers. If several plans have the same number of subscribers at the cut-off point, return all tied plans. The query must return the plan name and number of subscribers.
-- Explanation: I rank the plans by subscriber count using RANK() and keep ranks 1 to 3 so any tied plans at the cut-off point are included.
SELECT planName, numberOfSubscribers
FROM (
    SELECT 
        p.planName, 
        COUNT(s.subscriberID) AS numberOfSubscribers,
        RANK() OVER (ORDER BY COUNT(s.subscriberID) DESC) AS rnk
    FROM Plan p
    LEFT JOIN Subscriber s ON p.planID = s.planID
    GROUP BY p.planID, p.planName
) AS rankedPlans
WHERE rnk <= 3;

-- 8. Write a query that returns information about ten randomly selected subscribers. The result must include: full name; city; phone number; contract start date; contract end date; operator name; plan name; an indicator showing whether an additional internet data plan has been ordered; an indicator showing whether any additional services have been ordered.
-- Explanation: I join Subscriber with the person, city, plan, operator, and extra order tables, use CASE to check for NULLs, and return 10 random rows.
SELECT DISTINCT
    CONCAT(p.firstName, ' ', p.lastName) AS fullName,
    c.cityName,
    s.phoneNumber,
    s.contractStartDate,
    s.contractEndDate,
    o.operatorName,
    pl.planName,
    CASE WHEN oid.subscriberID IS NOT NULL THEN 'Yes' ELSE 'No' END AS hasAdditionalDataPlan,
    CASE WHEN oas.subscriberID IS NOT NULL THEN 'Yes' ELSE 'No' END AS hasAdditionalServices
FROM Subscriber s
JOIN Person p ON s.personID = p.personID
JOIN City c ON p.cityID = c.cityID
JOIN Plan pl ON s.planID = pl.planID
JOIN MobileNetworkOperator o ON pl.operatorID = o.operatorID
LEFT JOIN OrderedInternetDataPlan oid ON s.subscriberID = oid.subscriberID
LEFT JOIN OrderedAdditionalService oas ON s.subscriberID = oas.subscriberID
ORDER BY RANDOM()
LIMIT 10;

-- 9. Write a query that returns the top five subscribers by the number of calls made within Lithuania during October 2025.
-- Explanation: I filter P2PConnection for calls made inside Lithuania in October 2025, count them per subscriber, sort descending, and take the top 5.
SELECT s.subscriberID, s.phoneNumber, COUNT(*) AS totalCalls
FROM Subscriber s
JOIN P2PConnection p2p ON s.subscriberID = p2p.subscriberID
JOIN Service sv ON p2p.serviceID = sv.serviceID
JOIN Country c ON p2p.recipientCountry = c.countryCode
WHERE sv.serviceName LIKE '%Call%'
  AND p2p.connectionInitializationPlace = 'LT'
  AND c.countryName = 'Lithuania'
  AND p2p.connectionStart BETWEEN '2025-10-01' AND '2025-10-31 23:59:59'
GROUP BY s.subscriberID, s.phoneNumber
ORDER BY totalCalls DESC
LIMIT 5;

-- 10. Write a query that determines the most popular foreign country based on the number of calls made to that country. If several countries are equally popular, return all of them.
-- Explanation: I count calls per foreign country and use HAVING with >= ALL to return the country (or tied countries) with the highest number of calls.
SELECT c.countryName, COUNT(*) AS totalCalls
FROM P2PConnection p2p
JOIN Service sv ON p2p.serviceID = sv.serviceID
JOIN Country c ON p2p.recipientCountry = c.countryCode
WHERE sv.serviceName LIKE '%Call%'
  AND c.countryName <> 'Lithuania'
GROUP BY c.countryCode, c.countryName
HAVING COUNT(*) >= ALL (
    SELECT COUNT(*)
    FROM P2PConnection p2p2
    JOIN Service sv2 ON p2p2.serviceID = sv2.serviceID
    JOIN Country c2 ON p2p2.recipientCountry = c2.countryCode
    WHERE sv2.serviceName LIKE '%Call%'
      AND c2.countryName <> 'Lithuania'
    GROUP BY c2.countryCode
);
