/*******************************************************************************
** File:    001_create_database.sql
** Desc:    Creates the PayrollDB database and the script version table.
**          Scripts are applied in numeric order by database/init/run-scripts.sh
**
** Change History
** --------------------------------------------------------------------------
** Date        Author      Description
** 2008-03-14  J.Morrison  Initial version
** 2012-06-02  K.Lindqvist Added SchemaVersion table
*******************************************************************************/
USE master
GO

IF DB_ID('PayrollDB') IS NULL
BEGIN
    CREATE DATABASE PayrollDB
END
GO

ALTER DATABASE PayrollDB SET RECOVERY SIMPLE
GO

USE PayrollDB
GO

IF OBJECT_ID('dbo.SchemaVersion', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.SchemaVersion (
        ScriptName  VARCHAR(200) NOT NULL CONSTRAINT PK_SchemaVersion PRIMARY KEY,
        AppliedAt   DATETIME     NOT NULL CONSTRAINT DF_SchemaVersion_AppliedAt DEFAULT (GETDATE())
    )
END
GO
