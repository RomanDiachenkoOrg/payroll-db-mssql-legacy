/*******************************************************************************
** File:    013_seed_employees.sql
** Desc:    Demo employees, salary changes, deductions and login accounts.
**          Demo password for every account: Passw0rd!
*******************************************************************************/
USE PayrollDB
GO
SET NOCOUNT ON
EXEC sp_set_session_context @key = N'UserName', @value = N'admin@acme.test'
GO

INSERT INTO dbo.tblEmployee (strEmployeeNo, strFirstName, strLastName, strEmail, strPhone, intDepartmentID, strJobTitle,
                             chrEmploymentType, curSalary, curHourlyRate, dtHireDate, bPensionOptIn)
SELECT v.No, v.FirstName, v.LastName, v.Email, v.Phone, d.intDepartmentID, v.Title, v.Type, v.Salary, v.Rate, v.Hired, v.Pension
FROM (VALUES
    ('E0001', 'Daniel', 'Reed',      'daniel.reed@acme.test',     '+1 555 0101', 'ENG', 'Engineering Manager',      'S', 125000.00, NULL,  '2018-03-12', 1),
    ('E0002', 'Priya',  'Natarajan', 'priya.natarajan@acme.test', '+1 555 0102', 'ENG', 'Senior Software Engineer', 'S', 108000.00, NULL,  '2019-07-01', 1),
    ('E0003', 'Marcus', 'Bell',      'marcus.bell@acme.test',     '+1 555 0103', 'ENG', 'Software Engineer',        'S',  90000.00, NULL,  '2021-02-15', 0),
    ('E0004', 'Sofia',  'Alvarez',   'sofia.alvarez@acme.test',   '+1 555 0104', 'ENG', 'Software Engineer',        'S',  93500.00, NULL,  '2022-09-05', 1),
    ('E0005', 'Sam',    'Patel',     'sam.patel@acme.test',       '+1 555 0105', 'ENG', 'Support Technician',       'H',  NULL,     26.00, '2023-04-17', 0),
    ('E0006', 'Hannah', 'Cole',      'hannah.cole@acme.test',     '+1 555 0106', 'ENG', 'DevOps Engineer',          'S', 104000.00, NULL,  '2020-11-02', 1),
    ('E0007', 'Ethan',  'Wright',    'ethan.wright@acme.test',    NULL,          'ENG', 'Junior Developer',         'H',  NULL,     24.75, '2024-06-03', 0),
    ('E0008', 'Laura',  'Chen',      'laura.chen@acme.test',      '+1 555 0108', 'FIN', 'Finance Director',         'S', 125000.00, NULL,  '2017-01-09', 1),
    ('E0009', 'Tom',    'Fischer',   'tom.fischer@acme.test',     '+1 555 0109', 'FIN', 'Accountant',               'S',  68000.00, NULL,  '2020-05-18', 1),
    ('E0010', 'Grace',  'Okafor',    'grace.okafor@acme.test',    '+1 555 0110', 'FIN', 'Payroll Specialist',       'S',  61000.00, NULL,  '2021-08-23', 0),
    ('E0011', 'Kevin',  'Doyle',     'kevin.doyle@acme.test',     NULL,          'FIN', 'Accounts Clerk',           'H',  NULL,     22.40, '2022-01-10', 0),
    ('E0012', 'Rachel', 'Kim',       'rachel.kim@acme.test',      '+1 555 0112', 'SAL', 'Sales Manager',            'S',  92000.00, NULL,  '2018-10-01', 1),
    ('E0013', 'Jorge',  'Ramos',     'jorge.ramos@acme.test',     '+1 555 0113', 'SAL', 'Account Executive',        'S',  72000.00, NULL,  '2021-03-29', 0),
    ('E0014', 'Emily',  'Stone',     'emily.stone@acme.test',     '+1 555 0114', 'SAL', 'Account Executive',        'S',  70500.00, NULL,  '2022-07-11', 1),
    ('E0015', 'Noah',   'Brooks',    'noah.brooks@acme.test',     NULL,          'SAL', 'Sales Associate',          'H',  NULL,     19.80, '2024-02-19', 0),
    ('E0016', 'Mia',    'Turner',    'mia.turner@acme.test',      NULL,          'SAL', 'Sales Associate',          'H',  NULL,     19.80, '2023-09-04', 1),
    ('E0017', 'Oliver', 'Grant',     'oliver.grant@acme.test',    '+1 555 0117', 'OPS', 'Operations Manager',       'S',  89000.00, NULL,  '2019-04-08', 1),
    ('E0018', 'Ava',    'Morales',   'ava.morales@acme.test',     '+1 555 0118', 'OPS', 'Logistics Coordinator',    'S',  54000.00, NULL,  '2022-11-14', 0),
    ('E0019', 'Liam',   'Novak',     'liam.novak@acme.test',      NULL,          'OPS', 'Warehouse Operative',      'H',  NULL,     17.50, '2023-01-23', 0),
    ('E0020', 'Chloe',  'Dubois',    'chloe.dubois@acme.test',    NULL,          'OPS', 'Warehouse Operative',      'H',  NULL,     18.25, '2024-08-12', 1),
    ('E0021', 'Isaac',  'Mensah',    'isaac.mensah@acme.test',    '+1 555 0121', 'OPS', 'Forklift Operator',        'H',  NULL,     21.10, '2021-06-07', 0),
    ('E0022', 'Zoe',    'Harper',    'zoe.harper@acme.test',      '+1 555 0122', 'HR',  'HR Manager',               'S',  86000.00, NULL,  '2019-02-25', 1),
    ('E0023', 'Ben',    'Carter',    'ben.carter@acme.test',      NULL,          'HR',  'Recruiter',                'S',  58000.00, NULL,  '2023-05-15', 0),
    ('E0024', 'Nina',   'Rossi',     'nina.rossi@acme.test',      NULL,          'HR',  'HR Assistant',             'H',  NULL,     20.50, '2025-01-06', 1),
    ('E0025', 'Paul',   'Ivanov',    'paul.ivanov@acme.test',     '+1 555 0125', 'ENG', 'Software Engineer',        'S',  91000.00, NULL,  '2020-03-02', 0)
) v(No, FirstName, LastName, Email, Phone, Dept, Title, Type, Salary, Rate, Hired, Pension)
JOIN dbo.tblDepartment d ON d.strCode = v.Dept
ORDER BY v.No
GO

