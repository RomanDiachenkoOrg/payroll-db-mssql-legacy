/*******************************************************************************
** File:    005_views.sql
** Desc:    Reporting views. vwEmployee maps the legacy column names to the
**          naming used by the newer tables.
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.vwEmployee', 'V') IS NOT NULL DROP VIEW dbo.vwEmployee
GO
CREATE VIEW dbo.vwEmployee
AS
SELECT  e.intEmployeeID                                   AS EmployeeId,
        e.strEmployeeNo                                   AS EmployeeNo,
        e.strFirstName                                    AS FirstName,
        e.strLastName                                     AS LastName,
        dbo.fn_GetFullName(e.strFirstName, e.strLastName) AS FullName,
        e.strEmail                                        AS Email,
        e.strPhone                                        AS Phone,
        e.intDepartmentID                                 AS DepartmentId,
        d.strName                                         AS DepartmentName,
        e.strJobTitle                                     AS JobTitle,
        e.chrEmploymentType                               AS EmploymentType,
        CAST(e.curSalary AS DECIMAL(12,2))                AS AnnualSalary,
        CAST(e.curHourlyRate AS DECIMAL(8,2))             AS HourlyRate,
        CAST(e.dtHireDate AS DATE)                        AS HireDate,
        CAST(e.dtTerminationDate AS DATE)                 AS TerminationDate,
        e.bIsActive                                       AS IsActive,
        e.bPensionOptIn                                   AS PensionOptIn
FROM    dbo.tblEmployee e
JOIN    dbo.tblDepartment d ON d.intDepartmentID = e.intDepartmentID
GO

IF OBJECT_ID('dbo.vwTimesheetSummary', 'V') IS NOT NULL DROP VIEW dbo.vwTimesheetSummary
GO
CREATE VIEW dbo.vwTimesheetSummary
AS
SELECT  t.TimesheetId,
        t.EmployeeId,
        dbo.fn_GetFullName(e.strFirstName, e.strLastName) AS EmployeeName,
        e.intDepartmentID                                 AS DepartmentId,
        d.strName                                         AS DepartmentName,
        t.WeekStart,
        DATEADD(DAY, 6, t.WeekStart)                      AS WeekEnd,
        t.Status,
        t.Notes,
        dbo.fnTimesheetHours(t.TimesheetId)               AS TotalHours,
        t.SubmittedAt,
        t.DecidedAt,
        t.DecidedBy,
        t.RejectReason
FROM    dbo.Timesheet t
JOIN    dbo.tblEmployee e   ON e.intEmployeeID = t.EmployeeId
JOIN    dbo.tblDepartment d ON d.intDepartmentID = e.intDepartmentID
GO

IF OBJECT_ID('dbo.vwPayslipDetail', 'V') IS NOT NULL DROP VIEW dbo.vwPayslipDetail
GO
CREATE VIEW dbo.vwPayslipDetail
AS
SELECT  p.PayslipId,
        p.PayRunId,
        r.PeriodStart,
        r.PeriodEnd,
        r.PayDate,
        r.Status        AS PayRunStatus,
        p.EmployeeId,
        e.strEmployeeNo AS EmployeeNo,
        dbo.fn_GetFullName(e.strFirstName, e.strLastName) AS EmployeeName,
        e.strJobTitle   AS JobTitle,
        p.DepartmentId,
        d.strName       AS DepartmentName,
        p.EmploymentType,
        p.AnnualSalary,
        p.HourlyRate,
        p.RegularHours,
        p.OvertimeHours,
        p.Gross,
        p.IncomeTax,
        p.SocialContribution,
        p.Pension,
        p.OtherDeductions,
        p.Net
FROM    dbo.Payslip p
JOIN    dbo.PayRun r        ON r.PayRunId = p.PayRunId
JOIN    dbo.tblEmployee e   ON e.intEmployeeID = p.EmployeeId
JOIN    dbo.tblDepartment d ON d.intDepartmentID = p.DepartmentId
GO

IF OBJECT_ID('dbo.vwPayRunSummary', 'V') IS NOT NULL DROP VIEW dbo.vwPayRunSummary
GO
CREATE VIEW dbo.vwPayRunSummary
AS
SELECT  r.PayRunId,
        r.PeriodStart,
        r.PeriodEnd,
        r.PayDate,
        r.Status,
        r.Notes,
        r.CreatedBy,
        r.CreatedAt,
        r.CalculatedAt,
        r.ApprovedAt,
        r.ApprovedBy,
        r.PaidAt,
        COUNT(p.PayslipId)       AS PayslipCount,
        ISNULL(SUM(p.Gross), 0)  AS TotalGross,
        ISNULL(SUM(p.Net), 0)    AS TotalNet
FROM    dbo.PayRun r
LEFT JOIN dbo.Payslip p ON p.PayRunId = r.PayRunId
GROUP BY r.PayRunId, r.PeriodStart, r.PeriodEnd, r.PayDate, r.Status, r.Notes, r.CreatedBy,
         r.CreatedAt, r.CalculatedAt, r.ApprovedAt, r.ApprovedBy, r.PaidAt
GO
