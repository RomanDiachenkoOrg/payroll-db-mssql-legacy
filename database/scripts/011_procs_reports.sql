/*******************************************************************************
** File:    011_procs_reports.sql
** Desc:    Dashboard, reporting and audit procedures.
**          usp_Report_PayrollCostByDepartment builds its statement dynamically
**          so the same proc serves the screen and the CSV export (optional
**          department filter and grouping level).
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.usp_Dashboard_Get', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Dashboard_Get
GO
CREATE PROCEDURE dbo.usp_Dashboard_Get
    @UserRole     VARCHAR(10),
    @EmployeeId   INT = NULL,
    @DepartmentId INT = NULL
AS
BEGIN
    SET NOCOUNT ON

    DECLARE @intLastRun INT
    SELECT TOP 1 @intLastRun = PayRunId FROM dbo.PayRun WHERE Status = 'Paid' ORDER BY PeriodEnd DESC

    -- 1: key figures
    SELECT
        (SELECT COUNT(*) FROM dbo.tblEmployee
          WHERE bIsActive = 1 AND (@UserRole = 'Admin' OR intDepartmentID = @DepartmentId)) AS Headcount,
        (SELECT ISNULL(SUM(Gross), 0) FROM dbo.Payslip
          WHERE PayRunId = @intLastRun AND (@UserRole = 'Admin' OR DepartmentId = @DepartmentId)) AS LastPayrollGross,
        (SELECT Net FROM dbo.Payslip WHERE PayRunId = @intLastRun AND EmployeeId = @EmployeeId) AS MyLastNet,
        (SELECT PeriodEnd FROM dbo.PayRun WHERE PayRunId = @intLastRun) AS LastPayrollPeriodEnd,
        (SELECT COUNT(*) FROM dbo.vwTimesheetSummary
          WHERE Status = 'Submitted'
            AND (@UserRole = 'Admin'
                 OR (@UserRole = 'Manager' AND DepartmentId = @DepartmentId)
                 OR (@UserRole = 'Employee' AND EmployeeId = @EmployeeId))) AS PendingTimesheets,
        ISNULL((SELECT MIN(PayDate) FROM dbo.PayRun WHERE Status <> 'Paid' AND PayDate >= CAST(GETDATE() AS DATE)),
               EOMONTH(GETDATE())) AS NextPayDate

    -- 2: last six paid runs
    SELECT TOP 6 PayRunId, PeriodStart, PeriodEnd, TotalGross, TotalNet
      FROM dbo.vwPayRunSummary
     WHERE Status = 'Paid'
     ORDER BY PeriodEnd DESC

    -- 3: headcount by department
    SELECT d.strName AS DepartmentName, COUNT(e.intEmployeeID) AS Headcount
      FROM dbo.tblDepartment d
      LEFT JOIN dbo.tblEmployee e ON e.intDepartmentID = d.intDepartmentID AND e.bIsActive = 1
     GROUP BY d.strName
     ORDER BY d.strName
END
GO

IF OBJECT_ID('dbo.usp_Report_PayrollCostByDepartment', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Report_PayrollCostByDepartment
GO
CREATE PROCEDURE dbo.usp_Report_PayrollCostByDepartment
    @dtFrom        DATE,
    @dtTo          DATE,
    @DepartmentId  INT = NULL,
    @GroupBy       VARCHAR(20) = 'Department'    -- Department | PayRun
AS
BEGIN
    SET NOCOUNT ON

    IF @dtFrom IS NULL OR @dtTo IS NULL OR @dtFrom > @dtTo
    BEGIN RAISERROR('A valid date range is required.', 16, 1) RETURN END

    DECLARE @strSql NVARCHAR(MAX), @strGroup NVARCHAR(200)

    SET @strGroup = CASE @GroupBy
                        WHEN 'PayRun' THEN N'p.DepartmentName, p.PayRunId, p.PeriodStart'
                        ELSE N'p.DepartmentName' END

    SET @strSql = N'
        SELECT ' + @strGroup + N',
               COUNT(DISTINCT p.EmployeeId)  AS Employees,
               COUNT(*)                      AS Payslips,
               SUM(p.Gross)                  AS Gross,
               SUM(p.IncomeTax)              AS IncomeTax,
               SUM(p.SocialContribution)     AS SocialContribution,
               SUM(p.Pension)                AS Pension,
               SUM(p.OtherDeductions)        AS OtherDeductions,
               SUM(p.Net)                    AS Net
          FROM dbo.vwPayslipDetail p
         WHERE p.PayRunStatus IN (''Approved'', ''Paid'')
           AND p.PeriodStart >= @dtFrom
           AND p.PeriodEnd < @dtTo'

    IF @DepartmentId IS NOT NULL
        SET @strSql = @strSql + N'
           AND p.DepartmentId = @DepartmentId'

    SET @strSql = @strSql + N'
         GROUP BY ' + @strGroup + N'
         ORDER BY ' + @strGroup

    EXEC sp_executesql @strSql,
         N'@dtFrom DATE, @dtTo DATE, @DepartmentId INT',
         @dtFrom = @dtFrom, @dtTo = @dtTo, @DepartmentId = @DepartmentId
END
GO

IF OBJECT_ID('dbo.usp_AuditLog_Search', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_AuditLog_Search
GO
CREATE PROCEDURE dbo.usp_AuditLog_Search
    @TableName VARCHAR(100) = NULL,
    @UserName  NVARCHAR(150) = NULL,
    @Action    VARCHAR(10) = NULL,
    @dtFrom    DATE = NULL,
    @MaxRows   INT = 200
AS
BEGIN
    SET NOCOUNT ON
    SELECT TOP (@MaxRows) AuditLogId, OccurredAt, UserName, Action, TableName, RecordId, Details
      FROM dbo.AuditLog
     WHERE (@TableName IS NULL OR TableName = @TableName)
       AND (@UserName IS NULL OR UserName LIKE '%' + @UserName + '%')
       AND (@Action IS NULL OR Action = @Action)
       AND (@dtFrom IS NULL OR OccurredAt >= @dtFrom)
     ORDER BY OccurredAt DESC, AuditLogId DESC
END
GO

IF OBJECT_ID('dbo.usp_TaxBracket_List', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_TaxBracket_List
GO
CREATE PROCEDURE dbo.usp_TaxBracket_List
AS
BEGIN
    SET NOCOUNT ON
    SELECT TaxBracketId, LowerBound, UpperBound, Rate, ModifiedAt FROM dbo.TaxBracket ORDER BY LowerBound
    SELECT SettingKey, SettingValue, Description FROM dbo.PayrollSetting ORDER BY SettingKey
END
GO

IF OBJECT_ID('dbo.usp_TaxBracket_Update', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_TaxBracket_Update
GO
CREATE PROCEDURE dbo.usp_TaxBracket_Update
    @TaxBracketId INT,
    @Rate         DECIMAL(5,4),
    @ActorEmail   NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    IF @Rate IS NULL OR @Rate < 0 OR @Rate > 1
    BEGIN RAISERROR('Rate must be between 0 and 1.', 16, 1) RETURN END

    DECLARE @decOld DECIMAL(5,4)
    SELECT @decOld = Rate FROM dbo.TaxBracket WHERE TaxBracketId = @TaxBracketId
    UPDATE dbo.TaxBracket SET Rate = @Rate, ModifiedAt = SYSDATETIME() WHERE TaxBracketId = @TaxBracketId

    IF @decOld <> @Rate
        INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
        VALUES (@ActorEmail, 'UPDATE', 'TaxBracket', CAST(@TaxBracketId AS VARCHAR(50)),
                'Rate: ' + CAST(@decOld AS VARCHAR) + ' -> ' + CAST(@Rate AS VARCHAR))
END
GO

/* Housekeeping used by the nightly SQL Agent job (database/jobs). */
IF OBJECT_ID('dbo.sp_Maintenance_PurgeAuditLog', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_Maintenance_PurgeAuditLog
GO
CREATE PROCEDURE dbo.sp_Maintenance_PurgeAuditLog
    @intKeepDays INT = 2555      -- ~7 years
AS
BEGIN
    SET NOCOUNT ON
    DELETE FROM dbo.AuditLog WHERE OccurredAt < DATEADD(DAY, -@intKeepDays, SYSDATETIME())
    SELECT @@ROWCOUNT AS RowsDeleted
END
GO