/* raises */
DECLARE @id INT
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0002'
EXEC dbo.usp_SalaryHistory_Add @id, '2024-01-01', 118000.00, N'Promotion to Senior Software Engineer', 'admin@acme.test'
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0003'
EXEC dbo.usp_SalaryHistory_Add @id, '2025-04-01', 96000.00, N'Annual review', 'admin@acme.test'
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0005'
EXEC dbo.usp_SalaryHistory_Add @id, '2025-07-01', 28.50, N'Annual review', 'admin@acme.test'
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0012'
EXEC dbo.usp_SalaryHistory_Add @id, '2025-01-01', 98000.00, N'Annual review', 'admin@acme.test'
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0019'
EXEC dbo.usp_SalaryHistory_Add @id, '2026-01-01', 18.25, N'Rate alignment', 'admin@acme.test'
SELECT @id = intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = 'E0001'
EXEC dbo.usp_SalaryHistory_Add @id, '2026-10-01', 132000.00, N'Annual review', 'admin@acme.test'
GO

/* leavers */
UPDATE dbo.tblEmployee SET bIsActive = 0, dtTerminationDate = '2025-12-31' WHERE strEmployeeNo = 'E0011'
UPDATE dbo.tblEmployee SET bIsActive = 0, dtTerminationDate = '2026-06-30' WHERE strEmployeeNo = 'E0016'
UPDATE dbo.tblEmployee SET bIsActive = 0, dtTerminationDate = '2025-09-30' WHERE strEmployeeNo = 'E0025'
GO

/* fixed monthly deductions */
INSERT INTO dbo.EmployeeDeduction (EmployeeId, DeductionTypeId, Amount)
SELECT e.intEmployeeID, t.DeductionTypeId, ISNULL(v.Amount, t.DefaultAmount)
FROM (VALUES
    ('E0001', 'HEALTH', NULL), ('E0001', 'DENTAL', NULL), ('E0002', 'HEALTH', NULL), ('E0003', 'HEALTH', NULL),
    ('E0004', 'HEALTH', NULL), ('E0004', 'GYM', NULL), ('E0005', 'UNION', NULL), ('E0006', 'HEALTH', NULL),
    ('E0006', 'DENTAL', NULL), ('E0008', 'HEALTH', 120.00), ('E0009', 'HEALTH', NULL), ('E0010', 'DENTAL', NULL),
    ('E0012', 'HEALTH', NULL), ('E0013', 'HEALTH', NULL), ('E0014', 'GYM', NULL), ('E0017', 'HEALTH', NULL),
    ('E0019', 'UNION', NULL), ('E0020', 'UNION', NULL), ('E0021', 'UNION', NULL), ('E0021', 'HEALTH', NULL),
    ('E0022', 'HEALTH', NULL), ('E0023', 'DENTAL', NULL)
) v(No, Code, Amount)
JOIN dbo.tblEmployee e ON e.strEmployeeNo = v.No
JOIN dbo.DeductionType t ON t.Code = v.Code
GO

/* login accounts */
DECLARE @strSalt VARCHAR(32)
DECLARE @users TABLE (Email VARCHAR(150), Role VARCHAR(10), EmployeeNo VARCHAR(10), Active BIT)
INSERT INTO @users VALUES
    ('admin@acme.test',      'Admin',    NULL,    1),
    ('manager@acme.test',    'Manager',  'E0001', 1),
    ('employee@acme.test',   'Employee', 'E0005', 1),
    ('zoe.harper@acme.test', 'Admin',    'E0022', 1),
    ('rachel.kim@acme.test', 'Manager',  'E0012', 0)

DECLARE @strEmail VARCHAR(150), @strRole VARCHAR(10), @strNo VARCHAR(10), @bActive BIT
DECLARE curUsers CURSOR LOCAL FAST_FORWARD FOR SELECT Email, Role, EmployeeNo, Active FROM @users
OPEN curUsers
FETCH NEXT FROM curUsers INTO @strEmail, @strRole, @strNo, @bActive
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @strSalt = LEFT(REPLACE(CAST(NEWID() AS VARCHAR(36)), '-', ''), 16)
    INSERT INTO dbo.tblUser (strEmail, binPasswordHash, strPasswordSalt, strRole, intEmployeeID, bIsActive)
    VALUES (@strEmail, dbo.fnHashPassword(N'Passw0rd!', @strSalt), @strSalt, @strRole,
            (SELECT intEmployeeID FROM dbo.tblEmployee WHERE strEmployeeNo = @strNo), @bActive)
    FETCH NEXT FROM curUsers INTO @strEmail, @strRole, @strNo, @bActive
END
CLOSE curUsers
DEALLOCATE curUsers
GO
