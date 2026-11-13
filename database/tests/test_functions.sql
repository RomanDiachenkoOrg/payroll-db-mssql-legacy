/*  Scalar functions: income tax bands, settings, pay as of a date. */
DECLARE @d DECIMAL(12,2)

SET @d = dbo.fnCalcIncomeTax(800)
EXEC dbo.tst_AssertEquals 0.00, @d, N'no tax below 1000'
SET @d = dbo.fnCalcIncomeTax(1000)
EXEC dbo.tst_AssertEquals 0.00, @d, N'no tax at exactly 1000'
SET @d = dbo.fnCalcIncomeTax(2000)
EXEC dbo.tst_AssertEquals 150.00, @d, N'15% band'
SET @d = dbo.fnCalcIncomeTax(4000)
EXEC dbo.tst_AssertEquals 450.00, @d, N'top of the 15% band'
SET @d = dbo.fnCalcIncomeTax(5000)
EXEC dbo.tst_AssertEquals 700.00, @d, N'25% above 4000'

DECLARE @s DECIMAL(9,4) = dbo.fnGetSetting('SOCIAL_RATE')
EXEC dbo.tst_AssertEquals 0.0500, @s, N'social rate setting'

DECLARE @id INT
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0001'
SET @d = dbo.fnPayAsOf(@id, '2026-09-30')
EXEC dbo.tst_AssertEquals 125000.00, @d, N'salary before the October raise'
SET @d = dbo.fnPayAsOf(@id, '2026-10-31')
EXEC dbo.tst_AssertEquals 132000.00, @d, N'salary after the October raise'

DECLARE @name VARCHAR(121) = dbo.fn_GetFullName(' Ann ', 'Lee')
EXEC dbo.tst_AssertEquals 'Ann Lee', @name, N'full name is trimmed'
GO
