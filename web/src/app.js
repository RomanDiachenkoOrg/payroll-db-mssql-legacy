const path = require('path');
const express = require('express');
const session = require('express-session');

const fmt = require('./lib/format');
const flash = require('./lib/flash');
const { requireLogin } = require('./lib/auth');

const MENU = [
  { href: '/', label: 'Dashboard', roles: ['Admin', 'Manager', 'Employee'] },
  { href: '/employees', label: 'Employees', roles: ['Admin', 'Manager'] },
  { href: '/departments', label: 'Departments', roles: ['Admin'] },
  { href: '/timesheets', label: 'Timesheets', roles: ['Admin', 'Manager', 'Employee'] },
  { href: '/payruns', label: 'Pay runs', roles: ['Admin', 'Manager'] },
  { href: '/payslips', label: 'My payslips', roles: ['Manager', 'Employee'] },
  { href: '/reports', label: 'Reports', roles: ['Admin', 'Manager'] },
  { href: '/admin', label: 'Admin', roles: ['Admin'] },
];

function createApp() {
  const app = express();
  app.set('views', path.join(__dirname, '..', 'views'));
  app.set('view engine', 'ejs');
  app.disable('x-powered-by');

  app.use(express.urlencoded({ extended: true }));
  app.use(express.static(path.join(__dirname, '..', 'public')));
  app.use(session({
    name: 'payroll.sid',
    secret: process.env.SESSION_SECRET || 'dev-session-secret',
    resave: false,
    saveUninitialized: false,
    cookie: { httpOnly: true, sameSite: 'lax', maxAge: 8 * 60 * 60 * 1000 },
  }));
  app.use(flash);
  app.use((req, res, next) => {
    const user = req.session.user || null;
    res.locals.user = user;
    res.locals.fmt = fmt;
    res.locals.path = req.path;
    res.locals.menu = user ? MENU.filter((m) => m.roles.includes(user.role)) : [];
    next();
  });

  app.use(require('./routes/auth'));
  app.use(requireLogin);
  app.use(require('./routes/dashboard'));
  app.use('/employees', require('./routes/employees'));
  app.use('/departments', require('./routes/departments'));
  app.use('/timesheets', require('./routes/timesheets'));
  app.use('/payruns', require('./routes/payruns'));
  app.use('/payslips', require('./routes/payslips'));
  app.use('/reports', require('./routes/reports'));
  app.use('/admin', require('./routes/admin'));

  app.use((req, res) => res.status(404).render('error', { title: 'Not found', message: 'Page not found.' }));
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    console.error(err);
    res.status(500).render('error', { title: 'Error', message: err.message || 'Unexpected error' });
  });
  return app;
}

module.exports = { createApp };
