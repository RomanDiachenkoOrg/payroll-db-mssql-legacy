// Form validation shared by the employee / timesheet / pay run screens.
// The stored procedures validate again; this only gives quicker feedback.

const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

function isMonday(iso) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(iso || '')) return false;
  return new Date(`${iso}T00:00:00Z`).getUTCDay() === 1;
}

function validateEmployee(form) {
  const errors = {};
  if (!form.firstName || !form.firstName.trim()) errors.firstName = 'First name is required';
  if (!form.lastName || !form.lastName.trim()) errors.lastName = 'Last name is required';
  if (!form.email || !form.email.trim()) errors.email = 'Email is required';
  else if (!EMAIL_RE.test(form.email.trim())) errors.email = 'Enter a valid email address';
  if (!form.departmentId) errors.departmentId = 'Select a department';
  if (!['S', 'H'].includes(form.employmentType)) errors.employmentType = 'Select an employment type';
  const amount = Number(form.payAmount);
  if (!form.payAmount || Number.isNaN(amount) || amount <= 0) errors.payAmount = 'Must be greater than 0';
  if (!form.hireDate) errors.hireDate = 'Hire date is required';
  return errors;
}

function validateHours(hours) {
  if (!Array.isArray(hours) || hours.length !== 7) return 'Seven daily values are required';
  for (let i = 0; i < 7; i += 1) {
    const h = Number(hours[i]);
    if (hours[i] === '' || Number.isNaN(h) || h < 0 || h > 24) return 'Hours must be between 0 and 24';
  }
  return null;
}

function validatePeriod({ periodStart, periodEnd, payDate }) {
  const errors = {};
  if (!periodStart) errors.periodStart = 'Required';
  if (!periodEnd) errors.periodEnd = 'Required';
  if (!payDate) errors.payDate = 'Required';
  if (periodStart && periodEnd && periodEnd < periodStart) errors.periodEnd = 'Must be on or after period start';
  return errors;
}

module.exports = { EMAIL_RE, isMonday, validateEmployee, validateHours, validatePeriod };
