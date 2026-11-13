/*  Employee, department, login, timesheet and report procedures. */
SET NOCOUNT ON
DECLARE @failed BIT

-- login
DECLARE @login TABLE (UserId INT, Email VARCHAR(150), Role VARCHAR(10), EmployeeId INT, DepartmentId INT, DisplayName VARCHAR(121))
INSERT INTO @login EXEC dbo.sp_User_Login 'admin@acme.test', N'Passw0rd!'
DECLARE @role VARCHAR(10) = (SELECT Role FROM @login)
EXEC dbo.tst_AssertEquals 'Admin', @role, N'valid login returns the user'
DELETE FROM @login
INSERT INTO @login EXEC dbo.sp_User_Login 'admin@acme.test', N'wrong'
DECLARE @n INT = (SELECT COUNT(*) FROM @login)
EXEC dbo.tst_AssertEquals 0, @n, N'wrong password returns nothing'
INSERT INTO @login EXEC dbo.sp_User_Login 'rachel.kim@acme.test', N'Passw0rd!'
SET @n = (SELECT COUNT(*) FROM @login)
EXEC dbo.tst_AssertEquals 0, @n, N'inactive account cannot log in'

-- employee validation
DECLARE @future DATE = DATEADD(DAY, 30, GETDATE())
SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Employee_Save @FirstName = 'Future', @LastName = 'Hire', @Email = 'future.hire@example.test',
         @DepartmentId = 1, @EmploymentType = 'S', @PayAmount = 50000, @HireDate = @future, @ActorEmail = 'tests'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'future hire date is rejected'

SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Employee_Save @FirstName = 'Dup', @LastName = 'Email', @Email = 'DANIEL.REED@acme.test',
         @DepartmentId = 1, @EmploymentType = 'S', @PayAmount = 50000, @HireDate = '2024-01-01', @ActorEmail = 'tests'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'duplicate email is rejected'

SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Employee_Save @FirstName = 'Zero', @LastName = 'Pay', @Email = 'zero.pay@example.test',
         @DepartmentId = 1, @EmploymentType = 'S', @PayAmount = 0, @HireDate = '2024-01-01', @ActorEmail = 'tests'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'salary must be positive'

-- department with active employees cannot be deleted
SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Department_Delete 1, 'tests'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'department with active employees is protected'

-- search: first page, active filter, total count
CREATE TABLE #searchRows (EmployeeId INT, EmployeeNo VARCHAR(10), FullName VARCHAR(121), Email VARCHAR(150), DepartmentId INT,
                    DepartmentName VARCHAR(100), JobTitle VARCHAR(100), EmploymentType CHAR(1), AnnualSalary DECIMAL(12,2),
                    HourlyRate DECIMAL(8,2), HireDate DATE, TerminationDate DATE, IsActive BIT)
INSERT INTO #searchRows EXEC dbo.usp_Employee_Search @Status = 'Active', @PageNumber = 1, @PageSize = 10, @ReturnTotal = 0
SET @n = (SELECT COUNT(*) FROM #searchRows)
EXEC dbo.tst_AssertEquals 10, @n, N'first page has 10 rows'
SET @n = (SELECT COUNT(*) FROM #searchRows WHERE IsActive = 0)
EXEC dbo.tst_AssertEquals 0, @n, N'active filter'
DELETE FROM #searchRows
INSERT INTO #searchRows EXEC dbo.usp_Employee_Search @SearchText = 'patel', @Status = 'All', @ReturnTotal = 0
SET @n = (SELECT COUNT(*) FROM #searchRows)
EXEC dbo.tst_AssertEquals 1, @n, N'search by name'

-- timesheet workflow: managers cannot approve their own timesheet
DECLARE @mgr INT = (SELECT intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0001')
DECLARE @ts TABLE (Id INT)
INSERT INTO @ts EXEC dbo.usp_Timesheet_Save @mgr, '2026-11-16', 8, 8, 8, 8, 8, 0, 0, NULL, 'tests'
DECLARE @tsId INT = (SELECT Id FROM @ts)
EXEC dbo.usp_Timesheet_Submit @tsId, 'tests'
SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Timesheet_Decide @TimesheetId = @tsId, @Decision = 'Approve', @ActorEmail = 'manager@acme.test',
         @ActorRole = 'Manager', @ActorEmployeeId = @mgr, @ActorDepartmentId = 1
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'own timesheet cannot be approved'

SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Timesheet_Decide @TimesheetId = @tsId, @Decision = 'Reject', @Reason = '', @ActorEmail = 'admin@acme.test',
         @ActorRole = 'Admin'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'reject requires a reason'

SET @failed = 0
BEGIN TRY
    EXEC dbo.usp_Timesheet_Save @mgr, '2026-11-17', 8, 8, 8, 8, 8, 0, 0, NULL, 'tests'
END TRY
BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'week must start on a Monday'

-- report for the whole year contains every department with paid payroll
CREATE TABLE #rep (DepartmentName VARCHAR(100), Employees INT, Payslips INT, Gross DECIMAL(14,2), IncomeTax DECIMAL(14,2),
                   SocialContribution DECIMAL(14,2), Pension DECIMAL(14,2), OtherDeductions DECIMAL(14,2), Net DECIMAL(14,2))
INSERT INTO #rep EXEC dbo.usp_Report_PayrollCostByDepartment '2026-01-01', '2026-12-31'
SET @n = (SELECT COUNT(*) FROM #rep)
EXEC dbo.tst_AssertEquals 5, @n, N'report has five departments'
DECLARE @repGross DECIMAL(14,2) = (SELECT SUM(Gross) FROM #rep)
DECLARE @paidGross DECIMAL(14,2) = (SELECT SUM(TotalGross) FROM dbo.vwPayRunSummary WHERE Status = 'Paid')
EXEC dbo.tst_AssertEquals @paidGross, @repGross, N'report total equals paid runs'

-- audit trail
EXEC dbo.usp_SetAuditUser 'tests@acme.test'
UPDATE dbo.tblEmployee SET strJobTitle = 'Principal Engineer' WHERE strEmployeeNo = 'E0002'
DECLARE @details NVARCHAR(MAX), @who NVARCHAR(150)
SELECT TOP 1 @details = Details, @who = UserName FROM dbo.AuditLog WHERE TableName = 'tblEmployee' ORDER BY AuditLogId DESC
EXEC dbo.tst_AssertEquals N'tests@acme.test', @who, N'audit user from session context'
DECLARE @hasTitle BIT = CASE WHEN @details LIKE '%strJobTitle%Principal Engineer%' THEN 1 ELSE 0 END
EXEC dbo.tst_AssertTrue @hasTitle, N'audit details list the changed column'
GO
