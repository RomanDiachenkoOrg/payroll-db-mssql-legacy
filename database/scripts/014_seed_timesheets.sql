/*******************************************************************************
** File:    014_seed_timesheets.sql
** Desc:    Weekly timesheets for hourly staff, September - November 2026.
**          Warehouse staff alternate a Saturday shift week with a short week.
*******************************************************************************/
USE PayrollDB
GO
SET NOCOUNT ON
EXEC sp_set_session_context @key = N'UserName', @value = N'admin@acme.test'
GO

;WITH Weeks AS (
    SELECT CAST('2026-09-07' AS DATE) AS WeekStart, 1 AS W
    UNION ALL
    SELECT DATEADD(DAY, 7, WeekStart), W + 1 FROM Weeks WHERE WeekStart < '2026-11-09'
)
SELECT e.intEmployeeID AS EmployeeId, e.strEmployeeNo AS EmployeeNo, d.strCode AS DeptCode,
       CAST(RIGHT(e.strEmployeeNo, 2) AS INT) AS N, w.WeekStart, w.W,
       CASE
           WHEN w.WeekStart < '2026-11-02' THEN 'Approved'
           WHEN w.WeekStart = '2026-11-02' THEN
                CASE e.strEmployeeNo WHEN 'E0015' THEN 'Submitted' WHEN 'E0021' THEN 'Rejected' ELSE 'Approved' END
           ELSE CASE e.strEmployeeNo WHEN 'E0005' THEN 'Draft' WHEN 'E0007' THEN 'Submitted' WHEN 'E0019' THEN 'Submitted'
                                      WHEN 'E0020' THEN 'Draft' WHEN 'E0024' THEN 'Submitted' END
       END AS TargetStatus
INTO #SeedTimesheet
FROM dbo.tblEmployee e
JOIN dbo.tblDepartment d ON d.intDepartmentID = e.intDepartmentID
CROSS JOIN Weeks w
WHERE e.chrEmploymentType = 'H' AND e.bIsActive = 1

DELETE FROM #SeedTimesheet WHERE TargetStatus IS NULL

INSERT INTO dbo.Timesheet (EmployeeId, WeekStart, Status, CreatedAt)
SELECT EmployeeId, WeekStart, 'Draft', DATEADD(HOUR, 9, CAST(WeekStart AS DATETIME2(0)))
FROM #SeedTimesheet ORDER BY WeekStart, EmployeeId

INSERT INTO dbo.TimesheetEntry (TimesheetId, DayIndex, Hours)
SELECT t.TimesheetId, dd.DayIndex,
       CASE
           WHEN s.DeptCode = 'OPS' THEN
                CASE WHEN dd.DayIndex < 4 THEN 8
                     WHEN dd.DayIndex = 4 THEN CASE WHEN s.W % 2 = 0 THEN 8 ELSE 3 END
                     WHEN dd.DayIndex = 5 AND s.W % 2 = 0 THEN 5
                     ELSE 0 END
           WHEN dd.DayIndex <= 4 THEN
                8 + CASE WHEN (s.N * 3 + s.W + dd.DayIndex) % 6 = 0 THEN 2.5
                         WHEN (s.N + s.W * 2 + dd.DayIndex) % 9 = 0 THEN -2
                         ELSE 0 END
           ELSE 0
       END
FROM #SeedTimesheet s
JOIN dbo.Timesheet t ON t.EmployeeId = s.EmployeeId AND t.WeekStart = s.WeekStart
CROSS JOIN (VALUES (0), (1), (2), (3), (4), (5), (6)) dd(DayIndex)

UPDATE t SET Status = 'Submitted', SubmittedAt = DATEADD(HOUR, 113, CAST(t.WeekStart AS DATETIME2(0)))
FROM dbo.Timesheet t JOIN #SeedTimesheet s ON s.EmployeeId = t.EmployeeId AND s.WeekStart = t.WeekStart
WHERE s.TargetStatus IN ('Submitted', 'Approved', 'Rejected')

UPDATE t SET Status = 'Approved', DecidedAt = DATEADD(HOUR, 178, CAST(t.WeekStart AS DATETIME2(0))),
             DecidedBy = CASE WHEN s.DeptCode = 'ENG' THEN 'manager@acme.test' ELSE 'admin@acme.test' END
FROM dbo.Timesheet t JOIN #SeedTimesheet s ON s.EmployeeId = t.EmployeeId AND s.WeekStart = t.WeekStart
WHERE s.TargetStatus = 'Approved'

UPDATE t SET Status = 'Rejected', DecidedAt = DATEADD(HOUR, 179, CAST(t.WeekStart AS DATETIME2(0))),
             DecidedBy = 'admin@acme.test', RejectReason = N'Saturday shift was not scheduled - please correct the hours'
FROM dbo.Timesheet t JOIN #SeedTimesheet s ON s.EmployeeId = t.EmployeeId AND s.WeekStart = t.WeekStart
WHERE s.TargetStatus = 'Rejected'

DROP TABLE #SeedTimesheet
GO
