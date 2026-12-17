-- 1
ALTER TABLE Subscriber
ADD discount DECIMAL(3,2) NOT NULL DEFAULT 0.00;

-- 2
ALTER TABLE Person
ADD email VARCHAR(50) NULL;

-- 3
CREATE TABLE Domain (
    domainID INT IDENTITY(1,1),
    domainName VARCHAR(15)
);

-- 4
INSERT INTO Domain (domainName) VALUES ('gmail.com');
INSERT INTO Domain (domainName) VALUES ('yahoo.com');
INSERT INTO Domain (domainName) VALUES ('hotmail.com');
INSERT INTO Domain (domainName) VALUES ('eif.viko.lt');

-- 5
UPDATE Person
SET email = LOWER(firstName) + '.' + LOWER(lastName) + '@' +
    (SELECT TOP 1 domainName FROM Domain
     WHERE Person.personID = Person.personID
     ORDER BY NEWID());

-- 6
CREATE TABLE MobilePhone (
    mobTelID INT IDENTITY(1,1) PRIMARY KEY,
    manufacturer VARCHAR(15),
    model VARCHAR(30),
    price FLOAT,
    monthlyPrice FLOAT
);

-- 7
ALTER TABLE Subscriber
ADD mobTelID INT NULL;

-- 8
ALTER TABLE Subscriber
ADD CONSTRAINT FK_Subscriber_MobilePhone
FOREIGN KEY (mobTelID) REFERENCES MobilePhone(mobTelID);

-- 9
BULK INSERT MobilePhone
FROM 'C:\Temp\mobile-phones.txt'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a'
);

-- 10
UPDATE Subscriber
SET mobTelID = (SELECT TOP 1 mobTelID FROM MobilePhone
                WHERE Subscriber.subscriberID = Subscriber.subscriberID
                ORDER BY NEWID())
WHERE contractEndDate IS NULL;
