const express = require('express');
const db = require('../db');
const fmt = require('../lib/format');
const { isMonday, validateHours } = require('../lib/validation');

const router = express.Router();
const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const isUserError = (err) => err && err.number === 50000;

function currentMonday() {
  const d = new Date();
  d.setUTCHours(0, 0, 0, 0);
  d.setUTCDate(d.getUTCDate() - ((d.getUTCDay() + 6) % 7));
  return fmt.isoDate(d);
}

function canReview(user, ts) {
  if (ts.Status !== 'Submitted' || ts.EmployeeId === user.employeeId) return false;
  return user.role === 'Admin' || (user.role === 'Manager' && ts.DepartmentId === user.departmentId);
}

function canView(user, ts) {
  return user.role === 'Admin'
    || ts.EmployeeId === user.employeeId
    || (user.role === 'Manager' && ts.DepartmentId === user.departmentId);
}

router.get('/', async (req, res, next) => {
  try {
    const u = req.session.user;
    const status = ['Draft', 'Submitted', 'Approved', 'Rejected'].includes(req.query.status) ? req.query.status : '';
    const rows = await db.rows('dbo.usp_Timesheet_List', {
      UserRole: u.role, EmployeeId: u.employeeId, DepartmentId: u.departmentId, Status: status || null,
    });
    res.render('timesheets/index', { title: 'Timesheets', rows, status, canReview: (t) => canReview(u, t) });
  } catch (err) { next(err); }
});

async function renderEditor(req, res, { ts = null, hours, weekStart, notes = '', employeeId, error = null, status = 200 }) {
  const u = req.session.user;
  let employees = [];
  if (u.role === 'Admin' && !ts) {
    const [list] = await db.exec('dbo.usp_Employee_Search', { Status: 'Active', PageSize: 100 });
    employees = list;
  }
  const editable = !ts || (['Draft', 'Rejected'].includes(ts.Status) && (ts.EmployeeId === u.employeeId || u.role === 'Admin'));
  res.status(status).render('timesheets/edit', {
    title: ts ? 'Timesheet' : 'New timesheet',
    ts, hours, weekStart, notes, employeeId, employees, editable, error, DAYS,
    review: ts ? canReview(u, ts) : false,
  });
}

router.get('/new', async (req, res, next) => {
  try {
    const u = req.session.user;
    if (!u.employeeId && u.role !== 'Admin') return res.redirect('/timesheets');
    return await renderEditor(req, res, {
      hours: [0, 0, 0, 0, 0, 0, 0], weekStart: currentMonday(), employeeId: u.employeeId,
    });
  } catch (err) { return next(err); }
});

router.get('/:id', async (req, res, next) => {
  try {
    const [head, entries] = await db.exec('dbo.usp_Timesheet_Get', { TimesheetId: Number(req.params.id) });
    const ts = head[0];
    if (!ts) return res.status(404).render('error', { title: 'Not found', message: 'Timesheet not found.' });
    if (!canView(req.session.user, ts)) {
      return res.status(403).render('error', { title: 'Not allowed', message: 'You cannot view this timesheet.' });
    }
    const hours = [0, 0, 0, 0, 0, 0, 0];
    entries.forEach((e) => { hours[e.DayIndex] = Number(e.Hours); });
    return await renderEditor(req, res, {
      ts, hours, weekStart: fmt.isoDate(ts.WeekStart), notes: ts.Notes || '', employeeId: ts.EmployeeId,
    });
  } catch (err) { return next(err); }
});

router.post('/', async (req, res, next) => {
  const u = req.session.user;
  const hours = DAYS.map((d) => req.body[d.toLowerCase()]);
  const weekStart = req.body.weekStart;
  const employeeId = u.role === 'Admin' && req.body.employeeId ? Number(req.body.employeeId) : u.employeeId;
  let error = null;
  if (!isMonday(weekStart)) error = 'Week must start on a Monday.';
  else error = validateHours(hours);
  try {
    if (error) {
      return await renderEditor(req, res, { hours, weekStart, notes: req.body.notes, employeeId, error, status: 400 });
    }
    const p = {
      EmployeeId: employeeId,
      WeekStart: weekStart,
      Notes: req.body.notes,
      ActorEmail: u.email,
    };
    DAYS.forEach((d, i) => { p[d] = Number(hours[i]); });
    const saved = await db.one('dbo.usp_Timesheet_Save', p);
    if (req.body.action === 'submit') {
      await db.exec('dbo.usp_Timesheet_Submit', { TimesheetId: saved.TimesheetId, ActorEmail: u.email });
      req.flash('success', 'Timesheet submitted for approval.');
    } else {
      req.flash('success', 'Timesheet saved.');
    }
    return res.redirect(`/timesheets/${saved.TimesheetId}`);
  } catch (err) {
    if (!isUserError(err)) return next(err);
    return renderEditor(req, res, {
      hours, weekStart, notes: req.body.notes, employeeId, error: err.message, status: 400,
    }).catch(next);
  }
});

router.post('/:id/decide', async (req, res, next) => {
  const u = req.session.user;
  const decision = req.body.decision === 'Reject' ? 'Reject' : 'Approve';
  try {
    if (decision === 'Reject' && !(req.body.reason || '').trim()) {
      req.flash('error', 'A reason is required when rejecting a timesheet.');
      return res.redirect(`/timesheets/${req.params.id}`);
    }
    await db.exec('dbo.usp_Timesheet_Decide', {
      TimesheetId: Number(req.params.id),
      Decision: decision,
      Reason: req.body.reason || null,
      ActorEmail: u.email,
      ActorRole: u.role,
      ActorEmployeeId: u.employeeId,
      ActorDepartmentId: u.departmentId,
    });
    req.flash('success', decision === 'Approve' ? 'Timesheet approved.' : 'Timesheet rejected.');
  } catch (err) {
    if (!isUserError(err)) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect(req.body.returnTo === 'list' ? '/timesheets?status=Submitted' : `/timesheets/${req.params.id}`);
});

module.exports = router;
