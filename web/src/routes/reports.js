const express = require('express');
const db = require('../db');
const { requireRole } = require('../lib/auth');
const { sendCsv } = require('../lib/csv');

const router = express.Router();
router.use(requireRole('Admin', 'Manager'));

const COLUMNS = [
  { key: 'DepartmentName', label: 'Department' },
  { key: 'Employees', label: 'Employees' },
  { key: 'Payslips', label: 'Payslips' },
  { key: 'Gross', label: 'Gross' },
  { key: 'IncomeTax', label: 'Income tax' },
  { key: 'SocialContribution', label: 'Social contribution' },
  { key: 'Pension', label: 'Pension' },
  { key: 'OtherDeductions', label: 'Other deductions' },
  { key: 'Net', label: 'Net' },
];

function params(req) {
  const year = new Date().getFullYear();
  return {
    from: req.query.from || `${year}-01-01`,
    to: req.query.to || `${year}-12-31`,
  };
}

async function run(req, q) {
  const u = req.session.user;
  return db.rows('dbo.usp_Report_PayrollCostByDepartment', {
    dtFrom: q.from,
    dtTo: q.to,
    DepartmentId: u.role === 'Manager' ? u.departmentId : null,
    GroupBy: 'Department',
  });
}

router.get('/', async (req, res, next) => {
  const q = params(req);
  try {
    if (q.from > q.to) {
      return res.status(400).render('reports', { title: 'Reports', q, rows: [], error: '"From" must be before "To".', COLUMNS });
    }
    const rows = await run(req, q);
    return res.render('reports', { title: 'Reports', q, rows, error: null, COLUMNS });
  } catch (err) { return next(err); }
});

router.get('/export.csv', async (req, res, next) => {
  const q = params(req);
  try {
    const rows = q.from > q.to ? [] : await run(req, q);
    return sendCsv(res, `payroll-cost-${q.from}-${q.to}.csv`, COLUMNS, rows);
  } catch (err) { return next(err); }
});

module.exports = router;
