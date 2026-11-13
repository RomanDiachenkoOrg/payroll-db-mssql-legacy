const express = require('express');
const db = require('../db');
const { requireRole } = require('../lib/auth');

const router = express.Router();
router.use(requireRole('Admin'));

router.get('/', async (req, res, next) => {
  try {
    const [brackets, settings] = await db.exec('dbo.usp_TaxBracket_List');
    const users = await db.rows('dbo.usp_User_List');
    res.render('admin/settings', { title: 'Admin', brackets, settings, users });
  } catch (err) { next(err); }
});

router.post('/tax-brackets', async (req, res, next) => {
  try {
    const [brackets] = await db.exec('dbo.usp_TaxBracket_List');
    for (const b of brackets) {
      const value = req.body[`rate_${b.TaxBracketId}`];
      if (value !== undefined && Number(value) !== Number(b.Rate)) {
        await db.exec('dbo.usp_TaxBracket_Update', {
          TaxBracketId: b.TaxBracketId, Rate: Number(value), ActorEmail: req.session.user.email,
        });
      }
    }
    req.flash('success', 'Tax brackets saved.');
  } catch (err) {
    if (err.number !== 50000) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect('/admin');
});

router.post('/users/:id', async (req, res, next) => {
  try {
    await db.exec('dbo.usp_User_SetActive', {
      UserId: Number(req.params.id), IsActive: req.body.isActive === '1', ActorEmail: req.session.user.email,
    });
    req.flash('success', 'User updated.');
  } catch (err) {
    if (err.number !== 50000) return next(err);
    req.flash('error', err.message);
  }
  return res.redirect('/admin');
});

router.get('/audit', async (req, res, next) => {
  try {
    const q = {
      table: req.query.table || '',
      user: req.query.user || '',
      action: req.query.action || '',
      from: req.query.from || '',
    };
    const rows = await db.rows('dbo.usp_AuditLog_Search', {
      TableName: q.table || null, UserName: q.user || null, Action: q.action || null, dtFrom: q.from || null, MaxRows: 200,
    });
    res.render('admin/audit', { title: 'Audit log', rows, q });
  } catch (err) { next(err); }
});

module.exports = router;
