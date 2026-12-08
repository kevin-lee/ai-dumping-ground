/* gen-doc-page: figures. <figure class="viz" data-viz="TYPE"> holds a JSON spec. Types: bar, line, donut, flow, sequence, timeline, tree. */
(function () {
  'use strict';
  var D = window.DocPage, doc = document, root = doc.documentElement;
  var L = D.L, esc = D.esc, t = D.t;
  var figs = Array.prototype.slice.call(doc.querySelectorAll('.page figure.viz'));
  if (!figs.length) return;
  var SVGNS = 'http://www.w3.org/2000/svg';
  var reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---------- Helpers ----------
  var canvas = doc.createElement('canvas').getContext('2d');
  function textW(s, px, weight) { canvas.font = (weight || 400) + ' ' + px + 'px ' + getComputedStyle(doc.body).fontFamily; return canvas.measureText(String(s)).width; }
  function wrapText(s, px, maxW) {
    var words = String(s).split(/(\s+)/).filter(function (w) { return w.trim(); }), out = [], cur = '';
    words.forEach(function (w) {
      var next = cur ? cur + ' ' + w : w;
      if (textW(next, px) <= maxW || !cur) cur = next; else { out.push(cur); cur = w; }
    });
    if (cur) out.push(cur);
    // Break single words that are still too long (for example Korean text without spaces).
    var res = [];
    out.forEach(function (line) {
      while (textW(line, px) > maxW && line.length > 1) {
        var n = line.length; while (n > 1 && textW(line.slice(0, n), px) > maxW) n--;
        res.push(line.slice(0, n)); line = line.slice(n);
      }
      res.push(line);
    });
    return res.length ? res : [''];
  }
  function ellipsize(s, px, maxW) {
    s = String(s); if (textW(s, px) <= maxW) return s;
    while (s.length > 1 && textW(s + '…', px) > maxW) s = s.slice(0, -1);
    return s + '…';
  }
  function color(i) { return 'var(--s' + ((i % 8) + 1) + ')'; }
  function cvd() { return root.classList.contains('cvd'); }
  function fmt(v, spec) {
    if (v == null || isNaN(v)) return '–';
    var s = new Intl.NumberFormat(D.lang(), { maximumFractionDigits: spec.decimals != null ? spec.decimals : 2 }).format(v);
    var u = L(spec.unit);
    return u ? (u === '%' ? s + '%' : s + ' ' + u) : s;
  }
  function niceTicks(min, max, count) {
    if (min === max) { max = min + 1; }
    var span = max - min, step = Math.pow(10, Math.floor(Math.log10(span / count))), err = span / count / step;
    if (err >= 7.5) step *= 10; else if (err >= 3.5) step *= 5; else if (err >= 1.5) step *= 2;
    var lo = Math.floor(min / step) * step, hi = Math.ceil(max / step) * step, ticks = [];
    for (var v = lo; v <= hi + step / 2; v += step) ticks.push(+v.toFixed(10));
    return ticks;
  }
  // Patterns for the color vision deficiency mode: series 1 stays solid, the others get a texture.
  var PATTERNS = ['', 'M0 8L8 0', 'M0 0L8 8', 'M0 4H8', 'M4 0V8', 'M0 8L8 0M0 0L8 8', 'M0 2H8M0 6H8', 'dots'];
  function patternDefs(fid, n) {
    var s = '';
    for (var i = 1; i < n; i++) {
      var p = PATTERNS[i % PATTERNS.length];
      s += '<pattern id="' + fid + '-p' + i + '" width="8" height="8" patternUnits="userSpaceOnUse"><rect width="8" height="8" style="fill:' + color(i) + '"/>' +
        (p === 'dots' ? '<circle cx="4" cy="4" r="1.6" style="fill:var(--surface)" opacity=".85"/>' : '<path d="' + p + '" style="stroke:var(--surface)" stroke-width="1.6" opacity=".85"/>') + '</pattern>';
    }
    return s;
  }
  function fill(fid, i) { return cvd() && i % PATTERNS.length ? 'url(#' + fid + '-p' + i + ')' : color(i); }
  var DASHES = ['', '6 4', '2 3', '10 4 2 4', '1 4', '12 6', '4 2', '8 3 2 3'];
  function svgOpen(w, h, extra) { return '<svg xmlns="' + SVGNS + '" width="' + w + '" height="' + h + '" viewBox="0 0 ' + w + ' ' + h + '" role="img" ' + (extra || '') + '>'; }
  function barPath(x, y, w, h, end) {
    // A bar with 4 px rounded corners at its data end only.
    if (w <= 0 || h <= 0) return '';
    var r = Math.min(4, w / 2, h);
    if (end === 'top') return 'M' + x + ',' + (y + h) + 'V' + (y + r) + 'Q' + x + ',' + y + ' ' + (x + r) + ',' + y + 'H' + (x + w - r) + 'Q' + (x + w) + ',' + y + ' ' + (x + w) + ',' + (y + r) + 'V' + (y + h) + 'Z';
    if (end === 'bottom') return 'M' + x + ',' + y + 'V' + (y + h - r) + 'Q' + x + ',' + (y + h) + ' ' + (x + r) + ',' + (y + h) + 'H' + (x + w - r) + 'Q' + (x + w) + ',' + (y + h) + ' ' + (x + w) + ',' + (y + h - r) + 'V' + y + 'Z';
    if (end === 'right') return 'M' + x + ',' + y + 'H' + (x + w - r) + 'Q' + (x + w) + ',' + y + ' ' + (x + w) + ',' + (y + r) + 'V' + (y + h - r) + 'Q' + (x + w) + ',' + (y + h) + ' ' + (x + w - r) + ',' + (y + h) + 'H' + x + 'Z';
    if (end === 'left') return 'M' + (x + w) + ',' + y + 'H' + (x + r) + 'Q' + x + ',' + y + ' ' + x + ',' + (y + r) + 'V' + (y + h - r) + 'Q' + x + ',' + (y + h) + ' ' + (x + r) + ',' + (y + h) + 'H' + (x + w) + 'Z';
    return 'M' + x + ',' + y + 'h' + w + 'v' + h + 'h' + (-w) + 'Z';
  }
  function swatch(fid, i) { return '<span class="sw-dot" style="background:' + color(i) + '"></span>'; }
  function tableHtml(head, rows) {
    return '<table><thead><tr>' + head.map(function (h, i) { return '<th' + (i ? ' class="num"' : '') + '>' + esc(h) + '</th>'; }).join('') + '</tr></thead><tbody>' +
      rows.map(function (r) { return '<tr>' + r.map(function (c, i) { return '<td' + (i ? ' class="num"' : '') + '>' + esc(c) + '</td>'; }).join('') + '</tr>'; }).join('') + '</tbody></table>';
  }
  function btn(label, extra) { return '<button type="button" class="sbtn" ' + (extra || '') + '>' + esc(label) + '</button>'; }
  var ICON_TABLE = '<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18M3 15h18M9 4v16"/></svg>';

  // ---------- Frame shared by all figures ----------
  function frame(fig, spec, opts) {
    fig.innerHTML = '';
    fig.setAttribute('role', 'group');
    var head = doc.createElement('div'); head.className = 'viz-head';
    head.innerHTML = '<div class="viz-title"></div><div class="viz-acts"></div>';
    fig.appendChild(head);
    var F = { fig: fig, spec: spec, head: head, title: head.firstChild, acts: head.lastChild, fid: fig.id, hidden: {} };
    // Step buttons go above the figure, so the description below can change height without moving them.
    if (opts.steps) { F.steps = doc.createElement('div'); F.steps.className = 'viz-steps'; fig.appendChild(F.steps); }
    if (opts.legend) { F.legend = doc.createElement('div'); F.legend.className = 'legend'; fig.appendChild(F.legend); }
    F.plot = doc.createElement('div'); F.plot.className = 'viz-plot'; fig.appendChild(F.plot);
    if (opts.table) {
      F.table = doc.createElement('div'); F.table.className = 'viz-table'; F.table.hidden = true; fig.appendChild(F.table);
      var tb = doc.createElement('button'); tb.type = 'button'; tb.className = 'sbtn'; tb.setAttribute('aria-pressed', 'false');
      tb.addEventListener('click', function () {
        var on = tb.getAttribute('aria-pressed') !== 'true';
        tb.setAttribute('aria-pressed', String(on)); F.table.hidden = !on; F.plot.hidden = on; if (F.legend) F.legend.hidden = on;
      });
      F.tableBtn = tb; F.acts.appendChild(tb);
    }
    if (opts.detail) { F.detail = doc.createElement('div'); F.detail.className = 'viz-detail'; F.detail.setAttribute('aria-live', 'polite'); fig.appendChild(F.detail); }
    F.cap = doc.createElement('figcaption'); fig.appendChild(F.cap);
    F.labels = function () {
      F.title.textContent = L(spec.title); F.title.hidden = !spec.title;
      F.cap.innerHTML = L(spec.caption); F.cap.hidden = !spec.caption;
      if (spec.title) fig.setAttribute('aria-label', L(spec.title));
      if (F.tableBtn) F.tableBtn.innerHTML = ICON_TABLE + '<span>' + esc(t('table')) + '</span>';
    };
    return F;
  }
  function topbarH() { return parseFloat(getComputedStyle(root).getPropertyValue('--topbar-h')) || 56; }

  // ---------- Step buttons and description that stay on screen (flow and sequence) ----------
  // One column (buttons, legend, diagram, description) when it fits in the window below the top bar.
  // When it does not fit, the button row (Previous, Play, Next, Show all, count) and the description move to a panel
  // right of the diagram that stays on screen while the diagram scrolls (class `split`).
  // A flow without steps has no button row (F.steps is hidden), so only its description moves to the panel.
  // At 900px or less and in print, the figure uses one column. At 900px or less, the button row sticks below the top bar (CSS).
  // render() draws the diagram for the current width. details() returns the HTML of every description the figure can show.
  function stepLayout(F, render, details) {
    var body = doc.createElement('div'); body.className = 'steps-body';
    var main = doc.createElement('div'); main.className = 'steps-main';
    var side = doc.createElement('div'); side.className = 'steps-side';
    F.fig.insertBefore(body, F.legend || F.plot);
    if (F.legend) main.appendChild(F.legend);
    main.appendChild(F.plot); side.appendChild(F.steps); side.appendChild(F.detail);
    body.appendChild(main); body.appendChild(side);
    var narrowMq = window.matchMedia('(max-width: 900px)'), printMq = window.matchMedia('print');
    function isSplit() { return F.fig.classList.contains('split'); }
    // Measure the one-column layout with the tallest description. Every description is measured in one layout pass.
    // The copy has no aria-live, so a screen reader reads nothing.
    function fits() {
      var probe = doc.createElement('div'); probe.setAttribute('aria-hidden', 'true');
      probe.style.cssText = 'position:absolute;left:0;top:0;visibility:hidden;width:' + F.detail.clientWidth + 'px';
      probe.innerHTML = details().map(function (h) { return '<div class="viz-detail">' + h + '</div>'; }).join('');
      side.appendChild(probe);
      var maxH = 0; Array.prototype.forEach.call(probe.children, function (c) { maxH = Math.max(maxH, c.getBoundingClientRect().height); });
      side.removeChild(probe);
      // The button row is the first item of the one column and has no top margin, so the column starts at the top of `body`.
      // A hidden button row has no box, so do not measure from it.
      return F.detail.getBoundingClientRect().top - body.getBoundingClientRect().top + maxH <= innerHeight - topbarH();
    }
    // Draw in one column, and draw again with the side panel when the one column does not fit.
    // The diagram can change its size with the width (a flow can turn from left to right to top to bottom),
    // so the decision always uses the one-column drawing. Both drawings happen in one task, so the reader sees only the last one.
    function draw() {
      F.fig.classList.remove('split'); render();
      if (!narrowMq.matches && !printMq.matches && F.plot.firstChild && !fits()) { F.fig.classList.add('split'); render(); }
    }
    // Scroll the part of the diagram between the window coordinates top and bottom into view, below the top bar
    // and below the sticky button row. With the side panel or the sticky button row, put the part in the middle of the window.
    // Without them, the whole figure fits, so show all of it.
    function reveal(top, bottom) {
      var sticky = !isSplit() && narrowMq.matches;
      var visTop = topbarH() + 16 + (sticky ? F.steps.getBoundingClientRect().height : 0), visBottom = innerHeight - 16;
      if (top >= visTop && bottom <= visBottom) return;
      var behavior = reduceMotion ? 'auto' : 'smooth';
      if (isSplit() || sticky) scrollBy({ top: bottom - top > visBottom - visTop ? top - visTop : (top + bottom) / 2 - (visTop + visBottom) / 2, behavior: behavior });
      else body.scrollIntoView({ block: 'nearest', behavior: behavior });
    }
    // The window height decides the layout too. The ResizeObserver of the figure sees only width changes.
    var rt = 0;
    window.addEventListener('resize', function () { clearTimeout(rt); rt = setTimeout(draw, 100); });
    // Print always uses one column.
    window.addEventListener('beforeprint', function () { F.fig.classList.remove('split'); });
    window.addEventListener('afterprint', draw);
    return { draw: draw, reveal: reveal };
  }

  function legendButtons(F, names, onToggle) {
    if (!F.legend) return;
    if (names.length < 2) { F.legend.hidden = true; return; }
    F.legend.innerHTML = names.map(function (n, i) {
      return '<button type="button" data-i="' + i + '" aria-pressed="' + (!F.hidden[i]) + '">' + swatch(F.fid, i) + '<span>' + esc(n) + '</span></button>';
    }).join('');
    F.legend.onclick = function (e) {
      var b = e.target.closest('button[data-i]'); if (!b) return;
      var i = +b.getAttribute('data-i');
      var visible = names.filter(function (_, j) { return !F.hidden[j]; }).length;
      if (!F.hidden[i] && visible <= 1) return; // keep at least one series
      F.hidden[i] = !F.hidden[i]; onToggle();
    };
  }
  function hoverMarks(F, svg, onEnter) {
    svg.addEventListener('pointermove', function (e) {
      var m = e.target.closest('[data-tip]');
      if (!m) { F.fig.classList.remove('dimmed'); svg.querySelectorAll('.hot').forEach(function (x) { x.classList.remove('hot'); }); D.hideTip(true); return; }
      onEnter(m, e.clientX, e.clientY);
    });
    svg.addEventListener('pointerleave', function () { F.fig.classList.remove('dimmed'); svg.querySelectorAll('.hot').forEach(function (x) { x.classList.remove('hot'); }); D.hideTip(true); });
    svg.addEventListener('focusin', function (e) {
      var m = e.target.closest('[data-tip]'); if (!m) return;
      var r = m.getBoundingClientRect(); onEnter(m, r.left + r.width / 2, r.top);
    });
    svg.addEventListener('focusout', function () { D.hideTip(true); F.fig.classList.remove('dimmed'); });
  }

  // ---------- Bar ----------
  function bar(F) {
    var spec = F.spec, cats = spec.categories || [], series = spec.series || [];
    var horiz = !!spec.horizontal, stacked = !!spec.stacked;
    var names;
    function refresh() {
      F.labels();
      names = series.map(function (s) { return L(s.name); });
      F.table.innerHTML = tableHtml([L(spec.categoryLabel) || ''].concat(names), cats.map(function (c, j) { return [L(c)].concat(series.map(function (s) { return fmt(s.values[j], spec); })); }));
      draw();
    }
    function draw() {
      legendButtons(F, names, draw);
      var vis = series.map(function (_, i) { return !F.hidden[i]; });
      var W = Math.max(280, F.plot.clientWidth), px = 12;
      var vals = [];
      cats.forEach(function (_, j) {
        if (stacked) { var pos = 0, neg = 0; series.forEach(function (s, i) { if (!vis[i]) return; var v = +s.values[j] || 0; if (v >= 0) pos += v; else neg += v; }); vals.push(pos, neg); }
        else series.forEach(function (s, i) { if (vis[i]) vals.push(+s.values[j] || 0); });
      });
      var ticks = niceTicks(Math.min(0, Math.min.apply(null, vals)), Math.max(0, Math.max.apply(null, vals)), 5);
      var lo = ticks[0], hi = ticks[ticks.length - 1];
      var tickW = Math.max.apply(null, ticks.map(function (v) { return textW(fmt(v, spec), px); }));
      var nVis = vis.filter(Boolean).length, html = [];
      var fid = F.fid;
      if (!horiz) {
        var H = spec.height || 280, m = { l: tickW + 12, r: 8, t: 10, b: 30 };
        var iw = W - m.l - m.r, ih = H - m.t - m.b, band = iw / cats.length;
        var y = function (v) { return m.t + ih - (v - lo) / (hi - lo) * ih; };
        html.push(svgOpen(W, H, 'aria-hidden="true"') + '<defs>' + patternDefs(fid, series.length) + '</defs><g class="grid">');
        ticks.forEach(function (v) { html.push('<line x1="' + m.l + '" x2="' + (W - m.r) + '" y1="' + y(v) + '" y2="' + y(v) + '"/>'); });
        html.push('</g><g class="axis">');
        ticks.forEach(function (v) { html.push('<text x="' + (m.l - 6) + '" y="' + (y(v) + 4) + '" text-anchor="end" font-size="' + px + '">' + esc(fmt(v, spec)) + '</text>'); });
        cats.forEach(function (c, j) { html.push('<text x="' + (m.l + band * j + band / 2) + '" y="' + (H - 10) + '" text-anchor="middle" font-size="' + px + '">' + esc(ellipsize(L(c), px, band - 4)) + '</text>'); });
        html.push('<line x1="' + m.l + '" x2="' + (W - m.r) + '" y1="' + y(0) + '" y2="' + y(0) + '"/></g>');
        cats.forEach(function (c, j) {
          var gx = m.l + band * j + band * 0.12, gw = band * 0.76, k = 0, accP = 0, accN = 0;
          var bw = stacked ? gw : (gw - 2 * (nVis - 1)) / nVis;
          var visIdx = series.map(function (_, i) { return i; }).filter(function (i) { return vis[i]; });
          var lastPos = -1, lastNeg = -1;
          visIdx.forEach(function (i) { var v = +series[i].values[j] || 0; if (v >= 0) lastPos = i; else lastNeg = i; });
          html.push('<g tabindex="0" data-tip="' + j + '" class="cat">');
          visIdx.forEach(function (i) {
            var v = +series[i].values[j] || 0, x0, y0, h;
            if (stacked) {
              x0 = gx;
              if (v >= 0) { y0 = y(accP + v); h = y(accP) - y0; accP += v; } else { y0 = y(accN); h = y(accN + v) - y0; accN += v; }
              if (h > 2 && ((v >= 0 && i !== lastPos) || (v < 0 && i !== lastNeg))) { if (v >= 0) { y0 += 2; h -= 2; } else h -= 2; } // 2 px gap between stacked segments
            } else { x0 = gx + k * (bw + 2); y0 = v >= 0 ? y(v) : y(0); h = Math.abs(y(v) - y(0)); }
            var end = stacked ? (v >= 0 ? (i === lastPos ? 'top' : '') : (i === lastNeg ? 'bottom' : '')) : (v >= 0 ? 'top' : 'bottom');
            html.push('<path class="mark" data-i="' + i + '" d="' + barPath(x0, y0, bw, h, end) + '" style="fill:' + fill(fid, i) + '"/>');
            k++;
          });
          html.push('<rect x="' + (m.l + band * j) + '" y="' + m.t + '" width="' + band + '" height="' + ih + '" fill="transparent"/></g>');
        });
      } else {
        var labW = Math.min(W * 0.38, Math.max.apply(null, cats.map(function (c) { return textW(L(c), px); })) + 10);
        var rowH = stacked ? 30 : Math.max(26, nVis * 14 + 10);
        var m2 = { l: labW + 8, r: tickW / 2 + 8, t: 6, b: 26 }, H2 = m2.t + m2.b + rowH * cats.length;
        var iw2 = W - m2.l - m2.r;
        var x = function (v) { return m2.l + (v - lo) / (hi - lo) * iw2; };
        html.push(svgOpen(W, H2, 'aria-hidden="true"') + '<defs>' + patternDefs(fid, series.length) + '</defs><g class="grid">');
        ticks.forEach(function (v) { html.push('<line y1="' + m2.t + '" y2="' + (H2 - m2.b) + '" x1="' + x(v) + '" x2="' + x(v) + '"/>'); });
        html.push('</g><g class="axis">');
        ticks.forEach(function (v) { html.push('<text y="' + (H2 - 8) + '" x="' + x(v) + '" text-anchor="middle" font-size="' + px + '">' + esc(fmt(v, spec)) + '</text>'); });
        cats.forEach(function (c, j) { html.push('<text x="' + labW + '" y="' + (m2.t + rowH * j + rowH / 2 + 4) + '" text-anchor="end" font-size="' + px + '">' + esc(ellipsize(L(c), px, labW - 4)) + '</text>'); });
        html.push('<line y1="' + m2.t + '" y2="' + (H2 - m2.b) + '" x1="' + x(0) + '" x2="' + x(0) + '"/></g>');
        cats.forEach(function (c, j) {
          var gy = m2.t + rowH * j + rowH * 0.15, gh = rowH * 0.7, k = 0, accP = 0, accN = 0;
          var bh = stacked ? gh : (gh - 2 * (nVis - 1)) / nVis;
          var visIdx = series.map(function (_, i) { return i; }).filter(function (i) { return vis[i]; });
          var lastPos = -1, lastNeg = -1;
          visIdx.forEach(function (i) { var v = +series[i].values[j] || 0; if (v >= 0) lastPos = i; else lastNeg = i; });
          html.push('<g tabindex="0" data-tip="' + j + '" class="cat">');
          visIdx.forEach(function (i) {
            var v = +series[i].values[j] || 0, x0, w, y0;
            if (stacked) {
              y0 = gy;
              if (v >= 0) { x0 = x(accP); w = x(accP + v) - x0; accP += v; } else { x0 = x(accN + v); w = x(accN) - x0; accN += v; }
              if (w > 2 && ((v >= 0 && i !== lastPos) || (v < 0 && i !== lastNeg))) { if (v < 0) x0 += 2; w -= 2; }
            } else { y0 = gy + k * (bh + 2); x0 = v >= 0 ? x(0) : x(v); w = Math.abs(x(v) - x(0)); }
            var end = stacked ? (v >= 0 ? (i === lastPos ? 'right' : '') : (i === lastNeg ? 'left' : '')) : (v >= 0 ? 'right' : 'left');
            html.push('<path class="mark" data-i="' + i + '" d="' + barPath(x0, y0, w, bh, end) + '" style="fill:' + fill(fid, i) + '"/>');
            k++;
          });
          html.push('<rect x="' + m2.l + '" y="' + (m2.t + rowH * j) + '" width="' + iw2 + '" height="' + rowH + '" fill="transparent"/></g>');
        });
      }
      html.push('</svg>');
      F.plot.innerHTML = html.join('');
      var svg = F.plot.firstChild;
      hoverMarks(F, svg, function (g, cx, cy) {
        var j = +g.getAttribute('data-tip');
        svg.querySelectorAll('.hot').forEach(function (x) { x.classList.remove('hot'); });
        g.querySelectorAll('.mark').forEach(function (x) { x.classList.add('hot'); });
        F.fig.classList.add('dimmed');
        var rows = series.map(function (s, i) { return vis[i] ? '<div class="row">' + swatch(fid, i) + '<span>' + esc(L(s.name)) + '</span><b>' + esc(fmt(s.values[j], spec)) + '</b></div>' : ''; }).join('');
        if (stacked && nVis > 1) rows += '<div class="row"><span>' + esc(t('total')) + '</span><b>' + esc(fmt(series.reduce(function (a, s, i) { return a + (vis[i] ? +s.values[j] || 0 : 0); }, 0), spec)) + '</b></div>';
        D.showTipAt(cx, cy, '<div class="t-head">' + esc(L(cats[j])) + '</div>' + rows);
      });
    }
    F.draw = refresh; refresh();
  }

  // ---------- Line ----------
  function line(F) {
    var spec = F.spec, xs = spec.x || [], series = spec.series || [];
    var names;
    function refresh() {
      F.labels();
      names = series.map(function (s) { return L(s.name); });
      F.table.innerHTML = tableHtml([L(spec.xLabel) || ''].concat(names), xs.map(function (x, j) { return [L(x)].concat(series.map(function (s) { return fmt(s.values[j], spec); })); }));
      draw();
    }
    function draw() {
      legendButtons(F, names, draw);
      var vis = series.map(function (_, i) { return !F.hidden[i]; });
      var W = Math.max(280, F.plot.clientWidth), H = spec.height || 280, px = 12, fid = F.fid;
      var vals = []; series.forEach(function (s, i) { if (vis[i]) s.values.forEach(function (v) { if (v != null) vals.push(+v); }); });
      var minV = spec.yMin != null ? spec.yMin : Math.min.apply(null, vals), maxV = spec.yMax != null ? spec.yMax : Math.max.apply(null, vals);
      if (spec.yMin == null && minV > 0 && minV < maxV * 0.5) minV = 0;
      var ticks = niceTicks(minV, maxV, 5), lo = ticks[0], hi = ticks[ticks.length - 1];
      var tickW = Math.max.apply(null, ticks.map(function (v) { return textW(fmt(v, spec), px); }));
      var direct = vis.filter(Boolean).length <= 4 && series.length > 1;
      var endW = direct ? Math.min(W * 0.25, Math.max.apply(null, names.map(function (n) { return textW(n, px, 600); })) + 14) : 10;
      var m = { l: tickW + 12, r: endW, t: 12, b: 30 }, iw = W - m.l - m.r, ih = H - m.t - m.b;
      var X = function (j) { return m.l + (xs.length < 2 ? iw / 2 : j / (xs.length - 1) * iw); };
      var Y = function (v) { return m.t + ih - (v - lo) / (hi - lo) * ih; };
      var html = [svgOpen(W, H, 'aria-hidden="true"'), '<g class="grid">'];
      ticks.forEach(function (v) { html.push('<line x1="' + m.l + '" x2="' + (m.l + iw) + '" y1="' + Y(v) + '" y2="' + Y(v) + '"/>'); });
      html.push('</g><g class="axis">');
      ticks.forEach(function (v) { html.push('<text x="' + (m.l - 6) + '" y="' + (Y(v) + 4) + '" text-anchor="end" font-size="' + px + '">' + esc(fmt(v, spec)) + '</text>'); });
      var every = Math.max(1, Math.ceil(xs.length / Math.max(2, Math.floor(iw / 70))));
      xs.forEach(function (x, j) { if (j % every === 0 || j === xs.length - 1) html.push('<text x="' + X(j) + '" y="' + (H - 10) + '" text-anchor="middle" font-size="' + px + '">' + esc(L(x)) + '</text>'); });
      html.push('</g>');
      var labels = [];
      series.forEach(function (s, i) {
        if (!vis[i]) return;
        var d = '', pen = false;
        s.values.forEach(function (v, j) { if (v == null) { pen = false; return; } d += (pen ? 'L' : 'M') + X(j).toFixed(1) + ',' + Y(+v).toFixed(1); pen = true; });
        html.push('<path class="mark" data-i="' + i + '" d="' + d + '" fill="none" style="stroke:' + color(i) + '" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"' + (cvd() && DASHES[i % 8] ? ' stroke-dasharray="' + DASHES[i % 8] + '"' : '') + '/>');
        if (xs.length <= 30) s.values.forEach(function (v, j) { if (v != null) html.push('<circle class="mark" data-i="' + i + '" cx="' + X(j) + '" cy="' + Y(+v) + '" r="3.5" style="fill:' + color(i) + ';stroke:var(--surface)" stroke-width="1.5"/>'); });
        var lastJ = s.values.length - 1; while (lastJ >= 0 && s.values[lastJ] == null) lastJ--;
        if (direct && lastJ >= 0) labels.push({ y: Y(+s.values[lastJ]), x: X(lastJ), i: i });
      });
      // Direct labels at the line ends, pushed apart so they do not overlap.
      labels.sort(function (a, b) { return a.y - b.y; });
      for (var k = 1; k < labels.length; k++) if (labels[k].y - labels[k - 1].y < 15) labels[k].y = labels[k - 1].y + 15;
      labels.forEach(function (lb) { html.push('<text x="' + (lb.x + 8) + '" y="' + (lb.y + 4) + '" font-size="' + px + '" font-weight="600">' + esc(ellipsize(names[lb.i], px, endW - 10)) + '</text>'); });
      html.push('<line class="cross" x1="0" x2="0" y1="' + m.t + '" y2="' + (m.t + ih) + '" style="stroke:var(--muted)" stroke-dasharray="3 3" visibility="hidden"/>');
      html.push('<rect class="hit" x="' + m.l + '" y="' + m.t + '" width="' + iw + '" height="' + ih + '" fill="transparent" tabindex="0"/></svg>');
      F.plot.innerHTML = html.join('');
      var svg = F.plot.firstChild, cross = svg.querySelector('.cross'), hit = svg.querySelector('.hit'), cur = -1;
      function show(j, cx, cy) {
        cur = j; cross.setAttribute('x1', X(j)); cross.setAttribute('x2', X(j)); cross.setAttribute('visibility', 'visible');
        var rows = series.map(function (s, i) { return vis[i] ? '<div class="row">' + swatch(fid, i) + '<span>' + esc(L(s.name)) + '</span><b>' + esc(fmt(s.values[j], spec)) + '</b></div>' : ''; }).join('');
        D.showTipAt(cx, cy, '<div class="t-head">' + esc(L(xs[j])) + '</div>' + rows);
      }
      function hide() { cross.setAttribute('visibility', 'hidden'); D.hideTip(true); }
      hit.addEventListener('pointermove', function (e) {
        var r = svg.getBoundingClientRect(), sx = (e.clientX - r.left) * (W / r.width);
        var j = Math.round((sx - m.l) / iw * (xs.length - 1)); j = Math.max(0, Math.min(xs.length - 1, j));
        show(j, e.clientX, e.clientY);
      });
      hit.addEventListener('pointerleave', hide);
      hit.addEventListener('focus', function () { var r = hit.getBoundingClientRect(); show(Math.max(0, cur), r.left + r.width / 2, r.top); });
      hit.addEventListener('blur', hide);
      hit.addEventListener('keydown', function (e) {
        var d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0; if (!d) return;
        e.preventDefault(); var j = Math.max(0, Math.min(xs.length - 1, cur + d));
        var r = svg.getBoundingClientRect(); show(j, r.left + X(j) * r.width / W, r.top + m.t * r.height / H);
      });
    }
    F.draw = refresh; refresh();
  }

  // ---------- Donut ----------
  function donut(F) {
    var spec = F.spec, items = spec.items || [];
    var names, total0 = items.reduce(function (a, it) { return a + (+it.value || 0); }, 0);
    function refresh() {
      F.labels();
      names = items.map(function (it) { return L(it.label); });
      F.table.innerHTML = tableHtml(['', L(spec.valueLabel) || '', '%'], items.map(function (it) { return [L(it.label), fmt(it.value, spec), (total0 ? (it.value / total0 * 100).toFixed(1) : '0') + '%']; }));
      draw();
    }
    function draw() {
      legendButtons(F, names, draw);
      var fid = F.fid, W = Math.max(260, F.plot.clientWidth), size = Math.min(260, W), R = size / 2 - 4, r0 = R * 0.62, cx = size / 2, cy = size / 2;
      var vis = items.map(function (_, i) { return !F.hidden[i]; });
      var total = items.reduce(function (a, it, i) { return a + (vis[i] ? +it.value || 0 : 0); }, 0);
      var html = [svgOpen(size, size, 'aria-hidden="true"'), '<defs>' + patternDefs(fid, items.length) + '</defs>'];
      var a0 = -Math.PI / 2;
      items.forEach(function (it, i) {
        if (!vis[i] || !total) return;
        var frac = (+it.value || 0) / total, a1 = a0 + frac * Math.PI * 2;
        if (frac >= 0.9999) a1 = a0 + Math.PI * 2 - 0.0001;
        var large = a1 - a0 > Math.PI ? 1 : 0;
        var p = function (rr, a) { return (cx + rr * Math.cos(a)).toFixed(2) + ',' + (cy + rr * Math.sin(a)).toFixed(2); };
        var d = 'M' + p(R, a0) + 'A' + R + ',' + R + ' 0 ' + large + ' 1 ' + p(R, a1) + 'L' + p(r0, a1) + 'A' + r0 + ',' + r0 + ' 0 ' + large + ' 0 ' + p(r0, a0) + 'Z';
        html.push('<path class="mark" tabindex="0" data-tip="' + i + '" d="' + d + '" style="fill:' + fill(fid, i) + ';stroke:var(--surface)" stroke-width="2"/>');
        a0 = a1;
      });
      html.push('<text x="' + cx + '" y="' + (cy - 2) + '" text-anchor="middle" font-size="22" font-weight="700" style="fill:var(--ink)">' + esc(fmt(total, spec)) + '</text>');
      html.push('<text x="' + cx + '" y="' + (cy + 18) + '" text-anchor="middle" font-size="12" class="muted" style="fill:var(--muted)">' + esc(L(spec.centerLabel) || t('total')) + '</text></svg>');
      F.plot.innerHTML = html.join('');
      F.plot.style.display = 'flex'; F.plot.style.justifyContent = 'center';
      var svg = F.plot.firstChild;
      hoverMarks(F, svg, function (m, x, y) {
        var i = +m.getAttribute('data-tip');
        svg.querySelectorAll('.hot').forEach(function (z) { z.classList.remove('hot'); }); m.classList.add('hot'); F.fig.classList.add('dimmed');
        D.showTipAt(x, y, '<div class="row">' + swatch(fid, i) + '<span>' + esc(names[i]) + '</span><b>' + esc(fmt(items[i].value, spec)) + '</b></div><div class="row"><span></span><b>' + (total ? (items[i].value / total * 100).toFixed(1) : 0) + '%</b></div>');
      });
    }
    F.draw = refresh; refresh();
  }

  // ---------- Flow (layered graph with auto layout) ----------
  function flow(F) {
    var spec = F.spec, nodes = spec.nodes || [], edges = spec.edges || [], steps = spec.steps || [];
    // No direction: left to right when it fits at 85% or more, else top to bottom.
    var auto = !spec.direction, LR = (spec.direction || 'LR').toUpperCase() !== 'TB';
    var byId = {}; nodes.forEach(function (n, i) { byId[n.id] = n; n._i = i; });
    edges = edges.filter(function (e) { return byId[e.from] && byId[e.to]; });
    F.fig.classList.add('flow');
    // Ranks: longest path from the sources, with back edges (cycles) ignored.
    var out = {}, back = {}, seen = {}, rank = {};
    nodes.forEach(function (n) { out[n.id] = []; });
    edges.forEach(function (e, k) { out[e.from].push({ to: e.to, k: k }); });
    function dfs(u) { seen[u] = 1; out[u].forEach(function (o) { if (seen[o.to] === 1) back[o.k] = true; else if (!seen[o.to]) dfs(o.to); }); seen[u] = 2; }
    nodes.forEach(function (n) { if (!seen[n.id]) dfs(n.id); });
    var indeg = {}; nodes.forEach(function (n) { indeg[n.id] = 0; rank[n.id] = 0; });
    edges.forEach(function (e, k) { if (!back[k] && e.from !== e.to) indeg[e.to]++; });
    var queue = nodes.filter(function (n) { return !indeg[n.id]; }).map(function (n) { return n.id; });
    while (queue.length) {
      var u = queue.shift();
      out[u].forEach(function (o) { if (back[o.k] || o.to === u) return; rank[o.to] = Math.max(rank[o.to], rank[u] + 1); if (--indeg[o.to] === 0) queue.push(o.to); });
    }
    nodes.forEach(function (n) { if (n.rank != null) rank[n.id] = n.rank; });
    var maxRank = Math.max.apply(null, nodes.map(function (n) { return rank[n.id]; }).concat([0]));
    var layers = []; for (var r = 0; r <= maxRank; r++) layers.push([]);
    nodes.forEach(function (n) { layers[rank[n.id]].push(n.id); });
    // Order within each rank by the mean position of the neighbors (barycenter), a few sweeps.
    var pos = {};
    function setPos() { layers.forEach(function (ly) { ly.forEach(function (id, i) { pos[id] = i; }); }); }
    setPos();
    var preds = {}, succs = {};
    nodes.forEach(function (n) { preds[n.id] = []; succs[n.id] = []; });
    edges.forEach(function (e, k) { if (!back[k]) { preds[e.to].push(e.from); succs[e.from].push(e.to); } });
    for (var sweep = 0; sweep < 4; sweep++) {
      var down = sweep % 2 === 0;
      for (var li = down ? 1 : layers.length - 2; down ? li < layers.length : li >= 0; li += down ? 1 : -1) {
        var nb = down ? preds : succs;
        layers[li].sort(function (a, b) {
          var ba = nb[a].length ? nb[a].reduce(function (s, x) { return s + pos[x]; }, 0) / nb[a].length : pos[a];
          var bb = nb[b].length ? nb[b].reduce(function (s, x) { return s + pos[x]; }, 0) / nb[b].length : pos[b];
          return ba - bb || pos[a] - pos[b];
        });
        setPos();
      }
    }
    var groups = []; nodes.forEach(function (n) { if (n.group != null && groups.indexOf(n.group) < 0) groups.push(n.group); });
    var groupNames = spec.groups || {};
    var sel = null, step = -1, timer = 0, layout;
    F.labels();
    // Every flow uses stepLayout(), so the description stays on screen also without steps. Without steps, the button row is empty, so hide it.
    if (steps.length) setupSteps(); else F.steps.hidden = true;
    layout = stepLayout(F, draw, allDetails);
    function draw() {
      var px = 13, fid = F.fid, maxW = spec.nodeWidth || (LR ? 150 : 170);
      var hasEdgeLabels = edges.some(function (e) { return e.label; });
      var gapMain = hasEdgeLabels ? 88 : 56, gapCross = 22;
      nodes.forEach(function (n) {
        n._lines = wrapText(L(n.label), px, maxW);
        n._w = Math.max(84, Math.max.apply(null, n._lines.map(function (l) { return textW(l, px, 600); })) + 26);
        n._h = n._lines.length * 17 + 18 + (n.shape === 'db' ? 10 : 0);
      });
      // Size of each layer along the main axis and its length along the cross axis.
      var layerMain = layers.map(function (ly) { return Math.max.apply(null, ly.map(function (id) { return LR ? byId[id]._w : byId[id]._h; }).concat([0])); });
      var layerCross = layers.map(function (ly) { return ly.reduce(function (s, id) { return s + (LR ? byId[id]._h : byId[id]._w); }, 0) + gapCross * Math.max(0, ly.length - 1); });
      var crossMax = Math.max.apply(null, layerCross.concat([0]));
      var pad = 16, mainAt = pad;
      layers.forEach(function (ly, i) {
        var c = pad + (crossMax - layerCross[i]) / 2;
        ly.forEach(function (id) {
          var n = byId[id];
          if (LR) { n._x = mainAt + (layerMain[i] - n._w) / 2; n._y = c; c += n._h + gapCross; }
          else { n._y = mainAt + (layerMain[i] - n._h) / 2; n._x = c; c += n._w + gapCross; }
        });
        mainAt += layerMain[i] + gapMain;
      });
      var Wn = LR ? mainAt - gapMain + pad : crossMax + pad * 2;
      var Hn = LR ? crossMax + pad * 2 : mainAt - gapMain + pad;
      // Back edges loop around the outside, so leave room for them.
      var extra = edges.some(function (e, k) { return back[k] || e.from === e.to; }) ? 36 : 0;
      if (LR) Hn += extra; else Wn += extra;
      var html = [svgOpen(Wn, Hn, 'aria-label="' + esc(L(spec.title) || 'diagram') + '"')];
      html.push('<defs><marker id="' + fid + '-ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0L10,5L0,10z" style="fill:var(--line-2)"/></marker>' +
        '<marker id="' + fid + '-arh" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0L10,5L0,10z" style="fill:var(--accent)"/></marker></defs>');
      html.push('<g class="edges">');
      edges.forEach(function (e, k) {
        var a = byId[e.from], b = byId[e.to], d, lx, ly;
        if (e.from === e.to) {
          if (LR) { var sx = a._x + a._w * 0.7, sy = a._y + a._h; d = 'M' + sx + ',' + sy + 'C' + sx + ',' + (sy + 40) + ' ' + (a._x + a._w * 0.3) + ',' + (sy + 40) + ' ' + (a._x + a._w * 0.3) + ',' + sy; lx = a._x + a._w / 2; ly = sy + 32; }
          else { var sx2 = a._x + a._w, sy2 = a._y + a._h * 0.3; d = 'M' + sx2 + ',' + sy2 + 'C' + (sx2 + 40) + ',' + sy2 + ' ' + (sx2 + 40) + ',' + (a._y + a._h * 0.7) + ' ' + sx2 + ',' + (a._y + a._h * 0.7); lx = sx2 + 34; ly = a._y + a._h / 2; }
        } else if (back[k] || rank[e.to] <= rank[e.from] && rank[e.to] !== rank[e.from]) {
          if (LR) { var y0 = Math.max(a._y + a._h, b._y + b._h) + 30; d = 'M' + (a._x + a._w / 2) + ',' + (a._y + a._h) + 'C' + (a._x + a._w / 2) + ',' + y0 + ' ' + (b._x + b._w / 2) + ',' + y0 + ' ' + (b._x + b._w / 2) + ',' + (b._y + b._h); lx = (a._x + b._x + a._w / 2 + b._w / 2) / 2; ly = y0 - 6; }
          else { var x0 = Math.max(a._x + a._w, b._x + b._w) + 30; d = 'M' + (a._x + a._w) + ',' + (a._y + a._h / 2) + 'C' + x0 + ',' + (a._y + a._h / 2) + ' ' + x0 + ',' + (b._y + b._h / 2) + ' ' + (b._x + b._w) + ',' + (b._y + b._h / 2); lx = x0 - 6; ly = (a._y + b._y + a._h / 2 + b._h / 2) / 2; }
        } else if (rank[e.to] === rank[e.from]) {
          if (LR) { var up = a._y > b._y; var ay = up ? a._y : a._y + a._h, by = up ? b._y + b._h : b._y; d = 'M' + (a._x + a._w / 2) + ',' + ay + 'L' + (b._x + b._w / 2) + ',' + by; lx = (a._x + b._x + a._w / 2 + b._w / 2) / 2 + 6; ly = (ay + by) / 2; }
          else { var lf = a._x > b._x; var ax = lf ? a._x : a._x + a._w, bx = lf ? b._x + b._w : b._x; d = 'M' + ax + ',' + (a._y + a._h / 2) + 'L' + bx + ',' + (b._y + b._h / 2); lx = (ax + bx) / 2; ly = a._y + a._h / 2 - 6; }
        } else if (LR) {
          var x1 = a._x + a._w, y1 = a._y + a._h / 2, x2 = b._x, y2 = b._y + b._h / 2, cx = (x2 - x1) / 2;
          d = 'M' + x1 + ',' + y1 + 'C' + (x1 + cx) + ',' + y1 + ' ' + (x2 - cx) + ',' + y2 + ' ' + x2 + ',' + y2; lx = (x1 + x2) / 2; ly = (y1 + y2) / 2;
        } else {
          var x3 = a._x + a._w / 2, y3 = a._y + a._h, x4 = b._x + b._w / 2, y4 = b._y, cy = (y4 - y3) / 2;
          d = 'M' + x3 + ',' + y3 + 'C' + x3 + ',' + (y3 + cy) + ' ' + x4 + ',' + (y4 - cy) + ' ' + x4 + ',' + y4; lx = (x3 + x4) / 2; ly = (y3 + y4) / 2;
        }
        html.push('<g class="edge mark' + (e.style === 'dashed' ? ' dashed' : '') + '" data-k="' + k + '"><path d="' + d + '" marker-end="url(#' + fid + '-ar)"/>');
        if (e.label) {
          var lt = L(e.label), lw = textW(lt, 11.5) + 8;
          html.push('<rect x="' + (lx - lw / 2) + '" y="' + (ly - 9) + '" width="' + lw + '" height="16" rx="4"/><text x="' + lx + '" y="' + (ly + 3) + '" text-anchor="middle">' + esc(lt) + '</text>');
        }
        html.push('</g>');
      });
      html.push('</g><g class="nodes">');
      nodes.forEach(function (n) {
        var gi = n.group != null ? groups.indexOf(n.group) : -1;
        var stroke = gi >= 0 ? color(gi) : 'var(--line-2)';
        var bg = gi >= 0 ? 'color-mix(in srgb, ' + color(gi) + ' 14%, var(--surface))' : 'var(--surface)';
        var shape;
        if (n.shape === 'db') {
          var ex = 6, x = n._x, y = n._y, w = n._w, h = n._h;
          shape = '<path class="shape" d="M' + x + ',' + (y + ex) + 'A' + (w / 2) + ',' + ex + ' 0 0 1 ' + (x + w) + ',' + (y + ex) + 'V' + (y + h - ex) + 'A' + (w / 2) + ',' + ex + ' 0 0 1 ' + x + ',' + (y + h - ex) + 'Z" style="fill:' + bg + ';stroke:' + stroke + '"/><path d="M' + x + ',' + (y + ex) + 'A' + (w / 2) + ',' + ex + ' 0 0 0 ' + (x + w) + ',' + (y + ex) + '" fill="none" style="stroke:' + stroke + '" stroke-width="1.5"/>';
        } else {
          var rx = n.shape === 'pill' ? n._h / 2 : n.shape === 'square' ? 2 : 8;
          shape = '<rect x="' + n._x + '" y="' + n._y + '" width="' + n._w + '" height="' + n._h + '" rx="' + rx + '" style="fill:' + bg + ';stroke:' + stroke + '"' + (n.shape === 'dashed' ? ' stroke-dasharray="5 4"' : '') + '/>';
        }
        var ty = n._y + n._h / 2 - (n._lines.length - 1) * 8.5 + 4.5 + (n.shape === 'db' ? 4 : 0);
        var txt = n._lines.map(function (l, i) { return '<tspan x="' + (n._x + n._w / 2) + '" y="' + (ty + i * 17) + '">' + esc(l) + '</tspan>'; }).join('');
        html.push('<g class="node mark" tabindex="0" role="button" data-id="' + esc(n.id) + '" aria-label="' + esc(L(n.label)) + '">' + shape + '<text text-anchor="middle" font-weight="600">' + txt + '</text></g>');
      });
      html.push('</g></svg>');
      F.plot.innerHTML = html.join('');
      var svg = F.plot.firstChild, avail = F.plot.clientWidth || Wn;
      if (auto && LR && avail / Wn < 0.85) { LR = false; draw(); LR = true; return; }
      var scale = Math.min(1, avail / Wn);
      if (scale < 0.62) scale = 0.62; // keep labels readable, scroll the rest
      svg.setAttribute('width', Math.round(Wn * scale)); svg.setAttribute('height', Math.round(Hn * scale));
      if (F.legend) F.legend.hidden = !groups.length;
      if (groups.length && F.legend) {
        F.legend.hidden = false;
        F.legend.innerHTML = groups.map(function (g, i) { return '<span class="legend-item" style="display:inline-flex;align-items:center;gap:6px;padding:1px 8px">' + swatch(fid, i) + '<span>' + esc(L(groupNames[g]) || g) + '</span></span>'; }).join('');
      }
      bindNodes(svg);
      applyHighlight();
    }
    function neighbors(id) {
      var ns = [id], es = [];
      edges.forEach(function (e, k) { if (e.from === id || e.to === id) { es.push(k); ns.push(e.from === id ? e.to : e.from); } });
      return { nodes: ns, edges: es };
    }
    function applyHighlight() {
      var svg = F.plot.firstChild; if (!svg) return;
      var hot = null;
      if (step >= 0 && steps[step]) {
        var s = steps[step], ids = s.nodes || [];
        var es = s.edges ? s.edges.map(function (x) { var p = x.split('>'); return edges.findIndex(function (e) { return e.from === p[0].trim() && e.to === p[1].trim(); }); }) :
          edges.map(function (e, k) { return ids.indexOf(e.from) >= 0 && ids.indexOf(e.to) >= 0 ? k : -1; });
        hot = { nodes: ids, edges: es };
      } else if (sel) hot = neighbors(sel);
      F.fig.classList.toggle('dimmed', !!hot);
      svg.querySelectorAll('.node').forEach(function (g) { g.classList.toggle('hot', !!hot && hot.nodes.indexOf(g.getAttribute('data-id')) >= 0); });
      svg.querySelectorAll('.edge').forEach(function (g) {
        var on = !!hot && hot.edges.indexOf(+g.getAttribute('data-k')) >= 0;
        g.classList.toggle('hot', on); g.querySelector('path').setAttribute('marker-end', 'url(#' + F.fid + (on ? '-arh)' : '-ar)'));
      });
      F.detail.innerHTML = step >= 0 && steps[step] ? stepHTML(step) : sel ? nodeHTML(sel) : hintHTML();
    }
    function stepHTML(i) { return '<b>' + esc(t('stepOf', { i: i + 1, n: steps.length })) + '</b>' + L(steps[i].text); }
    function nodeHTML(id) {
      var n = byId[id], ins = edges.filter(function (e) { return e.to === id; }).map(function (e) { return L(byId[e.from].label) + (e.label ? ' (' + L(e.label) + ')' : ''); });
      var outs = edges.filter(function (e) { return e.from === id; }).map(function (e) { return L(byId[e.to].label) + (e.label ? ' (' + L(e.label) + ')' : ''); });
      return '<b>' + esc(L(n.label)) + '</b>' + (n.desc ? '<div>' + L(n.desc) + '</div>' : '') +
        (ins.length ? '<div class="hint">← ' + esc(ins.join(', ')) + '</div>' : '') + (outs.length ? '<div class="hint">→ ' + esc(outs.join(', ')) + '</div>' : '');
    }
    function hintHTML() { return '<span class="hint">' + esc(L(spec.hint) || t('clickHint')) + '</span>'; }
    function allDetails() { return steps.map(function (_, i) { return stepHTML(i); }).concat(nodes.map(function (n) { return nodeHTML(n.id); }), [hintHTML()]); }
    function bindNodes(svg) {
      svg.addEventListener('click', function (e) {
        var g = e.target.closest('.node');
        stopPlay(); step = -1; syncSteps();
        sel = g && sel !== g.getAttribute('data-id') ? g.getAttribute('data-id') : null; applyHighlight();
      });
      svg.addEventListener('keydown', function (e) {
        var g = e.target.closest('.node'); if (!g) return;
        if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); g.dispatchEvent(new MouseEvent('click', { bubbles: true })); }
        if (e.key === 'Escape') { sel = null; applyHighlight(); }
      });
    }
    function setupSteps() {
      F.steps.innerHTML = btn('', 'data-a="prev"') + btn('', 'data-a="play"') + btn('', 'data-a="next"') + btn('', 'data-a="all"') + '<span class="count"></span>';
      F.steps.addEventListener('click', function (e) {
        var b = e.target.closest('button[data-a]'); if (!b) return;
        var a = b.getAttribute('data-a');
        if (a === 'prev') { stopPlay(); go(step <= 0 ? steps.length - 1 : step - 1, true); }
        else if (a === 'next') { stopPlay(); go(step >= steps.length - 1 ? 0 : step + 1, true); }
        else if (a === 'all') { stopPlay(); go(-1); }
        else if (timer) stopPlay(); else { if (step >= steps.length - 1) step = -1; go(step + 1, true); timer = setInterval(function () { if (step >= steps.length - 1) stopPlay(); else go(step + 1, true); }, 2400); syncSteps(); }
      });
    }
    function stopPlay() { if (timer) { clearInterval(timer); timer = 0; syncSteps(); } }
    // A button or Play moves to a step whose nodes can be off screen. Scroll them into view.
    function go(i, reveal) {
      step = i; sel = null; syncSteps(); applyHighlight();
      var rs = reveal && F.plot.firstChild ? Array.prototype.map.call(F.plot.querySelectorAll('.node.hot'), function (g) { return g.getBoundingClientRect(); }) : [];
      if (rs.length) layout.reveal(Math.min.apply(null, rs.map(function (r) { return r.top; })), Math.max.apply(null, rs.map(function (r) { return r.bottom; })));
    }
    function syncSteps() {
      if (!steps.length) return;
      var bs = F.steps.querySelectorAll('button');
      bs[0].textContent = '← ' + t('prev'); bs[1].textContent = timer ? t('pause') : '▶ ' + t('play'); bs[2].textContent = t('nextStep') + ' →'; bs[3].textContent = t('all');
      F.steps.querySelector('.count').textContent = step >= 0 ? (step + 1) + ' / ' + steps.length : '';
    }
    syncSteps();
    F.draw = function () { F.labels(); syncSteps(); layout.draw(); };
    layout.draw();
  }

  // ---------- Sequence ----------
  function sequence(F) {
    var spec = F.spec, actors = spec.actors || [], msgs = spec.messages || [];
    var idx = {}; actors.forEach(function (a, i) { idx[a.id] = i; });
    F.fig.classList.add('seq');
    var step = -1, timer = 0;
    F.labels();
    F.steps.innerHTML = btn('', 'data-a="prev"') + btn('', 'data-a="play"') + btn('', 'data-a="next"') + btn('', 'data-a="all"') + '<span class="count"></span>';
    var layout = stepLayout(F, render, function () { return msgs.map(function (m, k) { return detailHTML(k); }).concat([detailHTML(-1)]); });
    function render() {
      var W0 = Math.max(320, F.plot.clientWidth), px = 12;
      var minCol = Math.max.apply(null, actors.map(function (a) { return textW(L(a.label), 13, 600) + 18; }).concat(msgs.filter(function (m) { return m.from !== m.to; }).map(function (m) { return textW(L(m.label), px) / Math.abs((idx[m.to] || 0) - (idx[m.from] || 0)) + 30; })).concat([110]));
      var colW = Math.max(minCol, (W0 - 20) / actors.length), W = colW * actors.length + 20;
      // A self-message label starts right of its lifeline. Widen the drawing when that label runs past the right edge.
      // The last actor's self-message label goes left of its lifeline instead (see below).
      msgs.forEach(function (m, k) {
        var a = idx[m.from];
        if (a == null || a !== idx[m.to] || a === actors.length - 1) return;
        W = Math.max(W, 10 + colW * a + colW / 2 + 40 + textW((k + 1) + '. ' + L(m.label), px) + 12);
      });
      var top = 44, rowH = 40, H = top + 20 + msgs.length * rowH + 50;
      var X = function (i) { return 10 + colW * i + colW / 2; };
      var fid = F.fid, html = [svgOpen(W, H, 'aria-label="' + esc(L(spec.title) || 'sequence') + '"')];
      html.push('<defs><marker id="' + fid + '-ar" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0L10,5L0,10z" style="fill:var(--muted)"/></marker>' +
        '<marker id="' + fid + '-arh" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0L10,5L0,10z" style="fill:var(--accent)"/></marker></defs>');
      actors.forEach(function (a, i) {
        var lw = Math.min(colW - 12, textW(L(a.label), 13, 600) + 22);
        html.push('<line class="life" x1="' + X(i) + '" x2="' + X(i) + '" y1="' + top + '" y2="' + (H - 34) + '"/>');
        [6, H - 34].forEach(function (y) { html.push('<g class="actor"><rect x="' + (X(i) - lw / 2) + '" y="' + y + '" width="' + lw + '" height="28" rx="6"/><text x="' + X(i) + '" y="' + (y + 18.5) + '" text-anchor="middle">' + esc(ellipsize(L(a.label), 13, lw - 10)) + '</text></g>'); });
      });
      msgs.forEach(function (m, k) {
        var a = idx[m.from], b = idx[m.to], y = top + 22 + k * rowH, d, tx, anchor = 'middle';
        if (a == null || b == null) return;
        var cls = 'msg' + (m.reply ? ' reply' : '') + (step >= 0 && k > step ? ' future' : '') + (k === step ? ' cur' : '');
        var self = a === b, lastSelf = self && a === actors.length - 1, lw = self ? textW((k + 1) + '. ' + L(m.label), px) : 0;
        if (self) { d = 'M' + X(a) + ',' + (y - 6) + 'h34v16h-34'; if (lastSelf) { tx = X(a) - 8; anchor = 'end'; } else { tx = X(a) + 40; anchor = 'start'; } }
        else { var dir = b > a ? 1 : -1; d = 'M' + (X(a) + dir * 2) + ',' + (y + 8) + 'L' + (X(b) - dir * 2) + ',' + (y + 8); tx = (X(a) + X(b)) / 2; }
        html.push('<g class="' + cls + '" data-k="' + k + '" tabindex="0" role="button"><rect x="' + (lastSelf ? X(a) - 12 - lw : Math.min(X(a), X(b)) - 4) + '" y="' + (y - 14) + '" width="' + (self ? 50 + lw : Math.abs(X(b) - X(a)) + 8) + '" height="30" fill="transparent"/>' +
          '<path d="' + d + '" marker-end="url(#' + fid + (k === step ? '-arh' : '-ar') + ')"/>' +
          '<text x="' + tx + '" y="' + (y + 2) + '" text-anchor="' + anchor + '"><tspan class="num">' + (k + 1) + '. </tspan>' + esc(L(m.label)) + '</text></g>');
      });
      html.push('</svg>');
      F.plot.innerHTML = html.join('');
      var svg = F.plot.firstChild;
      svg.addEventListener('click', function (e) { var g = e.target.closest('.msg'); if (g) { stopPlay(); go(+g.getAttribute('data-k')); } });
      svg.addEventListener('keydown', function (e) { var g = e.target.closest('.msg'); if (g && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); stopPlay(); go(+g.getAttribute('data-k')); } });
      sync();
    }
    function detailHTML(k) {
      if (k < 0) return '<span class="hint">' + esc(L(spec.hint) || t('clickHint')) + '</span>';
      var m = msgs[k], fa = actors[idx[m.from]], ta = actors[idx[m.to]];
      return '<b>' + (k + 1) + '. ' + esc(L(fa.label)) + ' → ' + esc(L(ta.label)) + ': ' + esc(L(m.label)) + '</b>' + (m.note ? '<div>' + L(m.note) + '</div>' : '');
    }
    function sync() {
      var bs = F.steps.querySelectorAll('button');
      bs[0].textContent = '← ' + t('prev'); bs[1].textContent = timer ? t('pause') : '▶ ' + t('play'); bs[2].textContent = t('nextStep') + ' →'; bs[3].textContent = t('all');
      F.steps.querySelector('.count').textContent = step >= 0 ? (step + 1) + ' / ' + msgs.length : '';
      F.detail.innerHTML = detailHTML(step);
    }
    function go(i, reveal) {
      step = i;
      var svg = F.plot.firstChild;
      svg.querySelectorAll('.msg').forEach(function (g) {
        var k = +g.getAttribute('data-k');
        g.classList.toggle('future', step >= 0 && k > step); g.classList.toggle('cur', k === step);
        g.querySelector('path').setAttribute('marker-end', 'url(#' + F.fid + (k === step ? '-arh)' : '-ar)'));
      });
      sync();
      // A button or Play moves to a message that can be off screen. Scroll it into view.
      var cur = reveal && svg.querySelector('.msg.cur');
      if (cur) { var r = cur.getBoundingClientRect(); layout.reveal(r.top, r.bottom); }
    }
    function stopPlay() { if (timer) { clearInterval(timer); timer = 0; sync(); } }
    F.steps.addEventListener('click', function (e) {
      var b = e.target.closest('button[data-a]'); if (!b) return;
      var a = b.getAttribute('data-a');
      if (a === 'prev') { stopPlay(); go(step <= 0 ? msgs.length - 1 : step - 1, true); }
      else if (a === 'next') { stopPlay(); go(step >= msgs.length - 1 ? 0 : step + 1, true); }
      else if (a === 'all') { stopPlay(); go(-1); }
      else if (timer) stopPlay();
      else { if (step >= msgs.length - 1) step = -1; go(step + 1, true); timer = setInterval(function () { if (step >= msgs.length - 1) stopPlay(); else go(step + 1, true); }, reduceMotion ? 3500 : 1800); sync(); }
    });
    F.draw = function () { F.labels(); layout.draw(); };
    layout.draw();
  }

  // ---------- Timeline ----------
  function timeline(F) {
    var spec = F.spec, events = spec.events || [];
    var groups = []; events.forEach(function (e) { if (e.group != null && groups.indexOf(e.group) < 0) groups.push(e.group); });
    var groupNames = spec.groups || {};
    var allBtn = doc.createElement('button'); allBtn.type = 'button'; allBtn.className = 'sbtn'; F.acts.appendChild(allBtn);
    var openAll = false;
    allBtn.addEventListener('click', function () { openAll = !openAll; F.plot.querySelectorAll('.desc').forEach(function (d) { d.hidden = !openAll; }); F.plot.querySelectorAll('li > button').forEach(function (b) { b.setAttribute('aria-expanded', String(openAll)); }); labels(); });
    function labels() { F.labels(); allBtn.textContent = openAll ? t('collapseAll') : t('expandAll'); }
    function draw() {
      labels();
      if (F.legend) {
        if (groups.length > 1) {
          F.legend.hidden = false;
          F.legend.innerHTML = groups.map(function (g, i) { return '<button type="button" data-i="' + i + '" aria-pressed="' + (!F.hidden[i]) + '">' + swatch(F.fid, i) + '<span>' + esc(L(groupNames[g]) || g) + '</span></button>'; }).join('');
          F.legend.onclick = function (e) { var b = e.target.closest('button[data-i]'); if (!b) return; var i = +b.getAttribute('data-i'); F.hidden[i] = !F.hidden[i]; draw(); };
        } else F.legend.hidden = true;
      }
      F.plot.innerHTML = '<ol class="tl">' + events.map(function (e, k) {
        var gi = e.group != null ? groups.indexOf(e.group) : 0;
        var did = F.fid + '-d' + k;
        return '<li style="--c:' + color(gi) + '"' + (F.hidden[gi] && e.group != null ? ' hidden' : '') + '><button type="button" aria-expanded="' + openAll + '" aria-controls="' + did + '"' + (e.desc ? '' : ' disabled') + '><span class="when">' + esc(L(e.when)) + '</span><span class="what">' + esc(L(e.title)) + '</span></button>' +
          (e.desc ? '<div class="desc" id="' + did + '"' + (openAll ? '' : ' hidden') + '>' + L(e.desc) + '</div>' : '') + '</li>';
      }).join('') + '</ol>';
    }
    F.plot.addEventListener('click', function (e) {
      var b = e.target.closest('li > button'); if (!b) return;
      var d = doc.getElementById(b.getAttribute('aria-controls')); if (!d) return;
      d.hidden = !d.hidden; b.setAttribute('aria-expanded', String(!d.hidden));
    });
    F.draw = draw; draw();
  }

  // ---------- Tree ----------
  function tree(F) {
    var spec = F.spec;
    var allBtn = doc.createElement('button'); allBtn.type = 'button'; allBtn.className = 'sbtn'; F.acts.appendChild(allBtn);
    var openState = {}, seq = 0;
    function node(n, depth, path) {
      var kids = n.children || [], key = path;
      if (openState[key] == null) openState[key] = n.open != null ? !!n.open : depth < (spec.openDepth != null ? spec.openDepth : 1);
      var exp = kids.length ? ' aria-expanded="' + openState[key] + '"' : '';
      return '<li data-key="' + esc(key) + '"' + exp + '><button type="button" class="tn"' + (kids.length ? '' : ' tabindex="-1"') + '><span class="car">' + (kids.length ? '▸' : '•') + '</span><span class="tl-label">' + esc(L(n.label)) + '</span>' +
        (n.note ? '<span class="tl-note">' + esc(L(n.note)) + '</span>' : '') + '</button>' +
        (kids.length ? '<ul>' + kids.map(function (c, i) { return node(c, depth + 1, path + '.' + i); }).join('') + '</ul>' : '') + '</li>';
    }
    function draw() {
      F.labels(); seq++;
      var anyClosed = Object.keys(openState).some(function (k) { return !openState[k]; });
      allBtn.textContent = anyClosed ? t('expandAll') : t('collapseAll');
      F.plot.innerHTML = '<ul class="tree" role="tree">' + [].concat(spec.root || spec.items || []).map(function (n, i) { return node(n, 0, String(i)); }).join('') + '</ul>';
    }
    F.plot.addEventListener('click', function (e) {
      var b = e.target.closest('.tn'); if (!b) return;
      var li = b.parentElement, key = li.getAttribute('data-key');
      if (!li.hasAttribute('aria-expanded')) return;
      openState[key] = !openState[key]; li.setAttribute('aria-expanded', String(openState[key]));
      var anyClosed = Object.keys(openState).some(function (k) { return !openState[k]; });
      allBtn.textContent = anyClosed ? t('expandAll') : t('collapseAll');
    });
    allBtn.addEventListener('click', function () {
      var anyClosed = Object.keys(openState).some(function (k) { return !openState[k]; });
      Object.keys(openState).forEach(function (k) { openState[k] = anyClosed; }); draw();
    });
    F.draw = draw; draw();
  }

  var TYPES = {
    bar: { fn: bar, legend: true, table: true }, line: { fn: line, legend: true, table: true }, donut: { fn: donut, legend: true, table: true },
    flow: { fn: flow, legend: true, detail: true, steps: true }, sequence: { fn: sequence, detail: true, steps: true },
    timeline: { fn: timeline, legend: true }, tree: { fn: tree }
  };
  var all = [];
  figs.forEach(function (fig, i) {
    var type = fig.getAttribute('data-viz'), def = TYPES[type];
    var src = fig.querySelector('script[type="application/json"]');
    if (!def || !src) return;
    var spec;
    try { spec = JSON.parse(src.textContent); } catch (e) { fig.textContent = 'Invalid figure data: ' + e.message; return; }
    if (!fig.id) fig.id = D.uniqueId('fig-' + (i + 1));
    var F = frame(fig, spec, def);
    try { def.fn(F); } catch (e) { F.plot.textContent = 'Figure error: ' + e.message; if (window.console) console.error(e); return; }
    all.push(F);
    var lastW = F.plot.clientWidth;
    if (window.ResizeObserver) new ResizeObserver(function () {
      var w = F.plot.clientWidth; if (Math.abs(w - lastW) < 4 || !w) return; lastW = w;
      clearTimeout(F._rt); F._rt = setTimeout(F.draw, 80);
    }).observe(fig);
  });
  D.onLang(function () { all.forEach(function (F) { F.draw(); }); });
  doc.addEventListener('docpage:cvd', function () { all.forEach(function (F) { F.draw(); }); });
})();
