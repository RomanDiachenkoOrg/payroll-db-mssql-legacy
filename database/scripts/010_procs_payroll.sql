/*******************************************************************************
** File:    010_procs_payroll.sql
** Desc:    Pay run procedures. usp_PayRun_Calculate walks the eligible
**          employees with a cursor and writes one Payslip per employee.
**
** Rules (monthly):
**   salaried  gross = annual salary / 12
**   hourly    gross = rate * regular + rate * 1.5 * overtime (overtime > 40h/week)
**   tax       dbo.fnCalcIncomeTax (progressive, dbo.TaxBracket)
**   social    PayrollSetting SOCIAL_RATE, pension PENSION_RATE if opted in
**   net       gross - tax - social - pension - other, rounded to cents
**
** 2013-02-11  K.Lindqvist Initial version (replaces sp_CalcPayroll)
** 2016-10-03  K.Lindqvist Salary history aware (fnPayAsOf)
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.usp_PayRun_List', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_List
GO
CREATE PROCEDURE dbo.usp_PayRun_List
AS
BEGIN
    SET NOCOUNT ON
    SELECT * FROM dbo.vwPayRunSummary ORDER BY PeriodStart DESC
END
GO

IF OBJECT_ID('dbo.usp_PayRun_Get', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_Get
GO
CREATE PROCEDURE dbo.usp_PayRun_Get
    @PayRunId     INT,
    @DepartmentId INT = NULL       -- managers only see their own department's lines
AS
BEGIN
    SET NOCOUNT ON
    SELECT * FROM dbo.vwPayRunSummary WHERE PayRunId = @PayRunId
    SELECT * FROM dbo.vwPayslipDetail
     WHERE PayRunId = @PayRunId AND (@DepartmentId IS NULL OR DepartmentId = @DepartmentId)
     ORDER BY DepartmentName, EmployeeName
END
GO

IF OBJECT_ID('dbo.usp_PayRun_Create', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_Create
GO
CREATE PROCEDURE dbo.usp_PayRun_Create
    @PeriodStart DATE,
    @PeriodEnd   DATE,
    @PayDate     DATE,
    @Notes       NVARCHAR(500) = NULL,
    @ActorEmail  NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF @PeriodStart IS NULL OR @PeriodEnd IS NULL OR @PayDate IS NULL
    BEGIN RAISERROR('Period start, period end and pay date are required.', 16, 1) RETURN END
    IF @PeriodEnd < @PeriodStart
    BEGIN RAISERROR('Period end must be on or after period start.', 16, 1) RETURN END
    IF @PayDate < @PeriodStart
    BEGIN RAISERROR('Pay date cannot be before the period starts.', 16, 1) RETURN END
    IF EXISTS (SELECT 1 FROM dbo.PayRun WHERE PeriodStart <= @PeriodEnd AND PeriodEnd >= @PeriodStart)
    BEGIN RAISERROR('The period overlaps an existing pay run.', 16, 1) RETURN END

    INSERT INTO dbo.PayRun (PeriodStart, PeriodEnd, PayDate, Notes, CreatedBy)
    VALUES (@PeriodStart, @PeriodEnd, @PayDate, NULLIF(@Notes, ''), @ActorEmail)

    SELECT CAST(SCOPE_IDENTITY() AS INT) AS PayRunId
END
GO

IF OBJECT_ID('dbo.usp_PayRun_Calculate', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_Calculate
GO
CREATE PROCEDURE dbo.usp_PayRun_Calculate
    @PayRunId   INT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    DECLARE @dtStart DATE, @dtEnd DATE, @strStatus VARCHAR(10)
    DECLARE @decSocialRate DECIMAL(9,4) = dbo.fnGetSetting('SOCIAL_RATE')
    DECLARE @decPensionRate DECIMAL(9,4) = dbo.fnGetSetting('PENSION_RATE')
    DECLARE @decOvertimeFactor DECIMAL(9,4) = dbo.fnGetSetting('OVERTIME_FACTOR')
    DECLARE @decWeeklyHours DECIMAL(9,4) = dbo.fnGetSetting('WEEKLY_HOURS')

    SELECT @dtStart = PeriodStart, @dtEnd = PeriodEnd, @strStatus = Status FROM dbo.PayRun WHERE PayRunId = @PayRunId

    IF @strStatus IS NULL BEGIN RAISERROR('Pay run does not exist.', 16, 1) RETURN END
    IF @strStatus NOT IN ('Draft', 'Calculated')
    BEGIN RAISERROR('Pay run is %s and cannot be recalculated.', 16, 1, @strStatus) RETURN END

    DECLARE @intEmployeeID INT, @intDepartmentID INT, @chrType CHAR(1), @bPension BIT
    DECLARE @decPay DECIMAL(12,2), @decTotalHours DECIMAL(8,2), @intWeeks INT
    DECLARE @decRegular DECIMAL(8,2), @decOvertime DECIMAL(8,2)
    DECLARE @decGross DECIMAL(12,2), @decTax DECIMAL(12,2), @decSocial DECIMAL(12,2), @decPension DECIMAL(12,2),
            @decOther DECIMAL(12,2)
    DECLARE @intCount INT = 0

    BEGIN TRY
        BEGIN TRAN

        DELETE FROM dbo.Payslip WHERE PayRunId = @PayRunId

        DECLARE curEmployees CURSOR LOCAL FAST_FORWARD FOR
            SELECT intEmployeeID, intDepartmentID, chrEmploymentType, bPensionOptIn
              FROM dbo.tblEmployee
             WHERE dtHireDate <= @dtEnd
               AND (dtTerminationDate IS NULL OR dtTerminationDate >= @dtStart)
             ORDER BY intEmployeeID

        OPEN curEmployees
        FETCH NEXT FROM curEmployees INTO @intEmployeeID, @intDepartmentID, @chrType, @bPension

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @decPay = dbo.fnPayAsOf(@intEmployeeID, @dtEnd)
            SET @decRegular = 0
            SET @decOvertime = 0

            IF @chrType = 'S'
            BEGIN
                SET @decGross = ROUND(@decPay / 12, 2)
            END
            ELSE
            BEGIN
                -- approved hours for weeks starting in the period
                SELECT @decTotalHours = ISNULL(SUM(te.Hours), 0),
                       @intWeeks = COUNT(DISTINCT t.TimesheetId)
                  FROM dbo.Timesheet t
                  JOIN dbo.TimesheetEntry te ON te.TimesheetId = t.TimesheetId
                 WHERE t.EmployeeId = @intEmployeeID
                   AND t.Status = 'Approved'
                   AND t.WeekStart BETWEEN @dtStart AND @dtEnd

                IF @decTotalHours > @intWeeks * @decWeeklyHours
                BEGIN
                    SET @decOvertime = @decTotalHours - @intWeeks * @decWeeklyHours
                    SET @decRegular = @decTotalHours - @decOvertime
                END
                ELSE
                    SET @decRegular = @decTotalHours

                SET @decGross = ROUND(@decPay * @decRegular + @decPay * @decOvertimeFactor * @decOvertime, 2)
            END

            IF @decGross > 0
            BEGIN
                SET @decTax = dbo.fnCalcIncomeTax(@decGross)
                SET @decSocial = ROUND(@decGross * @decSocialRate, 2)
                SET @decPension = CASE WHEN @bPension = 1 THEN ROUND(@decGross * @decPensionRate, 2) ELSE 0 END
                SET @decOther = dbo.fnOtherDeductions(@intEmployeeID)

                INSERT INTO dbo.Payslip (PayRunId, EmployeeId, DepartmentId, EmploymentType, AnnualSalary, HourlyRate,
                                         RegularHours, OvertimeHours, Gross, IncomeTax, SocialContribution, Pension,
                                         OtherDeductions, Net)
                VALUES (@PayRunId, @intEmployeeID, @intDepartmentID, @chrType,
                        CASE WHEN @chrType = 'S' THEN @decPay END,
                        CASE WHEN @chrType = 'H' THEN @decPay END,
                        @decRegular, @decOvertime, @decGross, @decTax, @decSocial, @decPension, @decOther,
                        @decGross - @decTax - @decSocial - @decPension - @decOther)

                SET @intCount = @intCount + 1
            END

            FETCH NEXT FROM curEmployees INTO @intEmployeeID, @intDepartmentID, @chrType, @bPension
        END

        CLOSE curEmployees
        DEALLOCATE curEmployees

        UPDATE dbo.PayRun SET Status = 'Calculated', CalculatedAt = SYSDATETIME() WHERE PayRunId = @PayRunId

        COMMIT
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK
        DECLARE @strMsg NVARCHAR(2048) = ERROR_MESSAGE()
        RAISERROR(@strMsg, 16, 1)
        RETURN
    END CATCH

    SELECT @intCount AS PayslipCount
END
GO

IF OBJECT_ID('dbo.usp_PayRun_Approve', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_Approve
GO
CREATE PROCEDURE dbo.usp_PayRun_Approve
    @PayRunId   INT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF NOT EXISTS (SELECT 1 FROM dbo.PayRun WHERE PayRunId = @PayRunId AND Status = 'Calculated')
    BEGIN RAISERROR('Only a calculated pay run can be approved.', 16, 1) RETURN END
    IF NOT EXISTS (SELECT 1 FROM dbo.Payslip WHERE PayRunId = @PayRunId)
    BEGIN RAISERROR('Pay run has no payslips.', 16, 1) RETURN END

    UPDATE dbo.PayRun SET Status = 'Approved', ApprovedAt = SYSDATETIME(), ApprovedBy = @ActorEmail
     WHERE PayRunId = @PayRunId
END
GO

IF OBJECT_ID('dbo.usp_PayRun_MarkPaid', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_MarkPaid
GO
CREATE PROCEDURE dbo.usp_PayRun_MarkPaid
    @PayRunId   INT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF NOT EXISTS (SELECT 1 FROM dbo.PayRun WHERE PayRunId = @PayRunId AND Status = 'Approved')
    BEGIN RAISERROR('Only an approved pay run can be marked as paid.', 16, 1) RETURN END

    UPDATE dbo.PayRun SET Status = 'Paid', PaidAt = SYSDATETIME() WHERE PayRunId = @PayRunId
END
GO

IF OBJECT_ID('dbo.usp_PayRun_Delete', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_PayRun_Delete
GO
CREATE PROCEDURE dbo.usp_PayRun_Delete
    @PayRunId   INT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF NOT EXISTS (SELECT 1 FROM dbo.PayRun WHERE PayRunId = @PayRunId AND Status IN ('Draft', 'Calculated'))
    BEGIN RAISERROR('Only draft or calculated pay runs can be deleted.', 16, 1) RETURN END

    DELETE FROM dbo.PayRun WHERE PayRunId = @PayRunId
END
GO

IF OBJECT_ID('dbo.usp_Payslip_Get', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Payslip_Get
GO
CREATE PROCEDURE dbo.usp_Payslip_Get
    @PayslipId INT
AS
BEGIN
    SET NOCOUNT ON
    SELECT * FROM dbo.vwPayslipDetail WHERE PayslipId = @PayslipId
END
GO

IF OBJECT_ID('dbo.usp_Payslip_ListForEmployee', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Payslip_ListForEmployee
GO
CREATE PROCEDURE dbo.usp_Payslip_ListForEmployee
    @EmployeeId INT
AS
BEGIN
    SET NOCOUNT ON
    SELECT PayslipId, PayRunId, PeriodStart, PeriodEnd, PayDate, PayRunStatus, Gross, Net
      FROM dbo.vwPayslipDetail
     WHERE EmployeeId = @EmployeeId AND PayRunStatus IN ('Approved', 'Paid')
     ORDER BY PeriodStart DESC
END
GO
