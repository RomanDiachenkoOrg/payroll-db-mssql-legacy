const test = require('node:test');
const assert = require('node:assert/strict');

const fmt = require('../src/lib/format');
const { toCsv, escapeCell } = require('../src/lib/csv');
const { isMonday, validateEmployee, validateHours, validatePeriod } = require('../src/lib/validation');

test('money formats USD with two decimals', () => {
  assert.equal(fmt.money(1234.5), '$1,234.50');
  assert.equal(fmt.money(null), '');
});

test('isoDate returns yyyy-mm-dd', () => {
  assert.equal(fmt.isoDate(new Date('2026-09-30T00:00:00Z')), '2026-09-30');
  assert.equal(fmt.isoDate(null), '');
});

test('csv escapes quotes, commas and newlines', () => {
  assert.equal(escapeCell('a,b'), '"a,b"');
  assert.equal(escapeCell('say "hi"'), '"say ""hi"""');
  assert.equal(escapeCell(null), '');
  const csv = toCsv([{ key: 'a', label: 'A' }, { key: 'b', label: 'B' }], [{ a: 1, b: 'x' }]);
  assert.equal(csv, 'A,B\r\n1,x\r\n');
});

test('isMonday', () => {
  assert.equal(isMonday('2026-11-09'), true);
  assert.equal(isMonday('2026-11-10'), false);
  assert.equal(isMonday('not a date'), false);
});

test('validateEmployee reports required fields and bad values', () => {
  const errors = validateEmployee({ email: 'nope', payAmount: '0', employmentType: 'S' });
  assert.ok(errors.firstName);
  assert.ok(errors.lastName);
  assert.equal(errors.email, 'Enter a valid email address');
  assert.equal(errors.payAmount, 'Must be greater than 0');
  assert.ok(errors.departmentId);
  assert.ok(errors.hireDate);
});

test('validateEmployee accepts a valid employee', () => {
  const errors = validateEmployee({
    firstName: 'Ann', lastName: 'Lee', email: 'ann.lee@acme.test', departmentId: '1',
    employmentType: 'H', payAmount: '21.5', hireDate: '2024-01-02',
  });
  assert.deepEqual(errors, {});
});

test('validateHours checks the 0-24 range', () => {
  assert.equal(validateHours([8, 8, 8, 8, 8, 0, 0]), null);
  assert.ok(validateHours([8, 8, 8, 8, 25, 0, 0]));
  assert.ok(validateHours([8, 8]));
});

test('validatePeriod rejects an end before the start', () => {
  assert.ok(validatePeriod({ periodStart: '2026-12-01', periodEnd: '2026-11-30', payDate: '2026-12-01' }).periodEnd);
  assert.deepEqual(validatePeriod({ periodStart: '2026-12-01', periodEnd: '2026-12-31', payDate: '2026-12-31' }), {});
});
