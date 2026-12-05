/* iPad prototype: scenes for the screen board (ipad-index.html) and the showcase.
   ipad.html?scene=<name>[&dark][&nofx] opens one state right after launch, without a
   restore splash. Nothing here adds behaviour the app does not have; scenes only tap
   the same controls a person would. */
(function () {
  'use strict';
  var q = location.search;
  function param(n) { var m = new RegExp('[?&]' + n + '=([^&]*)').exec(q); return m ? decodeURIComponent(m[1]) : null; }
  var scene = param('scene');

  /* tap a control as the tap engine would (so popovers anchor to it) */
  function tap(sel, root) {
    var el = typeof sel === 'string' ? (root || document).querySelector(sel) : sel;
    if (!el || !el._tap) return false;
    K.lastTap = el;
    el._tap(el, { dx: 0, dy: 0 });
    return true;
  }
  function hold(el) { if (!el || !el._hold) return; K.lastTap = el; var r = el.getBoundingClientRect(); el._hold(el, { x: r.left + r.width / 2, y: r.top + r.height / 2 }); }
  function later(ms, fn) { setTimeout(fn, ms); }
  function front() { return document.getElementById('front'); }
  function chat(id) { S.openChat(id); }
  function lastAnswerButton(label) {
    var bs = front().querySelectorAll('.msg.asst .actions .ab[aria-label="' + label + '"]');
    return bs[bs.length - 1];
  }

  var SCENES = {
    empty: function () { chat(null); },
    temp: function () { chat(null); later(60, function () { tap(front().querySelector('.empty-chat .switch')); }); },
    chat: function () { chat('k3'); },
    code: function () { chat('k2'); },
    chart: function () { chat('k5'); },
    image: function () { chat('k6'); },
    research: function () { chat('k7'); },
    mail: function () { chat('k8'); },
    project: function () { S.openRoot('project', 'p1'); },
    menu: function () { chat('k3'); later(80, function () { S.toggleDrawer(true); }); },
    search: function () {
      chat('k3'); S.toggleDrawer(true);
      later(120, function () { var i = document.querySelector('#drawer .searchbar input'); if (i) { i.value = 'казан'; var e = document.createEvent('Event'); e.initEvent('input', true, true); i.dispatchEvent(e); } });
    },
    model: function () { chat('k3'); later(150, function () { tap(front().querySelector('.bbtn.model-btn')); }); },
    plus: function () { chat('k1'); later(150, function () { tap(front().querySelector('.composer .plus')); }); },
    photos: function () { chat('k1'); later(150, function () { K.plusAnchor = front().querySelector('.composer .plus'); S.photoPicker(function () {}); }); },
    chatmenu: function () { chat('k3'); later(150, function () { tap(front().querySelector('.bbtn.more-btn')); }); },
    rowmenu: function () { chat('k3'); S.toggleDrawer(true); later(450, function () { var rows = document.querySelectorAll('#drawer .row.chat'); hold(rows[1]); }); },
    more: function () { chat('k1'); later(150, function () { tap(lastAnswerButton('Ещё')); }); },
    share: function () { chat('k3'); later(150, function () { tap(lastAnswerButton('Поделиться')); later(500, function () { tap(document.querySelectorAll('.alert .a-btn')[1]); }); }); },
    copy: function () { chat('k1'); later(150, function () { var b = front().querySelector('.msg.user .bubble'); hold(b); }); },
    account: function () { chat('k3'); later(60, function () { S.account(); }); },
    translate: function () { S.openRoot('translate'); },
    library: function () { S.openRoot('library'); },
    images: function () { S.openRoot('images'); },
    gpts: function () { S.openRoot('gpts'); },
    tasks: function () { S.openRoot('tasks'); },
    locked: function () { S.openRoot('locked'); },
    codex: function () { try { localStorage.setItem('rc-cx-verified', '1'); } catch (e) {} C.verified = true; S.openRoot('codex'); },
    'codex-list': function () { S.openRoot('codex'); later(400, function () { S.side().push(S.codexSideTasks('all')); }); },
    'codex-project': function () { S.openRoot('codex'); later(400, function () { S.side().push(S.codexSideTasks('project', C.workspaces[0])); }); },
    'codex-where': function () { S.openRoot('codex'); later(500, function () { S.codexWhere(); }); },
    'codex-computer': function () { S.openRoot('codex'); later(500, function () { S.codexWhere(); later(500, function () { tap(document.querySelector('.formsheet .cx-detail')); }); }); },
    'codex-pair': function () { S.openRoot('codex'); later(500, function () { S.codexAddComputer(); }); },
    'codex-code': function () { S.openRoot('codex'); later(500, function () { var n = S.codexAddComputer(); later(500, function () { tap(document.querySelectorAll('.formsheet .cx-btns .button')[1]); later(600, function () { var t = n.top(); if (t && t.setCode) t.setCode('K7Q2M9'); }); }); }); },
    'codex-new': function () { S.openRoot('codex'); later(500, function () { S.codexCompose(S.side().top()); }); },
    'codex-auto': function () { S.openRoot('codex'); later(400, function () { tap([].filter.call(document.querySelectorAll('#drawer .cx-side .row'), function (r) { return r.textContent.indexOf('Автоматизации') >= 0; })[0]); }); },
    'codex-empty': function () { C.hosts.forEach(function (h) { if (h.id === 'h1') h.online = false; }); S.openRoot('codex'); },
    voice: function () { chat('k1'); later(60, function () { S.voice(S.front().top()); }); },
    lightbox: function () { chat('k6'); later(60, function () { S.lightbox({ art: 'coffee', prompt: 'Логотип для кофейни «Зерно»' }); }); },
    welcome: function () { S.welcome(); },
    signin: function () { S.welcome(); later(100, function () { S.signIn({ done: function () {} }); }); },
    expired: function () { chat('k1'); M.session.state = 'expired'; M.emit('session'); },
    offline: function () { M.scenario.offline = true; chat('k1'); M.emit('scenario'); },
    sending: function () {
      chat('k1');
      later(200, function () { var s = S.front().top(); if (s.send) s.send('А можно без свёклы? И что тогда добавить для цвета?'); });
    }
  };
  S.scene = function (name) { var f = SCENES[name]; if (f) { try { f(); } catch (e) { window.__sceneErr = String(e); if (window.console) console.error(e); } } return !!f; };
  window.addEventListener('error', function (e) { (window.__errs = window.__errs || []).push(e.message); }, false);
  S.sceneNames = Object.keys(SCENES);

  function start() {
    if (/[?&]dark\b/.test(q)) { M.prefs.theme = 1; document.getElementById('app').classList.add('dark'); }
    if (!scene) return;
    /* a still shows a warmed-up app (the send-preparation lamp has its own scene) */
    if (scene !== 'sending' && scene !== 'offline') M.conn = { state: 'ready', left: 0, total: 0 };
    /* drop the restore splash: a scene is a still of a running app */
    var l = document.querySelector('#main > .welcome');
    if (l && l.parentNode) l.parentNode.removeChild(l);
    S.scene(scene);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', function () { setTimeout(start, 0); }, false);
  else setTimeout(start, 0);

  /* showcase commands */
  window.addEventListener('message', function (e) { var d = e.data || {}; if (d.type === 'scene') S.scene(d.name); }, false);
})();
