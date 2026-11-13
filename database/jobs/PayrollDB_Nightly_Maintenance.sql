/*******************************************************************************
** File:    PayrollDB_Nightly_Maintenance.sql
** Desc:    SQL Server Agent job definition used on the production server.
**          NOT applied by docker compose (SQL Server on Linux containers run
**          without SQL Agent by default). Run manually in msdb on a server
**          with SQL Agent enabled.
**
**          Steps
**            1. Recalculate open (Calculated) pay runs after rate changes
**            2. Purge audit entries older than ~7 years
**            3. Rebuild fragmented indexes / update statistics
**          Schedule: daily at 02:30
**
** 2010-05-18  J.Morrison  Initial version (step 3 only)
** 2017-01-09  A.Osei      Added audit purge
** 2019-03-22  A.Osei      Added recalculation of open pay runs
*******************************************************************************/
USE msdb
GO

DECLARE @jobId BINARY(16)

IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = N'PayrollDB - Nightly maintenance')
    EXEC msdb.dbo.sp_delete_job @job_name = N'PayrollDB - Nightly maintenance', @delete_unused_schedule = 1

EXEC msdb.dbo.sp_add_job
     @job_name = N'PayrollDB - Nightly maintenance',
     @enabled = 1,
     @description = N'Recalculates open pay runs, purges old audit rows and maintains indexes.',
     @category_name = N'Database Maintenance',
     @owner_login_name = N'sa',
     @job_id = @jobId OUTPUT

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_name = N'Recalculate open pay runs',
     @subsystem = N'TSQL',
     @database_name = N'PayrollDB',
     @command = N'
DECLARE @id INT
DECLARE curRuns CURSOR LOCAL FAST_FORWARD FOR
    SELECT PayRunId FROM dbo.PayRun WHERE Status = ''Calculated''
OPEN curRuns
FETCH NEXT FROM curRuns INTO @id
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.usp_PayRun_Calculate @id, ''sqlagent''
    FETCH NEXT FROM curRuns INTO @id
END
CLOSE curRuns
DEALLOCATE curRuns',
     @on_success_action = 3,      -- go to next step
     @on_fail_action = 3

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_name = N'Purge audit log',
     @subsystem = N'TSQL',
     @database_name = N'PayrollDB',
     @command = N'EXEC dbo.sp_Maintenance_PurgeAuditLog @intKeepDays = 2555',
     @on_success_action = 3,
     @on_fail_action = 3

EXEC msdb.dbo.sp_add_jobstep
     @job_id = @jobId,
     @step_name = N'Index and statistics maintenance',
     @subsystem = N'TSQL',
     @database_name = N'PayrollDB',
     @command = N'
DECLARE @sql NVARCHAR(MAX) = N''''
SELECT @sql = @sql + N''ALTER INDEX '' + QUOTENAME(i.name) + N'' ON '' + QUOTENAME(s.name) + N''.'' + QUOTENAME(o.name)
            + CASE WHEN ps.avg_fragmentation_in_percent > 30 THEN N'' REBUILD;'' ELSE N'' REORGANIZE;'' END + CHAR(10)
  FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, ''LIMITED'') ps
  JOIN sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
  JOIN sys.objects o ON o.object_id = ps.object_id
  JOIN sys.schemas s ON s.schema_id = o.schema_id
 WHERE ps.avg_fragmentation_in_percent > 10 AND ps.page_count > 100 AND i.name IS NOT NULL
EXEC sp_executesql @sql
EXEC sp_updatestats',
     @on_success_action = 1,      -- quit with success
     @on_fail_action = 2

EXEC msdb.dbo.sp_add_jobschedule
     @job_id = @jobId,
     @name = N'Daily 02:30',
     @freq_type = 4,              -- daily
     @freq_interval = 1,
     @active_start_time = 023000

EXEC msdb.dbo.sp_add_jobserver @job_id = @jobId, @server_name = N'(local)'
GO
