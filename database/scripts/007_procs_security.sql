/*******************************************************************************
** File:    007_procs_security.sql
** Desc:    Login and user administration procedures.
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.sp_User_Login', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_User_Login
GO
/*  Returns one row for a valid, active login; otherwise an empty result set.
    After 5 failed attempts the account is locked (bIsActive = 0). */
CREATE PROCEDURE dbo.sp_User_Login
    @strEmail     VARCHAR(150),
    @strPassword  NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON

    DECLARE @intUserID INT, @binHash VARBINARY(32), @strSalt VARCHAR(32), @bIsActive BIT

    SELECT @intUserID = intUserID, @binHash = binPasswordHash, @strSalt = strPasswordSalt, @bIsActive = bIsActive
      FROM dbo.tblUser
     WHERE strEmail = LTRIM(RTRIM(@strEmail))

    DECLARE @bOk BIT = 0

    IF @intUserID IS NOT NULL AND @bIsActive = 1
    BEGIN
        IF dbo.fnHashPassword(@strPassword, @strSalt) = @binHash
        BEGIN
            SET @bOk = 1
            UPDATE dbo.tblUser SET dtLastLogin = GETDATE(), intFailedLogins = 0 WHERE intUserID = @intUserID
        END
        ELSE
            UPDATE dbo.tblUser
               SET intFailedLogins = intFailedLogins + 1,
                   bIsActive = CASE WHEN intFailedLogins + 1 >= 5 THEN 0 ELSE bIsActive END
             WHERE intUserID = @intUserID
    END

    SELECT u.intUserID       AS UserId,
           u.strEmail        AS Email,
           u.strRole         AS Role,
           u.intEmployeeID   AS EmployeeId,
           e.intDepartmentID AS DepartmentId,
           ISNULL(dbo.fn_GetFullName(e.strFirstName, e.strLastName), 'Administrator') AS DisplayName
      FROM dbo.tblUser u
      LEFT JOIN dbo.tblEmployee e ON e.intEmployeeID = u.intEmployeeID
     WHERE u.intUserID = @intUserID
       AND @bOk = 1
END
GO

IF OBJECT_ID('dbo.usp_User_List', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_User_List
GO
CREATE PROCEDURE dbo.usp_User_List
AS
BEGIN
    SET NOCOUNT ON
    SELECT u.intUserID AS UserId, u.strEmail AS Email, u.strRole AS Role, u.intEmployeeID AS EmployeeId,
           dbo.fn_GetFullName(e.strFirstName, e.strLastName) AS EmployeeName,
           u.bIsActive AS IsActive, u.dtLastLogin AS LastLogin, u.intFailedLogins AS FailedLogins
      FROM dbo.tblUser u
      LEFT JOIN dbo.tblEmployee e ON e.intEmployeeID = u.intEmployeeID
     ORDER BY u.strEmail
END
GO

IF OBJECT_ID('dbo.usp_User_SetActive', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_User_SetActive
GO
CREATE PROCEDURE dbo.usp_User_SetActive
    @UserId     INT,
    @IsActive   BIT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF EXISTS (SELECT 1 FROM dbo.tblUser WHERE intUserID = @UserId AND strEmail = @ActorEmail) AND @IsActive = 0
    BEGIN
        RAISERROR('You cannot deactivate your own account.', 16, 1)
        RETURN
    END

    UPDATE dbo.tblUser SET bIsActive = @IsActive, intFailedLogins = 0 WHERE intUserID = @UserId

    INSERT INTO dbo.AuditLog (UserName, Action, TableName, RecordId, Details)
    VALUES (@ActorEmail, 'UPDATE', 'tblUser', CAST(@UserId AS VARCHAR(50)),
            'bIsActive -> ' + CAST(@IsActive AS VARCHAR))
END
GO
