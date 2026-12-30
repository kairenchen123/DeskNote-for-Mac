const $ = selector => document.querySelector(selector);
const note = $('.note');
const tasks = ['订好车票', '下载离线地图', '给相机充电', '带上一本书'];
const papers = ['奶油黄', '薄荷绿', '雾霾蓝', '丁香紫', '樱花粉', '素白'];

function progress() {
  const done = note.querySelectorAll('input:checked').length;
  $('#count').textContent = done + ' / ' + tasks.length;
  note.classList.toggle('complete', done === tasks.length);
}

tasks.forEach((title, index) => {
  const row = document.createElement('div');
  row.className = 'task';
  row.innerHTML = '<label><input type="checkbox"><svg aria-hidden="true"><use href="#tick"/></svg></label><input type="text" maxlength="36" autocomplete="off" spellcheck="false">';
  const [check, text] = row.querySelectorAll('input');
  text.value = title;
  text.placeholder = '写一项待办';
  text.setAttribute('aria-label', '编辑第 ' + (index + 1) + ' 项待办');
  const describe = () => check.setAttribute('aria-label', text.value || text.placeholder);
  text.addEventListener('input', describe);
  text.addEventListener('keydown', event => {
    if (event.key !== 'Enter' || event.isComposing) return;
    if (event.metaKey || event.ctrlKey) check.click();
    else text.blur();
  });
  describe();
  check.checked = index < 2;
  check.addEventListener('change', progress);
  $('#tasks').append(row);
});
progress();

papers.forEach((name, index) => {
  const button = document.createElement('button');
  button.dataset.color = index;
  button.title = name;
  button.setAttribute('aria-label', name);
  button.setAttribute('aria-pressed', String(index === 0));
  button.addEventListener('click', () => {
    note.dataset.color = index;
    for (const b of $('#papers').children) b.setAttribute('aria-pressed', String(button === b));
  });
  $('#papers').append(button);
});

const theme = $('#theme');
theme.addEventListener('click', () => {
  const night = document.body.classList.toggle('night');
  $('meta[name=theme-color]').content = night ? '#202639' : '#fcf9f2';
  theme.setAttribute('aria-label', night ? '切换到浅色模式' : '切换到深色模式');
  $('#theme use').setAttribute('href', night ? '#sun' : '#moon');
});
const menu = $('#menu');
function setOpen(open) {
  menu.setAttribute('aria-expanded', String(open));
  $('#nav').classList.toggle('open', open);
}
menu.addEventListener('click', () => setOpen(menu.getAttribute('aria-expanded') !== 'true'));
document.addEventListener('click', e => {
  if (!menu.contains(e.target)) setOpen(false);
});
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true') {
    setOpen(false);
    menu.focus();
  }
});
function showGuide() { $('#install').open = true; }
$('a[href="#install"]').addEventListener('click', showGuide);
if (location.hash === '#install') showGuide();
