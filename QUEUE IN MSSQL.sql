--  USE DATABASE & ENABLE SERVICE BROKER
USE AdventureWorks2022;
GO
ALTER DATABASE AdventureWorks2022 SET ENABLE_BROKER WITH ROLLBACK IMMEDIATE;
GO


--  CLEANUP OLD OBJECTS (IF EXIST)
IF EXISTS (SELECT * FROM sys.services WHERE name = 'EmployeeCategoryService')
    DROP SERVICE EmployeeCategoryService;
IF EXISTS (SELECT * FROM sys.service_queues WHERE name = 'EmployeeCategoryQueue')
    DROP QUEUE EmployeeCategoryQueue;
IF EXISTS (SELECT * FROM sys.service_contracts WHERE name = 'EmployeeCategoryContract')
    DROP CONTRACT EmployeeCategoryContract;
IF EXISTS (SELECT * FROM sys.service_message_types WHERE name = 'EmployeeCategoryMessage')
    DROP MESSAGE TYPE EmployeeCategoryMessage;
IF OBJECT_ID('dbo.EmployeeCategoryUpdateLog', 'U') IS NOT NULL
    DROP TABLE dbo.EmployeeCategoryUpdateLog;
GO


-- CREATE MESSAGE TYPE, CONTRACT, QUEUE & SERVICE
CREATE MESSAGE TYPE EmployeeCategoryMessage VALIDATION = NONE;
GO
CREATE CONTRACT EmployeeCategoryContract (EmployeeCategoryMessage SENT BY INITIATOR);
GO
CREATE QUEUE EmployeeCategoryQueue;
GO
CREATE SERVICE EmployeeCategoryService
    ON QUEUE EmployeeCategoryQueue (EmployeeCategoryContract);
GO


-- CREATE LOG TABLE
CREATE TABLE dbo.EmployeeCategoryUpdateLog
(
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    BusinessEntityID INT,
    OldJobTitle NVARCHAR(100),
    NewJobTitle NVARCHAR(100),
    UpdatedOn DATETIME DEFAULT GETDATE()
);
GO


--  SEND MULTIPLE MESSAGES TO THE QUEUE
DECLARE @handle UNIQUEIDENTIFIER;
DECLARE @Message NVARCHAR(MAX);

BEGIN DIALOG CONVERSATION @handle
FROM SERVICE EmployeeCategoryService
TO SERVICE 'EmployeeCategoryService'
ON CONTRACT EmployeeCategoryContract
WITH ENCRYPTION = OFF;

-- EMPLOYEE 1
SET @Message = N'<Employee>
                    <BusinessEntityID>1</BusinessEntityID>
                    <OldJobTitle>Production Technician</OldJobTitle>
                    <NewJobTitle>Production Head</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- EMPLOYEE 2
SET @Message = N'<Employee>
                    <BusinessEntityID>2</BusinessEntityID>
                    <OldJobTitle>Operations Associate</OldJobTitle>
                    <NewJobTitle>Operations Manager</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- EMPLOYEE 3
SET @Message = N'<Employee>
                    <BusinessEntityID>3</BusinessEntityID>
                    <OldJobTitle>Junior Engineer</OldJobTitle>
                    <NewJobTitle>Senior Engineer</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- EMPLOYEE 4
SET @Message = N'<Employee>
                    <BusinessEntityID>4</BusinessEntityID>
                    <OldJobTitle>Team Member</OldJobTitle>
                    <NewJobTitle>Project Lead</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- EMPLOYEE 5
SET @Message = N'<Employee>
                    <BusinessEntityID>5</BusinessEntityID>
                    <OldJobTitle>Quality Checker</OldJobTitle>
                    <NewJobTitle>Quality Analyst</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- Employee 6
SET @Message = N'<Employee>
                    <BusinessEntityID>6</BusinessEntityID>
                    <OldJobTitle>Support Assistant</OldJobTitle>
                    <NewJobTitle>Support Lead</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);

-- ✅ Employee 7 (new)
SET @Message = N'<Employee>
                    <BusinessEntityID>7</BusinessEntityID>
                    <OldJobTitle>HR Assistant</OldJobTitle>
                    <NewJobTitle>HR Specialist</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);
-- ✅ Employee 8 (new)
SET @Message = N'<Employee>
                    <BusinessEntityID>8</BusinessEntityID>
                    <OldJobTitle>HR Assistant</OldJobTitle>
                    <NewJobTitle>HR Specialist</NewJobTitle>
                 </Employee>';
SEND ON CONVERSATION @handle MESSAGE TYPE EmployeeCategoryMessage (@Message);



END CONVERSATION @handle;
PRINT '✅7 messages successfully added to queue.';
GO


CREATE OR ALTER PROCEDURE usp_ProcessEmployeeCategoryMessages
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE 
        @MessageBody NVARCHAR(MAX),
        @BusinessEntityID INT,
        @OldJobTitle NVARCHAR(100),
        @NewJobTitle NVARCHAR(100);

    WHILE 1 = 1
    BEGIN
        RECEIVE TOP(1)
            @MessageBody = CAST(message_body AS NVARCHAR(MAX))
        FROM EmployeeCategoryQueue;

        IF @@ROWCOUNT = 0 BREAK;

        DECLARE @XML XML = CAST(@MessageBody AS XML);

        SET @BusinessEntityID = @XML.value('(//BusinessEntityID)[1]', 'INT');
        SET @OldJobTitle = @XML.value('(//OldJobTitle)[1]', 'NVARCHAR(100)');
        SET @NewJobTitle = @XML.value('(//NewJobTitle)[1]', 'NVARCHAR(100)');

        UPDATE HumanResources.Employee
        SET JobTitle = @NewJobTitle
        WHERE BusinessEntityID = @BusinessEntityID;

        INSERT INTO dbo.EmployeeCategoryUpdateLog (BusinessEntityID, OldJobTitle, NewJobTitle)
        VALUES (@BusinessEntityID, @OldJobTitle, @NewJobTitle);

        PRINT '✅ Employee ' + CAST(@BusinessEntityID AS NVARCHAR(10)) +
              ' updated from ' + @OldJobTitle + ' → ' + @NewJobTitle;
    END
END;
GO

-- =============================================
-- 🔹 Enable Automatic Execution (Activation)
-- =============================================
ALTER QUEUE EmployeeCategoryQueue
WITH ACTIVATION (
    STATUS = ON,
    PROCEDURE_NAME = usp_ProcessEmployeeCategoryMessages,
    MAX_QUEUE_READERS = 5,
    EXECUTE AS SELF
);
GO

--  VERIFY RESULTS
SELECT * FROM dbo.EmployeeCategoryUpdateLog;
SELECT BusinessEntityID, JobTitle
FROM HumanResources.Employee
WHERE BusinessEntityID BETWEEN 1 AND 7;
GO


--  TRUNCATE LOG TABLE (OPTIONAL)
TRUNCATE TABLE dbo.EmployeeCategoryUpdateLog;
GO

SELECT name 
FROM sys.procedures
WHERE name = 'usp_ProcessEmployeeCategoryMessages';
EXEC usp_ProcessEmployeeCategoryMessages;

