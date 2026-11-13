# PayrollDB (SQL Server)

Payroll and HR database for a small company, written in T-SQL in the classic
"everything in stored procedures" style. The database has been in service since 2008:
the oldest tables (`tblEmployee`, `tblDepartment`, `tblUser`) keep their Hungarian column
names (`strFirstName`, `dtHireDate`, `curSalary`, `bIsActive`, ...) while tables added
later use plain PascalCase. Pay-run calculation, validation, auditing and reporting all
live in the database; a thin Node.js web front end calls **only stored procedures**.

## Tech stack

| Layer     | Technology |
|-----------|------------|
| Database  | SQL Server 2019 (Developer edition in Docker), T-SQL stored procedures, scalar UDFs, views, triggers |
| Scripts   | Numbered `.sql` scripts applied with `sqlcmd` (`database/scripts/001_...` - `015_...`) |
| Web       | Node.js 20, Express 4, EJS server-rendered pages, `mssql` (tedious driver), express-session |
| Tests     | T-SQL test scripts run by `node:test` against the database; Node unit tests for helpers |

## Prerequisites

- Docker Desktop 4.x / Docker Engine 24+ with Docker Compose v2 (x86-64; SQL Server 2019 images are amd64)
- Node.js 20+ and npm 10+ only if you want to run the web app or tests outside Docker

## Running

```bash
docker compose up -d --build
```

1. `db` starts SQL Server 2019 (`mcr.microsoft.com/mssql/server:2019-latest`).
2. `db-init` waits for the server and applies `database/scripts/*.sql` in order with `sqlcmd`
   (each script is recorded in `dbo.SchemaVersion`, so re-running is safe). Seed data is part of the scripts.
3. `web` starts once the database is ready.

| URL / port | What |
|------------|------|
| http://localhost:3000 | Web front end |
| `localhost,1433` | SQL Server (`sa` / `Payr0ll!Dev2019`, database `PayrollDB`) |

Ports and the SA password can be overridden with `WEB_PORT`, `DB_PORT` and `MSSQL_SA_PASSWORD`
(see `.env.example`). Reset everything with `docker compose down -v`.

## Demo accounts

Password for all accounts: `Passw0rd!`

| Email | Role | Notes |
|-------|------|-------|
| `admin@acme.test` | Admin | everything |
| `manager@acme.test` | Manager | Daniel Reed, Engineering - approves Engineering timesheets, reports |
| `employee@acme.test` | Employee | Sam Patel, hourly - own profile, timesheets, payslips |

Seed data: 5 departments, 25 employees (salaried and hourly, three leavers), salary history,
timesheets September-November 2026 in every status, paid pay runs for September and October 2026,
a draft run for November 2026, and the resulting audit trail.

## Screens

| Route | Screen |
|-------|--------|
| `/login` | Sign in (validation, wrong-password message), sign out from the header |
| `/` | Dashboard: headcount, last payroll, pending timesheets, next pay date, history chart |
| `/employees` | Search, department / status filter, sorting, paging |
| `/employees/new`, `/employees/:id/edit` | Create / edit employee (admin) |
| `/employees/:id` | Profile, salary history with "add raise", payslips, deactivate / reactivate |
| `/departments` | Department maintenance (admin) |
| `/timesheets`, `/timesheets/:id` | Weekly timesheets: enter, submit, approve / reject with a reason |
| `/payruns`, `/payruns/:id` | Create, calculate, review lines, approve, mark paid, CSV export |
| `/payslips`, `/payslips/:id` | Payslip breakdown, print view, CSV export |
| `/reports` | Payroll cost by department for a date range, CSV export |
| `/admin`, `/admin/audit` | Tax brackets, payroll settings, users, audit log |

## Database objects

- **Tables**: `tblDepartment`, `tblEmployee`, `tblUser` (legacy), `SalaryHistory`, `DeductionType`,
  `EmployeeDeduction`, `TaxBracket`, `PayrollSetting`, `Timesheet`, `TimesheetEntry`, `PayRun`, `Payslip`, `AuditLog`
- **Procedures**: `sp_User_Login`, `usp_Employee_*`, `usp_Department_*`, `usp_SalaryHistory_Add`,
  `usp_Timesheet_*`, `usp_PayRun_*` (calculation uses a cursor over employees), `usp_Payslip_*`,
  `usp_Dashboard_Get`, `usp_Report_PayrollCostByDepartment` (dynamic SQL), `usp_AuditLog_Search`, ...
- **Functions**: `fnCalcIncomeTax`, `fnPayAsOf`, `fnGetSetting`, `fnOtherDeductions`, `fnTimesheetHours`, `fn_GetFullName`, `fnHashPassword`
- **Views**: `vwEmployee`, `vwTimesheetSummary`, `vwPayslipDetail`, `vwPayRunSummary`
- **Triggers**: audit triggers on employees, departments, timesheets and pay runs; lock triggers on
  paid pay runs, approved payslips and submitted timesheet hours; salary history tracking on `tblEmployee`
- **SQL Agent job**: `database/jobs/PayrollDB_Nightly_Maintenance.sql` (documented, not applied by compose)

Calculation rules: salaried gross = annual salary / 12; hourly gross = rate x regular hours +
rate x 1.5 x overtime (hours above 40 per week); progressive monthly income tax (0-1000: 0%,
1000-4000: 15%, above 4000: 25%); social contribution 5%; pension 3% when opted in; fixed other
deductions per employee; amounts rounded to cents.

## Project structure

```
database/
  scripts/   001_create_database.sql ... 015_seed_pay_runs.sql   (applied in order)
  init/      run-scripts.sh                                       (sqlcmd runner used by db-init)
  jobs/      SQL Agent job definition
  tests/     T-SQL test scripts + assertion helpers
web/
  src/       Express app (routes/, lib/, db.js)
  views/     EJS templates
  public/    CSS and a little JavaScript
  test/      Node unit tests
  scripts/   run-db-tests.js (runs database/tests against a live database)
docker-compose.yml
```

## Tests

```bash
cd web
npm ci
npm test                 # unit tests (no database needed)
docker compose up -d     # from the repository root
npm run test:db          # T-SQL tests against localhost:1433, each script runs in a rolled back transaction
```

`DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD` configure the database connection for `test:db`.
CI (`.github/workflows/ci.yml`) runs SQL Server as a service container, applies the scripts and
runs both test suites.
