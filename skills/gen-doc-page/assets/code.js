/* gen-doc-page: code blocks and diffs. The toggles in the Code view pop-up apply to every block on the page. */
(function () {
  'use strict';
  var D = window.DocPage, doc = document, root = doc.documentElement;
  var codes = Array.prototype.slice.call(doc.querySelectorAll('.page .code'));
  var diffs = Array.prototype.slice.call(doc.querySelectorAll('.page .diff'));
  if (!codes.length && !diffs.length) return;
  var anchor = doc.getElementById('code-anchor');
  anchor.hidden = false;
  if (!diffs.length) Array.prototype.forEach.call(doc.querySelectorAll('[data-diff-only]'), function (b) { b.hidden = true; });
  var params = new URLSearchParams(location.search);
  var opt = {};
  ['wrap', 'split', 'full', 'ws'].forEach(function (k) {
    var v = params.get(k) || D.load(k);
    opt[k] = v === 'on' ? true : v === 'off' ? false : (k === 'split' ? window.innerWidth >= 1100 : false);
  });
  var hl = window.hljs && typeof window.hljs.highlight === 'function' ? window.hljs : null;
  function esc(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  function canHl(lang) { return hl && lang && hl.getLanguage(lang); }
  function highlight(text, lang) { return canHl(lang) ? hl.highlight(text, { language: lang, ignoreIllegals: true }).value : esc(text); }

  // ---------- Copy ----------
  var ICON_COPY = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V6a2 2 0 0 1 2-2h8"/></svg>';
  var ICON_OK = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 5 5 9-10"/></svg>';
  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) return navigator.clipboard.writeText(text);
    return new Promise(function (res, rej) {
      var ta = doc.createElement('textarea'); ta.value = text; ta.setAttribute('readonly', ''); ta.style.position = 'fixed'; ta.style.opacity = '0';
      doc.body.appendChild(ta); ta.select();
      try { doc.execCommand('copy') ? res() : rej(); } catch (e) { rej(e); } finally { ta.remove(); }
    });
  }
  // titleKey names the tooltip, textKey (optional) a short visible label next to the icon.
  function addCopy(box, getText, titleKey, textKey, cls) {
    var acts = box.querySelector('.acts');
    var b = doc.createElement('button'); b.type = 'button'; b.className = 'ibtn copy' + (textKey ? ' copy-text' : '') + (cls ? ' ' + cls : '');
    function paint(icon) { b.innerHTML = icon + (textKey ? '<span>' + D.esc(D.t(textKey)) + '</span>' : ''); }
    function label() { paint(ICON_COPY); b.setAttribute('aria-label', D.t(titleKey || 'copy')); b.title = D.t(titleKey || 'copy'); }
    label(); D.onLang(label);
    b.addEventListener('click', function () {
      copyText(getText()).then(function () {
        paint(ICON_OK); b.title = D.t('copied'); D.announce(D.t('copied'));
        setTimeout(label, 1400);
      });
    });
    acts.appendChild(b);
  }

  // ---------- Code blocks ----------
  codes.forEach(function (box) {
    var code = box.querySelector('pre > code');
    var raw = code.textContent, lang = box.getAttribute('data-lang');
    if (canHl(lang)) { code.innerHTML = highlight(raw, lang); code.classList.add('hljs'); }
    addCopy(box, function () { return raw; });
  });

  // ---------- Diff engine (Myers) ----------
  function myers(a, b) {
    var n = a.length, m = b.length, max = n + m, off = max + 1;
    var v = new Int32Array(2 * max + 3), trace = [], x, y, d, k;
    outer:
    for (d = 0; d <= max; d++) {
      trace.push(v.slice());
      for (k = -d; k <= d; k += 2) {
        if (k === -d || (k !== d && v[off + k - 1] < v[off + k + 1])) x = v[off + k + 1]; else x = v[off + k - 1] + 1;
        y = x - k;
        while (x < n && y < m && a[x] === b[y]) { x++; y++; }
        v[off + k] = x;
        if (x >= n && y >= m) break outer;
      }
    }
    var ops = []; x = n; y = m;
    for (d = trace.length - 1; d >= 0; d--) {
      var tv = trace[d]; k = x - y;
      var pk = (k === -d || (k !== d && tv[off + k - 1] < tv[off + k + 1])) ? k + 1 : k - 1;
      var px = tv[off + pk], py = px - pk;
      while (x > px && y > py) { ops.push({ t: '=', a: x - 1, b: y - 1 }); x--; y--; }
      if (d > 0) { if (x === px) ops.push({ t: '+', b: y - 1 }); else ops.push({ t: '-', a: x - 1 }); }
      x = px; y = py;
    }
    return ops.reverse();
  }
  function lines(text) { var l = text.split('\n'); if (l.length > 1 && l[l.length - 1] === '') l.pop(); return l; }
  // Split highlighted HTML into lines and reopen the spans that cross a line break.
  function htmlLines(html) {
    var tpl = doc.createElement('template'); tpl.innerHTML = html;
    var out = [''], stack = [];
    (function walk(node) {
      Array.prototype.forEach.call(node.childNodes, function (c) {
        if (c.nodeType === 3) {
          c.nodeValue.split('\n').forEach(function (p, i) {
            if (i > 0) {
              out[out.length - 1] += stack.map(function () { return '</span>'; }).join('');
              out.push(stack.map(function (s) { return '<span class="' + s + '">'; }).join(''));
            }
            out[out.length - 1] += esc(p);
          });
        } else if (c.nodeType === 1) {
          var cls = c.getAttribute('class') || '';
          out[out.length - 1] += '<span class="' + cls + '">'; stack.push(cls);
          walk(c);
          stack.pop(); out[out.length - 1] += '</span>';
        }
      });
    })(tpl.content);
    return out;
  }
  var CONTEXT = 3;
  diffs.forEach(function (box, bi) {
    var data = JSON.parse(box.querySelector('script[type="application/json"]').textContent);
    var lang = box.getAttribute('data-lang');
    var A = lines(data.before), B = lines(data.after);
    var HA = htmlLines(highlight(data.before, lang)), HB = htmlLines(highlight(data.after, lang));
    var body = box.querySelector('.diff-body');
    var opened = {};
    var cache = {};
    function opsFor(ws) {
      var key = ws ? 'ws' : 'exact';
      if (!cache[key]) {
        var norm = ws ? function (s) { return s.replace(/\s+/g, ''); } : function (s) { return s; };
        cache[key] = myers(A.map(norm), B.map(norm));
      }
      return cache[key];
    }
    function stats(ops) {
      var add = 0, del = 0; ops.forEach(function (o) { if (o.t === '+') add++; else if (o.t === '-') del++; });
      box.querySelector('.stat-add').textContent = '+' + add; box.querySelector('.stat-del').textContent = '−' + del;
      return add + del;
    }
    function visibleMask(ops) {
      var show = new Array(ops.length).fill(opt.full);
      if (!opt.full) ops.forEach(function (o, i) {
        if (o.t !== '=') for (var j = Math.max(0, i - CONTEXT); j <= Math.min(ops.length - 1, i + CONTEXT); j++) show[j] = true;
      });
      return show;
    }
    function gapRow(start, len, cols) {
      return '<tr class="gap"><td colspan="' + cols + '"><button type="button" data-gap="' + start + '">⋯ ' + D.esc(D.t('unchanged', { n: len })) + '</button></td></tr>';
    }
    function render() {
      var ops = opsFor(opt.ws), changed = stats(ops);
      box.classList.toggle('split', opt.split);
      if (!changed && !opt.full) { body.innerHTML = '<div class="same">' + D.esc(D.t('same')) + '</div>'; return; }
      var show = visibleMask(ops), cols = opt.split ? 6 : 4, html = [];
      html.push(opt.split
        ? '<colgroup><col style="width:3.6em"><col style="width:1.6em"><col><col style="width:3.6em"><col style="width:1.6em"><col></colgroup>'
        : '<colgroup><col style="width:3.6em"><col style="width:3.6em"><col style="width:1.6em"><col></colgroup>');
      var i = 0;
      while (i < ops.length) {
        if (!show[i] && !opened[i]) {
          var s = i; while (i < ops.length && !show[i]) i++;
          html.push(gapRow(s, i - s, cols)); continue;
        }
        if (!show[i]) { // an opened gap: render its lines as context
          var s2 = i; while (i < ops.length && !show[i]) { show[i] = true; i++; } i = s2;
        }
        var o = ops[i];
        if (!opt.split) {
          if (o.t === '=') html.push('<tr><td class="n">' + (o.a + 1) + '</td><td class="n">' + (o.b + 1) + '</td><td class="s"> </td><td class="c">' + HB[o.b] + '</td></tr>');
          else if (o.t === '-') html.push('<tr class="del"><td class="n">' + (o.a + 1) + '</td><td class="n"></td><td class="s">−</td><td class="c">' + HA[o.a] + '</td></tr>');
          else html.push('<tr class="add"><td class="n"></td><td class="n">' + (o.b + 1) + '</td><td class="s">+</td><td class="c">' + HB[o.b] + '</td></tr>');
          i++;
        } else if (o.t === '=') {
          html.push('<tr><td class="n">' + (o.a + 1) + '</td><td class="s"></td><td class="c">' + HA[o.a] + '</td><td class="n">' + (o.b + 1) + '</td><td class="s"></td><td class="c">' + HB[o.b] + '</td></tr>');
          i++;
        } else {
          var dels = [], adds = [];
          while (i < ops.length && ops[i].t !== '=' && (show[i] || opened[i])) { (ops[i].t === '-' ? dels : adds).push(ops[i]); i++; }
          for (var r = 0; r < Math.max(dels.length, adds.length); r++) {
            var dl = dels[r], ad = adds[r];
            html.push('<tr>' +
              (dl ? '<td class="n del">' + (dl.a + 1) + '</td><td class="s del">−</td><td class="c del">' + HA[dl.a] + '</td>' : '<td class="n empty"></td><td class="s empty"></td><td class="c empty"></td>') +
              (ad ? '<td class="n add">' + (ad.b + 1) + '</td><td class="s add">+</td><td class="c add">' + HB[ad.b] + '</td>' : '<td class="n empty"></td><td class="s empty"></td><td class="c empty"></td>') +
              '</tr>');
          }
        }
      }
      body.innerHTML = '<table class="' + (canHl(lang) ? 'hljs' : '') + '">' + html.join('') + '</table>';
    }
    body.addEventListener('click', function (e) {
      var b = e.target.closest('button[data-gap]'); if (!b) return;
      var start = +b.getAttribute('data-gap'), ops = opsFor(opt.ws), show = visibleMask(ops);
      for (var i = start; i < ops.length && !show[i]; i++) opened[i] = true;
      render();
    });
    box._render = render;
    D.onLang(render);
    addCopy(box, function () { return data.before; }, 'copyOld', 'oldCode', 'old');
    addCopy(box, function () { return data.after; }, 'copyNew', 'newCode', 'new');
    render();
  });

  // ---------- Global toggles ----------
  var toggles = Array.prototype.slice.call(doc.querySelectorAll('[data-toggle]'));
  function apply(k, on, quiet) {
    opt[k] = on; D.store(k, on ? 'on' : 'off');
    if (k === 'wrap') root.classList.toggle('wrap', on);
    toggles.forEach(function (b) { if (b.getAttribute('data-toggle') === k) b.setAttribute('aria-pressed', String(on)); });
    if (k !== 'wrap') diffs.forEach(function (b) { b._render(); });
    if (!quiet) D.announce(D.t(k) + ': ' + D.t(on ? 'on' : 'off'));
  }
  toggles.forEach(function (b) { b.addEventListener('click', function () { var k = b.getAttribute('data-toggle'); apply(k, !opt[k]); }); });
  ['wrap', 'split', 'full', 'ws'].forEach(function (k) { apply(k, opt[k], true); });
})();
