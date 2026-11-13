const express = require('express');
const db = require('../db');
const { requireRole } = require('../lib/auth');
const { validateEmployee } = require('../lib/validation');
const fmt = require('../lib/format');

const router = express.Router();
const PAGE_SIZE = 10;
const SORTS = ['Name', 'Department', 'HireDate', 'EmployeeNo'];

// RAISERROR(..., 16, 1) from a procedure surfaces as error number 50000
const isUserError = (err) => err && err.number === 50000;

router.get('/', requireRole('Admin', 'Manager'), async (req, res, next) => {
  try {
    const u = req.session.user;
    const q = {
      search: (req.query.search || '').trim(),
      department: u.role === 'Manager' ? String(u.departmentId) : (req.query.department || ''),
      status: ['Active', 'Inactive', 'All'].includes(req.query.status) ? req.query.status : 'Active',
      sort: SORTS.includes(req.query.sort) ? req.query.sort : 'Name',
      dir: req.query.dir === 'DESC' ? 'DESC' : 'ASC',
      page: Math.max(1, parseInt(req.query.page, 10) || 1),
    };
    const [rows, totals] = await db.exec('dbo.usp_Employee_Search', {
      SearchText: q.search || null,
      DepartmentId: q.department ? Number(q.department) : null,
      Status: q.status,
      SortColumn: q.sort,
      SortDirection: q.dir,
      PageNumber: q.page,
      PageSize: PAGE_SIZE,
    });
    const departments = await db.rows('dbo.usp_Department_List');
    const total = totals[0].TotalCount;
    res.render('employees/index', {
      title: 'Employees', rows, q, departments, total, pages: Math.max(1, Math.ceil(total / PAGE_SIZE)),
    });
  } catch (err) {
    next(err);
  }
});

function formFromEmployee(e) {
  return {
    firstName: e.FirstName,
    lastName: e.LastName,
    email: e.Email,
    phone: e.Phone || '',
    departmentId: String(e.DepartmentId),
    jobTitle: e.JobTitle || '',
    employmentType: e.EmploymentType,
    payAmount: e.EmploymentType === 'H' ? e.HourlyRate : e.AnnualSalary,
    hireDate: fmt.isoDate(e.HireDate),
    pensionOptIn: e.PensionOptIn,
  };
}

async function renderForm(res, { employeeId = null, form, errors = {}, error = null, status = 200 }) {
  const departments = await db.rows('dbo.usp_Department_List');
  res.status(status).render('employees/form', {
    title: employeeId ? 'Edit employee' : 'New employee', employeeId, form, errors, error, departments,
  });
}

router.get('/new', requireRole('Admin'), async (req, res, next) => {
  try {
    await renderForm(res, { form: { employmentType: 'S', hireDate: fmt.isoDate(new Date()), pensionOptIn: false } });
  } catch (err) { next(err); }
});

router.get('/:id/edit', requireRole('Admin'), async (req, res, next) => {
  try {
    const e = await db.one('dbo.usp_Employee_Get', { EmployeeId: Number(req.params.id) });
    if (!e) return res.status(404).render('error', { title: 'Not found', message: 'Employee not found.' });
    return renderForm(res, { employeeId: e.EmployeeId, form: formFromEmployee(e) });
  } catch (err) { return next(err); }
});

async function save(req, res, next) {
  const employeeId = req.params.id ? Number(req.params.id) : null;
  const form = { ...req.body, pensionOptIn: req.body.pensionOptIn === 'on' };
  const errors = validateEmployee(form);
  try {
    if (Object.keys(errors).length) {
      return await renderForm(res, { employeeId, form, errors, status: 400 });
    }
    const result = await db.one('dbo.usp_Employee_Save', {
      EmployeeId: employeeId,
      FirstName: form.firstName,
      LastName: form.lastName,
      Email: form.email,
      Phone: form.phone,
      DepartmentId: Number(form.departmentId),
      JobTitle: form.jobTitle,
      EmploymentType: form.employmentType,
      PayAmount: Number(form.payAmount),
      HireDate: form.hireDate,
      PensionOptIn: form.pensionOptIn,
      ActorEmail: req.session.user.email,
    });
    req.flash('success', employeeId ? 'Employee updated.' : 'Employee created.');
    return res.redirect(`/employees/${result.EmployeeId}`);
  } catch (err) {
    if (isUserError(err)) {
      return renderForm(res, { employeeId, form, errors, error: err.message, status: 400 }).catch(next);
    }
    return next(err);
  }
}

router.post('/', requireRole('Admin'), save);
router.post('/:id', requireRole('Admin'), save);

router.get('/:id', async (req, res, next) => {
  try {
    const u = req.session.user;
    const id = Number(req.params.id);
    if (u.role === 'Employee' && id !== u.employeeId) {
      return res.status(403).render('error', { title: 'Not allowed', message: 'You can only view your own profile.' });
    }
    const [emp, history, payslips, deductions] = await db.exec('dbo.usp_Employee_Get', { EmployeeId: id });
    const e = emp[0];
    if (!e) return res.status(404).render('error', { title: 'Not found', message: 'Employee not found.' });
    if (u.role === 'Manager' && e.DepartmentId !== u.departmentId && id !== u.employeeId) {
      return res.status(403).render('error', { title: 'Not allowed', message: 'This employee is not in your department.' });
    }
    return res.render('employees/detail', { title: e.FullName, e, history, payslips, deductions });
  } catch (err) { return next(err); }
});

function action(proc, buildParams, message) {
  return async (req, res, next) => {
    try {
      await db.exec(proc, { ...buildParams(req), ActorEmail: req.session.user.email });
      req.flash('success', message);
    } catch (err) {
      if (!isUserError(err)) return next(err);
      req.flash('error', err.message);
    }
    return res.redirect(`/employees/${req.params.id}`);
  };
}

router.post('/:id/deactivate', requireRole('Admin'), action('dbo.usp_Employee_Deactivate', (req) => ({
  EmployeeId: Number(req.params.id), TerminationDate: req.body.terminationDate || null,
}), 'Employee deactivated.'));

router.post('/:id/reactivate', requireRole('Admin'), action('dbo.usp_Employee_Reactivate', (req) => ({
  EmployeeId: Number(req.params.id),
}), 'Employee reactivated.'));

router.post('/:id/salary', requireRole('Admin'), action('dbo.usp_SalaryHistory_Add', (req) => ({
  EmployeeId: Number(req.params.id),
  EffectiveDate: req.body.effectiveDate || null,
  Amount: req.body.amount ? Number(req.body.amount) : null,
  Reason: req.body.reason,
}), 'Salary change recorded.'));

module.exports = router;
