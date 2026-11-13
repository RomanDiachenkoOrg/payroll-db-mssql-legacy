const express = require('express');
const db = require('../db');
const fmt = require('../lib/format');
const { sendCsv } = require('../lib/csv');

const router = express.Router();

const COLUMNS = [
  { key: 'EmployeeNo', label: 'Employee no.' },
  { key: 'EmployeeName', label: 'Employee' },
  { key: 'PeriodStart', label: 'Period start' },
  { key: 'PeriodEnd', label: 'Period end' },
  { key: 'PayDate', label: 'Pay date' },
  { key: 'RegularHours', label: 'Regular hours' },
  { key: 'OvertimeHours', label: 'Overtime hours' },
  { key: 'Gross', label: 'Gross' },
  { key: 'IncomeTax', label: 'Income tax' },
  { key: 'SocialContribution', label: 'Social contribution' },
  { key: 'Pension', label: 'Pension' },
  { key: 'OtherDeductions', label: 'Other deductions' },
  { key: 'Net', label: 'Net' },
];

router.get('/', async (req, res, next) => {
  try {
    const u = req.session.user;
    if (!u.employeeId) return res.redirect('/payruns');
    const rows = await db.rows('dbo.usp_Payslip_ListForEmployee', { EmployeeId: u.employeeId });
    return res.render('payslips', { title: 'My payslips', rows });
  } catch (err) { return next(err); }
});

async function load(req, res) {
  const u = req.session.user;
  const p = await db.one('dbo.usp_Payslip_Get', { PayslipId: Number(req.params.id) });
  if (!p) {
    res.status(404).render('error', { title: 'Not found', message: 'Payslip not found.' });
    return null;
  }
  const allowed = u.role === 'Admin'
    || p.EmployeeId === u.employeeId
    || (u.role === 'Manager' && p.DepartmentId === u.departmentId);
  const visible = u.role === 'Admin' || ['Approved', 'Paid'].includes(p.PayRunStatus);
  if (!allowed || !visible) {
    res.status(403).render('error', { title: 'Not allowed', message: 'You cannot view this payslip.' });
    return null;
  }
  return p;
}

router.get('/:id', async (req, res, next) => {
  try {
    const p = await load(req, res);
    if (!p) return undefined;
    const deductions = Number(p.IncomeTax) + Number(p.SocialContribution) + Number(p.Pension) + Number(p.OtherDeductions);
    return res.render('payslip', { title: 'Payslip', p, deductions, print: req.query.print === '1' });
  } catch (err) { return next(err); }
});

router.get('/:id/export.csv', async (req, res, next) => {
  try {
    const p = await load(req, res);
    if (!p) return undefined;
    return sendCsv(res, `payslip-${p.EmployeeNo}-${fmt.isoDate(p.PeriodStart)}.csv`, COLUMNS, [p]);
  } catch (err) { return next(err); }
});

module.exports = router;
