/*******************************************************************************
** File:    015_seed_pay_runs.sql
** Desc:    September and October 2026 are paid; November 2026 is a draft.
*******************************************************************************/
USE PayrollDB
GO
SET NOCOUNT ON
GO

DECLARE @id INT

EXEC dbo.usp_PayRun_Create '2026-09-01', '2026-09-30', '2026-09-30', N'September 2026 payroll', 'admin@acme.test'
SELECT @id = PayRunId FROM dbo.PayRun WHERE PeriodStart = '2026-09-01'
EXEC dbo.usp_PayRun_Calculate @id, 'admin@acme.test'
EXEC dbo.usp_PayRun_Approve @id, 'admin@acme.test'
EXEC dbo.usp_PayRun_MarkPaid @id, 'admin@acme.test'

EXEC dbo.usp_PayRun_Create '2026-10-01', '2026-10-31', '2026-10-30', N'October 2026 payroll', 'admin@acme.test'
SELECT @id = PayRunId FROM dbo.PayRun WHERE PeriodStart = '2026-10-01'
EXEC dbo.usp_PayRun_Calculate @id, 'admin@acme.test'
EXEC dbo.usp_PayRun_Approve @id, 'admin@acme.test'
EXEC dbo.usp_PayRun_MarkPaid @id, 'admin@acme.test'

EXEC dbo.usp_PayRun_Create '2026-11-01', '2026-11-30', '2026-11-30', N'November 2026 payroll', 'admin@acme.test'
GO

/* back-date the workflow timestamps of the historic runs (lock trigger disabled for the fix-up) */
DISABLE TRIGGER dbo.trg_PayRun_Lock ON dbo.PayRun
GO
UPDATE dbo.PayRun
   SET CreatedAt    = DATEADD(HOUR, -96 + 10, CAST(PayDate AS DATETIME2(0))),
       CalculatedAt = DATEADD(HOUR, -72 + 10, CAST(PayDate AS DATETIME2(0))),
       ApprovedAt   = DATEADD(HOUR, -48 + 15, CAST(PayDate AS DATETIME2(0))),
       PaidAt       = DATEADD(HOUR, 9, CAST(PayDate AS DATETIME2(0)))
 WHERE Status = 'Paid'
GO
ENABLE TRIGGER dbo.trg_PayRun_Lock ON dbo.PayRun
GO
