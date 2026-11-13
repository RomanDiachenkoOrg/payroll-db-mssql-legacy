/*******************************************************************************
** File:    008_procs_employees.sql
** Desc:    Employee, department and salary history procedures.
*******************************************************************************/
USE PayrollDB
GO

/* ---------- departments ---------- */
IF OBJECT_ID('dbo.usp_Department_List', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Department_List
GO
CREATE PROCEDURE dbo.usp_Department_List
AS
BEGIN
    SET NOCOUNT ON
    SELECT d.intDepartmentID AS DepartmentId, d.strCode AS Code, d.strName AS Name, d.strCostCenter AS CostCenter,
           (SELECT COUNT(*) FROM dbo.tblEmployee e WHERE e.intDepartmentID = d.intDepartmentID AND e.bIsActive = 1) AS ActiveEmployees
      FROM dbo.tblDepartment d
     ORDER BY d.strName
END
GO

IF OBJECT_ID('dbo.usp_Department_Save', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Department_Save
GO
CREATE PROCEDURE dbo.usp_Department_Save
    @DepartmentId INT = NULL,
    @Code         VARCHAR(10),
    @Name         VARCHAR(100),
    @CostCenter   VARCHAR(20) = NULL,
    @ActorEmail   NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    SET @Code = UPPER(LTRIM(RTRIM(@Code)))
    SET @Name = LTRIM(RTRIM(@Name))

    IF ISNULL(@Code, '') = '' OR ISNULL(@Name, '') = ''
    BEGIN
        RAISERROR('Code and name are required.', 16, 1)
        RETURN
    END
    IF EXISTS (SELECT 1 FROM dbo.tblDepartment WHERE (strCode = @Code OR strName = @Name)
                  AND intDepartmentID <> ISNULL(@DepartmentId, -1))
    BEGIN
        RAISERROR('A department with this code or name already exists.', 16, 1)
        RETURN
    END

    IF @DepartmentId IS NULL
    BEGIN
        INSERT INTO dbo.tblDepartment (strCode, strName, strCostCenter) VALUES (@Code, @Name, @CostCenter)
        SET @DepartmentId = SCOPE_IDENTITY()
    END
    ELSE
        UPDATE dbo.tblDepartment SET strCode = @Code, strName = @Name, strCostCenter = @CostCenter
         WHERE intDepartmentID = @DepartmentId

    SELECT @DepartmentId AS DepartmentId
END
GO

IF OBJECT_ID('dbo.usp_Department_Delete', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Department_Delete
GO
CREATE PROCEDURE dbo.usp_Department_Delete
    @DepartmentId INT,
    @ActorEmail   NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF EXISTS (SELECT 1 FROM dbo.tblEmployee WHERE intDepartmentID = @DepartmentId AND bIsActive = 1)
    BEGIN
        RAISERROR('Department has active employees and cannot be deleted.', 16, 1)
        RETURN
    END
    IF EXISTS (SELECT 1 FROM dbo.tblEmployee WHERE intDepartmentID = @DepartmentId)
    BEGIN
        RAISERROR('Department still has former employees on record and cannot be deleted.', 16, 1)
        RETURN
    END

    DELETE FROM dbo.tblDepartment WHERE intDepartmentID = @DepartmentId
END
GO

/* ---------- employees ---------- */
IF OBJECT_ID('dbo.usp_Employee_Search', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Employee_Search
GO
/*  Paged employee search.
    @SortColumn: Name | Department | HireDate | EmployeeNo
    Returns two result sets: rows for the page, then the total count
    (the count is skipped when @ReturnTotal = 0, e.g. for INSERT ... EXEC). */
CREATE PROCEDURE dbo.usp_Employee_Search
    @SearchText    VARCHAR(100) = NULL,
    @DepartmentId  INT = NULL,
    @Status        VARCHAR(10) = 'Active',     -- Active | Inactive | All
    @SortColumn    VARCHAR(20) = 'Name',
    @SortDirection VARCHAR(4) = 'ASC',
    @PageNumber    INT = 1,
    @PageSize      INT = 10,
    @ReturnTotal   BIT = 1
AS
BEGIN
    SET NOCOUNT ON

    IF @PageNumber < 1 SET @PageNumber = 1
    IF @PageSize NOT BETWEEN 1 AND 100 SET @PageSize = 10
    SET @SearchText = NULLIF(LTRIM(RTRIM(@SearchText)), '')

    ;WITH Filtered AS (
        SELECT v.*,
               ROW_NUMBER() OVER (ORDER BY
                    CASE WHEN @SortDirection = 'ASC' THEN
                        CASE @SortColumn
                            WHEN 'Department' THEN v.DepartmentName + '|' + v.LastName
                            WHEN 'HireDate'   THEN CONVERT(VARCHAR(10), v.HireDate, 120)
                            WHEN 'EmployeeNo' THEN v.EmployeeNo
                            ELSE v.LastName + '|' + v.FirstName END
                    END ASC,
                    CASE WHEN @SortDirection = 'DESC' THEN
                        CASE @SortColumn
                            WHEN 'Department' THEN v.DepartmentName + '|' + v.LastName
                            WHEN 'HireDate'   THEN CONVERT(VARCHAR(10), v.HireDate, 120)
                            WHEN 'EmployeeNo' THEN v.EmployeeNo
                            ELSE v.LastName + '|' + v.FirstName END
                    END DESC,
                    v.EmployeeId) AS RowNum
          FROM dbo.vwEmployee v
         WHERE (@SearchText IS NULL
                OR v.FullName LIKE '%' + @SearchText + '%'
                OR v.Email LIKE '%' + @SearchText + '%'
                OR v.EmployeeNo LIKE '%' + @SearchText + '%')
           AND (@DepartmentId IS NULL OR v.DepartmentId = @DepartmentId)
           AND (@Status = 'All' OR (@Status = 'Active' AND v.IsActive = 1) OR (@Status = 'Inactive' AND v.IsActive = 0))
    )
    SELECT *
      INTO #Page
      FROM Filtered

    SELECT EmployeeId, EmployeeNo, FullName, Email, DepartmentId, DepartmentName, JobTitle, EmploymentType,
           AnnualSalary, HourlyRate, HireDate, TerminationDate, IsActive
      FROM #Page
     WHERE RowNum BETWEEN (@PageNumber - 1) * @PageSize AND @PageNumber * @PageSize
     ORDER BY RowNum

    IF @ReturnTotal = 1
        SELECT COUNT(*) AS TotalCount FROM #Page
END
GO

IF OBJECT_ID('dbo.usp_Employee_Get', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Employee_Get
GO
CREATE PROCEDURE dbo.usp_Employee_Get
    @EmployeeId INT
AS
BEGIN
    SET NOCOUNT ON
    SELECT * FROM dbo.vwEmployee WHERE EmployeeId = @EmployeeId

    SELECT SalaryHistoryId, EffectiveDate, AnnualSalary, HourlyRate, Reason, CreatedBy, CreatedAt
      FROM dbo.SalaryHistory WHERE EmployeeId = @EmployeeId ORDER BY EffectiveDate DESC

    SELECT PayslipId, PayRunId, PeriodStart, PeriodEnd, PayDate, PayRunStatus, Gross, Net
      FROM dbo.vwPayslipDetail
     WHERE EmployeeId = @EmployeeId AND PayRunStatus IN ('Approved', 'Paid')
     ORDER BY PeriodStart DESC

    SELECT dt.Name, ed.Amount
      FROM dbo.EmployeeDeduction ed JOIN dbo.DeductionType dt ON dt.DeductionTypeId = ed.DeductionTypeId
     WHERE ed.EmployeeId = @EmployeeId
END
GO

IF OBJECT_ID('dbo.usp_Employee_Save', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Employee_Save
GO
/*  Insert (@EmployeeId NULL) or update an employee. Validation errors are raised
    with severity 16 and a user-facing message. Returns the employee id. */
CREATE PROCEDURE dbo.usp_Employee_Save
    @EmployeeId      INT = NULL,
    @FirstName       VARCHAR(60),
    @LastName        VARCHAR(60),
    @Email           VARCHAR(150),
    @Phone           VARCHAR(30) = NULL,
    @DepartmentId    INT,
    @JobTitle        VARCHAR(100) = NULL,
    @EmploymentType  CHAR(1),
    @PayAmount       DECIMAL(12,2),
    @HireDate        DATE,
    @PensionOptIn    BIT = 0,
    @ActorEmail      NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    SET @FirstName = LTRIM(RTRIM(@FirstName))
    SET @LastName  = LTRIM(RTRIM(@LastName))
    SET @Email     = LOWER(LTRIM(RTRIM(@Email)))

    IF ISNULL(@FirstName, '') = '' OR ISNULL(@LastName, '') = ''
    BEGIN RAISERROR('First and last name are required.', 16, 1) RETURN END
    IF ISNULL(@Email, '') = '' OR @Email NOT LIKE '%_@_%._%' OR @Email LIKE '% %'
    BEGIN RAISERROR('A valid email address is required.', 16, 1) RETURN END
    IF EXISTS (SELECT 1 FROM dbo.tblEmployee WHERE strEmail = @Email AND intEmployeeID <> ISNULL(@EmployeeId, -1))
    BEGIN RAISERROR('An employee with this email already exists.', 16, 1) RETURN END
    IF NOT EXISTS (SELECT 1 FROM dbo.tblDepartment WHERE intDepartmentID = @DepartmentId)
    BEGIN RAISERROR('Department does not exist.', 16, 1) RETURN END
    IF @EmploymentType NOT IN ('S', 'H')
    BEGIN RAISERROR('Employment type must be S or H.', 16, 1) RETURN END
    IF ISNULL(@PayAmount, 0) <= 0
    BEGIN RAISERROR('Salary / rate must be greater than zero.', 16, 1) RETURN END
    IF @HireDate IS NULL OR @HireDate > CAST(GETDATE() AS DATE)
    BEGIN RAISERROR('Hire date is required and cannot be in the future.', 16, 1) RETURN END

    IF @EmployeeId IS NULL
    BEGIN
        DECLARE @strNo VARCHAR(10)
        SELECT @strNo = 'E' + RIGHT('0000' + CAST(ISNULL(MAX(CAST(SUBSTRING(strEmployeeNo, 2, 9) AS INT)), 0) + 1 AS VARCHAR), 4)
          FROM dbo.tblEmployee WHERE strEmployeeNo LIKE 'E%'

        INSERT INTO dbo.tblEmployee (strEmployeeNo, strFirstName, strLastName, strEmail, strPhone, intDepartmentID,
                                     strJobTitle, chrEmploymentType, curSalary, curHourlyRate, dtHireDate, bPensionOptIn)
        VALUES (@strNo, @FirstName, @LastName, @Email, NULLIF(@Phone, ''), @DepartmentId, NULLIF(@JobTitle, ''),
                @EmploymentType,
                CASE WHEN @EmploymentType = 'S' THEN @PayAmount END,
                CASE WHEN @EmploymentType = 'H' THEN @PayAmount END,
                @HireDate, ISNULL(@PensionOptIn, 0))
        SET @EmployeeId = SCOPE_IDENTITY()
    END
    ELSE
    BEGIN
        UPDATE dbo.tblEmployee
           SET strFirstName = @FirstName,
               strLastName = @LastName,
               strEmail = @Email,
               strPhone = NULLIF(@Phone, ''),
               intDepartmentID = @DepartmentId,
               strJobTitle = NULLIF(@JobTitle, ''),
               chrEmploymentType = @EmploymentType,
               curSalary = CASE WHEN @EmploymentType = 'S' THEN @PayAmount END,
               curHourlyRate = CASE WHEN @EmploymentType = 'H' THEN @PayAmount END,
               dtHireDate = @HireDate,
               bPensionOptIn = ISNULL(@PensionOptIn, 0),
               dtModified = GETDATE()
         WHERE intEmployeeID = @EmployeeId
    END

    SELECT @EmployeeId AS EmployeeId
END
GO

IF OBJECT_ID('dbo.usp_Employee_Deactivate', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Employee_Deactivate
GO
CREATE PROCEDURE dbo.usp_Employee_Deactivate
    @EmployeeId      INT,
    @TerminationDate DATE = NULL,
    @ActorEmail      NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    IF NOT EXISTS (SELECT 1 FROM dbo.tblEmployee WHERE intEmployeeID = @EmployeeId AND bIsActive = 1)
    BEGIN RAISERROR('Employee is not active or does not exist.', 16, 1) RETURN END

    BEGIN TRAN
        UPDATE dbo.tblEmployee
           SET bIsActive = 0,
               dtTerminationDate = ISNULL(@TerminationDate, CAST(GETDATE() AS DATE)),
               dtModified = GETDATE()
         WHERE intEmployeeID = @EmployeeId

        UPDATE dbo.tblUser SET bIsActive = 0 WHERE intEmployeeID = @EmployeeId
    COMMIT
END
GO

IF OBJECT_ID('dbo.usp_Employee_Reactivate', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_Employee_Reactivate
GO
CREATE PROCEDURE dbo.usp_Employee_Reactivate
    @EmployeeId INT,
    @ActorEmail NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail
    UPDATE dbo.tblEmployee SET bIsActive = 1, dtTerminationDate = NULL, dtModified = GETDATE()
     WHERE intEmployeeID = @EmployeeId AND bIsActive = 0
    IF @@ROWCOUNT = 0
        RAISERROR('Employee is not inactive or does not exist.', 16, 1)
END
GO

IF OBJECT_ID('dbo.usp_SalaryHistory_Add', 'P') IS NOT NULL DROP PROCEDURE dbo.usp_SalaryHistory_Add
GO
CREATE PROCEDURE dbo.usp_SalaryHistory_Add
    @EmployeeId    INT,
    @EffectiveDate DATE,
    @Amount        DECIMAL(12,2),
    @Reason        NVARCHAR(200) = NULL,
    @ActorEmail    NVARCHAR(150)
AS
BEGIN
    SET NOCOUNT ON
    EXEC dbo.usp_SetAuditUser @ActorEmail

    DECLARE @chrType CHAR(1)
    SELECT @chrType = chrEmploymentType FROM dbo.tblEmployee WHERE intEmployeeID = @EmployeeId

    IF @chrType IS NULL BEGIN RAISERROR('Employee does not exist.', 16, 1) RETURN END
    IF ISNULL(@Amount, 0) <= 0 BEGIN RAISERROR('Amount must be greater than zero.', 16, 1) RETURN END
    IF @EffectiveDate IS NULL BEGIN RAISERROR('Effective date is required.', 16, 1) RETURN END
    IF EXISTS (SELECT 1 FROM dbo.SalaryHistory WHERE EmployeeId = @EmployeeId AND EffectiveDate = @EffectiveDate)
    BEGIN RAISERROR('A salary change already exists for this date.', 16, 1) RETURN END

    BEGIN TRAN
        INSERT INTO dbo.SalaryHistory (EmployeeId, EffectiveDate, AnnualSalary, HourlyRate, Reason, CreatedBy)
        VALUES (@EmployeeId, @EffectiveDate,
                CASE WHEN @chrType = 'S' THEN @Amount END,
                CASE WHEN @chrType = 'H' THEN @Amount END,
                NULLIF(LTRIM(RTRIM(@Reason)), ''), @ActorEmail)

        -- effective now and the latest change: becomes the current pay
        IF @EffectiveDate <= CAST(GETDATE() AS DATE)
           AND NOT EXISTS (SELECT 1 FROM dbo.SalaryHistory WHERE EmployeeId = @EmployeeId
                              AND EffectiveDate > @EffectiveDate AND EffectiveDate <= CAST(GETDATE() AS DATE))
        BEGIN
            EXEC sp_set_session_context @key = N'SkipPayHistory', @value = 1
            UPDATE dbo.tblEmployee
               SET curSalary = CASE WHEN @chrType = 'S' THEN @Amount END,
                   curHourlyRate = CASE WHEN @chrType = 'H' THEN @Amount END,
                   dtModified = GETDATE()
             WHERE intEmployeeID = @EmployeeId
            EXEC sp_set_session_context @key = N'SkipPayHistory', @value = 0
        END
    COMMIT
END
GO
