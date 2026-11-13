const express = require('express');
const db = require('../db');

const router = express.Router();

router.get('/', async (req, res, next) => {
  try {
    const u = req.session.user;
    const [kpi, history, headcount] = await db.exec('dbo.usp_Dashboard_Get', {
      UserRole: u.role, EmployeeId: u.employeeId, DepartmentId: u.departmentId,
    });
    const runs = (history || []).slice().reverse();
    const max = Math.max(1, ...runs.map((r) => Number(r.TotalGross)));
    res.render('dashboard', { title: 'Dashboard', kpi: kpi[0], runs, max, headcount: headcount || [] });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
