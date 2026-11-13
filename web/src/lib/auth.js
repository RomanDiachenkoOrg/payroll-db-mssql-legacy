// Session based authentication / role checks.

function requireLogin(req, res, next) {
  if (!req.session.user) {
    req.session.returnTo = req.originalUrl;
    return res.redirect('/login');
  }
  return next();
}

function requireRole(...roles) {
  return (req, res, next) => {
    const user = req.session.user;
    if (!user) return res.redirect('/login');
    if (!roles.includes(user.role)) {
      return res.status(403).render('error', { title: 'Not allowed', message: 'You do not have access to this page.' });
    }
    return next();
  };
}

module.exports = { requireLogin, requireRole };
