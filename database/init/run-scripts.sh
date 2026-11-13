#!/bin/bash
# Applies database/scripts/*.sql in order. Scripts already recorded in
# dbo.SchemaVersion are skipped, so the container can be re-run safely.
set -e

DB_HOST="${DB_HOST:-db}"
SA_PASSWORD="${MSSQL_SA_PASSWORD:?MSSQL_SA_PASSWORD is required}"
SCRIPT_DIR="${SCRIPT_DIR:-/database/scripts}"

if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then
  SQLCMD="/opt/mssql-tools18/bin/sqlcmd -C"
else
  SQLCMD="/opt/mssql-tools/bin/sqlcmd"
fi
run() { $SQLCMD -S "$DB_HOST" -U sa -P "$SA_PASSWORD" -b "$@"; }

echo "Waiting for SQL Server at $DB_HOST ..."
for i in $(seq 1 60); do
  if run -Q "SELECT 1" > /dev/null 2>&1; then break; fi
  sleep 2
  if [ "$i" = 60 ]; then echo "SQL Server did not start"; exit 1; fi
done

for f in $(ls "$SCRIPT_DIR"/*.sql | sort); do
  name=$(basename "$f")
  applied=$(run -h -1 -W -Q "SET NOCOUNT ON; IF DB_ID('PayrollDB') IS NOT NULL AND OBJECT_ID('PayrollDB.dbo.SchemaVersion') IS NOT NULL SELECT COUNT(*) FROM PayrollDB.dbo.SchemaVersion WHERE ScriptName = '$name' ELSE SELECT 0" | tr -d '[:space:]')
  if [ "$applied" = "1" ]; then
    echo "skip  $name"
    continue
  fi
  echo "apply $name"
  run -I -i "$f" > /tmp/sqlcmd.log || { cat /tmp/sqlcmd.log; echo "FAILED: $name"; exit 1; }
  run -Q "SET NOCOUNT ON; INSERT INTO PayrollDB.dbo.SchemaVersion (ScriptName) VALUES ('$name')"
done
echo "Database is up to date."
