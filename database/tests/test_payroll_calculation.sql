/*  usp_PayRun_Calculate on a fresh period with one salaried and one hourly employee. */
SET NOCOUNT ON
DECLARE @eng INT = (SELECT intDepartmentID FROM dbo.tblDepartment WHERE strCode = 'FIN')
DECLARE @t TABLE (Id INT)

INSERT INTO @t EXEC dbo.usp_Employee_Save @FirstName = 'Test', @LastName = 'Salaried', @Email = 'test.salaried@example.test',
     @DepartmentId = @eng, @EmploymentType = 'S', @PayAmount = 60000, @HireDate = '2026-01-05', @PensionOptIn = 1,
     @ActorEmail = 'tests'
INSERT INTO @t EXEC dbo.usp_Employee_Save @FirstName = 'Test', @LastName = 'Hourly', @Email = 'test.hourly@example.test',
     @DepartmentId = @eng, @EmploymentType = 'H', @PayAmount = 20, @HireDate = '2026-01-05', @PensionOptIn = 0,
     @ActorEmail = 'tests'

DECLARE @sal INT = (SELECT intEmployeeID FROM dbo.tblEmployee WHERE strEmail = 'test.salaried@example.test')
DECLARE @hr INT = (SELECT intEmployeeID FROM dbo.tblEmployee WHERE strEmail = 'test.hourly@example.test')

INSERT INTO dbo.EmployeeDeduction (EmployeeId, DeductionTypeId, Amount)
SELECT @sal, DeductionTypeId, 85 FROM dbo.DeductionType WHERE Code = 'HEALTH'

-- one approved 45 hour week, one draft week that must be ignored
DECLARE @ts TABLE (Id INT)
INSERT INTO @ts EXEC dbo.usp_Timesheet_Save @hr, '2027-01-04', 9, 9, 9, 9, 9, 0, 0, NULL, 'tests'
DECLARE @tsId INT = (SELECT MAX(Id) FROM @ts)
EXEC dbo.usp_Timesheet_Submit @tsId, 'tests'
EXEC dbo.usp_Timesheet_Decide @TimesheetId = @tsId, @Decision = 'Approve', @ActorEmail = 'tests', @ActorRole = 'Admin'
INSERT INTO @ts EXEC dbo.usp_Timesheet_Save @hr, '2027-01-11', 8, 8, 8, 8, 8, 0, 0, NULL, 'tests'

DECLARE @run TABLE (Id INT)
INSERT INTO @run EXEC dbo.usp_PayRun_Create '2027-01-01', '2027-01-31', '2027-01-29', NULL, 'tests'
DECLARE @runId INT = (SELECT Id FROM @run)
DECLARE @cnt TABLE (Cnt INT)
INSERT INTO @cnt EXEC dbo.usp_PayRun_Calculate @runId, 'tests'

DECLARE @status VARCHAR(10) = (SELECT Status FROM dbo.PayRun WHERE PayRunId = @runId)
EXEC dbo.tst_AssertEquals 'Calculated', @status, N'run is calculated'

DECLARE @gross DECIMAL(12,2), @tax DECIMAL(12,2), @social DECIMAL(12,2), @pension DECIMAL(12,2), @other DECIMAL(12,2), @net DECIMAL(12,2)
SELECT @gross = Gross, @tax = IncomeTax, @social = SocialContribution, @pension = Pension, @other = OtherDeductions, @net = Net
  FROM dbo.Payslip WHERE PayRunId = @runId AND EmployeeId = @sal
EXEC dbo.tst_AssertEquals 5000.00, @gross, N'salaried gross = annual / 12'
EXEC dbo.tst_AssertEquals 700.00, @tax, N'salaried income tax'
EXEC dbo.tst_AssertEquals 250.00, @social, N'social contribution 5%'
EXEC dbo.tst_AssertEquals 150.00, @pension, N'pension 3%'
EXEC dbo.tst_AssertEquals 85.00, @other, N'other deductions'
EXEC dbo.tst_AssertEquals 3815.00, @net, N'salaried net'

DECLARE @reg DECIMAL(6,2), @ot DECIMAL(6,2)
SELECT @reg = RegularHours, @ot = OvertimeHours, @gross = Gross, @net = Net
  FROM dbo.Payslip WHERE PayRunId = @runId AND EmployeeId = @hr
EXEC dbo.tst_AssertEquals 40.00, @reg, N'regular hours capped at 40'
EXEC dbo.tst_AssertEquals 5.00, @ot, N'overtime hours'
EXEC dbo.tst_AssertEquals 950.00, @gross, N'hourly gross with 1.5x overtime'
EXEC dbo.tst_AssertEquals 902.50, @net, N'hourly net'

DECLARE @leavers INT = (SELECT COUNT(*) FROM dbo.Payslip p JOIN dbo.tblEmployee e ON e.intEmployeeID = p.EmployeeId
                         WHERE p.PayRunId = @runId AND e.dtTerminationDate < '2027-01-01')
EXEC dbo.tst_AssertEquals 0, @leavers, N'leavers are not paid'

DECLARE @octGross DECIMAL(12,2) = (SELECT p.Gross FROM dbo.Payslip p JOIN dbo.PayRun r ON r.PayRunId = p.PayRunId
                                    JOIN dbo.tblEmployee e ON e.intEmployeeID = p.EmployeeId
                                   WHERE r.PeriodStart = '2026-10-01' AND e.strEmployeeNo = 'E0001')
EXEC dbo.tst_AssertEquals 11000.00, @octGross, N'October payslip uses the raised salary'
GO
