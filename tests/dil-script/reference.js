#!/usr/bin/env node
// Regenerates the expected trees in cases.json by running each case in node,
// a real JavaScript engine, with a host that mirrors CGXDILScript: same node
// shape, same DIL hooks, same handling of host components.
//
//   node tests/dil-script/reference.js
//
// Cases with "parse": false or an "error" expectation are left as written.
'use strict';
const fs = require('fs');
const path = require('path');

const FRAGMENT = Symbol('fragment');
const ELEMENT = Symbol('element');

function host(constants, appData, state, copies) {
  let hookIndex = 0, rendered, didRender = false;
  function jsx(type, props, ...children) {
    props = Object.assign({}, props || {});
    if (children.length === 0 && 'children' in props) { children = [props.children]; delete props.children; }
    if (typeof type === 'function' && !type.component) {
      if (children.length) props.children = children.length === 1 ? children[0] : children;
      return type(props);
    }
    const tag = type === FRAGMENT ? null : typeof type === 'string' ? type : type.component;
    return { [ELEMENT]: true, type: tag, props, children };
  }
  const slot = (options) => options && options.key != null ? 'key:' + String(options.key) : '#' + (hookIndex++);
  const DIL = {
    useState(initial, options) {
      const s = slot(options);
      if (!state.has(s)) state.set(s, typeof initial === 'function' ? initial() : initial);
      const set = (value) => {
        const old = state.get(s);
        const next = typeof value === 'function' ? value(old) : value;
        if (!Object.is(old, next)) { state.set(s, next); state.changed = true; }
      };
      return [state.get(s), set];
    },
    useRef(initial) { const s = '#' + (hookIndex++); if (!state.has(s)) state.set(s, { current: initial }); return state.get(s); },
    useConstants: () => constants,
    useAppData: (select) => typeof select === 'function' ? select(appData) : appData,
    useMemo: (compute) => compute(),
    useCallback: (fn) => fn,
    useEffect: () => undefined,
    render(value) { rendered = value; didRender = true; },
  };
  const GenUI = { copy: (text) => copies.push(String(text)) };
  // Capitalised free names are host components, as in CGXDILScript.
  const components = new Proxy({}, {
    has: (target, name) => typeof name === 'string' && /^[A-Z]/.test(name) && name !== 'DIL' && name !== 'GenUI' && !(name in globalThis),
    get: (target, name) => { const component = function () {}; component.component = name; return component; },
  });
  function nodes() {
    function append(value, out) {
      if (value == null || typeof value === 'boolean') return;
      if (typeof value === 'string') { if (value.length) out.push(value); return; }
      if (typeof value === 'number') { out.push(String(value)); return; }
      if (Array.isArray(value)) { value.forEach((item) => append(item, out)); return; }
      if (value[ELEMENT]) {
        if (value.type === null) { value.children.forEach((item) => append(item, out)); return; }
        const children = [];
        value.children.forEach((item) => append(item, children));
        const node = { type: value.type, props: plain(value.props), children };
        Object.defineProperty(node, 'handlers', { value: value.props });
        out.push(node);
      }
    }
    function plain(value) {
      if (value === undefined || value === null) return null;
      if (typeof value === 'function') return '<function>';
      if (typeof value === 'number') return Number.isFinite(value) ? value : String(value);
      if (typeof value !== 'object') return value;
      if (Array.isArray(value)) return value.map(plain);
      if (value[ELEMENT]) { const out = []; append(value, out); return out.length === 1 ? out[0] : out; }
      const out = {};
      for (const key of Object.keys(value)) if (value[key] !== undefined) out[key] = plain(value[key]);
      return out;
    }
    const out = [];
    append(rendered, out);
    return didRender ? out : null;
  }
  return { DIL, __dil: { jsx, jsxs: jsx, Fragment: FRAGMENT }, GenUI, components, nodes };
}

function render(code, constants, appData, state, copies) {
  const h = host(constants, appData, state, copies);
  const run = new Function('DIL', '__dil', 'GenUI', '__components', 'with (__components) {\n' + code + '\n}');
  run(h.DIL, h.__dil, h.GenUI, h.components);
  return h.nodes();
}

function find(nodes, query) {
  let seen = 0, found;
  (function walk(list) {
    for (const node of list) {
      if (found || typeof node === 'string') continue;
      if (node.type === query.type && seen++ === query.index) { found = node.handlers[query.prop]; return; }
      walk(node.children);
    }
  })(nodes);
  if (typeof found !== 'function') throw new Error('no handler for ' + JSON.stringify(query));
  return found;
}

const file = path.join(__dirname, 'cases.json');
const cases = JSON.parse(fs.readFileSync(file, 'utf8'));
for (const c of cases) {
  if (c.parse === false || c.error) continue;
  const code = fs.readFileSync(path.join(__dirname, 'cases', c.file), 'utf8');
  const state = new Map(), copies = [];
  let nodes = render(code, c.constants || {}, c.appData || {}, state, copies);
  c.expect = nodes;
  for (const step of c.steps || []) {
    state.changed = false;
    copies.length = 0;
    find(nodes, step.find)(...(step.args || []));
    step.changed = !!state.changed;
    step.copied = copies.slice();
    copies.length = 0;
    nodes = render(code, c.constants || {}, c.appData || {}, state, copies);
    step.expect = nodes;
  }
}
fs.writeFileSync(file, JSON.stringify(cases, null, 1) + '\n');
console.log('updated', cases.length, 'cases');
