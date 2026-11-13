// View helpers exposed to EJS templates via res.locals.fmt

const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' });

function toDate(value) {
  if (!value) return null;
  return value instanceof Date ? value : new Date(value);
}

module.exports = {
  money(value) {
    if (value === null || value === undefined || value === '') return '';
    return money.format(Number(value));
  },
  number(value, digits = 2) {
    if (value === null || value === undefined) return '';
    return Number(value).toFixed(digits);
  },
  // ISO yyyy-mm-dd (UTC, as returned by tedious for DATE columns)
  isoDate(value) {
    const d = toDate(value);
    return d ? d.toISOString().slice(0, 10) : '';
  },
  date(value) {
    const d = toDate(value);
    if (!d) return '';
    return d.toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' });
  },
  dateTime(value) {
    const d = toDate(value);
    if (!d) return '';
    return d.toLocaleString('en-US', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'UTC' });
  },
  employmentType(code) {
    return code === 'H' ? 'Hourly' : 'Salaried';
  },
};
