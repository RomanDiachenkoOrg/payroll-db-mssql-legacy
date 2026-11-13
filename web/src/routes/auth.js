const express = require('express');
const db = require('../db');
const { EMAIL_RE } = require('../lib/validation');

const router = express.Router();

router.get('/login', (req, res) => {
  if (req.session.user) return res.redirect('/');
  return res.render('login', { title: 'Sign in', email: '', errors: {}, error: null });
});

router.post('/login', async (req, res, next) => {
  const email = (req.body.email || '').trim();
  const password = req.body.password || '';
  const errors = {};
  if (!email) errors.email = 'Email is required';
  else if (!EMAIL_RE.test(email)) errors.email = 'Enter a valid email address';
  if (!password) errors.password = 'Password is required';
  if (Object.keys(errors).length) {
    return res.status(400).render('login', { title: 'Sign in', email, errors, error: null });
  }
  try {
    const user = await db.one('dbo.sp_User_Login', { strEmail: email, strPassword: password });
    if (!user) {
      return res.status(401).render('login', { title: 'Sign in', email, errors: {}, error: 'Invalid email or password.' });
    }
    const returnTo = req.session.returnTo || '/';
    return req.session.regenerate((err) => {
      if (err) return next(err);
      req.session.user = {
        id: user.UserId,
        email: user.Email,
        role: user.Role,
        employeeId: user.EmployeeId,
        departmentId: user.DepartmentId,
        name: user.DisplayName,
      };
      return res.redirect(returnTo);
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/logout', (req, res) => {
  req.session.destroy(() => res.redirect('/login'));
});

module.exports = router;
