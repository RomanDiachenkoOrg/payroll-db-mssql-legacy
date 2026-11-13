/*******************************************************************************
** File:    009_procs_timesheets.sql
** Desc:    Weekly timesheet procedures (save, submit, approve, reject).
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.usp_Timesheet_List', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Timesheet_List
GO
/*  Admin: all; Manager: own department; Employee: own timesheets. */
CREATE PROCEDURE dbo.usp_Timesheet_List
    @UserRole      VARCHAR(10),
    @EmployeeId    INT = NULL,
    @DepartmentId  INT = NULL,
    @Status        VARCHAR(10) = NULL
AS
BEGIN
    SET NOCOUNT ON
    SELECT TOP 500 *
      FROM dbo.vwTimesheetSummary
     WHERE (@Status IS NULL OR Status = @Status)
       AND (   @UserRole = 'Admin'
            OR (@UserRole = 'Manager' AND DepartmentId = @DepartmentId)
            OR (@UserRole = 'Employee' AND EmployeeId = @EmployeeId))
     ORDER BY WeekStart DESC, EmployeeName
END
GO

IF OBJECT_ID('dbo.usp_Timesheet_Get', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Timesheet_Get
GO
CREATE PROCEDURE dbo.usp_Timesheet_Get
    @TimesheetId INT
AS
BEGIN
    SET NOCOUNT ON
    SELECT * FROM dbo.vwTimesheetSummary WHERE TimesheetId = @TimesheetId
    SELECT DayIndex, Hours FROM dbo.TimesheetEntry WHERE TimesheetId = @TimesheetId ORDER BY DayIndex
END
GO

IF OBJECT_ID('dbo.usp_Timesheet_Save', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Timesheet_Save
GO
/*  Creates or updates the timesheet for (employee, week). Hours are passed as
    seven separate parameters (Mon..Sun). Returns the timesheet id. */
CREATE PROCEDURE dbo.usp_Timesheet_Save
    @EmployeeId  INT,
    @WeekStart   DATE,
    @Mon DECIMAL(4,2) = 0, @Tue DECIMAL(4,2) = 0, @Wed DECIMAL(4,2) = 0, @Thu DECIMAL(4,2) = 0,
    @Fri DECIMAL(4,2) = 0, @Sat DECIMAL(4,2) = 0, @Sun DECIMAL(4,2) = 0,
    @Notes       NVARCHAR(500) = NULL,
    @ActorEmail  NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    DECLARE @TimesheetId INT, @strStatus VARCHAR(10)

    IF NOT EXISTS (SELECT 1 FROM dbo.tblEmployee WHERE intEmployeeID = @EmployeeId AND bIsActive = 1)
    BEGIN RAISERROR('Timesheets can only be entered for active employees.', 16, 1) RETURN END
    -- DATEPART(weekday) depends on DATEFIRST; compare against a known Monday instead
    IF @WeekStart IS NULL OR DATEDIFF(DAY, '19000101', @WeekStart) % 7 <> 0
    BEGIN RAISERROR('Week must start on a Monday.', 16, 1) RETURN END
    IF EXISTS (SELECT 1 FROM (VALUES (@Mon), (@Tue), (@Wed), (@Thu), (@Fri), (@Sat), (@Sun)) h(v)
                WHERE v IS NULL OR v < 0 OR v > 24)
    BEGIN RAISERROR('Hours must be between 0 and 24.', 16, 1) RETURN END

    SELECT @TimesheetId = TimesheetId, @strStatus = Status
      FROM dbo.Timesheet WHERE EmployeeId = @EmployeeId AND WeekStart = @WeekStart

    IF @strStatus IN ('Submitted', 'Approved')
    BEGIN RAISERROR('This timesheet has been submitted and can no longer be edited.', 16, 1) RETURN END

    BEGIN TRAN
        IF @TimesheetId IS NULL
        BEGIN
            INSERT INTO dbo.Timesheet (EmployeeId, WeekStart, Notes) VALUES (@EmployeeId, @WeekStart, NULLIF(@Notes, ''))
            SET @TimesheetId = SCOPE_IDENTITY()
        END
        ELSE
            UPDATE dbo.Timesheet SET Status = 'Draft', Notes = NULLIF(@Notes, ''), RejectReason = NULL, ModifiedAt = SYSDATETIME()
             WHERE TimesheetId = @TimesheetId

        DELETE FROM dbo.TimesheetEntry WHERE TimesheetId = @TimesheetId
        INSERT INTO dbo.TimesheetEntry (TimesheetId, DayIndex, Hours)
        VALUES (@TimesheetId, 0, @Mon), (@TimesheetId, 1, @Tue), (@TimesheetId, 2, @Wed), (@TimesheetId, 3, @Thu),
               (@TimesheetId, 4, @Fri), (@TimesheetId, 5, @Sat), (@TimesheetId, 6, @Sun)
    COMMIT

    SELECT @TimesheetId AS TimesheetId
END
GO

IF OBJECT_ID('dbo.usp_Timesheet_Submit', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Timesheet_Submit
GO
CREATE PROCEDURE dbo.usp_Timesheet_Submit
    @TimesheetId INT,
    @ActorEmail  NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF NOT EXISTS (SELECT 1 FROM dbo.Timesheet WHERE TimesheetId = @TimesheetId AND Status IN ('Draft', 'Rejected'))
    BEGIN RAISERROR('Only draft or rejected timesheets can be submitted.', 16, 1) RETURN END
    IF dbo.fnTimesheetHours(@TimesheetId) = 0
    BEGIN RAISERROR('Cannot submit an empty timesheet.', 16, 1) RETURN END

    UPDATE dbo.Timesheet
       SET Status = 'Submitted', SubmittedAt = SYSDATETIME(), RejectReason = NULL, ModifiedAt = SYSDATETIME()
     WHERE TimesheetId = @TimesheetId
END
GO

IF OBJECT_ID('dbo.usp_Timesheet_Decide', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Timesheet_Decide
GO
/*  @Decision: Approve | Reject. Managers may only decide for their own department
    and never on their own timesheet. */
CREATE PROCEDURE dbo.usp_Timesheet_Decide
    @TimesheetId       INT,
    @Decision          VARCHAR(10),
    @Reason            NVARCHAR(500) = NULL,
    @ActorEmail        NVARCHAR(150),
    @ActorRole         VARCHAR(10),
    @ActorEmployeeId   INT = NULL,
    @ActorDepartmentId INT = NULL
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    DECLARE @EmployeeId INT, @DepartmentId INT, @strStatus VARCHAR(10)
    SELECT @EmployeeId = t.EmployeeId, @DepartmentId = e.intDepartmentID, @strStatus = t.Status
      FROM dbo.Timesheet t JOIN dbo.tblEmployee e ON e.intEmployeeID = t.EmployeeId
     WHERE t.TimesheetId = @TimesheetId

    IF @EmployeeId IS NULL BEGIN RAISERROR('Timesheet does not exist.', 16, 1) RETURN END
    IF @ActorRole NOT IN ('Admin', 'Manager') OR (@ActorRole = 'Manager' AND @DepartmentId <> @ActorDepartmentId)
    BEGIN RAISERROR('You are not allowed to decide on this timesheet.', 16, 1) RETURN END
    IF @EmployeeId = @ActorEmployeeId
    BEGIN RAISERROR('You cannot approve or reject your own timesheet.', 16, 1) RETURN END
    IF @strStatus <> 'Submitted'
    BEGIN RAISERROR('Only submitted timesheets can be approved or rejected.', 16, 1) RETURN END

    IF @Decision = 'Approve'
        UPDATE dbo.Timesheet SET Status = 'Approved', DecidedAt = SYSDATETIME(), DecidedBy = @ActorEmail, ModifiedAt = SYSDATETIME()
         WHERE TimesheetId = @TimesheetId
    ELSE IF @Decision = 'Reject'
    BEGIN
        IF LEN(LTRIM(ISNULL(@Reason, ''))) = 0
        BEGIN RAISERROR('A reason is required when rejecting a timesheet.', 16, 1) RETURN END
        UPDATE dbo.Timesheet SET Status = 'Rejected', RejectReason = LTRIM(RTRIM(@Reason)), DecidedAt = SYSDATETIME(),
                                 DecidedBy = @ActorEmail, ModifiedAt = SYSDATETIME()
         WHERE TimesheetId = @TimesheetId
    END
    ELSE
        RAISERROR('Unknown decision.', 16, 1)
END
GO
