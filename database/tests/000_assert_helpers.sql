/*  Assertion helpers used by the SQL test scripts (installed by the test runner). */
CREATE OR ALTER PROCEDURE dbo.tst_AssertEquals
    @Expected SQL_VARIANT,
    @Actual   SQL_VARIANT,
    @Message  NVARCHAR(400)
AS
BEGIN
    IF (@Expected IS NULL AND @Actual IS NULL) OR @Expected = @Actual RETURN
    DECLARE @e NVARCHAR(100) = ISNULL(CONVERT(NVARCHAR(100), @Expected), N'NULL')
    DECLARE @a NVARCHAR(100) = ISNULL(CONVERT(NVARCHAR(100), @Actual), N'NULL')
    RAISERROR(N'FAILED: %s (expected %s, actual %s)', 16, 1, @Message, @e, @a)
END
GO

CREATE OR ALTER PROCEDURE dbo.tst_AssertTrue
    @Condition BIT,
    @Message   NVARCHAR(400)
AS
BEGIN
    IF @Condition = 1 RETURN
    RAISERROR(N'FAILED: %s', 16, 1, @Message)
END
GO
