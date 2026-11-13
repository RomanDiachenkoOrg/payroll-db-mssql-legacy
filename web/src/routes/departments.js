const express = require('express');
const db = require('../db');
const { requireRole } = require('../lib/auth');

const router = express.Router();
router.use(requireRole('Admin'));

router.get('/', async (req, res, next) => {
  try {
    const departments = await db.rows('dbo.usp_Department_List');
    const editing = req.query.edit ? departments.find((d) => d.DepartmentId === Number(req.query.edit)) : null;
    res.render('departments', { title: 'Departments', departments, editing });
  } catch (err) { next(err); }
});

router.post('/', async (req, res, next) => {
  const { departmentId, code, name, costCenter } = req.body;
  if (!code || !name) {
    req.flash('error', 'Code and name are required.');
    return res.redirect('/departments');
  }
  if (!/^[A-Za-z]{2,10}$/.test(code.trim())) {
    req.flash('error', 'Code must be 2-10 letters.');
    return res.redirect('/departments');
  }
  try {
    await db.exec('dbo.usp_Department_Save', {
      DepartmentId: departmentId ? Number(departmentId) : null,
      Code: code,
      Name: name,
      CostCenter: costCenter,
      ActorEmail: req.session.user.email,
    });
    req.flash('success', 'Department saved.');
  } catch (err) {
    if (err.number !== 50000) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect('/departments');
});

router.post('/:id/delete', async (req, res, next) => {
  try {
    await db.exec('dbo.usp_Department_Delete', { DepartmentId: Number(req.params.id), ActorEmail: req.session.user.email });
    req.flash('success', 'Department deleted.');
  } catch (err) {
    if (err.number !== 50000) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect('/departments');
});

module.exports = router;
