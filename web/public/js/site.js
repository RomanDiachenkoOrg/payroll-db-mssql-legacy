// Progressive enhancements: confirmation prompts and live timesheet totals.
(function () {
  document.querySelectorAll('form[data-confirm]').forEach(function (form) {
    form.addEventListener('submit', function (e) {
      if (!window.confirm(form.getAttribute('data-confirm'))) e.preventDefault();
    });
  });

  var inputs = document.querySelectorAll('.hours-input');
  var total = document.getElementById('total-hours');
  if (inputs.length && total) {
    var update = function () {
      var sum = 0;
      inputs.forEach(function (i) { sum += Number(i.value) || 0; });
      total.textContent = sum.toFixed(2);
    };
    inputs.forEach(function (i) { i.addEventListener('input', update); });
  }
})();
