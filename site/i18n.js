/* The language switch. Portuguese is the page as written; English is applied on top from en.js.
   Which one: ?lang=en or ?lang=pt in the address, else what this browser chose before, else English when the
   browser isn't set to Portuguese. The PT / EN links in the header set it. */
(function () {
  var root = document.documentElement, pick = null;
  try {
    var q = new URLSearchParams(location.search).get('lang');
    if (q === 'en' || q === 'pt') { pick = q; localStorage.setItem('jv-lang', q); }
    else pick = localStorage.getItem('jv-lang');
  } catch (e) {}
  if (pick !== 'en' && pick !== 'pt') pick = /^pt\b/i.test(navigator.language || 'pt') ? 'pt' : 'en';
  window.JV_LANG = pick;
  root.setAttribute('data-lang', pick);
  if (pick !== 'en') return;

  root.lang = 'en';
  root.classList.add('jv-wait');                        // hidden until the words are English (see styles.css)
  var show = function () { root.classList.remove('jv-wait'); };
  setTimeout(show, 2500);                               // never leave the page hidden

  var ATTRS = ['alt', 'aria-label', 'placeholder', 'title'];
  var RULES = [
    [/^(\d+) de (\d+) ligados?$/, '$1 of $2 on'],
    [/^às (\d\d:\d\d)$/, 'at $1'],
    [/^hoje (\d\d:\d\d)$/, 'today $1'],
    [/^ontem (\d\d:\d\d)$/, 'yesterday $1'],
    [/^(\d+) respondidas?$/, '$1 answered']
  ];
  var D = null;
  function one(s) {
    if (Object.prototype.hasOwnProperty.call(D, s)) return D[s];
    for (var i = 0; i < RULES.length; i++) if (RULES[i][0].test(s)) return s.replace(RULES[i][0], RULES[i][1]);
    return null;
  }
  function say(raw) {                                   // null when there is nothing to change
    var s = raw.replace(/\s+/g, ' ').trim();
    if (!s) return null;
    var t = one(s);
    if (t === null && s.indexOf(' · ') > 0) {           // "a · b": each part on its own
      var hit = false, parts = s.split(' · ').map(function (p) { var x = one(p); if (x !== null) hit = true; return x === null ? p : x; });
      if (hit) t = parts.join(' · ');
    }
    if (t === null || t === s) return null;
    return raw.match(/^\s*/)[0] + t + raw.match(/\s*$/)[0];
  }
  function text(n) { var t = say(n.nodeValue); if (t !== null) n.nodeValue = t; }
  function attrs(el) {
    for (var i = 0; i < ATTRS.length; i++) { var v = el.getAttribute(ATTRS[i]); if (v) { var t = say(v); if (t !== null) el.setAttribute(ATTRS[i], t); } }
  }
  function walk(node) {
    if (node.nodeType === 3) return text(node);
    if (node.nodeType !== 1 || /^(SCRIPT|STYLE|CODE)$/.test(node.tagName)) return;
    attrs(node);
    for (var c = node.firstChild; c; c = c.nextSibling) walk(c);
  }
  function start() {
    D = window.JV_EN || {};
    var t = say(document.title); if (t !== null) document.title = t;
    document.querySelectorAll('meta[name="description"],meta[property="og:title"],meta[property="og:description"]').forEach(function (m) { var x = say(m.content); if (x !== null) m.content = x; });
    var loc = document.querySelector('meta[property="og:locale"]'); if (loc) loc.content = 'en_GB';
    walk(document.body);
    // The interactive parts draw themselves later and change as they are used: keep them English too.
    new MutationObserver(function (list) {
      for (var i = 0; i < list.length; i++) {
        var m = list[i];
        if (m.type === 'characterData') text(m.target);
        else if (m.type === 'attributes') attrs(m.target);
        else for (var k = 0; k < m.addedNodes.length; k++) walk(m.addedNodes[k]);
      }
    }).observe(document.body, {subtree: true, childList: true, characterData: true, attributes: true, attributeFilter: ATTRS});
    requestAnimationFrame(function () { requestAnimationFrame(show); });
  }
  var s = document.createElement('script');
  s.src = 'en.js';
  s.onload = function () { if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start(); };
  s.onerror = show;
  document.head.appendChild(s);
})();
