const express = require('express');
const db = require('../db');
const fmt = require('../lib/format');
const { requireRole } = require('../lib/auth');
const { validatePeriod } = require('../lib/validation');
const { sendCsv } = require('../lib/csv');

const router = express.Router();
router.use(requireRole('Admin', 'Manager'));
const isUserError = (err) => err && err.number === 50000;

const LINE_COLUMNS = [
  { key: 'EmployeeNo', label: 'Employee no.' },
  { key: 'EmployeeName', label: 'Employee' },
  { key: 'DepartmentName', label: 'Department' },
  { key: 'EmploymentType', label: 'Type' },
  { key: 'RegularHours', label: 'Regular hours' },
  { key: 'OvertimeHours', label: 'Overtime hours' },
  { key: 'Gross', label: 'Gross' },
  { key: 'IncomeTax', label: 'Income tax' },
  { key: 'SocialContribution', label: 'Social contribution' },
  { key: 'Pension', label: 'Pension' },
  { key: 'OtherDeductions', label: 'Other deductions' },
  { key: 'Net', label: 'Net' },
];

function nextPeriod(runs) {
  const latest = runs[0];
  const start = latest ? new Date(latest.PeriodEnd) : new Date();
  if (latest) start.setUTCDate(start.getUTCDate() + 1);
  else start.setUTCDate(1);
  const end = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + 1, 0));
  return { periodStart: fmt.isoDate(start), periodEnd: fmt.isoDate(end), payDate: fmt.isoDate(end), notes: '' };
}

router.get('/', async (req, res, next) => {
  try {
    const runs = await db.rows('dbo.usp_PayRun_List');
    res.render('payruns/index', { title: 'Pay runs', runs, form: nextPeriod(runs), errors: {}, error: null });
  } catch (err) { next(err); }
});

router.post('/', requireRole('Admin'), async (req, res, next) => {
  const form = req.body;
  const errors = validatePeriod(form);
  try {
    if (!Object.keys(errors).length) {
      const created = await db.one('dbo.usp_PayRun_Create', {
        PeriodStart: form.periodStart,
        PeriodEnd: form.periodEnd,
        PayDate: form.payDate,
        Notes: form.notes,
        ActorEmail: req.session.user.email,
      });
      req.flash('success', 'Pay run created.');
      return res.redirect(`/payruns/${created.PayRunId}`);
    }
    const runs = await db.rows('dbo.usp_PayRun_List');
    return res.status(400).render('payruns/index', { title: 'Pay runs', runs, form, errors, error: null });
  } catch (err) {
    if (!isUserError(err)) return next(err);
    const runs = await db.rows('dbo.usp_PayRun_List');
    return res.status(400).render('payruns/index', { title: 'Pay runs', runs, form, errors, error: err.message });
  }
});

async function loadRun(req) {
  const u = req.session.user;
  const [head, lines] = await db.exec('dbo.usp_PayRun_Get', {
    PayRunId: Number(req.params.id),
    DepartmentId: u.role === 'Manager' ? u.departmentId : null,
  });
  return { run: head[0], lines };
}

router.get('/:id', async (req, res, next) => {
  try {
    const { run, lines } = await loadRun(req);
    if (!run) return res.status(404).render('error', { title: 'Not found', message: 'Pay run not found.' });
    const total = (k) => lines.reduce((a, l) => a + Number(l[k]), 0);
    return res.render('payruns/detail', { title: 'Pay run', run, lines, total });
  } catch (err) { return next(err); }
});

router.get('/:id/export.csv', async (req, res, next) => {
  try {
    const { run, lines } = await loadRun(req);
    if (!run) return res.status(404).send('Not found');
    return sendCsv(res, `payrun-${fmt.isoDate(run.PeriodStart)}.csv`, LINE_COLUMNS, lines);
  } catch (err) { return next(err); }
});

const ACTIONS = {
  calculate: ['dbo.usp_PayRun_Calculate', 'Pay run calculated.'],
  approve: ['dbo.usp_PayRun_Approve', 'Pay run approved.'],
  pay: ['dbo.usp_PayRun_MarkPaid', 'Pay run marked as paid.'],
  delete: ['dbo.usp_PayRun_Delete', 'Pay run deleted.'],
};

router.post('/:id/:action', requireRole('Admin'), async (req, res, next) => {
  const entry = ACTIONS[req.params.action];
  if (!entry) return res.status(404).render('error', { title: 'Not found', message: 'Unknown action.' });
  try {
    await db.exec(entry[0], { PayRunId: Number(req.params.id), ActorEmail: req.session.user.email });
    req.flash('success', entry[1]);
    if (req.params.action === 'delete') return res.redirect('/payruns');
  } catch (err) {
    if (!isUserError(err) && !/locked|cannot be changed/i.test(err.message)) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect(`/payruns/${req.params.id}`);
});

module.exports = router;
