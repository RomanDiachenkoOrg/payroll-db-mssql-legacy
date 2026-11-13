/*******************************************************************************
** File:    003_constraints_indexes.sql
** Desc:    Keys, check constraints and indexes.
*******************************************************************************/
USE PayrollDB
GO

/* tblDepartment */
ALTER TABLE dbo.tblDepartment ADD CONSTRAINT UQ_tblDepartment_strCode UNIQUE (strCode)
ALTER TABLE dbo.tblDepartment ADD CONSTRAINT UQ_tblDepartment_strName UNIQUE (strName)
GO

/* tblEmployee */
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT UQ_tblEmployee_strEmployeeNo UNIQUE (strEmployeeNo)
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT UQ_tblEmployee_strEmail UNIQUE (strEmail)
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT FK_tblEmployee_tblDepartment
    FOREIGN KEY (intDepartmentID) REFERENCES dbo.tblDepartment (intDepartmentID)
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT CK_tblEmployee_chrEmploymentType
    CHECK (chrEmploymentType IN ('S', 'H'))
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT CK_tblEmployee_PayBasis
    CHECK ((chrEmploymentType = 'S' AND curSalary > 0 AND curHourlyRate IS NULL)
        OR (chrEmploymentType = 'H' AND curHourlyRate > 0 AND curSalary IS NULL))
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT CK_tblEmployee_strEmail
    CHECK (strEmail LIKE '%_@_%._%' AND strEmail NOT LIKE '% %')
ALTER TABLE dbo.tblEmployee ADD CONSTRAINT CK_tblEmployee_dtTerminationDate
    CHECK (dtTerminationDate IS NULL OR dtTerminationDate >= dtHireDate)
GO
CREATE NONCLUSTERED INDEX IX_tblEmployee_intDepartmentID ON dbo.tblEmployee (intDepartmentID) INCLUDE (bIsActive)
CREATE NONCLUSTERED INDEX IX_tblEmployee_Name ON dbo.tblEmployee (strLastName, strFirstName)
GO

/* SalaryHistory */
ALTER TABLE dbo.SalaryHistory ADD CONSTRAINT FK_SalaryHistory_tblEmployee
    FOREIGN KEY (EmployeeId) REFERENCES dbo.tblEmployee (intEmployeeID)
ALTER TABLE dbo.SalaryHistory ADD CONSTRAINT UQ_SalaryHistory_EmployeeDate UNIQUE (EmployeeId, EffectiveDate)
ALTER TABLE dbo.SalaryHistory ADD CONSTRAINT CK_SalaryHistory_OneBasis
    CHECK ((AnnualSalary IS NOT NULL AND HourlyRate IS NULL AND AnnualSalary > 0)
        OR (HourlyRate IS NOT NULL AND AnnualSalary IS NULL AND HourlyRate > 0))
GO

/* Deductions */
ALTER TABLE dbo.DeductionType ADD CONSTRAINT UQ_DeductionType_Code UNIQUE (Code)
ALTER TABLE dbo.EmployeeDeduction ADD CONSTRAINT FK_EmployeeDeduction_tblEmployee
    FOREIGN KEY (EmployeeId) REFERENCES dbo.tblEmployee (intEmployeeID)
ALTER TABLE dbo.EmployeeDeduction ADD CONSTRAINT FK_EmployeeDeduction_DeductionType
    FOREIGN KEY (DeductionTypeId) REFERENCES dbo.DeductionType (DeductionTypeId)
ALTER TABLE dbo.EmployeeDeduction ADD CONSTRAINT CK_EmployeeDeduction_Amount CHECK (Amount >= 0)
GO

/* TaxBracket */
ALTER TABLE dbo.TaxBracket ADD CONSTRAINT UQ_TaxBracket_LowerBound UNIQUE (LowerBound)
ALTER TABLE dbo.TaxBracket ADD CONSTRAINT CK_TaxBracket_Rate CHECK (Rate BETWEEN 0 AND 1)
ALTER TABLE dbo.TaxBracket ADD CONSTRAINT CK_TaxBracket_Bounds CHECK (UpperBound IS NULL OR UpperBound > LowerBound)
GO

