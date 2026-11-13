#!/usr/bin/env node
// Runs the T-SQL test scripts in database/tests against a running PayrollDB.
// Each script is split on GO batches and executed inside a transaction that is
// rolled back afterwards, so tests never change the data. A failing assertion
// is a RAISERROR from dbo.tst_Assert* (see database/tests/000_assert_helpers.sql).
const fs = require('fs');
const path = require('path');
const test = require('node:test');
const assert = require('node:assert/strict');
const db = require('../src/db');

const dir = path.join(__dirname, '..', '..', 'database', 'tests');
const splitBatches = (sqlText) => sqlText.split(/^\s*GO\s*$/im).map((b) => b.trim()).filter(Boolean);

const files = fs.readdirSync(dir).filter((f) => f.endsWith('.sql')).sort();
const helpers = files.filter((f) => f.startsWith('000_'));
const suites = files.filter((f) => !f.startsWith('000_'));

test.before(async () => {
  const pool = await db.sql.connect(db.config);
  for (const f of helpers) {
    for (const batch of splitBatches(fs.readFileSync(path.join(dir, f), 'utf8'))) {
      await pool.request().batch(batch);
    }
  }
});

test.after(async () => {
  await db.sql.close();
});

for (const file of suites) {
  test(file.replace(/\.sql$/, ''), async () => {
    const pool = await db.sql.connect(db.config);
    const tx = new db.sql.Transaction(pool);
    await tx.begin();
    try {
      for (const batch of splitBatches(fs.readFileSync(path.join(dir, file), 'utf8'))) {
        await new db.sql.Request(tx).batch(batch);
      }
    } catch (err) {
      assert.fail(`${file}: ${err.message}`);
    } finally {
      try { await tx.rollback(); } catch (e) { /* already rolled back by a trigger */ }
    }
  });
}
