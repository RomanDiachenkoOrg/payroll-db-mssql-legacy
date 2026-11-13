/*  Seed data sanity and pay run workflow guards. */
SET NOCOUNT ON
DECLARE @n INT

SET @n = (SELECT COUNT(*) FROM dbo.tblDepartment)
EXEC dbo.tst_AssertEquals 5, @n, N'five departments'
SET @n = (SELECT COUNT(*) FROM dbo.tblEmployee)
EXEC dbo.tst_AssertTrue @n, N'employees seeded'
SET @n = (SELECT COUNT(*) FROM dbo.PayRun WHERE Status = 'Paid')
EXEC dbo.tst_AssertEquals 2, @n, N'two paid pay runs'
SET @n = (SELECT COUNT(*) FROM dbo.PayRun WHERE Status = 'Draft')
EXEC dbo.tst_AssertEquals 1, @n, N'one draft pay run'
SET @n = (SELECT COUNT(DISTINCT Status) FROM dbo.Timesheet)
EXEC dbo.tst_AssertEquals 4, @n, N'timesheets in every status'

-- workflow guards inside the procedures
DECLARE @draft INT = (SELECT PayRunId FROM dbo.PayRun WHERE Status = 'Draft')
DECLARE @failed BIT = 0
BEGIN TRY EXEC dbo.usp_PayRun_Approve @draft, 'tests' END TRY BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'draft run cannot be approved'

SET @failed = 0
BEGIN TRY EXEC dbo.usp_PayRun_Create '2026-10-15', '2026-11-14', '2026-11-14', NULL, 'tests' END TRY BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'overlapping periods are rejected'

DECLARE @paid INT = (SELECT MIN(PayRunId) FROM dbo.PayRun WHERE Status = 'Paid')
SET @failed = 0
BEGIN TRY EXEC dbo.usp_PayRun_Calculate @paid, 'tests' END TRY BEGIN CATCH SET @failed = 1 END CATCH
EXEC dbo.tst_AssertTrue @failed, N'paid run cannot be recalculated'
GO
