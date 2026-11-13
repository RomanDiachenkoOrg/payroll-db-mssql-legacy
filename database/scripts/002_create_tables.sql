/*******************************************************************************
** File:    002_create_tables.sql
** Desc:    Core tables.
**          tblDepartment / tblEmployee are the original 2008 tables and keep
**          their Hungarian column names (the old VB6 client still reads them).
**          Tables added after the 2013 rewrite use plain PascalCase.
**
** Change History
** --------------------------------------------------------------------------
** 2008-03-14  J.Morrison  tblDepartment, tblEmployee, tblUser
** 2009-11-20  J.Morrison  bPensionOptIn
** 2013-02-11  K.Lindqvist Timesheet, PayRun, Payslip (replaces tblPayHistory)
** 2015-08-30  K.Lindqvist SalaryHistory, DeductionType, EmployeeDeduction
** 2017-01-09  A.Osei      AuditLog, TaxBracket, PayrollSetting
*******************************************************************************/
USE PayrollDB
GO

SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

/* ---------- legacy tables ---------- */

CREATE TABLE dbo.tblDepartment (
    intDepartmentID  INT IDENTITY(1,1) NOT NULL,
    strCode          VARCHAR(10)   NOT NULL,
    strName          VARCHAR(100)  NOT NULL,
    strCostCenter    VARCHAR(20)   NULL,
    dtCreated        DATETIME      NOT NULL CONSTRAINT DF_tblDepartment_dtCreated DEFAULT (GETDATE()),
    CONSTRAINT PK_tblDepartment PRIMARY KEY CLUSTERED (intDepartmentID)
)
GO

CREATE TABLE dbo.tblEmployee (
    intEmployeeID       INT IDENTITY(1,1) NOT NULL,
    strEmployeeNo       VARCHAR(10)   NOT NULL,
    strFirstName        VARCHAR(60)   NOT NULL,
    strLastName         VARCHAR(60)   NOT NULL,
    strEmail            VARCHAR(150)  NOT NULL,
    strPhone            VARCHAR(30)   NULL,
    intDepartmentID     INT           NOT NULL,
    strJobTitle         VARCHAR(100)  NULL,
    chrEmploymentType   CHAR(1)       NOT NULL,       -- S = salaried, H = hourly
    curSalary           MONEY         NULL,           -- annual, salaried only
    curHourlyRate       MONEY         NULL,           -- hourly only
    dtHireDate          DATETIME      NOT NULL,
    dtTerminationDate   DATETIME      NULL,
    bIsActive           BIT           NOT NULL CONSTRAINT DF_tblEmployee_bIsActive DEFAULT (1),
    bPensionOptIn       BIT           NOT NULL CONSTRAINT DF_tblEmployee_bPensionOptIn DEFAULT (0),
    dtCreated           DATETIME      NOT NULL CONSTRAINT DF_tblEmployee_dtCreated DEFAULT (GETDATE()),
    dtModified          DATETIME      NULL,
    CONSTRAINT PK_tblEmployee PRIMARY KEY CLUSTERED (intEmployeeID)
)
GO

/* ---------- 2013+ tables ---------- */

CREATE TABLE dbo.SalaryHistory (
    SalaryHistoryId  INT IDENTITY(1,1) NOT NULL,
    EmployeeId       INT           NOT NULL,
    EffectiveDate    DATE          NOT NULL,
    AnnualSalary     DECIMAL(12,2) NULL,
    HourlyRate       DECIMAL(8,2)  NULL,
    Reason           NVARCHAR(200) NULL,
    CreatedBy        NVARCHAR(150) NOT NULL,
    CreatedAt        DATETIME2(0)  NOT NULL CONSTRAINT DF_SalaryHistory_CreatedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_SalaryHistory PRIMARY KEY CLUSTERED (SalaryHistoryId)
)
GO

CREATE TABLE dbo.DeductionType (
    DeductionTypeId  INT IDENTITY(1,1) NOT NULL,
    Code             VARCHAR(20)   NOT NULL,
    Name             NVARCHAR(100) NOT NULL,
    DefaultAmount    DECIMAL(10,2) NOT NULL CONSTRAINT DF_DeductionType_DefaultAmount DEFAULT (0),
    IsActive         BIT           NOT NULL CONSTRAINT DF_DeductionType_IsActive DEFAULT (1),
    CONSTRAINT PK_DeductionType PRIMARY KEY CLUSTERED (DeductionTypeId)
)
GO

CREATE TABLE dbo.EmployeeDeduction (
    EmployeeId       INT           NOT NULL,
    DeductionTypeId  INT           NOT NULL,
    Amount           DECIMAL(10,2) NOT NULL,
    CONSTRAINT PK_EmployeeDeduction PRIMARY KEY CLUSTERED (EmployeeId, DeductionTypeId)
)
GO

CREATE TABLE dbo.TaxBracket (
    TaxBracketId  INT IDENTITY(1,1) NOT NULL,
    LowerBound    DECIMAL(12,2) NOT NULL,
    UpperBound    DECIMAL(12,2) NULL,
    Rate          DECIMAL(5,4)  NOT NULL,
    ModifiedAt    DATETIME2(0)  NOT NULL CONSTRAINT DF_TaxBracket_ModifiedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_TaxBracket PRIMARY KEY CLUSTERED (TaxBracketId)
)
GO

CREATE TABLE dbo.PayrollSetting (
    SettingKey    VARCHAR(30)    NOT NULL,
    SettingValue  DECIMAL(9,4)   NOT NULL,
    Description   NVARCHAR(200)  NULL,
    CONSTRAINT PK_PayrollSetting PRIMARY KEY CLUSTERED (SettingKey)
)
GO

