/*******************************************************************************
** File:    006_triggers.sql
** Desc:    Audit triggers and locking rules.
**          The acting user is taken from SESSION_CONTEXT(N'UserName'), which
**          every write procedure sets through dbo.usp_SetAuditUser.
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.usp_SetAuditUser', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_SetAuditUser
GO
CREATE PROCEDURE dbo.usp_SetAuditUser
    @UserName NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    IF @UserName IS NOT NULL
        EXEC sp_set_session_context @key = N'UserName', @value = @UserName
END
GO

/* ---------------- tblDepartment ---------------- */
IF OBJECT_ID('dbo.trg_tblDepartment_Audit', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_tblDepartment_Audit
GO
CREATE TRIGGER dbo.trg_tblDepartment_Audit ON dbo.tblDepartment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    DECLARE @strUser NVARCHAR(150) = ISNULL(CAST(SESSION_CONTEXT(N'UserName') AS NVARCHAR(150)), SUSER_SNAME())

    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser,
           CASE WHEN d.intDepartmentID IS NULL THEN 'INSERT' WHEN i.intDepartmentID IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
           'tblDepartment',
           CAST(ISNULL(i.intDepartmentID, d.intDepartmentID) AS VARCHAR(50)),
           CASE WHEN d.intDepartmentID IS NOT NULL AND i.intDepartmentID IS NOT NULL
                THEN 'strName: ' + d.strName + ' -> ' + i.strName + '; strCode: ' + d.strCode + ' -> ' + i.strCode
                ELSE ISNULL(i.strCode, d.strCode) + ' ' + ISNULL(i.strName, d.strName) END
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.intDepartmentID = i.intDepartmentID
END
GO

/* ---------------- tblEmployee ---------------- */
IF OBJECT_ID('dbo.trg_tblEmployee_Audit', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_tblEmployee_Audit
GO
CREATE TRIGGER dbo.trg_tblEmployee_Audit ON dbo.tblEmployee
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    DECLARE @strUser NVARCHAR(150) = ISNULL(CAST(SESSION_CONTEXT(N'UserName') AS NVARCHAR(150)), SUSER_SNAME())

    -- inserts / deletes
    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser, 'INSERT', 'tblEmployee', CAST(i.intEmployeeID AS VARCHAR(50)),
           i.strEmployeeNo + ' ' + dbo.fn_GetFullName(i.strFirstName, i.strLastName)
    FROM inserted i
    WHERE NOT EXISTS (SELECT 1 FROM deleted)

    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser, 'DELETE', 'tblEmployee', CAST(d.intEmployeeID AS VARCHAR(50)),
           d.strEmployeeNo + ' ' + dbo.fn_GetFullName(d.strFirstName, d.strLastName)
    FROM deleted d
    WHERE NOT EXISTS (SELECT 1 FROM inserted)

    -- updates: list changed columns
    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser, 'UPDATE', 'tblEmployee', CAST(i.intEmployeeID AS VARCHAR(50)), x.strChanges
    FROM inserted i
    JOIN deleted d ON d.intEmployeeID = i.intEmployeeID
    CROSS APPLY (SELECT STUFF(
          CASE WHEN i.strFirstName <> d.strFirstName THEN '; strFirstName: ' + d.strFirstName + ' -> ' + i.strFirstName ELSE '' END
        + CASE WHEN i.strLastName <> d.strLastName THEN '; strLastName: ' + d.strLastName + ' -> ' + i.strLastName ELSE '' END
        + CASE WHEN i.strEmail <> d.strEmail THEN '; strEmail: ' + d.strEmail + ' -> ' + i.strEmail ELSE '' END
        + CASE WHEN i.intDepartmentID <> d.intDepartmentID THEN '; intDepartmentID: ' + CAST(d.intDepartmentID AS VARCHAR) + ' -> ' + CAST(i.intDepartmentID AS VARCHAR) ELSE '' END
        + CASE WHEN ISNULL(i.strJobTitle, '') <> ISNULL(d.strJobTitle, '') THEN '; strJobTitle: ' + ISNULL(d.strJobTitle, '') + ' -> ' + ISNULL(i.strJobTitle, '') ELSE '' END
        + CASE WHEN ISNULL(i.curSalary, 0) <> ISNULL(d.curSalary, 0) THEN '; curSalary: ' + ISNULL(CONVERT(VARCHAR, d.curSalary, 1), 'NULL') + ' -> ' + ISNULL(CONVERT(VARCHAR, i.curSalary, 1), 'NULL') ELSE '' END
        + CASE WHEN ISNULL(i.curHourlyRate, 0) <> ISNULL(d.curHourlyRate, 0) THEN '; curHourlyRate: ' + ISNULL(CONVERT(VARCHAR, d.curHourlyRate, 1), 'NULL') + ' -> ' + ISNULL(CONVERT(VARCHAR, i.curHourlyRate, 1), 'NULL') ELSE '' END
        + CASE WHEN i.dtHireDate <> d.dtHireDate THEN '; dtHireDate: ' + CONVERT(VARCHAR(10), d.dtHireDate, 120) + ' -> ' + CONVERT(VARCHAR(10), i.dtHireDate, 120) ELSE '' END
        + CASE WHEN i.bIsActive <> d.bIsActive THEN '; bIsActive: ' + CAST(d.bIsActive AS VARCHAR) + ' -> ' + CAST(i.bIsActive AS VARCHAR) ELSE '' END
        + CASE WHEN i.bPensionOptIn <> d.bPensionOptIn THEN '; bPensionOptIn: ' + CAST(d.bPensionOptIn AS VARCHAR) + ' -> ' + CAST(i.bPensionOptIn AS VARCHAR) ELSE '' END
        , 1, 2, '') AS strChanges) x
    WHERE x.strChanges IS NOT NULL
END
GO

/* Initial salary history row + history on direct pay changes */
IF OBJECT_ID('dbo.trg_tblEmployee_SalaryHistory', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_tblEmployee_SalaryHistory
GO
CREATE TRIGGER dbo.trg_tblEmployee_SalaryHistory ON dbo.tblEmployee
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON
    IF TRIGGER_NESTLEVEL() > 1 RETURN
    -- usp_SalaryHistory_Add records the history row itself
    IF ISNULL(CAST(SESSION_CONTEXT(N'SkipPayHistory') AS INT), 0) = 1 RETURN

    DECLARE @strUser NVARCHAR(150) = ISNULL(CAST(SESSION_CONTEXT(N'UserName') AS NVARCHAR(150)), SUSER_SNAME())

    INSERT INTO dbo.SalaryHistory (EmployeeId, EffectiveDate, AnnualSalary, HourlyRate, Reason, CreatedBy)
    SELECT i.intEmployeeID, CAST(i.dtHireDate AS DATE), i.curSalary, i.curHourlyRate, N'Starting pay', @strUser
    FROM inserted i
    WHERE NOT EXISTS (SELECT 1 FROM deleted)

    IF EXISTS (SELECT 1 FROM deleted) AND (UPDATE(curSalary) OR UPDATE(curHourlyRate))
    BEGIN
        DELETE sh
        FROM dbo.SalaryHistory sh
        JOIN inserted i ON i.intEmployeeID = sh.EmployeeId
        JOIN deleted d ON d.intEmployeeID = i.intEmployeeID
        WHERE sh.EffectiveDate = CAST(GETDATE() AS DATE)
          AND (ISNULL(i.curSalary, 0) <> ISNULL(d.curSalary, 0) OR ISNULL(i.curHourlyRate, 0) <> ISNULL(d.curHourlyRate, 0))

        INSERT INTO dbo.SalaryHistory (EmployeeId, EffectiveDate, AnnualSalary, HourlyRate, Reason, CreatedBy)
        SELECT i.intEmployeeID, CAST(GETDATE() AS DATE), i.curSalary, i.curHourlyRate, N'Pay updated on employee record', @strUser
        FROM inserted i
        JOIN deleted d ON d.intEmployeeID = i.intEmployeeID
        WHERE ISNULL(i.curSalary, 0) <> ISNULL(d.curSalary, 0) OR ISNULL(i.curHourlyRate, 0) <> ISNULL(d.curHourlyRate, 0)
    END
END
GO

/* ---------------- Timesheet ---------------- */
IF OBJECT_ID('dbo.trg_Timesheet_Audit', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_Timesheet_Audit
GO
CREATE TRIGGER dbo.trg_Timesheet_Audit ON dbo.Timesheet
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    DECLARE @strUser NVARCHAR(150) = ISNULL(CAST(SESSION_CONTEXT(N'UserName') AS NVARCHAR(150)), SUSER_SNAME())

    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser,
           CASE WHEN d.TimesheetId IS NULL THEN 'INSERT' WHEN i.TimesheetId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
           'Timesheet',
           CAST(ISNULL(i.TimesheetId, d.TimesheetId) AS VARCHAR(50)),
           'Employee ' + CAST(ISNULL(i.EmployeeId, d.EmployeeId) AS VARCHAR) + ', week ' + CONVERT(VARCHAR(10), ISNULL(i.WeekStart, d.WeekStart), 120)
           + CASE WHEN d.Status IS NOT NULL AND i.Status IS NOT NULL AND d.Status <> i.Status
                  THEN ', Status: ' + d.Status + ' -> ' + i.Status ELSE '' END
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.TimesheetId = i.TimesheetId
    WHERE d.TimesheetId IS NULL OR i.TimesheetId IS NULL OR d.Status <> i.Status
END
GO

/* ---------------- PayRun ---------------- */
IF OBJECT_ID('dbo.trg_PayRun_Lock', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_PayRun_Lock
GO
CREATE TRIGGER dbo.trg_PayRun_Lock ON dbo.PayRun
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    IF EXISTS (SELECT 1 FROM deleted WHERE Status = 'Paid')
    BEGIN
        RAISERROR('Pay run is paid and locked.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END
    IF EXISTS (SELECT 1 FROM deleted d WHERE d.Status = 'Approved' AND NOT EXISTS (SELECT 1 FROM inserted))
    BEGIN
        RAISERROR('An approved pay run cannot be deleted.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END
END
GO

IF OBJECT_ID('dbo.trg_PayRun_Audit', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_PayRun_Audit
GO
CREATE TRIGGER dbo.trg_PayRun_Audit ON dbo.PayRun
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    DECLARE @strUser NVARCHAR(150) = ISNULL(CAST(SESSION_CONTEXT(N'UserName') AS NVARCHAR(150)), SUSER_SNAME())

    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    SELECT @strUser,
           CASE WHEN d.PayRunId IS NULL THEN 'INSERT' WHEN i.PayRunId IS NULL THEN 'DELETE' ELSE 'UPDATE' END,
           'PayRun',
           CAST(ISNULL(i.PayRunId, d.PayRunId) AS VARCHAR(50)),
           'Period ' + CONVERT(VARCHAR(10), ISNULL(i.PeriodStart, d.PeriodStart), 120) + ' - '
                     + CONVERT(VARCHAR(10), ISNULL(i.PeriodEnd, d.PeriodEnd), 120)
           + CASE WHEN d.Status IS NOT NULL AND i.Status IS NOT NULL AND d.Status <> i.Status
                  THEN ', Status: ' + d.Status + ' -> ' + i.Status ELSE '' END
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.PayRunId = i.PayRunId
END
GO

/* ---------------- Payslip ---------------- */
IF OBJECT_ID('dbo.trg_Payslip_Lock', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_Payslip_Lock
GO
CREATE TRIGGER dbo.trg_Payslip_Lock ON dbo.Payslip
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON
    IF EXISTS (SELECT 1
                 FROM (SELECT PayRunId FROM inserted UNION SELECT PayRunId FROM deleted) x
                 JOIN dbo.PayRun r ON r.PayRunId = x.PayRunId
                WHERE r.Status IN ('Approved', 'Paid'))
    BEGIN
        RAISERROR('Payslips of an approved or paid pay run cannot be changed.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END
END
GO

/* ---------------- TimesheetEntry ---------------- */
IF OBJECT_ID('dbo.trg_TimesheetEntry_Lock', 'TR') IS NOT NULL DROP TRIGGER dbo.trg_TimesheetEntry_Lock
GO
CREATE TRIGGER dbo.trg_TimesheetEntry_Lock ON dbo.TimesheetEntry
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Timesheet t ON t.TimesheetId = i.TimesheetId
                WHERE t.Status IN ('Submitted', 'Approved'))
    BEGIN
        RAISERROR('Hours of a submitted or approved timesheet cannot be changed.', 16, 1)
        ROLLBACK TRANSACTION
        RETURN
    END
END
GO
