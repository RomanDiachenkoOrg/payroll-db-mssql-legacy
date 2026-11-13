/*******************************************************************************
** File:    012_seed_reference_data.sql
** Desc:    Departments, tax brackets, payroll settings, deduction types.
*******************************************************************************/
USE PayrollDB
GO
SET NOCOUNT ON
EXEC sp_set_session_context @key = N'UserName', @value = N'system'
GO

INSERT INTO dbo.tblDepartment (strCode, strName, strCostCenter) VALUES
    ('ENG', 'Engineering', 'CC-100'),
    ('FIN', 'Finance',     'CC-200'),
    ('SAL', 'Sales',       'CC-300'),
    ('OPS', 'Operations',  'CC-400'),
    ('HR',  'HR',          'CC-500')

INSERT INTO dbo.TaxBracket (LowerBound, UpperBound, Rate) VALUES
    (0.00,    1000.00, 0.0000),
    (1000.00, 4000.00, 0.1500),
    (4000.00, NULL,    0.2500)

INSERT INTO dbo.PayrollSetting (SettingKey, SettingValue, Description) VALUES
    ('SOCIAL_RATE',     0.0500, N'Social contribution, % of gross'),
    ('PENSION_RATE',    0.0300, N'Pension contribution for opted-in employees, % of gross'),
    ('OVERTIME_FACTOR', 1.5000, N'Overtime pay multiplier'),
    ('WEEKLY_HOURS',   40.0000, N'Regular hours per week before overtime')

INSERT INTO dbo.DeductionType (Code, Name, DefaultAmount) VALUES
    ('HEALTH', N'Health insurance', 85.00),
    ('DENTAL', N'Dental plan',      12.50),
    ('UNION',  N'Union membership', 15.00),
    ('GYM',    N'Gym membership',   29.90)
GO