CREATE TABLE dbo.Timesheet (
    TimesheetId    INT IDENTITY(1,1) NOT NULL,
    EmployeeId     INT            NOT NULL,
    WeekStart      DATE           NOT NULL,
    Status         VARCHAR(10)    NOT NULL CONSTRAINT DF_Timesheet_Status DEFAULT ('Draft'),
    Notes          NVARCHAR(500)  NULL,
    SubmittedAt    DATETIME2(0)   NULL,
    DecidedAt      DATETIME2(0)   NULL,
    DecidedBy      NVARCHAR(150)  NULL,
    RejectReason   NVARCHAR(500)  NULL,
    CreatedAt      DATETIME2(0)   NOT NULL CONSTRAINT DF_Timesheet_CreatedAt DEFAULT (SYSDATETIME()),
    ModifiedAt     DATETIME2(0)   NULL,
    CONSTRAINT PK_Timesheet PRIMARY KEY CLUSTERED (TimesheetId)
)
GO

CREATE TABLE dbo.TimesheetEntry (
    TimesheetId  INT          NOT NULL,
    DayIndex     TINYINT      NOT NULL,   -- 0 = Monday
    Hours        DECIMAL(4,2) NOT NULL CONSTRAINT DF_TimesheetEntry_Hours DEFAULT (0),
    CONSTRAINT PK_TimesheetEntry PRIMARY KEY CLUSTERED (TimesheetId, DayIndex)
)
GO

CREATE TABLE dbo.PayRun (
    PayRunId      INT IDENTITY(1,1) NOT NULL,
    PeriodStart   DATE           NOT NULL,
    PeriodEnd     DATE           NOT NULL,
    PayDate       DATE           NOT NULL,
    Status        VARCHAR(10)    NOT NULL CONSTRAINT DF_PayRun_Status DEFAULT ('Draft'),
    Notes         NVARCHAR(500)  NULL,
    CreatedBy     NVARCHAR(150)  NOT NULL,
    CreatedAt     DATETIME2(0)   NOT NULL CONSTRAINT DF_PayRun_CreatedAt DEFAULT (SYSDATETIME()),
    CalculatedAt  DATETIME2(0)   NULL,
    ApprovedAt    DATETIME2(0)   NULL,
    ApprovedBy    NVARCHAR(150)  NULL,
    PaidAt        DATETIME2(0)   NULL,
    CONSTRAINT PK_PayRun PRIMARY KEY CLUSTERED (PayRunId)
)
GO

CREATE TABLE dbo.Payslip (
    PayslipId           INT IDENTITY(1,1) NOT NULL,
    PayRunId            INT            NOT NULL,
    EmployeeId          INT            NOT NULL,
    DepartmentId        INT            NOT NULL,
    EmploymentType      CHAR(1)        NOT NULL,
    AnnualSalary        DECIMAL(12,2)  NULL,
    HourlyRate          DECIMAL(8,2)   NULL,
    RegularHours        DECIMAL(6,2)   NOT NULL CONSTRAINT DF_Payslip_RegularHours DEFAULT (0),
    OvertimeHours       DECIMAL(6,2)   NOT NULL CONSTRAINT DF_Payslip_OvertimeHours DEFAULT (0),
    Gross               DECIMAL(12,2)  NOT NULL,
    IncomeTax           DECIMAL(12,2)  NOT NULL,
    SocialContribution  DECIMAL(12,2)  NOT NULL,
    Pension             DECIMAL(12,2)  NOT NULL,
    OtherDeductions     DECIMAL(12,2)  NOT NULL,
    Net                 DECIMAL(12,2)  NOT NULL,
    CreatedAt           DATETIME2(0)   NOT NULL CONSTRAINT DF_Payslip_CreatedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Payslip PRIMARY KEY CLUSTERED (PayslipId)
)
GO

CREATE TABLE dbo.tblUser (
    intUserID         INT IDENTITY(1,1) NOT NULL,
    strEmail          VARCHAR(150)   NOT NULL,
    binPasswordHash   VARBINARY(32)  NOT NULL,
    strPasswordSalt   VARCHAR(32)    NOT NULL,
    strRole           VARCHAR(10)    NOT NULL,     -- Admin / Manager / Employee
    intEmployeeID     INT            NULL,
    bIsActive         BIT            NOT NULL CONSTRAINT DF_tblUser_bIsActive DEFAULT (1),
    dtLastLogin       DATETIME       NULL,
    intFailedLogins   INT            NOT NULL CONSTRAINT DF_tblUser_intFailedLogins DEFAULT (0),
    dtCreated         DATETIME       NOT NULL CONSTRAINT DF_tblUser_dtCreated DEFAULT (GETDATE()),
    CONSTRAINT PK_tblUser PRIMARY KEY CLUSTERED (intUserID)
)
GO

CREATE TABLE dbo.AuditLog (
    AuditLogId   BIGINT IDENTITY(1,1) NOT NULL,
    OccurredAt   DATETIME2(3)   NOT NULL CONSTRAINT DF_AuditLog_OccurredAt DEFAULT (SYSDATETIME()),
    UserName     NVARCHAR(150)  NOT NULL,
    Action       VARCHAR(10)    NOT NULL,
    TableName    VARCHAR(100)   NOT NULL,
    RecordId     VARCHAR(50)    NULL,
    Details      NVARCHAR(MAX)  NULL,
    CONSTRAINT PK_AuditLog PRIMARY KEY CLUSTERED (AuditLogId)
)
GO
