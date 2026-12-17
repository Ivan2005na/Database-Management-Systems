-- 1. In the Subscriber table, add a new column named discount with the data type DECIMAL(3,2), the NOT NULL constraint, and a default value of 0.00.
-- Explanation: I added the discount column with ALTER TABLE. Since the table already has data, I used DEFAULT 0.00 so every existing subscriber gets a value and NOT NULL doesn't fail.
ALTER TABLE Subscriber
ADD discount DECIMAL(3,2) NOT NULL DEFAULT 0.00;

-- 2. In the Person table, add a new column named email with the data type VARCHAR(50). This column must allow NULL values.
-- Explanation: I added the email column and allowed NULL, because nobody has an email yet until I fill it in step 5.
ALTER TABLE Person
ADD email VARCHAR(50) NULL;

-- 3. Create a new table named Domain with the following columns: domainID – INT, with the IDENTITY property; domainName – VARCHAR(15).
-- Explanation: I created the Domain table and used IDENTITY(1,1) so SQL Server generates the IDs automatically, starting at 1.
CREATE TABLE Domain (
    domainID INT IDENTITY(1,1),
    domainName VARCHAR(15)
);

-- 4. Insert the following records into the Domain table: gmail.com, yahoo.com, hotmail.com, and eif.viko.lt.
-- Explanation: I inserted the four domains and only listed the domainName column, because the ID is filled in by IDENTITY.
INSERT INTO Domain (domainName) VALUES ('gmail.com');
INSERT INTO Domain (domainName) VALUES ('yahoo.com');
INSERT INTO Domain (domainName) VALUES ('hotmail.com');
INSERT INTO Domain (domainName) VALUES ('eif.viko.lt');

-- 5. Update the records in the Person table by assigning an email address to each person. The email address must follow this format: firstname.lastname@domain. The domain must be randomly selected from the Domain table.
-- Explanation: I build the email with LOWER() and +, and pick a random domain with TOP 1 and ORDER BY NEWID(). The WHERE Person.personID = Person.personID trick makes the subquery run once per person, so everyone gets their own random domain instead of the same one.
UPDATE Person
SET email = LOWER(firstName) + '.' + LOWER(lastName) + '@' +
    (SELECT TOP 1 domainName FROM Domain
     WHERE Person.personID = Person.personID
     ORDER BY NEWID());

-- 6. Create a new table named MobilePhone with the following columns: mobTelID – INT; manufacturer – VARCHAR(15); model – VARCHAR(30); price – FLOAT; monthlyPrice – FLOAT. The mobTelID column must use the IDENTITY property.
-- Explanation: I created the MobilePhone table with IDENTITY on mobTelID, and I also made it the PRIMARY KEY so the foreign key in step 8 can point to it.
CREATE TABLE MobilePhone (
    mobTelID INT IDENTITY(1,1) PRIMARY KEY,
    manufacturer VARCHAR(15),
    model VARCHAR(30),
    price FLOAT,
    monthlyPrice FLOAT
);

-- 7. In the Subscriber table, add a new column named mobTelID with the data type INT. Remember that not all subscribers purchase a mobile phone together with their mobile plan.
-- Explanation: I added mobTelID as NULL, because not every subscriber buys a phone, so some of them will simply have no value here.
ALTER TABLE Subscriber
ADD mobTelID INT NULL;

-- 8. Create a foreign key relationship between the mobTelID column in the Subscriber table and the mobTelID column in the MobilePhone table.
-- Explanation: I added a named foreign key, so a subscriber can only be linked to a phone that actually exists in MobilePhone.
ALTER TABLE Subscriber
ADD CONSTRAINT FK_Subscriber_MobilePhone
FOREIGN KEY (mobTelID) REFERENCES MobilePhone(mobTelID);

-- 9. Import data from a .txt file into the MobilePhone table using the BULK INSERT statement. The file is available in the GitHub repository.
-- Explanation: I loaded the file with BULK INSERT, skipping the header line with FIRSTROW = 2. The values are separated by commas and each line ends with a line feed (0x0a). The ID column in the file is empty, so IDENTITY generates the IDs.
BULK INSERT MobilePhone
FROM 'C:\Temp\mobile-phones.txt'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a'
);

-- 10. Update the records in the Subscriber table by assigning values to the mobTelID column. Only subscribers whose contract end date is NULL have purchased a mobile phone. Assign a randomly selected mobile phone to each of these subscribers.
-- Explanation: I only update subscribers with contractEndDate IS NULL, and I give each one a random phone with TOP 1 and ORDER BY NEWID(), using the same per-row trick as in step 5.
UPDATE Subscriber
SET mobTelID = (SELECT TOP 1 mobTelID FROM MobilePhone
                WHERE Subscriber.subscriberID = Subscriber.subscriberID
                ORDER BY NEWID())
WHERE contractEndDate IS NULL;