/* Timesheet */
ALTER TABLE dbo.Timesheet ADD CONSTRAINT FK_Timesheet_tblEmployee
    FOREIGN KEY (EmployeeId) REFERENCES dbo.tblEmployee (intEmployeeID)
ALTER TABLE dbo.Timesheet ADD CONSTRAINT UQ_Timesheet_EmployeeWeek UNIQUE (EmployeeId, WeekStart)
ALTER TABLE dbo.Timesheet ADD CONSTRAINT CK_Timesheet_Status
    CHECK (Status IN ('Draft', 'Submitted', 'Approved', 'Rejected'))
ALTER TABLE dbo.Timesheet ADD CONSTRAINT CK_Timesheet_RejectReason
    CHECK (Status <> 'Rejected' OR LEN(LTRIM(ISNULL(RejectReason, ''))) > 0)
GO
CREATE NONCLUSTERED INDEX IX_Timesheet_Status ON dbo.Timesheet (Status) INCLUDE (EmployeeId, WeekStart)
GO
ALTER TABLE dbo.TimesheetEntry ADD CONSTRAINT FK_TimesheetEntry_Timesheet
    FOREIGN KEY (TimesheetId) REFERENCES dbo.Timesheet (TimesheetId) ON DELETE CASCADE
ALTER TABLE dbo.TimesheetEntry ADD CONSTRAINT CK_TimesheetEntry_DayIndex CHECK (DayIndex BETWEEN 0 AND 6)
ALTER TABLE dbo.TimesheetEntry ADD CONSTRAINT CK_TimesheetEntry_Hours CHECK (Hours BETWEEN 0 AND 24)
GO

/* PayRun / Payslip */
ALTER TABLE dbo.PayRun ADD CONSTRAINT CK_PayRun_Status CHECK (Status IN ('Draft', 'Calculated', 'Approved', 'Paid'))
ALTER TABLE dbo.PayRun ADD CONSTRAINT CK_PayRun_Period CHECK (PeriodEnd >= PeriodStart)
ALTER TABLE dbo.PayRun ADD CONSTRAINT CK_PayRun_PayDate CHECK (PayDate >= PeriodStart)
GO
ALTER TABLE dbo.Payslip ADD CONSTRAINT FK_Payslip_PayRun
    FOREIGN KEY (PayRunId) REFERENCES dbo.PayRun (PayRunId) ON DELETE CASCADE
ALTER TABLE dbo.Payslip ADD CONSTRAINT FK_Payslip_tblEmployee
    FOREIGN KEY (EmployeeId) REFERENCES dbo.tblEmployee (intEmployeeID)
ALTER TABLE dbo.Payslip ADD CONSTRAINT FK_Payslip_tblDepartment
    FOREIGN KEY (DepartmentId) REFERENCES dbo.tblDepartment (intDepartmentID)
ALTER TABLE dbo.Payslip ADD CONSTRAINT UQ_Payslip_RunEmployee UNIQUE (PayRunId, EmployeeId)
GO
CREATE NONCLUSTERED INDEX IX_Payslip_EmployeeId ON dbo.Payslip (EmployeeId)
GO

/* tblUser */
ALTER TABLE dbo.tblUser ADD CONSTRAINT UQ_tblUser_strEmail UNIQUE (strEmail)
ALTER TABLE dbo.tblUser ADD CONSTRAINT CK_tblUser_strRole CHECK (strRole IN ('Admin', 'Manager', 'Employee'))
ALTER TABLE dbo.tblUser ADD CONSTRAINT FK_tblUser_tblEmployee
    FOREIGN KEY (intEmployeeID) REFERENCES dbo.tblEmployee (intEmployeeID)
GO

/* AuditLog */
CREATE NONCLUSTERED INDEX IX_AuditLog_OccurredAt ON dbo.AuditLog (OccurredAt DESC)
CREATE NONCLUSTERED INDEX IX_AuditLog_Table ON dbo.AuditLog (TableName, RecordId)
GO
