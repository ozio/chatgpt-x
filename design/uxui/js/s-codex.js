/* Codex section: tasks on the user's computer or in the account's cloud, in named presets.
   “essentials”: the core loop — verify device, pick project, start, watch transcript,
   approve, answer, read commands and diff. “connected” adds connections, cloud, model,
   plan, network approval, review, MCP; “full” adds organisation, settings and extras.
   Membership is explicit in js/presets.js (PRESETS.codex).
   Everything is simulated; nothing here talks to a network. */
(function () {
  'use strict';
  var S = window.S, C = window.C = {};
  var now = Date.now(), MIN = 60000, H = 3600000;

  /* ---------- Codex presets (js/presets.js) ---------- */
  var FEAT = {}, P = window.PRESETS;
  window.CODEX_FEATURES.list.forEach(function (f) { FEAT[f.id] = f; });
  C.PRESETS = P.codex.order;
  C.preset = null;
  try {
    /* ?codex= takes a preset id; the old digits 0…3 and rc-codex are read here only */
    var q = /[?&]codex=([a-z]+|\d)/.exec(location.search);
    C.preset = P.parse('codex', q && q[1]) || P.parse('codex', localStorage.getItem('rc-codex-preset')) || P.parse('codex', localStorage.getItem('rc-codex'));
  } catch (e) {}
  if (!C.preset) C.preset = P.codex.def;
  /* ipad.html (js/ready.js): Codex shows exactly the functions the real app has */
  C.enabled = function () { return window.READY ? true : C.preset !== 'off'; };
  C.presetInfo = function (id) { return P.codex.list[id || C.preset]; };
  C.on = function (id) { if (!FEAT[id]) { if (window.console) console.warn('unknown codex feature', id); return false; } if (window.READY) return !!window.READY.codex[id]; return P.has('codex', C.preset, id); };
  C.setPreset = function (v) {
    v = P.parse('codex', v); if (!v) return;
    try { localStorage.setItem('rc-codex-preset', v); } catch (e) {}
    if (window.parent !== window) { try { window.parent.postMessage({ type: 'codex', value: v }, '*'); } catch (e) {} }
    var u = location.search.replace(/[?&]codex=[a-z0-9]+/, '').replace(/[?&]open=codex/, '');
    location.replace(location.pathname + (u ? u + '&' : '?') + 'codex=' + v + '&open=codex');
  };
  C.verified = false;
  try { C.verified = localStorage.getItem('rc-cx-verified') === '1'; } catch (e) {}
  if (!C.enabled()) C.verified = false;
  /* the app no longer has a device check (docs/feature-map.json: codex.secure-setup is blocked);
     with js/ready.js Codex opens straight on the task list, pairing a computer lives in Connections */
  if (window.READY && !C.on('codex.secure-setup')) C.verified = true;

  /* ---------- Mock data ---------- */
  C.workspaces = [
    { id: 'w1', name: 'shop-web', path: '~/src/shop-web', branch: 'main' },
    { id: 'w2', name: 'shop-api', path: '~/src/shop-api', branch: 'main' },
    { id: 'w3', name: 'dotfiles', path: '~/dotfiles', branch: 'master' }
  ];
  C.hosts = [
    { id: 'h1', name: 'MacBook Pro', type: 'relay', via: 'через ChatGPT', online: true, server: 'alexey-mbp', os: 'macOS 15.2 · arm64', ver: '0.64.0', seen: 'сегодня, 12:04' },
    { id: 'h2', name: 'iMac в офисе', type: 'relay', via: 'через ChatGPT', online: false, os: 'macOS 14.7 · x86_64', ver: '0.61.2', seen: 'вчера, 19:40' },
    { id: 'h3', name: 'Сервер сборки', type: 'ssh', via: 'SSH · 192.168.1.30', online: true, host: '192.168.1.30', user: 'build' }
  ];
  C.envs = [
    { id: 'e1', name: 'shop-web', repo: 'github.com/acme/shop-web', setup: 'npm ci · 41 с', machine: 'Стандартный' },
    { id: 'e2', name: 'shop-api', repo: 'github.com/acme/shop-api', setup: 'pip install -r requirements.txt · 1 мин 12 с', machine: 'Стандартный' }
  ];
  C.where = 'h1';
  C.models = [{ name: 'GPT-5.5-Codex', sub: 'Для кода, по умолчанию' }, { name: 'GPT-5.5', sub: 'Общий, для анализа и текста' }, { name: 'GPT-5.5 mini', sub: 'Быстро и экономно' }];
  C.prefs = { model: 0, effort: 1, fast: false, plan: false, policy: 1, style: 0, lock: false };

  function L(t) { var a = 0, d = 0; t.forEach(function (l) { if (l.charAt(0) === '+') a++; else if (l.charAt(0) === '-') d++; }); return [a, d]; }
  function file(p, k, hunks) { var a = 0, d = 0; hunks.forEach(function (h) { var x = L(h.lines); a += x[0]; d += x[1]; }); return { p: p, k: k, a: a, d: d, hunks: hunks }; }
  var DIFF_LINK = [
    file('src/auth/link.js', 'M', [{ h: 'function verifyLink(token)', o: 12, n: 12, lines: [
      ' export function verifyLink(token) {',
      '-  const data = jwt.decode(token);',
      '-  if (data.exp < Date.now()) return null;',
      '+  const data = jwt.verify(token, SECRET, {',
      '+    algorithms: ["HS256"],',
      '+    clockTolerance: 30',
      '+  });',
      '   return findUser(data.sub);',
      ' }'] }]),
    file('src/auth/link.test.js', 'A', [{ h: 'новый файл', o: 0, n: 1, lines: [
      '+import { verifyLink } from "./link";',
      '+',
      '+test("просроченная ссылка не пускает", () => {',
      '+  expect(verifyLink(expired)).toBeNull();',
      '+});'] }])
  ];
  var DIFF_CSS = [
    file('build/css.js', 'M', [{ h: 'async function buildCss()', o: 30, n: 30, lines: [
      ' async function buildCss() {',
      '-  const files = await glob("src/**/*.css");',
      '-  for (const f of files) await compile(f);',
      '+  const files = await glob("src/**/*.css");',
      '+  const stale = files.filter(cache.changed);',
      '+  await Promise.all(stale.map(compile));',
      '+  cache.save();',
      ' }'] }, { h: 'module.exports', o: 58, n: 59, lines: [
      ' module.exports = {',
      '-  buildCss',
      '+  buildCss,',
      '+  clearCache: cache.clear',
      ' };'] }]),
    file('build/cache.js', 'A', [{ h: 'новый файл', o: 0, n: 1, lines: [
      '+const fs = require("fs");',
      '+const FILE = ".cache/css.json";',
      '+let seen = load();',
      '+exports.changed = (f) => mtime(f) !== seen[f];',
      '+exports.save = () => fs.writeFileSync(FILE, JSON.stringify(seen));',
      '+exports.clear = () => { seen = {}; };'] }]),
    file('package.json', 'M', [{ h: '"scripts"', o: 6, n: 6, lines: [
      '   "scripts": {',
      '-    "css": "node build/css.js"',
      '+    "css": "node build/css.js",',
      '+    "css:clean": "node -e \\"require(\'./build/css\').clearCache()\\""',
      '   },'] }])
  ];
  DIFF_CSS[0].review = [{ after: 5, text: 'Кэш не сбрасывается при смене browserslist — после обновления браузеров CSS останется старым.' }];

  function tsk(o) { o.items = o.items || []; o.t = o.t || now; return o; }
  C.tasks = [
    tsk({ id: 'x1', title: 'Починить вход по ссылке', ws: 'shop-web', branch: 'fix/link-expiry', host: 'h1', t: now - 4 * MIN, state: 'run', diff: DIFF_LINK, items: [
      { k: 'user', text: 'Вход по ссылке из письма пускает даже с просроченной ссылкой. Найди причину и исправь, добавь тест.' },
      { k: 'agent', md: 'Ищу, где проверяется ссылка.' },
      { k: 'cmd', cmd: 'rg -n "verifyLink" src', out: ['src/auth/link.js:12:export function verifyLink(token) {', 'src/routes/login.js:44:  const user = verifyLink(req.query.t);'], exit: 0, sec: 0.2 },
      { k: 'agent', md: 'Причина: токен только **декодируется**, подпись и срок не проверяются по-настоящему. Заменил `jwt.decode` на `jwt.verify` и добавил тест.' },
      { k: 'files', files: DIFF_LINK },
      { k: 'approval', kind: 'cmd', cmd: 'npm test -- src/auth', cwd: '~/src/shop-web', why: 'Запустить тесты модуля входа', state: 'pending' }
    ]}),
    tsk({ id: 'x2', title: 'Добавить тёмную тему в настройки', ws: 'shop-web', branch: 'feature/dark-theme', host: 'h1', t: now - 18 * MIN, state: 'run', items: [
      { k: 'user', text: 'Добавь в настройки профиля переключатель тёмной темы.' },
      { k: 'agent', md: 'В проекте уже есть CSS-переменные для цветов, так что тема ляжет поверх них.' },
      { k: 'ask', q: 'Как включать тёмную тему?', opts: ['Как в системе', 'Только вручную', 'Как в системе + ручной выбор'], state: 'pending' }
    ]}),
    tsk({ id: 'x3', title: 'Обновить зависимости', ws: 'shop-api', branch: 'chore/deps', host: 'h1', t: now - 1 * MIN, state: 'run', live: true, items: [
      { k: 'user', text: 'Обнови зависимости до последних патч-версий и прогони тесты.' },
      { k: 'agent', md: 'Обновляю патч-версии, мажорные не трогаю.' }
    ]}),
    tsk({ id: 'x4', title: 'Ускорить сборку CSS', ws: 'shop-web', branch: 'perf/css-cache', host: 'h1', t: now - 2 * H, state: 'done', diff: DIFF_CSS, goal: { text: 'Сборка CSS быстрее 2 с', used: 0.35 }, items: [
      { k: 'user', text: 'Сборка CSS идёт 9 секунд. Ускорь, не меняя результат.' },
      { k: 'plan', state: 'done', steps: [{ t: 'Замерить, какие шаги медленные', done: true }, { t: 'Пересобирать только изменённые файлы', done: true }, { t: 'Сравнить результат со старой сборкой', done: true }] },
      { k: 'hook', name: 'pre-run · проверка рабочей копии', ok: true, sec: 0.4 },
      { k: 'sub', agents: [{ name: 'Замеры сборки', state: 'done', note: '9,1 с → 1,6 с' }, { name: 'Сравнение CSS', state: 'done', note: 'идентичен' }] },
      { k: 'cmd', cmd: 'npm run css', out: ['> node build/css.js', 'compiled 3 of 148 files', 'done in 1.6s'], exit: 0, sec: 1.6 },
      { k: 'mcp', server: 'github', tool: 'create_issue', args: 'title: «Сбрасывать кэш CSS при смене browserslist»', result: 'Создана задача #212', state: 'done' },
      { k: 'files', files: DIFF_CSS },
      { k: 'rich', title: 'Время сборки, с', bars: [['до', 9.1], ['после', 1.6]] },
      { k: 'review', n: 1 },
      { k: 'agent', md: 'Готово: сборка **9,1 с → 1,6 с**, CSS побайтно совпадает. Кэш лежит в `.cache/css.json`, сбросить — `npm run css:clean`.' }
    ]}),
    tsk({ id: 'x5', title: 'Тесты для парсера дат', ws: 'shop-api', branch: 'main', host: 'h1', t: now - 26 * H, state: 'err', items: [
      { k: 'user', text: 'Напиши тесты для parse_date и почини, если найдёшь ошибки.' },
      { k: 'cmd', cmd: 'pytest tests/test_dates.py', out: ['collected 12 items', 'tests/test_dates.py ........F...', 'FAILED test_dst_switch - AssertionError', '1 failed, 11 passed in 0.84s'], exit: 1, sec: 0.8 },
      { k: 'hook', name: 'post-run · линтер', ok: false, sec: 1.2, note: 'остановил задачу: 2 ошибки flake8' },
      { k: 'agent', md: 'Один тест падает на переходе на летнее время. Нужна ваша помощь: в какой зоне считать даты без смещения?' }
    ]}),
    tsk({ id: 'x6', title: 'Переименовать модуль auth', ws: 'shop-web', host: 'h1', t: now - 5 * 24 * H, state: 'done', archived: true, items: [
      { k: 'user', text: 'Переименуй модуль auth в session.' },
      { k: 'agent', md: 'Переименовал модуль и 14 импортов.' }
    ]}),
    tsk({ id: 'x7', title: 'Разобрать логи nginx за ночь', ws: 'logs', host: 'h1', t: now - 3 * H, state: 'done', items: [
      { k: 'user', text: 'Посмотри ~/logs/nginx за ночь: откуда всплеск 502?' },
      { k: 'agent', md: 'Всплеск 502 с 03:10 до 03:24: upstream shop-api перезапускался после обновления. Повторных ошибок нет.' }
    ]})
  ];
  /* Local automations of ChatGPT on the computer: read only on the phone (docs/codex-ui.md) */
  C.automations = [
    { id: 'a1', name: 'Утренний отчёт о сборке', sched: 'По будням в 9:00', ws: 'shop-web', copy: 'Отдельная рабочая копия', model: 'GPT-5.5-Codex', on: true, text: 'Собери проект, прогони тесты и коротко напиши, что сломалось за ночь.', runs: [['Сегодня, 9:00', 'ok', 'x4'], ['Вчера, 9:00', 'ok', null]] },
    { id: 'a2', name: 'Обновить зависимости', sched: 'Каждую субботу в 10:00', ws: 'shop-api', copy: 'Отдельная рабочая копия', model: 'GPT-5.5-Codex', on: true, text: 'Обнови патч-версии зависимостей и открой задачу с результатами тестов.', runs: [['Сб, 10:00', 'ok', 'x3']] },
    { id: 'a3', name: 'Проверка битых ссылок', sched: 'Каждый час в :40', ws: 'shop-web', copy: 'Текущая ветка', model: 'GPT-5.5 mini', on: false, text: 'Пройди по ссылкам в docs/ и сообщи о битых.', runs: [] }
  ];
  C.updated = Date.now();
  C.task = function (id) { for (var i = 0; i < C.tasks.length; i++) if (C.tasks[i].id === id) return C.tasks[i]; return null; };
  C.pending = function (t) { for (var i = 0; i < t.items.length; i++) { var it = t.items[i]; if ((it.k === 'approval' || it.k === 'ask' || (it.k === 'plan' && C.on('codex.plan'))) && it.state === 'pending') return it; } return null; };
  C.waiting = function () { return C.tasks.filter(function (t) { return !t.archived && t.state === 'run' && C.pending(t); }).length; };
  C.sum = function (files) { var a = 0, d = 0; (files || []).forEach(function (f) { a += f.a; d += f.d; }); return [a, d]; };
  C.wsOf = function (name) { for (var i = 0; i < C.workspaces.length; i++) if (C.workspaces[i].name === name) return C.workspaces[i]; return C.workspaces[0]; };
  C.hostName = function (id) { var h = C.hosts.filter(function (x) { return x.id === id; })[0]; if (h) return h.name; var e = C.envs.filter(function (x) { return x.id === id; })[0]; return e ? 'Облако · ' + e.name : 'Компьютер'; };
  var subs = [];
  C.changed = function (t) { subs.slice().forEach(function (f) { f(t); }); S.renderDrawer(); };
  C.listen = function (el, fn) { subs.push(function (t) { if (K.inDoc(el)) fn(t); }); };

  /* ---------- Simulation: a task advances by itself until it needs the user ---------- */
  function later(ms, fn) { setTimeout(fn, ms); }
  C.liveCmd = function (t, cmd, lines, exit, then) {
    var it = { k: 'cmd', cmd: cmd, out: [], state: 'run', started: Date.now() };
    t.items.push(it); C.changed(t);
    var i = 0;
    (function step() {
      if (it.stopped) return;
      if (i < lines.length) { it.out.push(lines[i++]); C.changed(t); later(700, step); return; }
      it.state = 'done'; it.exit = exit; it.sec = Math.round((Date.now() - it.started) / 100) / 10; C.changed(t);
      if (then) later(700, then);
    })();
    return it;
  };
  function runDeps(t) {
    C.liveCmd(t, 'npm outdated --long', ['Package   Current  Wanted', 'fastify   4.26.1   4.26.2', 'pg        8.11.3   8.11.5', 'zod       3.22.4   3.22.6'], 0, function () {
      t.items.push({ k: 'approval', kind: 'net', domain: 'registry.npmjs.org', cmd: 'npm update fastify pg zod', why: 'Скачать обновлённые пакеты', state: 'pending' });
      t.state = 'run'; C.changed(t);
    });
  }
  C.afterApproval = function (t, it) {
    if (t.id === 'x1') {
      C.liveCmd(t, it.cmd, ['PASS src/auth/link.test.js', '  ✓ просроченная ссылка не пускает (4 ms)', 'Tests: 6 passed, 6 total'], 0, function () {
        t.items.push({ k: 'agent', md: 'Тесты проходят. Изменения готовы к проверке: 2 файла.' });
        finish(t);
      });
    } else if (t.id === 'x3') {
      C.liveCmd(t, it.cmd, ['changed 3 packages in 4s'], 0, function () {
        C.liveCmd(t, 'npm test', ['Tests: 58 passed, 58 total'], 0, function () {
          t.diff = [file('package-lock.json', 'M', [{ h: '"node_modules/zod"', o: 812, n: 812, lines: ['   "node_modules/zod": {', '-    "version": "3.22.4",', '+    "version": "3.22.6",', '   },'] }])];
          t.items.push({ k: 'files', files: t.diff });
          t.items.push({ k: 'agent', md: 'Обновил 3 пакета, все 58 тестов проходят.' });
          finish(t);
        });
      });
    } else { t.items.push({ k: 'agent', md: 'Продолжаю.' }); C.changed(t); }
  };
  C.afterDeny = function (t, it) {
    t.items.push({ k: 'agent', md: 'Хорошо, не выполняю `' + it.cmd + '`. Скажите, как поступить иначе.' }); C.changed(t);
  };
  C.afterAnswer = function (t, it, ans) {
    t.items.push({ k: 'agent', md: 'Делаю так: **' + ans + '**.' }); C.changed(t);
    later(900, function () {
      C.liveCmd(t, 'npm run lint', ['✔ 0 problems'], 0, function () {
        t.diff = [file('src/settings/theme.js', 'A', [{ h: 'новый файл', o: 0, n: 1, lines: ['+export function applyTheme(mode) {', '+  document.body.dataset.theme = mode;', '+}'] }])];
        t.items.push({ k: 'files', files: t.diff });
        t.items.push({ k: 'agent', md: 'Переключатель добавлен в «Профиль › Оформление».' });
        finish(t);
      });
    });
  };
  function finish(t) { t.state = 'done'; t.t = Date.now(); C.changed(t); }
  C.reply = function (t, text) {
    t.items.push({ k: 'user', text: text });
    if (t.state !== 'run') { t.state = 'run'; }
    C.changed(t);
    later(1200, function () { t.items.push({ k: 'agent', md: t.state === 'run' && C.pending(t) ? 'Учту это, когда вы ответите на запрос выше.' : 'Принял, учитываю: «' + text + '».' }); if (!C.pending(t) && t.state === 'run') finish(t); else C.changed(t); });
  };
  C.newTask = function (o) {
    var t = tsk({ id: 'x' + (+new Date()), title: o.title, ws: o.ws, host: C.where, state: 'run', t: Date.now(), items: [{ k: 'user', text: o.text, att: o.att }] });
    if (o.goal) t.goal = { text: o.goal, used: 0 };
    C.tasks.unshift(t);
    later(900, function () {
      if (o.plan) {
        t.items.push({ k: 'plan', state: 'pending', steps: [{ t: 'Найти место в коде, где это делается' }, { t: 'Внести изменение и обновить тесты' }, { t: 'Запустить тесты и показать diff' }] });
        C.changed(t); return;
      }
      startWork(t);
    });
    return t;
  };
  function startWork(t) {
    t.items.push({ k: 'agent', md: 'Смотрю структуру проекта **' + K.esc(t.ws) + '**.' }); C.changed(t);
    later(800, function () {
      C.liveCmd(t, 'git status --short && ls src', ['src/: auth  routes  settings  ui'], 0, function () {
        t.items.push({ k: 'approval', kind: 'cmd', cmd: 'npm test', cwd: C.wsOf(t.ws).path, why: 'Проверить, что всё работает до изменений', state: 'pending' });
        C.changed(t);
      });
    });
  }
  C.acceptPlan = function (t, it) {
    it.state = 'go'; C.changed(t);
    later(600, function () { it.steps[0].done = true; C.changed(t); startWork(t); });
  };

  /* ---------- Shared bits ---------- */
  function lampFor(t) {
    if (t.state === 'err') return 'err';
    if (t.state === 'done') return 'ok';
    return C.pending(t) ? 'info' : 'busy';
  }
  function statusText(t) {
    if (t.state === 'err') return 'Остановлена с ошибкой';
    if (t.state === 'done') { var s = C.sum(t.diff); return 'Готово' + (t.diff ? ' · +' + s[0] + ' −' + s[1] : ''); }
    var p = C.pending(t);
    if (p) return p.k === 'ask' ? 'Ждёт вашего ответа' : (p.k === 'plan' ? 'Ждёт согласия с планом' : 'Ждёт разрешения');
    return 'Выполняется · ' + K.ago(t.t).replace(/ назад$/, '');
  }
  function ph(title, glyph, color) {
    return K.h('div', 'part ph', K.tile(glyph, color, 29) + '<b>' + title + '</b>Этот элемент задачи пока не показывается на ' + K.dev + ' — он сохранён в задаче.');
  }
  function plusMinus(a, d) { return '<span class="cx-pm"><i class="a">+' + a + '</i> <i class="d">−' + d + '</i></span>'; }
  function badge(k) { return '<span class="cx-k ' + k + '">' + k + '</span>'; }
  function splitPath(p) { var i = p.lastIndexOf('/'); return i < 0 ? ['', p] : [p.slice(0, i + 1), p.slice(i + 1)]; }

  /* ---------- Root: Codex ---------- */
  /* the first visit with a device check (presets that still have it), then the old list */
  function legacyScreen() {
    var s = K.screen('Codex');
    var filter = 0;
    s.right = { icon: K.barGlyph('compose'), action: function () { if (C.verified) newTask(s); } };
    function draw() {
      var keep = s.scroll.scrollTop;
      s.body.innerHTML = '';
      if (!C.verified) return setup();
      if (C.on('codex.connections')) {
        var gh = K.group(s.body, null);
        var cur = C.hosts.filter(function (h) { return h.id === C.where; })[0];
        var env = C.envs.filter(function (e) { return e.id === C.where; })[0];
        K.cell(gh, { icon: K.tile(env ? 'cloud' : 'devices', env ? 'blue' : 'dark'), titleHTML: K.esc(cur ? cur.name : 'Облако · ' + env.name), sub: '<span class="lamp ' + (env || cur.online ? 'ok' : '') + '"></span>' + (env ? env.repo : (cur.online ? 'Подключён · ' + cur.via : 'Не в сети')), action: function () { s.nav.push(connections()); } }).classList.add('cx-host');
      }
      var segs = ['Активные', 'Готовые']; if (C.on('codex.archive')) segs.push('Архив');
      if (filter >= segs.length) filter = 0;
      var w = K.h('div', 'seg-wrap'); w.appendChild(K.seg(segs, filter, function (i) { filter = i; draw(); }, true)); s.body.appendChild(w);
      var list = C.tasks.filter(function (t) {
        if (t.archived) return filter === 2;
        if (filter === 2) return false;
        return filter === 0 ? t.state === 'run' : t.state !== 'run';
      });
      /* one section per project (working directory), as the projects list orders them;
         inside a project the tasks that wait for you come first, then the newest */
      var order = C.workspaces.map(function (w) { return w.name; });
      list.forEach(function (t) { if (order.indexOf(t.ws) < 0) order.push(t.ws); });
      order.forEach(function (ws) {
        var arr = list.filter(function (t) { return t.ws === ws; });
        if (!arr.length) return;
        arr.sort(function (a, b) { return (C.pending(b) ? 1 : 0) - (C.pending(a) ? 1 : 0) || b.t - a.t; });
        var need = filter === 0 ? arr.filter(function (t) { return C.pending(t); }).length : 0;
        var g = K.group(s.body, ws, null, need ? '<span class="cx-need">ждут вас: ' + need + '</span>' : K.esc(C.wsOf(ws).name === ws ? C.wsOf(ws).path : ''));
        arr.forEach(function (t) { taskRow(g, t); });
      });
      if (!list.length) s.body.appendChild(K.h('div', 'empty', filter === 0 ? '<b>Нет активных задач</b>Нажмите ✎, чтобы поручить Codex работу в проекте.' : (filter === 1 ? '<b>Пока ничего не завершено</b>' : '<b>Архив пуст</b>Смахните задачу влево, чтобы убрать её сюда.')));
      if (C.on('codex.approval-policy')) {
        var gs = K.group(s.body, null);
        K.cell(gs, { icon: K.tile('gear', 'gray'), title: 'Настройки Codex', action: function () { s.nav.push(settings()); } });
      }
      s.body.appendChild(K.h('div', 'note', 'Codex работает ' + (C.on('codex.cloud') ? 'на вашем компьютере или в облаке' : 'там, где его запустил ваш аккаунт') + '. ' + K.dev + ' показывает ход работы и останавливает задачу только там, где нужно ваше решение.'));
      s.scroll.scrollTop = keep;
    }
    function taskRow(g, t) {
      var s2 = C.sum(t.diff), p = C.pending(t);
      var c = K.cell(g, { titleHTML: '<span class="lamp ' + lampFor(t) + '"></span>' + K.esc(t.title), sub: (p ? '<b class="cx-need">' + statusText(t) + '</b>' : (t.state === 'run' ? 'выполняется' : (t.state === 'err' ? 'остановлена с ошибкой · ' : '') + K.ago(t.t))), value: t.diff ? plusMinus(s2[0], s2[1]) : null, action: function () { s.nav.push(S.codexTask(t.id)); } });
      c.classList.add('cx-row');
      if (C.on('codex.archive') && !t.archived) K.swipeDelete(c, 'В архив', function () { t.archived = true; K.hud('В архиве'); draw(); S.renderDrawer(); });
      if (C.on('codex.rename')) K.hold(c, function () { taskMenu(t, s, draw); });
    }
    function setup() {
      var b = s.body;
      var box = K.h('div', 'cx-setup', K.tile('shield', 'dark', 57) + '<h2>Проверка ' + K.dev + ' для Codex</h2><p>Codex запускает команды и меняет файлы в ваших проектах. Один раз подтвердим, что этот ' + K.dev + ' принадлежит вашему аккаунту. Ключ устройства хранится в связке ключей ' + K.dev + ' и никуда не передаётся.</p>');
      b.appendChild(box);
      var g = K.group(b, null);
      var steps = ['Создаю ключ устройства', 'Подписываю запрос аккаунта', 'Аккаунт подтвердил ' + K.dev + ''];
      var cells = steps.map(function (x) { var c = K.cell(g, { titleHTML: '<span class="lamp"></span>' + x }); c.classList.add('noarrow'); return c; });
      var r = K.h('div', 'btn-row', '<div class="button green">Проверить ' + K.dev + '</div>'); b.appendChild(r);
      var busy = false;
      K.tap(r.firstChild, function () {
        if (busy) return; busy = true; K.disable(r.firstChild, true);
        var i = 0;
        (function next() {
          if (i > 0) cells[i - 1].querySelector('.lamp').className = 'lamp ok';
          if (i === steps.length) { C.verified = true; try { localStorage.setItem('rc-cx-verified', '1'); } catch (e) {} setTimeout(function () { K.hud(K.dev + ' подтверждён'); if (S.onCodexVerified) S.onCodexVerified(); else if (s.nav) { var hm = home(); hm.left = s.left; s.nav.replace(hm); } else draw(); }, 400); return; }
          cells[i].querySelector('.lamp').className = 'lamp busy';
          i++; setTimeout(next, 900);
        })();
      });
      b.appendChild(K.h('div', 'note', 'Если проверка не пройдёт, раздел Codex останется закрытым, а обычные чаты продолжат работать.'));
    }
    C.listen(s.el, function () { if (!s.nav || s.nav.top() === s) draw(); });
    draw();
    s.onReturn = draw;
    return s;
  };

  function taskMenu(t, scr, redraw) {
    var b = [];
    if (C.on('codex.rename')) b.push({ title: 'Переименовать', action: function () { K.alert({ title: 'Название задачи', field: { value: t.title }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Сохранить', action: function (v) { if (v) { t.title = v; C.changed(t); if (redraw) redraw(); } } }] }); } });
    if (C.on('codex.fork')) b.push({ title: 'Ответвить', action: function () {
      var f = tsk({ id: 'x' + (+new Date()), title: t.title + ' (ветка)', ws: t.ws, host: t.host, state: 'done', t: Date.now(), diff: t.diff, items: t.items.filter(function (it) { return it.k === 'user' || it.k === 'agent' || it.k === 'files'; }).concat([{ k: 'agent', md: 'Это ответвление. Исходная задача не изменится — опишите другой подход.' }]) });
      C.tasks.unshift(f); C.changed(f); K.hud('Ответвлено'); scr.nav.push(S.codexTask(f.id));
    } });
    if (C.on('codex.files')) b.push({ title: 'Файлы проекта', action: function () { scr.nav.push(files(C.wsOf(t.ws), '')); } });
    if (C.on('codex.archive')) b.push({ title: t.archived ? 'Вернуть из архива' : 'В архив', action: function () { t.archived = !t.archived; K.hud(t.archived ? 'В архиве' : 'Возвращено'); C.changed(t); if (redraw) redraw(); } });
    K.sheet({ title: t.title, buttons: b });
  }

  /* ---------- Task transcript ---------- */
  S.codexTask = function (id) {
    var t = C.task(id);
    var s = { title: t.title, backTitle: 'Задача' };
    var el = s.el = K.h('div', 'chat linen cx-task');
    el.style.position = 'absolute';
    var banner = K.h('div', 'banner hidden');
    var scroll = K.h('div', 'scroll'), inner = K.h('div', 'inner');
    scroll.appendChild(inner); el.appendChild(scroll); el.appendChild(banner);
    var comp = composer();
    el.appendChild(comp.el);
    var tv = K.h('div', 'tv-inner cx-tv');
    s.titleView = tv;
    if (C.on('codex.rename')) s.right = { icon: K.barGlyph('more'), action: function () { taskMenu(t, s, function () { title(); draw(); }); } };
    function title() { tv.innerHTML = '<span class="tt">' + K.esc(t.title) + '</span><span class="st"><span class="lamp ' + lampFor(t) + '"></span>' + statusText(t) + '</span>'; }
    var drop = null;
    function draw() {
      var atEnd = scroll.scrollTop + scroll.clientHeight >= scroll.scrollHeight - 30;
      inner.innerHTML = '';
      if (t.goal && C.on('codex.goals')) {
        var gl = K.h('div', 'cx-goal', '<div class="gt"><b>Цель:</b> ' + K.esc(t.goal.text) + '<span>бюджет ' + Math.round(t.goal.used * 100) + ' %</span></div>');
        var pr = K.progress(); pr.set(t.goal.used); gl.appendChild(pr); inner.appendChild(gl);
      }
      if (t.diff) {
        var sm = C.sum(t.diff);
        var strip = K.h('div', 'cx-strip', K.glyph('branch', 16, '#3c6f57') + '<b>Изменения</b> · ' + t.diff.length + ' ' + plural(t.diff.length, 'файл', 'файла', 'файлов') + plusMinus(sm[0], sm[1]) + K.chev());
        K.tap(strip, function () { s.nav.push(S.codexDiff(t)); });
        inner.appendChild(strip);
      }
      t.items.forEach(function (it) { var n = item(it); if (n) inner.appendChild(n); });
      if (t.state === 'run' && !C.pending(t) && !runningCmd()) inner.appendChild(K.h('div', 'cx-working', '<span class="spinner small">' + K.spinnerSVG('#5f6f67') + '</span>Codex работает…'));
      if (t.state !== 'run' && C.on('codex.feedback')) inner.appendChild(feedback());
      title(); comp.refresh();
      if (atEnd) scroll.scrollTop = scroll.scrollHeight;
    }
    function stopCmd(it) { it.stopped = true; it.state = 'done'; it.exit = 130; it.sec = Math.round((Date.now() - it.started) / 100) / 10; t.items.push({ k: 'agent', md: 'Команда остановлена по вашему запросу. Что сделать дальше?' }); t.state = 'done'; C.changed(t); }
    function runningCmd() { for (var i = 0; i < t.items.length; i++) if (t.items[i].k === 'cmd' && t.items[i].state === 'run') return t.items[i]; return null; }
    function wrap(cls, html) { var w = K.h('div', 'msg asst cx-item ' + (cls || '')); if (html != null) w.innerHTML = html; return w; }
    function item(it) {
      if (it.k === 'user') {
        var u = K.h('div', 'msg user');
        u.innerHTML = (it.att ? '<div class="cx-att">' + K.glyph('photo', 14, '#fff') + ' ' + K.esc(it.att) + '</div>' : '') + '<div class="bubble">' + K.esc(it.text) + '</div>';
        return u;
      }
      if (it.k === 'agent') { var a = wrap('', '<div class="card"><div class="who">' + K.glyph('terminal', 16, '#3c6f57', ' style="float:left;margin-right:6px"') + 'Codex</div><div class="md">' + S.md(it.md) + '</div></div>'); return a; }
      if (it.k === 'gap') return K.h('div', 'cx-gap', '<span class="lamp ok"></span>Связь восстановлена · загружено ' + it.n + ' ' + plural(it.n, 'событие', 'события', 'событий'));
      if (it.k === 'cmd') return cmdCard(it);
      if (it.k === 'files') return filesCard(it);
      if (it.k === 'approval') return approvalCard(it);
      if (it.k === 'ask') return askCard(it);
      if (it.k === 'plan') return C.on('codex.plan') ? planCard(it) : wrap('', '').appendChild(ph('План работы', 'sliders', 'green')).parentNode;
      if (it.k === 'mcp') return C.on('codex.mcp') ? mcpCard(it) : wrap('', '').appendChild(ph('Вызов инструмента', 'apps', 'purple')).parentNode;
      if (it.k === 'review') return C.on('codex.review') ? reviewCard(it) : wrap('', '').appendChild(ph('Ревью изменений', 'edit', 'orange')).parentNode;
      if (it.k === 'sub') return C.on('codex.subagents') ? subCard(it) : wrap('', '').appendChild(ph('Подагенты', 'person', 'teal')).parentNode;
      if (it.k === 'rich') return C.on('codex.rich-output') ? richCard(it) : wrap('', '').appendChild(ph('График', 'chart', 'teal')).parentNode;
      if (it.k === 'hook') return C.on('codex.hooks') ? K.h('div', 'cx-hook' + (it.ok ? '' : ' bad'), '<span class="lamp ' + (it.ok ? 'ok' : 'err') + '"></span>hook ' + K.esc(it.name) + ' · ' + (it.ok ? 'прошёл' : K.esc(it.note || 'остановил')) + ' · ' + String(it.sec).replace('.', ',') + ' с') : null;
      return null;
    }
    function cmdCard(it) {
      var run = it.state === 'run';
      var head = run ? '<span class="lamp busy"></span>выполняется<span class="cc stop">Стоп</span>' : '<span class="lamp ' + (it.exit === 0 ? 'ok' : 'err') + '"></span>код ' + it.exit + ' · ' + String(it.sec).replace('.', ',') + ' с' + (it.stopped ? ' · остановлено' : '');
      var tail = it.out.slice(-4);
      var w = wrap('', '<div class="code cx-term"><div class="ch">Терминал<span class="cst">' + head + '</span></div><pre><span class="pr">$ </span>' + K.esc(it.cmd) + (tail.length ? '\n' + K.esc(tail.join('\n')) : '') + (it.out.length > 4 ? '\n<span class="more">… ещё ' + (it.out.length - 4) + ' стр.</span>' : '') + '</pre></div>');
      var stop = w.querySelector('.stop');
      if (stop) K.tap(stop, function () { stopCmd(it); }, { instant: true });
      K.tap(w.querySelector('pre'), function () { s.nav.push(output(it)); });
      return w;
    }
    function filesCard(it) {
      var sm = C.sum(it.files);
      var w = wrap('', '<div class="cx-files"><div class="fh">Изменено ' + it.files.length + ' ' + plural(it.files.length, 'файл', 'файла', 'файлов') + plusMinus(sm[0], sm[1]) + '</div></div>');
      var box = w.firstChild;
      it.files.forEach(function (f) {
        var sp = splitPath(f.p);
        var r = K.h('div', 'fr', badge(f.k) + '<span class="fp"><small>' + K.esc(sp[0]) + '</small>' + K.esc(sp[1]) + '</span>' + plusMinus(f.a, f.d));
        K.tap(r, function () { s.nav.push(S.codexFile(t, f)); });
        box.appendChild(r);
      });
      return w;
    }
    function approvalCard(it) {
      var net = it.kind === 'net', mcp = it.kind === 'mcp';
      var head = net ? 'Codex просит доступ в сеть' : (mcp ? 'Codex хочет вызвать инструмент' : 'Codex ждёт разрешения');
      var body = '<div class="ah"><span class="lamp ' + (it.state === 'pending' ? 'info' : (it.state === 'denied' ? 'err' : 'ok')) + '"></span>' + head + '</div>';
      if (net) body += '<div class="aw">' + (C.on('codex.network-approval') ? K.tile('globe', 'blue', 29) : '') + '<b>' + K.esc(it.domain) + '</b><small>' + K.esc(it.why) + '</small></div>';
      else body += '<div class="aw"><small>' + K.esc(it.why) + (it.cwd ? ' · в ' + K.esc(it.cwd) : '') + '</small></div>';
      body += '<pre>$ ' + K.esc(it.cmd) + '</pre>';
      if (it.state === 'pending') body += '<div class="ab"><div class="button small">Отклонить</div><div class="button small green">' + (net && C.on('codex.network-approval') ? 'Разрешить…' : 'Разрешить') + '</div></div>';
      else body += '<div class="ar">' + (it.state === 'denied' ? 'Отклонено' : (it.always ? 'Разрешено всегда для ' + K.esc(it.domain) : 'Разрешено')) + '</div>';
      var w = wrap('', '<div class="cx-approve' + (it.state === 'pending' ? ' pending' : '') + '">' + body + '</div>');
      if (it.state === 'pending') {
        var bs = w.querySelectorAll('.ab .button');
        K.tap(bs[0], function () { it.state = 'denied'; C.changed(t); C.afterDeny(t, it); });
        K.tap(bs[1], function () {
          function ok(always) { it.state = 'ok'; it.always = always; C.changed(t); C.afterApproval(t, it); }
          if (net && C.on('codex.network-approval')) K.sheet({ title: 'Доступ к ' + it.domain + ' для этой задачи', buttons: [{ title: 'Только сейчас', action: function () { ok(false); } }, { title: 'Всегда для ' + it.domain, action: function () { ok(true); } }] });
          else ok(false);
        });
      }
      return w;
    }
    function askCard(it) {
      var sel = it.sel != null ? it.sel : -1;
      var w = wrap('', '');
      var html = '<div class="clarify' + (it.state !== 'pending' ? ' answered' : '') + '"><div class="cq">' + K.esc(it.q) + '<small>Codex спрашивает</small></div>';
      it.opts.forEach(function (o, i) { html += '<div class="opt' + (i === sel ? ' checked' : '') + '">' + K.esc(o) + '<span class="check"></span></div>'; });
      if (it.state === 'pending') html += '<div class="own"><input type="text" placeholder="Свой ответ"></div><div class="cf"><div class="button small green" style="display:inline-block;padding:0 18px">Ответить</div></div>';
      else html += '<div class="cf" style="text-align:left;font-size:13px;color:#5f6f67">Ваш ответ: <b>' + K.esc(it.answer) + '</b></div>';
      w.innerHTML = html + '</div>';
      if (it.state !== 'pending') return w;
      var opts = w.querySelectorAll('.opt'), inp = w.querySelector('input'), go = w.querySelector('.cf .button');
      function upd() { K.disable(go, sel < 0 && !inp.value.trim()); }
      Array.prototype.forEach.call(opts, function (o, i) { K.tap(o, function () { sel = i; it.sel = i; inp.value = ''; Array.prototype.forEach.call(opts, function (x, k) { K.cls(x, 'checked', k === i); }); upd(); }, { instant: true }); });
      inp.addEventListener('input', function () { if (inp.value) { sel = -1; it.sel = null; Array.prototype.forEach.call(opts, function (x) { x.classList.remove('checked'); }); } upd(); }, false);
      K.tap(go, function () { if (go._disabled) return; it.answer = inp.value.trim() || it.opts[sel]; it.state = 'done'; C.changed(t); C.afterAnswer(t, it, it.answer); });
      upd();
      return w;
    }
    function planCard(it) {
      var html = '<div class="cx-plan"><div class="ph2">' + K.glyph('sliders', 16, '#3c6f57') + ' План' + (it.state === 'pending' ? '<span>ждёт согласия</span>' : '') + '</div>';
      it.steps.forEach(function (st, i) { html += '<div class="ps' + (st.done ? ' done' : '') + '"><span class="n">' + (st.done ? '✓' : i + 1) + '</span>' + K.esc(st.t) + '</div>'; });
      if (it.state === 'pending') html += '<div class="ab"><div class="button small">Изменить</div><div class="button small green">Выполнить план</div></div>';
      var w = wrap('', html + '</div>');
      if (it.state === 'pending') {
        var bs = w.querySelectorAll('.ab .button');
        K.tap(bs[0], function () { comp.focus('План: '); });
        K.tap(bs[1], function () { C.acceptPlan(t, it); });
      }
      return w;
    }
    function mcpCard(it) {
      return wrap('', '<div class="cx-mcp">' + K.tile('apps', 'purple', 29) + '<div class="mt"><b>' + K.esc(it.server) + '</b> · ' + K.esc(it.tool) + '</div><div class="ma">' + K.esc(it.args) + '</div><div class="mr"><span class="lamp ok"></span>' + K.esc(it.result) + '</div></div>');
    }
    function reviewCard(it) {
      var w = wrap('', '<div class="cx-strip review">' + K.glyph('edit', 16, '#8a6a00') + '<b>Ревью</b> · ' + it.n + ' ' + plural(it.n, 'замечание', 'замечания', 'замечаний') + K.chev() + '</div>');
      K.tap(w.firstChild, function () { s.nav.push(S.codexDiff(t)); });
      return w;
    }
    function subCard(it) {
      var html = '<div class="cx-files"><div class="fh">Подагенты · ' + it.agents.length + '</div>';
      it.agents.forEach(function (a) { html += '<div class="fr"><span class="lamp ' + (a.state === 'done' ? 'ok' : 'busy') + '"></span><span class="fp">' + K.esc(a.name) + '</span><span class="cx-pm"><i>' + K.esc(a.note) + '</i></span></div>'; });
      return wrap('', html + '</div>');
    }
    function richCard(it) {
      var max = 0; it.bars.forEach(function (b) { max = Math.max(max, b[1]); });
      var html = '<div class="cx-rich"><div class="rt">' + K.esc(it.title) + '</div>';
      it.bars.forEach(function (b) { html += '<div class="rb"><span>' + K.esc(b[0]) + '</span><i style="width:' + Math.round(b[1] / max * 190) + 'px"></i><b>' + String(b[1]).replace('.', ',') + '</b></div>'; });
      return wrap('', html + '</div>');
    }
    function feedback() {
      var f = K.h('div', 'cx-fb', 'Как результат?<span class="up">' + K.glyph('thumb', 18, '#5f6f67') + '</span><span class="down">' + K.glyph('thumb', 18, '#5f6f67', ' style="-webkit-transform:scaleY(-1)"') + '</span>');
      K.tap(f.querySelector('.up'), function () { K.hud('Спасибо'); }, { instant: true });
      K.tap(f.querySelector('.down'), function () { reportProblem(); }, { instant: true });
      return f;
    }
    function composer() {
      var c = { el: K.h('div', 'composer') };
      var row = K.h('div', 'row');
      var plus = K.h('div', 'plus', K.glyph('plus', 18, '#4b5d55'));
      var wrapF = K.h('div', 'fieldwrap');
      var ta = document.createElement('textarea'); ta.placeholder = 'Сообщение для Codex'; ta.rows = 1;
      var mic = K.h('div', 'mic', K.glyph('mic', 20, '#6b7a72'));
      var send = K.h('div', 'send', 'Отпр.');
      wrapF.appendChild(ta); wrapF.appendChild(mic); row.appendChild(plus); row.appendChild(wrapF); row.appendChild(send); c.el.appendChild(row);
      var hasPlus = C.on('codex.attachments'), hasMic = C.on('codex.voice');
      K.cls(c.el, 'has-plus', hasPlus); K.cls(plus, 'hidden', !hasPlus);
      K.cls(c.el, 'has-mic', hasMic); K.cls(mic, 'hidden', !hasMic);
      if (hasPlus || hasMic) ta.placeholder = 'Сообщение';
      function fit() { ta.style.height = '30px'; var h = Math.min(118, Math.max(30, ta.scrollHeight)); ta.style.height = h + 'px'; scroll.style.bottom = c.el.offsetHeight + 'px'; }
      ta.addEventListener('input', function () { fit(); c.refresh(); }, false);
      c.refresh = function () {
        var txt = !!ta.value.trim(), rc = runningCmd();
        send.className = 'send';
        if (!txt && rc) { send.classList.add('stop'); send.innerHTML = K.glyph('stop', 14, '#fff'); }
        else { send.textContent = 'Отпр.'; K.disable(send, !txt); }
      };
      c.focus = function (pre) { ta.value = pre || ''; fit(); c.refresh(); ta.focus(); };
      K.tap(send, function () {
        var rc = runningCmd();
        if (!ta.value.trim() && rc) { stopCmd(rc); return; }
        if (!ta.value.trim()) return;
        var v = ta.value.trim(); ta.value = ''; fit(); C.reply(t, v);
      }, { instant: true });
      K.tap(plus, function () {
        K.actGrid({ items: [
          { icon: K.tile('photo', 'orange', 57), title: 'Фото', action: function () { S.photoPicker(function () { attach('Снимок экрана.png'); }); } },
          { icon: K.tile('camera', 'graphite', 57), title: 'Камера', action: function () { S.cameraSim(function () { attach('Фото.jpg'); }); } }
        ] });
      }, { instant: true });
      K.tap(mic, function () {
        var h = K.hud('Говорите…', 'busy');
        setTimeout(function () { h.done('Распознано'); c.focus('Добавь ещё проверку пустого токена'); }, 1600);
      }, { instant: true });
      function attach(name) { t.items.push({ k: 'user', text: 'Посмотри на снимок — так выглядит ошибка.', att: name }); C.changed(t); }
      setTimeout(fit, 0);
      return c;
    }
    function updateBanner(state) {
      K.cls(banner, 'hidden', !state); K.cls(el, 'has-banner', !!state);
      if (state) { banner.className = 'banner warn'; banner.innerHTML = '<span class="lamp busy"></span>Связь с компьютером потеряна. Задача продолжает работу — переподключаюсь…'; }
    }
    function maybeDrop() {
      if (!M.scenario.codexDrop || t.state !== 'run' || drop) return;
      drop = setTimeout(function () {
        if (!K.inDoc(el)) return;
        updateBanner(true);
        setTimeout(function () { updateBanner(false); t.items.push({ k: 'gap', n: 3 }); t.items.push({ k: 'agent', md: 'Пока связи не было, я закончил анализ — продолжаю с того же места.' }); C.changed(t); }, 3500);
      }, 1500);
    }
    s.onShow = function () {
      title(); draw(); scroll.scrollTop = scroll.scrollHeight; maybeDrop();
      if (t.live && !t.started) { t.started = true; setTimeout(function () { runDeps(t); }, 600); }
    };
    s.onReturn = draw;
    C.listen(el, function (x) { if (x === t) draw(); });
    draw();
    return s;
  };

  function plural(n, a, b, c) { var m = n % 10, h = n % 100; if (m === 1 && h !== 11) return a; if (m >= 2 && m <= 4 && (h < 12 || h > 14)) return b; return c; }

  /* ---------- Command output ---------- */
  function output(it) {
    var s = K.screen('Вывод', { cls: 'cx-out' });
    function draw() { s.body.innerHTML = '<pre><span class="pr">$ </span>' + K.esc(it.cmd) + '\n' + K.esc(it.out.join('\n')) + '\n\n<span class="ex">' + (it.state === 'run' ? '● выполняется…' : 'код завершения ' + it.exit) + '</span></pre>'; }
    draw();
    s.right = { title: 'Копир.', action: function () { K.hud('Скопировано'); } };
    var iv = setInterval(function () { if (!K.inDoc(s.el)) { clearInterval(iv); return; } draw(); }, 700);
    return s;
  }

  /* ---------- Diff ---------- */
  S.codexDiff = function (t) {
    var s = K.screen('Изменения');
    function draw() {
      s.body.innerHTML = '';
      var sm = C.sum(t.diff);
      var g = K.group(s.body, t.diff.length + ' ' + plural(t.diff.length, 'файл', 'файла', 'файлов'), null, '+' + sm[0] + ' −' + sm[1]);
      t.diff.forEach(function (f) {
        var sp = splitPath(f.p);
        var c = K.cell(g, { titleHTML: badge(f.k) + K.esc(sp[1]) + (f.review && f.reviewed && C.on('codex.review') ? ' <span class="cx-rv">' + f.review.length + '</span>' : ''), sub: K.esc(sp[0] || '/'), value: plusMinus(f.a, f.d), action: function () { s.nav.push(S.codexFile(t, f)); } });
        c.classList.add('cx-row');
      });
      var ws = C.wsOf(t.ws);
      s.body.appendChild(K.h('div', 'note', 'Изменения лежат в ' + K.esc(ws.path) + (C.on('codex.worktree') ? ' · ветка codex/' + t.id : '') + '. Отправка в репозиторий — на компьютере.'));
    }
    if (C.on('codex.review')) s.right = { title: 'Ревью', action: function () {
      var h = K.hud('Codex проверяет…', 'busy');
      setTimeout(function () { var n = 0; t.diff.forEach(function (f) { if (f.review) { f.reviewed = true; n += f.review.length; } }); h.done(n ? 'Замечаний: ' + n : 'Замечаний нет'); draw(); }, 1600);
    } };
    t.diff.forEach(function (f) { if (t.items.some(function (i) { return i.k === 'review'; })) f.reviewed = true; });
    draw();
    s.onReturn = draw;
    return s;
  };
  S.codexFile = function (t, f) {
    var sp = splitPath(f.p);
    var s = K.screen(sp[1], { cls: 'paper cx-diff' });
    var idx = t.diff ? t.diff.indexOf(f) : -1;
    if (t.diff && idx >= 0 && idx < t.diff.length - 1) s.right = { title: 'Далее', action: function () { s.nav.replace(S.codexFile(t, t.diff[idx + 1])); } };
    var html = '<div class="dfh">' + badge(f.k) + '<span>' + K.esc(f.p) + '</span>' + plusMinus(f.a, f.d) + '</div>';
    f.hunks.forEach(function (h) {
      var o = h.o, n = h.n;
      html += '<div class="hk">@@ ' + K.esc(h.h) + '</div>';
      h.lines.forEach(function (l, i) {
        var k = l.charAt(0), txt = l.slice(1), cls = k === '+' ? 'add' : (k === '-' ? 'del' : 'ctx');
        var on = k === '+' ? '' : o++, nn = k === '-' ? '' : n++;
        html += '<div class="dl ' + cls + '"><span class="no">' + on + '</span><span class="no">' + nn + '</span><span class="sg">' + (k === ' ' ? '' : (k === '-' ? '−' : '+')) + '</span><code>' + (K.esc(txt) || ' ') + '</code></div>';
        if (f.review && f.reviewed && C.on('codex.review') && h === f.hunks[0]) f.review.forEach(function (r) { if (r.after === i) html += '<div class="cx-note"><b>Codex · ревью</b>' + K.esc(r.text) + '<div class="button small">Исправить</div></div>'; });
      });
    });
    s.body.innerHTML = html;
    Array.prototype.forEach.call(s.body.querySelectorAll('.cx-note .button'), function (b) { K.tap(b, function () { K.hud('Отправлено в задачу'); C.reply(t, 'Исправь замечание ревью в ' + f.p + '.'); }); });
    return s;
  };

  /* ---------- New task ---------- */
  function newTask(root) {
    var o = { ws: C.workspaces[0].name, plan: C.prefs.plan, att: null, goal: null, branch: 0 };
    var e = K.screen('Новая задача');
    var nav = new K.Nav();
    function draw() {
      var keepTa = e.body.querySelector('textarea'); var txt = keepTa ? keepTa.value : '';
      e.body.innerHTML = '';
      var g = K.group(e.body, null);
      var ws = C.wsOf(o.ws);
      K.cell(g, { icon: K.tile('folder', 'blue'), title: 'Проект', value: K.esc(ws.name), action: function () { nav.push(workspaces(o, draw)); } });
      if (C.on('codex.cloud')) K.cell(g, { icon: K.tile(C.where.charAt(0) === 'e' ? 'cloud' : 'devices', 'dark'), title: 'Где', value: K.esc(C.hostName(C.where)), action: function () { nav.push(connections(true, draw)); } });
      if (C.on('codex.model')) K.cell(g, { icon: K.tile('brain', 'purple'), title: 'Модель', value: K.esc(C.models[C.prefs.model].name.replace('GPT-', '')) + ' · ' + ['низк.', 'средн.', 'выс.'][C.prefs.effort], action: function () { nav.push(modelScreen(draw)); } });
      if (C.on('codex.worktree')) K.cell(g, { icon: K.tile('branch', 'teal'), title: 'Ветка', value: o.branch ? K.esc(ws.branch) : 'новая', action: function (c) { K.sheet({ title: 'Где вносить изменения', buttons: [{ title: 'Новая ветка в отдельном worktree', check: !o.branch, action: function () { o.branch = 0; draw(); } }, { title: 'Текущая ветка ' + ws.branch, check: !!o.branch, action: function () { o.branch = 1; draw(); } }] }); } });
      var gp = K.group(e.body, 'Что сделать');
      var cp = K.cell(gp, { title: '', cls: 'area' }); cp.innerHTML = '';
      var ta = document.createElement('textarea'); ta.placeholder = 'Опишите задачу: что изменить, как проверить результат'; ta.value = txt; cp.appendChild(ta);
      if (C.on('codex.attachments')) K.cell(gp, { icon: K.tile('photo', 'orange'), title: o.att ? o.att : 'Добавить снимок экрана', action: function () { S.photoPicker(function () { o.att = 'Снимок экрана.png'; draw(); }); } });
      if (C.on('codex.plan')) {
        var gpl = K.group(e.body, null, 'Codex сначала предложит план и подождёт вашего согласия.');
        var pc = K.cell(gpl, { title: 'Сначала план', cls: 'has-switch' }); pc.querySelector('.t').classList.add('plain');
        pc.appendChild(K.toggle(o.plan, function (v) { o.plan = v; }));
      }
      if (C.on('codex.goals')) {
        var gg = K.group(e.body, null);
        K.cell(gg, { icon: K.tile('flag', 'red'), title: 'Цель и бюджет', value: o.goal ? K.esc(o.goal) : 'нет', action: function () { K.alert({ title: 'Цель задачи', message: 'Codex остановится, когда цель достигнута или бюджет израсходован.', field: { value: o.goal || '', placeholder: 'Например, «тесты зелёные»' }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Готово', action: function (v) { o.goal = v || null; draw(); } }] }); } });
      }
      ta.addEventListener('input', function () { K.disable(e.layer.querySelector('.nb-right .bbtn'), !ta.value.trim()); }, false);
    }
    e.left = { title: 'Отмена', action: function () { nav.dismiss(); } };
    e.right = { title: 'Запустить', style: 'done', disabled: true, action: function () {
      var ta = e.body.querySelector('textarea'), v = ta.value.trim(); if (!v) return;
      var t = C.newTask({ title: v.split(/[.\n]/)[0].slice(0, 40), text: v, ws: o.ws, plan: o.plan, att: o.att, goal: o.goal });
      nav.dismiss(); root.nav.push(S.codexTask(t.id)); S.renderDrawer();
    } };
    draw();
    nav.push(e, false); K.present(nav);
    setTimeout(function () { var ta = e.body.querySelector('textarea'); if (ta) ta.focus(); }, 450);
  }
  function workspaces(o, done) {
    var s = K.screen('Проект');
    var g = K.group(s.body, 'Недавние на ' + C.hostName(C.where));
    C.workspaces.forEach(function (w) { K.cell(g, { icon: K.tile('folder', 'blue'), title: w.name, sub: K.esc(w.path) + ' · ' + K.esc(w.branch), check: w.name === o.ws, action: function () { o.ws = w.name; done(); s.nav.pop(); }, noArrow: true }); });
    var g2 = K.group(s.body, null);
    K.cell(g2, { title: 'Другой каталог…', action: function () { K.alert({ title: 'Путь на компьютере', field: { value: '~/src/' }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Выбрать', action: function (v) { if (!v) return; var n = v.replace(/\/$/, '').split('/').pop(); C.workspaces.push({ id: 'w' + Date.now(), name: n, path: v, branch: 'main' }); o.ws = n; done(); s.nav.pop(); } }] }); } });
    return s;
  }
  function modelScreen(done) {
    var s = K.screen('Модель');
    function draw() {
      s.body.innerHTML = '';
      var g = K.group(s.body, null);
      C.models.forEach(function (m, i) { K.cell(g, { title: m.name, sub: m.sub, check: i === C.prefs.model, noArrow: true, action: function () { C.prefs.model = i; draw(); done(); } }); });
      s.body.appendChild(K.h('div', 'group-head', 'Глубина рассуждения'));
      var w = K.h('div', 'seg-wrap'); w.style.marginTop = '0'; w.appendChild(K.seg(['Низкая', 'Средняя', 'Высокая'], C.prefs.effort, function (i) { C.prefs.effort = i; done(); }, true)); s.body.appendChild(w);
      var g2 = K.group(s.body, null, 'Быстрый режим отвечает раньше и расходует лимит быстрее.');
      var c = K.cell(g2, { title: 'Быстрый режим', cls: 'has-switch' }); c.querySelector('.t').classList.add('plain');
      c.appendChild(K.toggle(C.prefs.fast, function (v) { C.prefs.fast = v; done(); }));
    }
    draw();
    return s;
  }

  /* =================== Codex in the app's own design (docs/codex-ui.md) ===================
     The structure of the native section: Mail's mailboxes at the root (what needs you,
     what runs, the computer's projects, automations, tasks outside projects, all tasks,
     the archive), a Mail inbox for every list, Settings › Wi-Fi for where tasks run, the
     Wi-Fi network card for a computer, Setup Assistant for pairing, Mail compose for a new
     task. Lists are split by project; inside one project, by status. iPhone draws the
     native screens; the iPad master column draws the same structure in the sidebar's
     material (S.codexSide). */
  function stripMd(s) { return String(s || '').replace(/\*\*|`/g, '').replace(/\s+/g, ' ').trim(); }
  C.state = function (t) {
    if (t.state === 'err') return 'failed';
    if (t.state === 'run' && !t.archived) return C.pending(t) ? 'attention' : 'running';
    return 'idle';
  };
  /* the line under a task's title: what waits for you, or the latest message */
  C.event = function (t) {
    var p = t.state === 'run' ? C.pending(t) : null;
    if (p) return p.k === 'ask' ? 'Ждёт вашего ответа: ' + (p.q || '') : p.k === 'plan' ? 'Ждёт согласия с планом' : 'Ждёт разрешения: ' + (p.cmd || p.target || '');
    for (var i = t.items.length - 1; i >= 0; i--) { var it = t.items[i]; if (it.k === 'agent' && it.md) return stripMd(it.md); if (it.k === 'user' && it.text) return stripMd(it.text); }
    return '';
  };
  C.project = function (t) { for (var i = 0; i < C.workspaces.length; i++) if (C.workspaces[i].name === t.ws) return C.workspaces[i]; return null; };
  C.host = function () { return C.hosts.filter(function (h) { return h.id === C.where; })[0] || null; };
  C.env = function () { return C.envs.filter(function (e) { return e.id === C.where; })[0] || null; };
  function hostLine(h) { return h.type === 'ssh' ? 'SSH · ' + h.host : h.online ? 'В сети · через ChatGPT' : 'Не в сети · был ' + h.seen; }
  function whereName() { var h = C.host(), e = C.env(); return e ? 'Облако · ' + e.name : h ? h.name : 'Нет компьютера'; }
  function whereLamp() { var h = C.host(), e = C.env(); return e || (h && h.online) ? 'ok' : h ? 'warn' : ''; }
  function when(t) {
    var d = new Date(t), n = new Date();
    if (d.toDateString() === n.toDateString()) return K.clock(t);
    if (d.toDateString() === new Date(n.getTime() - 86400000).toDateString()) return 'вчера';
    if (n - d < 6 * 86400000) return ['вс', 'пн', 'вт', 'ср', 'чт', 'пт', 'сб'][d.getDay()];
    return d.getDate() + '.' + ('0' + (d.getMonth() + 1)).slice(-2);
  }
  function rank(t) { var s = C.state(t); return s === 'attention' ? 0 : s === 'running' ? 1 : 2; }
  var KIND = { waiting: 'Ждут вас', running: 'Выполняются', all: 'Все задачи', none: 'Без проекта', archive: 'Архив' };
  function keeps(kind, project, t) {
    if (kind === 'archive') return !!t.archived;
    if (t.archived) return false;
    if (kind === 'project') return C.project(t) === project;
    if (kind === 'none') return !C.project(t);
    if (kind === 'waiting') return C.state(t) === 'attention';
    if (kind === 'running') return C.state(t) === 'running';
    return true;
  }
  C.listOf = function (kind, project, q) {
    q = (q || '').toLowerCase();
    return C.tasks.filter(function (t) { return keeps(kind, project, t) && (!q || (t.title + ' ' + C.event(t)).toLowerCase().indexOf(q) >= 0); })
      .sort(function (a, b) { return b.t - a.t; });
  };
  /* Sections: inside one project as Mail does (waiting, running, today, earlier); every
     other list by project in the order of its newest task, waiting first inside it. */
  C.sectionsOf = function (kind, list) {
    var out = [];
    if (kind === 'project') {
      var mid = new Date(); mid.setHours(0, 0, 0, 0);
      var g = [[], [], [], []];
      list.forEach(function (t) { var r = rank(t); g[r < 2 ? r : (t.t >= mid.getTime() ? 2 : 3)].push(t); });
      ['Ждут вас', 'Выполняются', 'Сегодня', 'Раньше'].forEach(function (n, i) { if (g[i].length) out.push([n, g[i]]); });
      return out;
    }
    var keys = [], by = {};
    list.forEach(function (t) { var p = C.project(t), k = p ? p.name : (t.ws || 'Без проекта'); if (!by[k]) { by[k] = []; keys.push(k); } by[k].push(t); });
    keys.forEach(function (k) { out.push([k, by[k].sort(function (a, b) { return kind === 'archive' ? b.t - a.t : rank(a) - rank(b) || b.t - a.t; })]); });
    return out;
  };
  /* the root's mailboxes */
  C.mailboxes = function () {
    var live = C.tasks.filter(function (t) { return !t.archived; }).sort(function (a, b) { return b.t - a.t; });
    var m = { w: 0, r: 0, loose: 0, projects: [] }, seen = [];
    live.forEach(function (t) {
      var s = C.state(t), p = C.project(t);
      if (s === 'attention') m.w++; else if (s === 'running') m.r++;
      if (!p) { m.loose++; return; }
      if (seen.indexOf(p) >= 0) return;
      seen.push(p);
      var own = live.filter(function (x) { return C.project(x) === p; });
      m.projects.push({ p: p, n: own.length, top: own[0], w: own.filter(function (x) { return C.state(x) === 'attention'; }).length, r: own.filter(function (x) { return C.state(x) === 'running'; }).length });
    });
    m.autoOn = C.automations.filter(function (a) { return a.on; }).length;
    return m;
  };
  C.connect = function (h, done) {
    var hd = K.hud('Подключаюсь…', 'busy');
    setTimeout(function () { h.online = true; C.where = h.id; C.updated = Date.now(); hd.done('Подключено'); C.changed(); if (done) done(); }, 900);
  };
  function moreSheet(s) {
    var b = [{ title: 'Где выполнять', action: function () { S.codexWhere(); } }, { title: 'Добавить компьютер', action: function () { S.codexAddComputer(); } }];
    if (C.on('codex.approval-policy')) b.push({ title: 'Настройки Codex', action: function () { s.nav.push(settings()); } });
    var h = C.host();
    if (h && h.online && h.type !== 'ssh') b.push({ title: 'Отключиться', red: true, action: function () { h.online = false; C.changed(); } });
    K.sheet({ title: 'Codex', buttons: b });
  }
  /* bottom toolbar: [glyph] · «Обновлено в 12:04» · [⋯] */
  function bottomBar(s, glyph, action, status) {
    var tb = K.h('div', 'toolbar bottom cx-tb');
    var l = K.bbtn({ icon: K.barGlyph(glyph), action: action }), r = K.bbtn({ icon: K.barGlyph('more'), action: function () { moreSheet(s); } });
    l.classList.add('l'); r.classList.add('r');
    var st = K.h('div', 'cx-tbs');
    tb.appendChild(l); tb.appendChild(st); tb.appendChild(r);
    s.el.appendChild(tb); s.el.classList.add('has-tb');
    return function () { st.innerHTML = status(); };
  }
  /* an empty or blocked state on linen (CGXEmptyStateView) */
  function emptyState(o) {
    var e = K.h('div', 'cx-empty', (o.glyph ? '<div class="eg">' + K.glyph(o.glyph, 64, '#aab8b0') + '</div>' : '') + '<h2>' + K.esc(o.title) + '</h2>' + (o.message ? '<p>' + o.message + '</p>' : ''));
    if (o.primary) { var p = K.h('div', 'button green', K.esc(o.primary[0])); K.tap(p, o.primary[1]); e.appendChild(p); }
    if (o.secondary) { var q = K.h('div', 'button', K.esc(o.secondary[0])); K.tap(q, o.secondary[1]); e.appendChild(q); }
    return e;
  }
  /* «нет компьютера» / «не подключён»: the same states the app shows */
  function blocked(cb) {
    var h = C.host(), e = C.env();
    if (!h && !e) return emptyState({ glyph: 'devices', title: 'Подключите компьютер', message: 'Codex работает на вашем Mac или PC либо в облачном окружении. ' + K.dev + ' следит за задачами, отвечает Codex и запускает новые.', primary: ['Подключить компьютер', function () { S.codexAddComputer(); }], secondary: ['Компьютер или облако', function () { S.codexWhere(); }] });
    if (h && !h.online && !e) return emptyState({ glyph: 'devices', title: h.name, message: 'Не подключён. На компьютере должен быть открыт Codex.', primary: ['Подключиться', function () { C.connect(h, cb); }], secondary: ['Другой компьютер', function () { S.codexWhere(); }] });
    return null;
  }

  /* ---------- Codex: Mail mailboxes (iPhone) ---------- */
  function home() {
    var s = K.screen('Codex', { backTitle: 'Codex' });
    var tv = K.h('div', 'tv-inner');
    s.titleView = tv;
    K.tap(tv, function () { S.codexWhere(); }, { instant: true });
    s.right = { icon: K.barGlyph('compose'), action: function () { if (!blocked()) S.codexCompose(s); } };
    var busy = false;
    var drawBar = bottomBar(s, 'regen', function () { busy = true; drawBar(); setTimeout(function () { busy = false; C.updated = Date.now(); draw(); }, 800); },
      function () { return busy ? 'Обновляю…' : 'Обновлено в ' + K.clock(C.updated); });
    function open(kind, project) { s.nav.push(S.codexTasks(kind, project)); }
    function box(g, title, glyph, color, value, lamp, fn) {
      return K.cell(g, { icon: K.tile(glyph, color), title: title, value: (lamp ? '<span class="lamp ' + lamp + '"></span>' : '') + (value || ''), action: fn });
    }
    function draw() {
      var l = whereLamp();
      tv.innerHTML = '<span class="tt">Codex</span><span class="st">' + (l ? '<span class="lamp ' + l + '"></span>' : '') + K.esc(whereName()) + '<span class="caret">' + K.glyph('down', 10, '#fff') + '</span></span>';
      drawBar();
      var b = s.body; b.innerHTML = '';
      var e = blocked(draw);
      K.cls(s.el, 'tb-off', !!e);
      if (e) { b.appendChild(e); return; }
      var m = C.mailboxes();
      if (m.w || m.r) {
        var g0 = K.group(b, null);
        if (m.w) box(g0, 'Ждут вас', 'bell', 'blue', m.w, 'info', function () { open('waiting'); });
        if (m.r) box(g0, 'Выполняются', 'play', 'orange', m.r, 'busy', function () { open('running'); });
      }
      if (m.projects.length) {
        var gp = K.group(b, 'Проекты');
        m.projects.forEach(function (x) {
          K.cell(gp, { icon: K.tile('folder', 'teal'), title: x.p.name, sub: K.esc(x.top.title), value: (x.w || x.r ? '<span class="lamp ' + (x.w ? 'info' : 'busy') + '"></span>' : '') + x.n, action: function () { open('project', x.p); } }).classList.add('cx-mb');
        });
        if (C.workspaces.length > m.projects.length) box(gp, 'Все проекты', 'folder', 'gray', C.workspaces.length, null, function () { s.nav.push(projectsScreen()); });
      }
      var gm = K.group(b, null);
      if (!C.env()) box(gm, 'Автоматизации', 'clock', 'purple', m.autoOn ? m.autoOn + ' вкл.' : '', null, function () { s.nav.push(automationsScreen()); });
      if (m.loose) box(gm, 'Без проекта', 'folder', 'gray', m.loose, null, function () { open('none'); });
      box(gm, 'Все задачи', 'search', 'dark', '', null, function () { open('all'); });
      box(gm, 'Архив', 'archive', 'gray', '', null, function () { open('archive'); });
    }
    C.listen(s.el, function () { if (!s.nav || s.nav.top() === s) draw(); });
    s.onReturn = draw;
    draw();
    return s;
  }

  /* ---------- A Mail inbox: one list of tasks ---------- */
  S.codexTasks = function (kind, project) {
    var s = K.screen(project ? project.name : KIND[kind], { cls: 'paper cx-inbox' });
    if (kind !== 'archive') s.right = { icon: K.barGlyph('compose'), action: function () { S.codexCompose(s, project); } };
    var q = '', created = false, count = 0;
    var sb = K.h('div', 'searchbar', '<div class="sf"><span class="mag">' + K.glyph('search', 14, '#7f9188') + '</span><input type="search" placeholder="Поиск"><span class="clear">✕</span></div>');
    var inp = sb.querySelector('input');
    inp.addEventListener('input', function () { q = inp.value; K.cls(sb, 'has-text', !!q); rows(); }, false);
    K.tap(sb.querySelector('.clear'), function () { q = ''; inp.value = ''; K.cls(sb, 'has-text', false); rows(); }, { instant: true });
    var listEl = K.h('div', 'cx-list');
    s.body.appendChild(sb); s.body.appendChild(listEl);
    var drawBar = bottomBar(s, 'sliders', function () {
      K.sheet({ title: 'Сортировка', buttons: [{ title: 'По последнему обновлению', check: !created, action: function () { created = false; rows(); } }, { title: 'По созданию', check: created, action: function () { created = true; rows(); } }] });
    }, function () { return 'Обновлено в ' + K.clock(C.updated) + '<br>Задач: ' + count; });
    function rows() {
      var list = C.listOf(kind, project, q);
      if (created) list.sort(function (a, b) { return (b.id > a.id) - (b.id < a.id); });
      count = list.length;
      listEl.innerHTML = '';
      var secs = C.sectionsOf(kind, list);
      if (!secs.length) listEl.appendChild(K.h('div', 'cx-none', q ? 'Ничего не найдено.' : kind === 'archive' ? 'В архиве нет задач.' : 'Здесь нет задач.'));
      secs.forEach(function (sec) {
        listEl.appendChild(K.h('div', 'cx-lh', K.esc(sec[0]) + '<small>' + sec[1].length + '</small>'));
        sec[1].forEach(function (t) { listEl.appendChild(taskCell(t, kind)); });
      });
      drawBar();
    }
    function taskCell(t, k) {
      var st = C.state(t), sum = C.sum(t.diff), ev = C.event(t);
      var c = K.h('div', 'cx-tc ' + st + (k === 'archive' ? ' archived' : ''),
        '<span class="mk">' + (st === 'attention' ? '<i class="dot"></i>' : st === 'running' ? '<span class="lamp busy"></span>' : st === 'failed' ? '<span class="lamp err"></span>' : '') + '</span>' +
        '<div class="r1"><b>' + K.esc(t.title) + '</b><span class="tm">' + when(t.t) + '</span></div>' +
        '<div class="r2"><span class="pj">' + K.esc(t.branch || C.wsOf(t.ws).branch || '') + '</span>' + (t.diff ? '<span class="pm">' + plusMinus(sum[0], sum[1]) + '</span>' : '') + '</div>' +
        (ev ? '<div class="ev">' + K.esc(ev) + '</div>' : '') + K.chev());
      K.tap(c, function () { s.nav.push(S.codexTask(t.id)); }, { keep: true });
      return c;
    }
    C.listen(s.el, function () { if (!s.nav || s.nav.top() === s) rows(); });
    s.onReturn = rows;
    rows();
    return s;
  };
  function projectsScreen() {
    var s = K.screen('Проекты');
    var g = K.group(s.body, null);
    C.workspaces.forEach(function (w) { K.cell(g, { icon: K.tile('folder', 'teal'), title: w.name, sub: K.esc(w.path), action: function () { s.nav.push(S.codexTasks('project', w)); } }); });
    return s;
  }

  /* ---------- Automations (read only: they live on the computer) ---------- */
  function automationsScreen() {
    var s = K.screen('Автоматизации');
    [['Включены', true], ['На паузе', false]].forEach(function (x) {
      var arr = C.automations.filter(function (a) { return a.on === x[1]; });
      if (!arr.length) return;
      var g = K.group(s.body, x[0]);
      arr.forEach(function (a) { K.cell(g, { icon: K.tile('clock', x[1] ? 'purple' : 'gray'), title: a.name, sub: K.esc(a.sched + ' · ' + a.ws), action: function () { s.nav.push(automationDetail(a)); } }); });
    });
    s.body.appendChild(K.h('div', 'note', 'Автоматизации запускает ChatGPT на компьютере. Здесь их видно, а меняются они там.'));
    return s;
  }
  function automationDetail(a) {
    var s = K.screen(a.name, { backTitle: 'Назад' });
    var g = K.group(s.body, null);
    K.cell(g, { title: 'Состояние', value: a.on ? '<span class="lamp ok"></span>Включена' : 'На паузе' });
    K.cell(g, { title: 'Расписание', value: K.esc(a.sched) });
    K.cell(g, { title: 'Проект', value: K.esc(a.ws) });
    K.cell(g, { title: 'Рабочая копия', value: K.esc(a.copy) });
    K.cell(g, { title: 'Модель', value: K.esc(a.model.replace('GPT-', '')) });
    var gi = K.group(s.body, 'Задание');
    K.cell(gi, { titleHTML: K.esc(a.text), cls: 'note-cell' });
    var gr = K.group(s.body, 'Последние запуски', 'Изменить автоматизацию можно в Codex на компьютере.');
    if (!a.runs.length) K.cell(gr, { titleHTML: 'Запусков пока не было.', cls: 'note-cell' });
    a.runs.forEach(function (r) { var t = r[2] && C.task(r[2]); K.cell(gr, { titleHTML: '<span class="lamp ' + r[1] + '"></span>' + K.esc(r[0]), value: t ? K.esc(t.title) : null, action: t ? function () { s.nav.push(S.codexTask(t.id)); } : null }); });
    return s;
  }

  /* ---------- Where to run (Settings › Wi-Fi) ---------- */
  function whereScreen(close) {
    var s = K.screen('Где выполнять');
    function draw() {
      s.body.innerHTML = '';
      var g = K.group(s.body, 'Компьютеры');
      C.hosts.forEach(function (h) {
        var c = K.cell(g, { titleHTML: K.esc(h.name), sub: '<span class="lamp ' + (h.online ? 'ok' : '') + '"></span>' + K.esc(hostLine(h)), cls: 'cx-wifi' + (C.where === h.id ? ' on' : ''), noArrow: true, action: function () { pick(h); } });
        c.insertAdjacentHTML('afterbegin', '<span class="lck"></span>');
        var d = K.h('span', 'cx-detail', '<i></i>'); c.appendChild(d);
        K.tap(d, function () { s.nav.push(computerScreen(h, close)); }, { instant: true });
      });
      var o = K.cell(g, { title: 'Другой компьютер…', cls: 'cx-wifi plain-t', action: function () { s.nav.push(addComputerScreen(false, close)); } });
      o.insertAdjacentHTML('afterbegin', '<span class="lck"></span>');
      if (C.on('codex.cloud')) {
        var gc = K.group(s.body, 'Облако', 'На компьютере должен быть открыт Codex. Новые облачные окружения создаются в Codex на компьютере или на chatgpt.com.');
        var en = C.env();
        var cc = K.cell(gc, { title: 'Codex Cloud', sub: en ? K.esc(en.name + ' · ' + en.repo) : 'Задачи в облачном окружении', cls: 'cx-wifi' + (en ? ' on' : ''), noArrow: true, action: function () { if (!en) { C.where = C.envs[0].id; C.updated = Date.now(); C.changed(); close(); } else s.nav.push(envsScreen()); } });
        cc.insertAdjacentHTML('afterbegin', '<span class="lck"></span>');
        if (en) { var dd = K.h('span', 'cx-detail', '<i></i>'); cc.appendChild(dd); K.tap(dd, function () { s.nav.push(envsScreen()); }, { instant: true }); }
      }
    }
    function pick(h) {
      if (C.where === h.id && h.online) { close(); return; }
      if (!h.online) { K.alert({ title: h.name + ' не в сети', message: 'Откройте Codex на компьютере и попробуйте снова. Задачи на нём продолжатся, когда он появится в сети.', buttons: [{ title: 'OK' }] }); return; }
      C.connect(h, close);
    }
    draw();
    s.onReturn = draw;
    return s;
  }
  function envsScreen() {
    var s = K.screen('Окружения');
    function draw() {
      s.body.innerHTML = '';
      var g = K.group(s.body, null);
      C.envs.forEach(function (en) { K.cell(g, { icon: K.tile('cloud', 'blue'), title: en.name, sub: K.esc(en.repo), check: C.where === en.id, noArrow: true, action: function () { C.where = en.id; C.changed(); draw(); } }); });
    }
    draw();
    return s;
  }
  S.codexWhere = function () { var nav = S.modalScreen(whereScreen(function () { nav.dismiss(); }), 'Готово'); };

  /* ---------- A computer (the Wi-Fi network card) ---------- */
  function computerScreen(h, close) {
    var s = K.screen('Компьютер');
    function draw() {
      var b = s.body; b.innerHTML = '';
      b.appendChild(K.h('div', 'cx-devh', K.tile('devices', 'graphite', 57) + '<b>' + K.esc(h.name) + '</b><span><span class="lamp ' + (h.online ? 'ok' : '') + '"></span>' + (h.type === 'ssh' ? 'SSH' : h.online ? 'В сети · через ChatGPT' : 'Не в сети') + '</span>'));
      var g = K.group(b, null);
      if (h.type === 'ssh') {
        K.cell(g, { title: 'Имя', value: K.esc(h.name) });
        K.cell(g, { title: 'Хост', value: K.esc(h.host) });
        K.cell(g, { title: 'Логин', value: K.esc(h.user) });
        K.cell(g, { title: 'Подключение', value: 'SSH' });
      } else {
        K.cell(g, { title: 'Имя', value: K.esc(h.name), action: function () {
          K.alert({ title: 'Имя компьютера', message: 'Видно только на этом ' + K.dev + '. Пустое имя — имя самого компьютера.', field: { value: h.name }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Сохранить', action: function (v) { h.name = v || h.server || h.name; draw(); C.changed(); } }] });
        } });
        if (h.server) K.cell(g, { title: 'Имя на компьютере', value: K.esc(h.server) });
        K.cell(g, { title: 'Система', value: K.esc(h.os) });
        K.cell(g, { title: 'Codex', value: K.esc(h.ver) });
        K.cell(g, { title: 'Подключение', value: 'Через ChatGPT' });
        K.cell(g, { title: 'Последняя связь', value: K.esc(h.seen) });
        var gk = K.group(b, 'Ключ этого ' + K.dev);
        K.cell(gk, { titleHTML: 'Ключ хранит ssh-agent (OpenSSH из Cydia) и не выдаёт его наружу. После перезагрузки ' + K.dev + ' компьютер нужно подключить заново.', cls: 'note-cell' });
      }
      if (C.where !== h.id) { var gu = K.group(b, null); K.cell(gu, { title: 'Использовать этот компьютер', cls: 'link center', noArrow: true, action: function () { if (h.online) C.connect(h, function () { s.nav.pop(); }); else { C.where = h.id; C.changed(); s.nav.pop(); } } }); }
      var gf = K.group(b, null);
      K.cell(gf, { title: 'Забыть компьютер', cls: 'destructive center', noArrow: true, action: function () {
        K.sheet({ title: 'Задачи на этом компьютере останутся на нём. Чтобы снова работать с ним с ' + K.dev + ', подключите его заново.', buttons: [{ title: 'Забыть компьютер', red: true, action: function () {
          C.hosts.splice(C.hosts.indexOf(h), 1); if (C.where === h.id) C.where = C.hosts[0] ? C.hosts[0].id : null; C.changed(); s.nav.pop();
        } }] });
      } });
    }
    draw();
    return s;
  }

  /* ---------- Add a computer (Setup Assistant) ---------- */
  function stepsEl(steps, dim) {
    var w = K.h('div', 'cx-steps' + (dim ? ' dim' : ''));
    steps.forEach(function (x, i) {
      var mark = x[2] === 'busy' ? '<span class="spinner small">' + K.spinnerSVG('#6b7a72') + '</span>' : x[2] === 'done' ? '<span class="n done"></span>' : x[2] === 'fail' ? '<span class="n fail">!</span>' : '<span class="n">' + (i + 1) + '</span>';
      w.appendChild(K.h('div', 'st ' + (x[2] || 'pending'), '<span class="mk">' + mark + '</span><b>' + K.esc(x[0]) + '</b>' + (x[1] ? '<span class="dt">' + K.esc(x[1]) + '</span>' : '')));
    });
    return w;
  }
  function addComputerScreen(code, close) {
    var s = K.screen(code ? 'Ввести код' : 'Добавить компьютер', { backTitle: 'Назад' });
    var b = s.body;
    if (!code) {
      b.appendChild(emptyState({ glyph: 'devices', title: 'Подключите компьютер', message: K.dev + ' управляет Codex на вашем Mac или PC.' }));
      b.appendChild(stepsEl([['Откройте ChatGPT на компьютере', 'Войдите в тот же аккаунт ChatGPT.'], ['Настройки › Подключения › Управлять этим Mac или PC', null], ['Нажмите «Добавить»', 'Появится QR-код, под ним — код вида ABCD-EFGH.']], false));
      var bs = K.h('div', 'cx-btns', '<div class="button green">Сканировать QR-код</div><div class="button">Ввести код</div><div class="cx-pillrow"><span class="pill">Подключиться по SSH…</span></div>');
      b.appendChild(bs);
      var btn = bs.querySelectorAll('.button');
      K.tap(btn[0], function () { S.cameraSim(function () { s.nav.push(pairScreen(close)); }); });
      K.tap(btn[1], function () { s.nav.push(addComputerScreen(true, close)); });
      K.tap(bs.querySelector('.pill'), function () { ssh(function () { close(); }); }, { instant: true });
    } else {
      b.appendChild(emptyState({ title: 'Код с компьютера', message: 'Введите код, который показан под QR-кодом в Codex на компьютере.' }));
      var box = K.h('div', 'cx-code'), inp = K.h('input', 'cx-ci');
      inp.maxLength = 9; inp.setAttribute('autocapitalize', 'characters'); inp.setAttribute('autocorrect', 'off');
      var cells = [];
      for (var i = 0; i < 8; i++) { if (i === 4) box.appendChild(K.h('span', 'dash', '–')); var c = K.h('span', 'bx'); cells.push(c); box.appendChild(c); }
      box.appendChild(inp);
      b.appendChild(box);
      var val = s.prefill || '';
      function paint() {
        cells.forEach(function (c, k) { c.textContent = val.charAt(k) || ''; K.cls(c, 'cur', k === val.length); });
        var nb = s.layer && s.layer.querySelector('.nb-right .bbtn'); if (nb) K.disable(nb, val.length < 8);
      }
      inp.addEventListener('input', function () { val = inp.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8); inp.value = val; paint(); }, false);
      K.tap(box, function () { inp.focus(); }, { instant: true });
      s.right = { title: 'Далее', style: 'done', disabled: true, action: function () { if (val.length === 8) s.nav.push(pairScreen(close)); } };
      s.onShow = function () { paint(); setTimeout(function () { try { inp.focus(); } catch (e) {} }, 300); };
      s.setCode = function (v) { val = v; inp.value = v; paint(); };
    }
    return s;
  }
  function pairScreen(close) {
    var s = K.screen('Подключение', { backTitle: 'Назад' });
    var titles = [['Проверяю код', null], ['Подписываю ключ этого ' + K.dev, 'Ключ остаётся в ssh-agent.'], ['Подключаюсь к компьютеру', null]], i = 0;
    s.body.appendChild(emptyState({ glyph: 'devices', title: 'Подключение', message: 'Не закрывайте Codex на компьютере.' }));
    var holder = K.h('div', ''); s.body.appendChild(holder);
    function draw() { holder.innerHTML = ''; holder.appendChild(stepsEl(titles.map(function (x, k) { return [x[0], x[1], k < i ? 'done' : k === i ? 'busy' : 'pending']; }), true)); }
    (function step() {
      draw();
      if (i === titles.length) {
        var h = { id: 'h' + (+new Date()), name: 'Mac mini', type: 'relay', via: 'через ChatGPT', online: true, server: 'studio-mini', os: 'macOS 15.2 · arm64', ver: '0.64.0', seen: 'сейчас' };
        C.hosts.unshift(h); C.where = h.id; C.updated = Date.now();
        setTimeout(function () { K.hud('Компьютер подключён'); C.changed(); close(); }, 500);
        return;
      }
      i++; setTimeout(step, 900);
    })();
    return s;
  }
  S.codexAddComputer = function () { var nav = S.modalScreen(addComputerScreen(false, function () { nav.dismiss(); }), null, { cancel: true }); return nav; };

  /* ---------- New task (Mail compose) ---------- */
  S.codexCompose = function (root, project) {
    var o = { ws: project ? project.name : (C.project(C.tasks[0]) || C.workspaces[0]).name, plan: C.prefs.plan, branch: 0, goal: null, att: null };
    var e = K.screen('Новая задача', { cls: 'paper cx-compose' });
    var nav = new K.Nav();
    var text = '';
    function field(label, value, lamp, fn, placeholder) {
      var f = K.h('div', 'cx-cf', '<label>' + label + '</label><span class="cv' + (value ? '' : ' ph') + '">' + (lamp ? '<span class="lamp ' + lamp + '"></span>' : '') + (value || placeholder || '') + '</span>' + K.chev());
      K.tap(f, fn); e.body.appendChild(f); return f;
    }
    function draw() {
      e.body.innerHTML = '';
      var en = C.env(), h = C.host();
      field('Где:', K.esc(en ? 'Облако · ' + en.name : h ? h.name : ''), en || h ? whereLamp() : null, function () { nav.push(whereScreen(function () { nav.popToRoot(true); draw(); })); }, 'Выбрать');
      if (!en) field('Проект:', K.esc(C.wsOf(o.ws).path), null, function () { nav.push(workspaces(o, draw)); });
      if (C.on('codex.worktree') && !en) field('Ветка:', o.branch ? K.esc(C.wsOf(o.ws).branch) : 'новая рабочая копия', null, function () {
        K.sheet({ title: 'Где вносить изменения', buttons: [{ title: 'Новая рабочая копия', check: !o.branch, action: function () { o.branch = 0; draw(); } }, { title: 'Текущая ветка ' + C.wsOf(o.ws).branch, check: !!o.branch, action: function () { o.branch = 1; draw(); } }] });
      });
      if (C.on('codex.model')) field('Модель:', K.esc(C.models[C.prefs.model].name.replace('GPT-', '')) + ' · ' + ['низк.', 'средн.', 'выс.'][C.prefs.effort], null, function () { nav.push(modelScreen(draw)); });
      if (C.on('codex.goals')) field('Цель:', o.goal ? K.esc(o.goal) : '', null, function () {
        K.alert({ title: 'Цель задачи', message: 'Codex остановится, когда цель достигнута или кончится бюджет.', field: { value: o.goal || '', placeholder: 'Например: тесты зелёные' }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Готово', action: function (v) { o.goal = v || null; draw(); } }] });
      }, 'нет');
      if (C.on('codex.plan')) {
        var pf = K.h('div', 'cx-cf sw', '<label>Сначала план</label>');
        pf.appendChild(K.toggle(o.plan, function (v) { o.plan = v; }));
        e.body.appendChild(pf);
      }
      var ta = K.h('textarea', 'cx-ct'); ta.placeholder = 'Что сделать Codex?'; ta.value = text;
      ta.addEventListener('input', function () { text = ta.value; var bt = e.layer && e.layer.querySelector('.nb-right .bbtn'); if (bt) K.disable(bt, !text.trim()); }, false);
      e.body.appendChild(ta);
      if (C.on('codex.attachments')) {
        var at = K.h('div', 'cx-att', o.att ? '<span class="chip green">' + K.glyph('photo', 14, '#fff') + K.esc(o.att) + '<i>✕</i></span>' : '<span class="pill">Добавить снимок экрана</span>');
        K.tap(at.firstChild, function () { if (o.att) { o.att = null; draw(); } else S.photoPicker(function () { o.att = 'Снимок экрана.png'; draw(); }); }, { instant: true });
        e.body.appendChild(at);
      }
    }
    e.left = { title: 'Отмена', action: function () { nav.dismiss(); } };
    e.right = { title: 'Начать', style: 'done', disabled: true, action: function () {
      var v = text.trim(); if (!v) return;
      var t = C.newTask({ title: v.split(/[.\n]/)[0].slice(0, 40), text: v, ws: o.ws, plan: o.plan, att: o.att, goal: o.goal });
      t.branch = o.branch ? C.wsOf(o.ws).branch : 'codex/' + t.id.slice(-4);
      nav.dismiss(); if (root && root.nav) root.nav.push(S.codexTask(t.id)); S.renderDrawer();
    } };
    draw();
    nav.push(e, false); K.present(nav);
    setTimeout(function () { var ta = e.body.querySelector('textarea'); if (ta) ta.focus(); }, 450);
    return nav;
  };

  /* ---------- iPad master column: the same structure in the sidebar's material ---------- */
  function sideScreen(title, backTitle) {
    var s = { title: title, backTitle: backTitle || title, current: null };
    s.el = K.h('div', 'dr linen-dark cx-side');
    s.sc = K.h('div', 'dscroll nosearch');
    s.foot = K.h('div', 'foot cx-host');
    s.el.appendChild(s.sc); s.el.appendChild(s.foot);
    return s;
  }
  function sideFoot(s) {
    var h = C.host(), en = C.env(), l = whereLamp();
    s.foot.innerHTML = '<span class="av cx-av">' + K.glyph(en ? 'cloud' : 'devices', 18, '#fff') + '</span><div class="nm">' + K.esc(whereName()) + '</div>' +
      '<div class="em">' + (l ? '<span class="lamp ' + l + '"></span>' : '') + K.esc(en ? en.repo : h ? hostLine(h) : 'Подключите компьютер') + '</div><span class="gear">' + K.glyph('down', 16, '#cfe7da') + '</span>';
  }
  function sideRow(s, glyph, title, right, fn, cls) {
    var r = K.h('div', 'row' + (cls ? ' ' + cls : ''), '<span class="gl">' + K.glyph(glyph, 20, '#cfe7da') + '</span>' + K.esc(title) + (right ? '<span class="cnt">' + right + '</span>' : ''));
    K.tap(r, fn); s.sc.appendChild(r); return r;
  }
  function sideHead(s, t, right) { s.sc.appendChild(K.h('div', 'dh', K.esc(t) + (right ? '<span class="dhr">' + right + '</span>' : ''))); }
  function sideBlocked(s) {
    var h = C.host(), en = C.env();
    if (en || (h && h.online)) return false;
    s.sc.appendChild(K.h('div', 'dempty', h ? K.esc(h.name) + ' не подключён. На компьютере должен быть открыт Codex.' : 'Codex работает на вашем Mac или PC либо в облаке. Подключите компьютер, чтобы видеть задачи.'));
    if (h) sideRow(s, 'devices', 'Подключиться', null, function () { C.connect(h); });
    sideRow(s, 'plus', 'Подключить компьютер', null, function () { S.codexAddComputer(); });
    sideRow(s, 'cloud', 'Компьютер или облако', null, function () { S.codexWhere(); });
    return true;
  }
  S.codexSide = function () {
    var s = sideScreen('Codex');
    s.right = { icon: K.barGlyph('compose'), action: function () { if (!C.env() && !(C.host() && C.host().online)) return; S.codexCompose(s); } };
    function open(kind, project) { s.nav.push(sideTasks(kind, project)); }
    function draw() {
      var keep = s.sc.scrollTop;
      s.sc.innerHTML = '';
      sideFoot(s);
      if (sideBlocked(s)) return;
      var m = C.mailboxes();
      if (m.w) sideRow(s, 'bell', 'Ждут вас', '<span class="lamp info"></span>' + m.w, function () { open('waiting'); });
      if (m.r) sideRow(s, 'play', 'Выполняются', '<span class="lamp busy"></span>' + m.r, function () { open('running'); });
      if (m.projects.length) {
        sideHead(s, 'Проекты');
        m.projects.forEach(function (x) {
          var r = K.h('div', 'row task proj', '<span class="gl">' + K.glyph('folder', 16, '#7fdcd8') + '</span><b>' + K.esc(x.p.name) + '</b><i>' + K.esc(x.top.title) + '</i><span class="cnt">' + (x.w || x.r ? '<span class="lamp ' + (x.w ? 'info' : 'busy') + '"></span>' : '') + x.n + '</span>');
          K.tap(r, function () { open('project', x.p); });
          s.sc.appendChild(r);
        });
        if (C.workspaces.length > m.projects.length) sideRow(s, 'folder', 'Все проекты', String(C.workspaces.length), function () { s.nav.push(projectsScreen()); }, 'sub');
      }
      sideHead(s, 'Ещё');
      if (!C.env()) sideRow(s, 'clock', 'Автоматизации', m.autoOn ? m.autoOn + ' вкл.' : '', function () { s.nav.push(automationsScreen()); });
      if (m.loose) sideRow(s, 'folder', 'Без проекта', String(m.loose), function () { open('none'); });
      sideRow(s, 'search', 'Все задачи', null, function () { open('all'); });
      sideRow(s, 'archive', 'Архив', null, function () { open('archive'); });
      if (C.on('codex.approval-policy')) sideRow(s, 'gear', 'Настройки Codex', null, function () { s.nav.push(settings()); });
      s.sc.scrollTop = keep;
    }
    K.tap(s.foot, function () { S.codexWhere(); });
    C.listen(s.el, draw);
    s.onReturn = draw;
    draw();
    return s;
  };
  function sideTasks(kind, project) {
    var s = sideScreen(project ? project.name : KIND[kind], 'Назад');
    if (kind !== 'archive') s.right = { icon: K.barGlyph('compose'), action: function () { S.codexCompose(s, project); } };
    function row(t) {
      var st = C.state(t), sm = C.sum(t.diff), ev = C.event(t), need = st === 'attention';
      var r = K.h('div', 'row task' + (s.current === t.id ? ' cur' : '') + (st === 'idle' ? ' past' : '') + (t.diff ? ' has-pm' : ''),
        '<span class="lamp ' + lampFor(t) + '"></span><b>' + K.esc(t.title) + '</b><i class="' + (need ? 'need' : st === 'failed' ? 'fail' : '') + '">' + K.esc(ev || t.branch || '') + '</i>' +
        '<span class="tm">' + when(t.t) + '</span>' + (t.diff ? '<span class="pm">' + plusMinus(sm[0], sm[1]) + '</span>' : ''));
      K.tap(r, function () { s.select(t.id); s.nav.push(S.codexTask(t.id)); });
      s.sc.appendChild(r);
    }
    function draw() {
      var keep = s.sc.scrollTop;
      s.sc.innerHTML = '';
      sideFoot(s);
      var secs = C.sectionsOf(kind, C.listOf(kind, project));
      if (!secs.length) s.sc.appendChild(K.h('div', 'dempty', kind === 'archive' ? 'В архиве нет задач.' : 'Здесь нет задач.'));
      secs.forEach(function (sec) {
        var w = kind === 'project' ? 0 : sec[1].filter(function (t) { return C.state(t) === 'attention'; }).length;
        sideHead(s, sec[0], w ? '<b>ждут вас: ' + w + '</b>' : String(sec[1].length));
        sec[1].forEach(row);
      });
      s.sc.scrollTop = keep;
    }
    s.select = function (id) { s.current = id; draw(); };
    K.tap(s.foot, function () { S.codexWhere(); });
    C.listen(s.el, draw);
    s.onReturn = draw;
    draw();
    return s;
  }
  S.codexSideTasks = sideTasks;

  S.codexScreen = function () { return C.verified ? home() : legacyScreen(); };

  /* ---------- Connections ---------- */
  function connections(pick, done) {
    var s = K.screen(pick ? 'Где выполнять' : 'Подключения');
    function draw() {
      s.body.innerHTML = '';
      var g = K.group(s.body, 'Компьютеры');
      C.hosts.forEach(function (h) {
        var c = K.cell(g, { icon: K.tile('devices', h.online ? 'dark' : 'gray'), titleHTML: '<span class="lamp ' + (h.online ? 'ok' : '') + '"></span>' + K.esc(h.name), sub: h.online ? h.via : 'Не в сети · был ' + h.seen, check: C.where === h.id, action: function () {
          if (pick || !C.on('codex.desktop')) { if (!h.online) { K.alert({ title: h.name + ' не в сети', message: 'Включите компьютер и откройте на нём Codex. Задачи на нём продолжатся, когда он появится.', buttons: [{ title: 'OK' }] }); return; } C.where = h.id; draw(); if (done) done(); if (pick) s.nav.pop(); else C.changed(); return; }
          s.nav.push(hostDetail(h, draw));
        }, noArrow: pick || !C.on('codex.desktop') });
        if (!pick) K.swipeDelete(c, 'Отключить', function () { C.hosts.splice(C.hosts.indexOf(h), 1); if (C.where === h.id) C.where = C.hosts[0] ? C.hosts[0].id : C.envs[0].id; draw(); C.changed(); });
      });
      if (!pick) K.cell(g, { title: 'Добавить компьютер…', action: function () { addHost(draw); } }).classList.add('cx-add');
      var ge = K.group(s.body, 'Облако', pick ? null : 'Облачное окружение клонирует репозиторий и выполняет задачу без вашего компьютера.');
      C.envs.forEach(function (en) {
        K.cell(ge, { icon: K.tile('cloud', 'blue'), title: en.name, sub: K.esc(en.repo), check: C.where === en.id, noArrow: pick, action: function () { if (pick) { C.where = en.id; if (done) done(); s.nav.pop(); return; } s.nav.push(envDetail(en)); } });
      });
    }
    draw();
    s.onReturn = draw;
    return s;
  }
  function hostDetail(h, done) {
    var s = K.screen(h.name);
    var g = K.group(s.body, null);
    K.cell(g, { title: 'Подключение', value: K.esc(h.via) });
    K.cell(g, { title: 'Состояние', value: h.online ? 'в сети' : 'не в сети' });
    var g2 = K.group(s.body, null);
    K.cell(g2, { title: 'Использовать для новых задач', check: C.where === h.id, noArrow: true, action: function (c) { C.where = h.id; c.classList.add('checked'); done(); C.changed(); } });
    if (C.on('codex.desktop')) {
      var g3 = K.group(s.body, null, 'Снимок экрана по запросу. Управление мышью и клавиатурой с ' + K.dev + ' не поддерживается.');
      K.cell(g3, { icon: K.tile('devices', 'graphite'), title: 'Экран компьютера', action: function () { s.nav.push(desktop(h)); } });
    }
    return s;
  }
  function desktop(h) {
    var s = K.screen('Экран', { cls: 'paper' });
    function shot() {
      s.body.innerHTML = '<div class="cx-desk"><div class="mb"><i></i><i></i><i></i></div><div class="wn"><div class="tb">Terminal — codex</div><pre>$ codex resume\n› Ускорить сборку CSS\n  ✓ npm run css  1.6s</pre></div></div><div class="note" style="text-align:center">Снимок ' + K.clock(Date.now()) + ' · ' + K.esc(h.name) + '</div>';
    }
    s.right = { title: 'Обновить', action: function () { var hd = K.hud('Снимаю экран…', 'busy'); setTimeout(function () { shot(); hd.done('Обновлено'); }, 1100); } };
    shot();
    return s;
  }
  function envDetail(en) {
    var s = K.screen(en.name);
    var g = K.group(s.body, null);
    K.cell(g, { title: 'Репозиторий', sub: K.esc(en.repo) });
    K.cell(g, { title: 'Подготовка', sub: '<span class="lamp ok"></span>' + K.esc(en.setup) });
    if (C.on('codex.computers')) {
      var g2 = K.group(s.body, 'Компьютер');
      ['Стандартный · 4 ядра', 'Большой · 16 ядер'].forEach(function (m) { K.cell(g2, { title: m, check: m.indexOf(en.machine) === 0, noArrow: true, action: function () { en.machine = m.split(' ·')[0]; s.nav.replace(envDetail(en)); } }); });
    }
    var g3 = K.group(s.body, null);
    K.cell(g3, { title: 'Использовать для новых задач', check: C.where === en.id, noArrow: true, action: function (c) { C.where = en.id; c.classList.add('checked'); C.changed(); } });
    return s;
  }
  function addHost(done) {
    K.sheet({ title: 'Как подключить компьютер? На нём должен быть открыт Codex.', buttons: [
      { title: 'Сканировать QR-код', action: function () { S.cameraSim(function () { pairing('QR-код', done); }); } },
      { title: 'Ввести код', action: function () { K.alert({ title: 'Код сопряжения', message: 'Код показан в Codex на компьютере: Настройки › Мобильное устройство.', field: { value: '', placeholder: '8 символов' }, buttons: [{ title: 'Отмена', cancel: true }, { title: 'Подключить', action: function (v) { if (v) pairing('код', done); } }] }); } },
      { title: 'Вручную по SSH', action: function () { ssh(done); } }
    ] });
  }
  function pairing(how, done) {
    var h = K.hud('Сопряжение…', 'busy');
    setTimeout(function () { C.hosts.push({ id: 'h' + Date.now(), name: 'Mac mini', via: 'Сопряжение', online: true }); h.done('Подключено'); done(); C.changed(); }, 1500);
  }
  function ssh(done) {
    var e = K.screen('SSH');
    var nav = new K.Nav();
    var g = K.group(e.body, 'Компьютер');
    function field(title, ph, val, type) { var c = K.cell(g, { title: title, cls: 'field-cell' }); var i = K.h('input', 'field'); i.placeholder = ph; i.value = val || ''; if (type) i.type = type; c.appendChild(i); return i; }
    var host = field('Хост', '192.168.1.30'), port = field('Порт', '22', '22', 'number'), user = field('Логин', 'alex');
    var gk = K.group(e.body, 'Ключ', 'Добавьте открытый ключ в ~/.ssh/authorized_keys на компьютере. Закрытый ключ не покидает ' + K.dev + '.');
    var key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK7q…x2Lw chatgptx@iphone';
    var kc = K.cell(gk, { title: 'Ключ ' + K.dev, sub: '<span class="cx-mono">' + K.esc(key) + '</span>' });
    K.cell(gk, { title: 'Скопировать открытый ключ', action: function () { K.hud('Скопировано'); }, noArrow: true }).classList.add('cx-add');
    void kc; void port;
    e.left = { title: 'Отмена', action: function () { nav.dismiss(); } };
    e.right = { title: 'Подключить', style: 'done', action: function () {
      if (!host.value) { host.focus(); return; }
      K.alert({ title: 'Неизвестный ключ сервера', message: 'Первое подключение к ' + K.esc(host.value) + '. Сверьте отпечаток с выводом <b>ssh-keygen -lf</b> на компьютере.', list: [{ k: 'ED25519 ', v: 'SHA256:9f2c…a71e' }], buttons: [{ title: 'Отмена', cancel: true }, { title: 'Доверять', action: function () {
        var hd = K.hud('Подключаюсь…', 'busy');
        setTimeout(function () { C.hosts.push({ id: 'h' + Date.now(), name: host.value, via: 'SSH · ' + (user.value || 'alex') + '@' + host.value, online: true }); hd.done('Подключено'); nav.dismiss(); done(); C.changed(); }, 1400);
      } }] });
    } };
    nav.push(e, false); K.present(nav);
  }

  /* ---------- Settings ---------- */
  function settings() {
    var s = K.screen('Настройки', { backTitle: 'Codex' });
    function draw() {
      s.body.innerHTML = '';
      if (C.on('codex.profile')) {
        var p = K.h('div', 'cx-prof', '<span class="av">' + M.user.initials + '</span><b>' + K.esc(M.user.name) + '</b><div class="st"><span><b>14</b>задач за неделю</span><span><b class="a">+2 318</b>строк</span><span><b class="d">−611</b>строк</span></div>');
        s.body.appendChild(p);
      }
      var g = K.group(s.body, 'Работа');
      var pol = ['Спрашивать всегда', 'В папке проекта без вопросов', 'Полный доступ'];
      K.cell(g, { icon: K.tile('shield', 'green'), title: 'Разрешения', value: pol[C.prefs.policy].split(' ')[0] === 'В' ? 'В проекте' : pol[C.prefs.policy].replace('Спрашивать всегда', 'Всегда'), action: function () { s.nav.push(policy(pol, draw)); } });
      var sty = ['Обычный', 'Кратко', 'Подробно с пояснениями'];
      if (C.on('codex.personality')) K.cell(g, { icon: K.tile('text', 'gray'), title: 'Стиль ответов', value: sty[C.prefs.style], action: function (c) { K.sheet({ buttons: sty.map(function (x, i) { return { title: x, check: i === C.prefs.style, action: function () { C.prefs.style = i; draw(); } }; }) }); } });
      if (C.on('codex.local-lock')) {
        var gl = K.group(s.body, null, 'Код-пароль спрашивается при входе в раздел Codex. Обычные чаты он не закрывает.');
        var lc = K.cell(gl, { title: 'Блокировка паролем', cls: 'has-switch' }); lc.querySelector('.t').classList.add('plain');
        lc.appendChild(K.toggle(C.prefs.lock, function (v, sw) {
          if (!v) { C.prefs.lock = false; return; }
          lockPad('Придумайте код Codex', function (ok) { C.prefs.lock = ok; sw.set(ok); });
        }));
      }
      if (C.on('codex.feedback')) { var gf = K.group(s.body, null); K.cell(gf, { title: 'Сообщить о проблеме', action: reportProblem }); }
    }
    draw();
    return s;
  }
  function policy(pol, done) {
    var s = K.screen('Разрешения');
    function draw() {
      s.body.innerHTML = '';
      var g = K.group(s.body, 'Команды', ['Codex спрашивает перед каждой командой и изменением.', 'Чтение, правки и команды в папке проекта — без вопросов. Сеть и всё за пределами проекта — с разрешения.', 'Codex ничего не спрашивает. Используйте только на отдельной машине.'][C.prefs.policy]);
      pol.forEach(function (p, i) { K.cell(g, { title: p, check: i === C.prefs.policy, noArrow: true, action: function () { C.prefs.policy = i; draw(); done(); } }); });
    }
    draw();
    return s;
  }
  function lockPad(title, done) {
    var nav = new K.Nav();
    var p = S.pinPad({ title: title, msg: 'Четыре цифры', check: function () { return true; }, ok: function () { nav.dismiss(); K.hud('Codex закрыт кодом'); done(true); } });
    var scr = { title: 'Код Codex', el: p, left: { title: 'Отмена', action: function () { nav.dismiss(); done(false); } } };
    nav.push(scr, false); K.present(nav);
  }
  function reportProblem() {
    S.editor({ title: 'Проблема', text: '', note: 'К отчёту приложится идентификатор задачи. Код и файлы проекта не отправляются.', done: 'Отпр.', action: function (v) { if (v) K.hud('Отчёт отправлен'); } });
  }

  /* ---------- Files ---------- */
  var TREE = { '': ['src/', 'build/', 'tests/', 'package.json', 'README.md'], 'src/': ['auth/', 'routes/', 'settings/', 'index.js'], 'src/auth/': ['link.js', 'link.test.js', 'session.js'], 'build/': ['css.js', 'cache.js'], 'tests/': ['e2e.spec.js'], 'src/routes/': ['login.js'], 'src/settings/': ['profile.js'] };
  function files(ws, dir) {
    var s = K.screen(dir ? dir.replace(/\/$/, '').split('/').pop() : ws.name);
    var g = K.group(s.body, ws.path + '/' + dir);
    (TREE[dir] || ['index.js']).forEach(function (n) {
      var isDir = /\/$/.test(n);
      K.cell(g, { icon: K.tile(isDir ? 'folder' : 'file', isDir ? 'blue' : 'gray'), title: n.replace(/\/$/, ''), action: function () { s.nav.push(isDir ? files(ws, dir + n) : fileView(dir + n)); } });
    });
    return s;
  }
  function fileView(p) {
    var s = K.screen(p.split('/').pop(), { cls: 'cx-out light' });
    s.body.innerHTML = '<pre>// ' + K.esc(p) + '\n\nexport function verifyLink(token) {\n  const data = jwt.verify(token, SECRET, {\n    algorithms: ["HS256"],\n    clockTolerance: 30\n  });\n  return findUser(data.sub);\n}\n</pre>';
    s.right = { title: 'В задачу', action: function () { K.hud('Файл упомянут'); } };
    return s;
  }

  /* ---------- Lock gate on entering Codex ---------- */
  S.codexEnter = function (open) {
    if (!C.prefs.lock || !C.on('codex.local-lock')) return open();
    var nav = new K.Nav();
    var p = S.pinPad({ title: 'Код Codex', msg: '', check: function (v) { return v === M.prefs.pin; }, ok: function () { nav.dismiss(); open(); } });
    nav.push({ title: 'Codex', el: p, left: { title: 'Отмена', action: function () { nav.dismiss(); } } }, false); K.present(nav);
  };
})();
