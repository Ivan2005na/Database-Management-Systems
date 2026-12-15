-- 1. Write a query that returns the number of records in the City table.
-- Explanation: I just count all the rows in the City table using COUNT(*).
SELECT COUNT(*) AS totalCities
FROM City;

-- 2. Write a query that returns the plans—their names and prices—from the Plan table that include an internet data plan. Extend the result set with: the internet data plan name; the included data allowance in MB; the internet data plan price; the corresponding mobile network operator name. Use information from the InternetDataPlan and MobileNetworkOperator tables.
-- Explanation: I join Plan with InternetDataPlan and MobileNetworkOperator to get the data plan details and the operator's name. Using a regular JOIN automatically skips plans without mobile data.
SELECT 
    p.planName,
    p.price AS planPrice,
    d.internetDataPlanName,
    d.dataAllowanceMB,
    d.price AS internetDataPlanPrice,
    o.operatorName
FROM [Plan] p
JOIN InternetDataPlan d ON p.internetDataPlanID = d.internetDataPlanID
JOIN MobileNetworkOperator o ON p.operatorID = o.operatorID;

-- 3. Write a query that returns all mobile network operators—their names—and the plans they offer—their names and prices—that include at least 100 free minutes for calls within the Lithuanian network.
-- Explanation: I connect MobileNetworkOperator and Plan with PlanBundle, Service, and Discount to find plans that include at least 100 free minutes for calls in Lithuania.
SELECT o.operatorName, p.planName, p.price
FROM MobileNetworkOperator o
JOIN [Plan] p ON o.operatorID = p.operatorID
JOIN PlanBundle pb ON p.planID = pb.planID
JOIN Service s ON pb.serviceID = s.serviceID
LEFT JOIN Discount d ON pb.bundleID = d.bundleID
WHERE s.serviceName LIKE 'Skambu%Lietuvos%'
  AND (pb.price = 0 OR (d.quantity >= 100 AND d.price = 0));

-- 4. Write a query that returns a summary showing the number of users in each city.
-- Explanation: I use a LEFT JOIN between City and Person and group by city so every city shows up with its user count, even if it has zero users.
SELECT c.cityName, COUNT(p.personID) AS numberOfUsers
FROM City c
LEFT JOIN Person p ON c.cityID = p.cityID
GROUP BY c.cityID, c.cityName;

-- 5. Write a query that returns the cities with no users.
-- Explanation: I do a LEFT JOIN from City to Person and keep only the rows where personID is NULL, which gives me the cities with no users.
SELECT c.cityName
FROM City c
LEFT JOIN Person p ON c.cityID = p.cityID
WHERE p.personID IS NULL;

-- 6. Write queries that calculate the average number of users per city: excluding cities with no users; including cities with no users.
-- Explanation (excluding empty cities): I divide the total number of users by the number of cities that actually have users using an inner join.
SELECT COUNT(p.personID) * 1.0 / COUNT(DISTINCT c.cityID) AS avgUsersExcludingEmpty
FROM City c
JOIN Person p ON c.cityID = p.cityID;

-- Explanation (including empty cities): I use a LEFT JOIN so cities with zero users are also counted in the total number of cities when calculating the average.
SELECT COUNT(p.personID) * 1.0 / COUNT(DISTINCT c.cityID) AS avgUsersIncludingEmpty
FROM City c
LEFT JOIN Person p ON c.cityID = p.cityID;

-- 7. Write a query that returns the name of the operator offering the largest number of plans. If several operators offer the same maximum number of plans, return all of them.
-- Explanation: I count the plans per operator and use HAVING to match the highest plan count, which also returns all operators if there is a tie.
SELECT o.operatorName
FROM MobileNetworkOperator o
JOIN [Plan] p ON o.operatorID = p.operatorID
GROUP BY o.operatorID, o.operatorName
HAVING COUNT(p.planID) = (
    SELECT MAX(planCount)
    FROM (
        SELECT COUNT(planID) AS planCount
        FROM [Plan]
        GROUP BY operatorID
    ) AS counts
);

-- 8. Write a query that returns a list of people who subscribed to any plan between January 3, 2025 and January 10, 2025, inclusive. The result must include: the person’s first name; the person’s last name; the plan name; the contract start date.
-- Explanation: I join Person, Subscriber, and Plan, and filter the contract start dates with BETWEEN to include both January 3 and January 10, 2025.
SELECT p.firstName, p.lastName, pl.planName, s.contractStartDate
FROM Person p
JOIN Subscriber s ON p.personID = s.personID
JOIN [Plan] pl ON s.planID = pl.planID
WHERE s.contractStartDate BETWEEN '2025-01-03' AND '2025-01-10';

-- 9. Write a query that calculates the average price of the plans offered by each operator. The result must include: the operator name; the average plan price. Sort the results by the average price in descending order.
-- Explanation: I join MobileNetworkOperator and Plan, group by operator to get the average price with AVG(), and sort the results from highest to lowest.
SELECT o.operatorName, AVG(p.price) AS averagePlanPrice
FROM MobileNetworkOperator o
JOIN [Plan] p ON o.operatorID = p.operatorID
GROUP BY o.operatorID, o.operatorName
ORDER BY averagePlanPrice DESC;

-- 10. Write a query that determines how many additional services are provided by each operator. The result must include: the operator name; the number of additional services.
-- Explanation: I use a LEFT JOIN between MobileNetworkOperator and OperatorAdditionalService so all operators show up in the count, even if they offer zero extra services.
SELECT o.operatorName, COUNT(oas.additionalServiceID) AS numberOfAdditionalServices
FROM MobileNetworkOperator o
LEFT JOIN OperatorAdditionalService oas ON o.operatorID = oas.operatorID
GROUP BY o.operatorID, o.operatorName;
