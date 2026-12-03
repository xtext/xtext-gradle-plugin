// Shows each build script of a page in one DSL at a time, with a tab for each DSL.
// The choice applies to all build scripts and is remembered across pages.
document.addEventListener('DOMContentLoaded', function () {
  var dsls = [
    { name: 'Kotlin', block: 'language-kotlin' },
    { name: 'Groovy', block: 'language-groovy' }
  ];
  var groups = document.querySelectorAll('.dsl-tabs');

  function select(name) {
    groups.forEach(function (group) {
      group.querySelectorAll('.dsl-tab').forEach(function (tab) {
        tab.classList.toggle('selected', tab.textContent === name);
      });
      dsls.forEach(function (dsl) {
        var block = group.querySelector('.' + dsl.block);
        if (block) {
          block.style.display = dsl.name === name ? '' : 'none';
        }
      });
    });
  }

  groups.forEach(function (group) {
    var bar = document.createElement('div');
    bar.className = 'dsl-tab-bar';
    dsls.forEach(function (dsl) {
      var tab = document.createElement('button');
      tab.type = 'button';
      tab.className = 'dsl-tab';
      tab.textContent = dsl.name;
      tab.addEventListener('click', function () {
        select(dsl.name);
        try {
          window.localStorage.setItem('dsl', dsl.name);
        } catch (e) {
        }
      });
      bar.appendChild(tab);
    });
    group.insertBefore(bar, group.firstChild);
  });

  var remembered = null;
  try {
    remembered = window.localStorage.getItem('dsl');
  } catch (e) {
  }
  select(remembered === 'Groovy' ? 'Groovy' : 'Kotlin');
});
