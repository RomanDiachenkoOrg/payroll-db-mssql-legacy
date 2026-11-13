/*******************************************************************************
** File:    004_functions.sql
** Desc:    Scalar user defined functions used by procedures and views.
**
** 2008-04-02  J.Morrison  fn_GetFullName, fnCalcIncomeTax (flat 3 bands)
** 2013-02-11  K.Lindqvist fnGetSetting, fnPayAsOf
** 2017-01-09  A.Osei      fnCalcIncomeTax reads dbo.TaxBracket instead of constants
*******************************************************************************/
USE PayrollDB
GO

IF OBJECT_ID('dbo.fn_GetFullName', 'FN') IS NOT NULL DROP FUNCTION dbo.fn_GetFullName
GO
CREATE FUNCTION dbo.fn_GetFullName (@strFirstName VARCHAR(60), @strLastName VARCHAR(60))
RETURNS VARCHAR(121)
AS
BEGIN
    RETURN LTRIM(RTRIM(ISNULL(@strFirstName, ''))) + ' ' + LTRIM(RTRIM(ISNULL(@strLastName, '')))
END
GO

IF OBJECT_ID('dbo.fnGetSetting', 'FN') IS NOT NULL DROP FUNCTION dbo.fnGetSetting
GO
CREATE FUNCTION dbo.fnGetSetting (@SettingKey VARCHAR(30))
RETURNS DECIMAL(9,4)
AS
BEGIN
    DECLARE @decValue DECIMAL(9,4)
    SELECT @decValue = SettingValue FROM dbo.PayrollSetting WHERE SettingKey = @SettingKey
    RETURN ISNULL(@decValue, 0)
END
GO

/* Progressive monthly income tax, rounded to cents (half away from zero). */
IF OBJECT_ID('dbo.fnCalcIncomeTax', 'FN') IS NOT NULL DROP FUNCTION dbo.fnCalcIncomeTax
GO
CREATE FUNCTION dbo.fnCalcIncomeTax (@decGross DECIMAL(12,2))
RETURNS DECIMAL(12,2)
AS
BEGIN
    DECLARE @decTax DECIMAL(18,6)

    SELECT @decTax = SUM(
               (CASE WHEN UpperBound IS NULL OR @decGross < UpperBound THEN @decGross ELSE UpperBound END
                - LowerBound) * Rate)
      FROM dbo.TaxBracket
     WHERE @decGross > LowerBound

    RETURN ROUND(ISNULL(@decTax, 0), 2)
END
GO

/* Annual salary (salaried) or hourly rate (hourly) in force on a date. */
IF OBJECT_ID('dbo.fnPayAsOf', 'FN') IS NOT NULL DROP FUNCTION dbo.fnPayAsOf
GO
CREATE FUNCTION dbo.fnPayAsOf (@EmployeeId INT, @AsOf DATE)
RETURNS DECIMAL(12,2)
AS
BEGIN
    DECLARE @decPay DECIMAL(12,2)

    SELECT TOP 1 @decPay = ISNULL(AnnualSalary, HourlyRate)
      FROM dbo.SalaryHistory
     WHERE EmployeeId = @EmployeeId
       AND EffectiveDate <= @AsOf
     ORDER BY EffectiveDate DESC

    IF @decPay IS NULL
        SELECT @decPay = ISNULL(curSalary, curHourlyRate)
          FROM dbo.tblEmployee
         WHERE intEmployeeID = @EmployeeId

    RETURN @decPay
END
GO

IF OBJECT_ID('dbo.fnOtherDeductions', 'FN') IS NOT NULL DROP FUNCTION dbo.fnOtherDeductions
GO
CREATE FUNCTION dbo.fnOtherDeductions (@EmployeeId INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    DECLARE @decTotal DECIMAL(12,2)
    SELECT @decTotal = SUM(ed.Amount)
      FROM dbo.EmployeeDeduction ed
      JOIN dbo.DeductionType dt ON dt.DeductionTypeId = ed.DeductionTypeId
     WHERE ed.EmployeeId = @EmployeeId
       AND dt.IsActive = 1
    RETURN ISNULL(@decTotal, 0)
END
GO

IF OBJECT_ID('dbo.fnTimesheetHours', 'FN') IS NOT NULL DROP FUNCTION dbo.fnTimesheetHours
GO
CREATE FUNCTION dbo.fnTimesheetHours (@TimesheetId INT)
RETURNS DECIMAL(6,2)
AS
BEGIN
    DECLARE @decHours DECIMAL(6,2)
    SELECT @decHours = SUM(Hours) FROM dbo.TimesheetEntry WHERE TimesheetId = @TimesheetId
    RETURN ISNULL(@decHours, 0)
END
GO

/* Hash used for tblUser.binPasswordHash (salt + password, SHA2-256). */
IF OBJECT_ID('dbo.fnHashPassword', 'FN') IS NOT NULL DROP FUNCTION dbo.fnHashPassword
GO
CREATE FUNCTION dbo.fnHashPassword (@strPassword NVARCHAR(128), @strSalt VARCHAR(32))
RETURNS VARBINARY(32)
AS
BEGIN
    RETURN HASHBYTES('SHA2_256', CONVERT(NVARCHAR(200), @strSalt) + @strPassword)
END
GO
