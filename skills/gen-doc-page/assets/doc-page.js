/* gen-doc-page: core page UI (preferences, language, outline, sidebar, search, glossary, tooltips). */
(function () {
  'use strict';
  var doc = document, root = doc.documentElement;
  var PAGE = JSON.parse(doc.getElementById('doc-page-data').textContent);
  var LANGS = PAGE.languages; // [{code, label, name}]
  var params = new URLSearchParams(location.search);
  var $ = function (id) { return doc.getElementById(id); };
  var qsa = function (sel, el) { return Array.prototype.slice.call((el || doc).querySelectorAll(sel)); };
  var reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---------- Storage ----------
  function load(k) { try { return localStorage.getItem('docpage.' + k); } catch (e) { return null; } }
  function store(k, v) { try { localStorage.setItem('docpage.' + k, v); } catch (e) { /* private mode */ } }

  // ---------- UI strings ----------
  var I18N = {
    en: {
      skip: 'Skip to content', search: 'Search', searchPh: 'Search', clear: 'Clear search', scope: 'Search scope',
      scopePage: 'Whole page', scopeSection: 'Current section', scopePageT: 'Search the whole page', scopeSectionT: 'Search only the section you are reading',
      top: 'Move to top', theme: 'Theme', themeSystem: 'System theme', themeLight: 'Light theme', themeDark: 'Dark theme',
      width: 'Page width', wStandard: 'Standard', wWide: 'Wide', wFull: 'Full', next: 'next',
      fontSize: 'Zoom', fontDec: 'Zoom out', fontInc: 'Zoom in', fontPct: 'Zoom in percent', reset: 'Reset',
      cvd: 'Color vision deficiency colors', codeView: 'Code view', wrap: 'Line wrap', split: 'Side by side diff',
      full: 'Show whole files', ws: 'Ignore whitespace', outline: 'Outline', collapse: 'Collapse the outline', expand: 'Pin the outline open',
      resize: 'Resize the outline', glossary: 'Glossary', usedIn: 'Used in', notUsed: 'Not used in the text', refs: 'References',
      seeGlossary: 'Glossary entry', copy: 'Copy', copied: 'Copied', noMatch: 'No matches', matches: '{n} matches', oneMatch: '1 match',
      moreMatches: '{n} more matches. Type more to narrow the search.', inSection: 'in {s}', lang: 'Language',
      table: 'Table', chart: 'Chart', prev: 'Previous', nextStep: 'Next', play: 'Play', pause: 'Pause', all: 'Show all', resetView: 'Reset',
      expandAll: 'Expand all', collapseAll: 'Collapse all', clickHint: 'Select an item to see its details.',
      unchanged: '{n} unchanged lines', same: 'No differences', total: 'Total', stepOf: 'Step {i} of {n}',
      close: 'Close', help: 'Keyboard shortcuts', shortcuts: 'Keyboard shortcuts', copyOld: 'Copy the original code', copyNew: 'Copy the new code', oldCode: 'Original', newCode: 'New',
      kSearch: 'Search', kOutline: 'Collapse or expand the outline', kCvd: 'Color vision deficiency colors', kCode: 'Show or hide the Code view settings',
      kFont: 'Show or hide the zoom settings', kWidth: 'Change the page width', kTop: 'Move to top', kLang: 'Change the language', kLangMenu: 'Open or close the language menu', kHelp: 'Show or hide this list', kEsc: 'Close the pop-up that has the focus, else the last one opened', kZoomKeys: 'Zoom panel', kZoomStep: 'Zoom out, zoom in', kZoomReset: 'Reset the zoom to 100%',
      on: 'on', off: 'off', theme_set: 'Theme: {v}', width_set: 'Page width: {v}', font_set: 'Zoom: {v}%', lang_set: 'Language: {v}'
    },
    ko: {
      skip: '본문으로 건너뛰기', search: '검색', searchPh: '검색', clear: '검색어 지우기', scope: '검색 범위',
      scopePage: '전체 페이지', scopeSection: '현재 섹션', scopePageT: '페이지 전체에서 검색', scopeSectionT: '지금 읽는 섹션에서만 검색',
      top: '맨 위로', theme: '테마', themeSystem: '시스템 테마', themeLight: '라이트 테마', themeDark: '다크 테마',
      width: '페이지 너비', wStandard: '기본', wWide: '넓게', wFull: '전체', next: '다음',
      fontSize: '확대/축소', fontDec: '축소', fontInc: '확대', fontPct: '확대 비율 (퍼센트)', reset: '초기화',
      cvd: '색각 이상 색상', codeView: '코드 보기', wrap: '줄 바꿈', split: '나란히 비교',
      full: '파일 전체 보기', ws: '공백 무시', outline: '목차', collapse: '목차 접기', expand: '목차 고정',
      resize: '목차 너비 조절', glossary: '용어집', usedIn: '사용 위치', notUsed: '본문에서 사용하지 않음', refs: '참고 자료',
      seeGlossary: '용어집 항목', copy: '복사', copied: '복사됨', noMatch: '결과 없음', matches: '{n}개 결과', oneMatch: '1개 결과',
      moreMatches: '결과가 {n}개 더 있습니다. 검색어를 더 입력하세요.', inSection: '{s}에서', lang: '언어',
      table: '표', chart: '차트', prev: '이전', nextStep: '다음', play: '재생', pause: '일시 정지', all: '모두 보기', resetView: '초기화',
      expandAll: '모두 펼치기', collapseAll: '모두 접기', clickHint: '항목을 선택하면 자세한 내용이 나옵니다.',
      unchanged: '변경 없는 {n}줄', same: '차이 없음', total: '합계', stepOf: '{n}단계 중 {i}단계',
      close: '닫기', help: '단축키', shortcuts: '단축키', copyOld: '원래 코드 복사', copyNew: '새 코드 복사', oldCode: '원래', newCode: '새 코드',
      kSearch: '검색', kOutline: '목차 접기 또는 펼치기', kCvd: '색각 이상 색상', kCode: '코드 보기 설정 보이기 또는 숨기기',
      kFont: '확대/축소 설정 보이기 또는 숨기기', kWidth: '페이지 너비 바꾸기', kTop: '맨 위로', kLang: '언어 바꾸기', kLangMenu: '언어 메뉴 열기 또는 닫기', kHelp: '이 목록 보이기 또는 숨기기', kEsc: '포커스가 있는 팝업 닫기, 없으면 마지막에 연 팝업 닫기', kZoomKeys: '확대/축소 패널', kZoomStep: '축소, 확대', kZoomReset: '100%로 초기화',
      on: '켜짐', off: '꺼짐', theme_set: '테마: {v}', width_set: '페이지 너비: {v}', font_set: '확대/축소: {v}%', lang_set: '언어: {v}'
    }
  };
  var state = { lang: LANGS[0].code };
  function t(key, vars) {
    var s = (I18N[state.lang] && I18N[state.lang][key]) || I18N.en[key] || key;
    if (vars) Object.keys(vars).forEach(function (k) { s = s.split('{' + k + '}').join(vars[k]); });
    return s;
  }
  // A localized value is a string or an object keyed by language code.
  function L(v, lang) {
    if (v == null) return '';
    if (typeof v !== 'object') return String(v);
    lang = lang || state.lang;
    if (v[lang] != null) return v[lang];
    for (var i = 0; i < LANGS.length; i++) if (v[LANGS[i].code] != null) return v[LANGS[i].code];
    return '';
  }
  function esc(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  // Stacked label: all languages in one grid cell, so the widest one sets the width.
  function stackHtml(fn) {
    if (LANGS.length < 2) return '<span>' + esc(fn(state.lang)) + '</span>';
    return '<span class="lstack">' + LANGS.map(function (l) {
      return '<span data-l="' + l.code + '"' + (l.code === state.lang ? '' : ' data-off') + ' lang="' + l.code + '-x-ui">' + esc(fn(l.code)) + '</span>';
    }).join('') + '</span>';
  }
  function tIn(lang, key) { return (I18N[lang] && I18N[lang][key]) || I18N.en[key] || key; }
  var live = $('live');
  function announce(msg) { live.textContent = ''; setTimeout(function () { live.textContent = msg; }, 30); }

  // ---------- Language ----------
  var langStyle = doc.createElement('style');
  langStyle.textContent = LANGS.map(function (l) {
    return 'html:not([data-lang="' + l.code + '"]) [lang="' + l.code + '"]:not(html) { display: none !important; }';
  }).join('\n');
  doc.head.appendChild(langStyle);
  var langListeners = [];
  function onLang(fn) { langListeners.push(fn); }
  function applyI18n() {
    qsa('[data-i18n]').forEach(function (el) {
      var key = el.getAttribute('data-i18n');
      el.innerHTML = stackHtml(function (lc) { return tIn(lc, key); });
    });
    qsa('[data-i18n-attr]').forEach(function (el) {
      el.getAttribute('data-i18n-attr').split(',').forEach(function (pair) {
        var p = pair.split(':'); el.setAttribute(p[0], t(p[1]));
      });
    });
  }
  function syncStacks() {
    qsa('.lstack > [data-l]').forEach(function (s) {
      if (s.getAttribute('data-l') === state.lang) s.removeAttribute('data-off'); else s.setAttribute('data-off', '');
    });
  }
  var langBtn = $('btn-lang');
  function applyLang(code, quiet) {
    if (!LANGS.some(function (l) { return l.code === code; })) code = LANGS[0].code;
    state.lang = code;
    root.setAttribute('data-lang', code);
    root.setAttribute('lang', code);
    doc.title = L(PAGE.title);
    store('lang.' + PAGE.id, code);
    applyI18n(); syncStacks(); syncWidthBtn(); syncLangBtn();
    langListeners.forEach(function (fn) { fn(code); });
    if (!quiet) announce(t('lang_set', { v: langName(code) }));
  }
  function langName(code) { var l = LANGS.filter(function (x) { return x.code === code; })[0]; return l ? l.name : code; }
  function nextLang() { var i = LANGS.findIndex(function (l) { return l.code === state.lang; }); return LANGS[(i + 1) % LANGS.length].code; }
  // The language button morphs its label. 2 languages: a click switches. 3 languages: a click goes to the next one,
  // and dots under the label show the position. 4 or more: a click opens a menu with the native names.
  // The labels use "<code>-x-ui" as lang, so the right font shows and the language CSS does not hide them.
  var LANG_MODE = LANGS.length >= 4 ? 'menu' : LANGS.length === 3 ? 'dots' : 'toggle';
  var langMenu = null, langItems = [];
  function syncLangBtn() {
    if (langBtn.hidden) return;
    var label = tIn(state.lang, 'lang') + ': ' + langName(state.lang) + (LANG_MODE === 'menu' ? '' : ' \u2192 ' + langName(nextLang()));
    langBtn.setAttribute('aria-label', label); langBtn.title = label;
    if (LANG_MODE === 'dots') qsa('.lang-dots i', langBtn).forEach(function (d, i) { d.classList.toggle('on', LANGS[i].code === state.lang); });
    langItems.forEach(function (it) { it.setAttribute('aria-checked', String(it.getAttribute('data-code') === state.lang)); });
  }
  var showLangBtn = LANGS.length > 1 && (PAGE.langButton !== 'param' || params.get('lang-mode') === 'on');
  if (showLangBtn) {
    langBtn.hidden = false;
    langBtn.innerHTML = '<span class="lstack">' + LANGS.map(function (l) { return '<span data-l="' + l.code + '" lang="' + l.code + '-x-ui">' + esc(l.label) + '</span>'; }).join('') + '</span>' +
      (LANG_MODE === 'dots' ? '<span class="lang-dots" aria-hidden="true">' + LANGS.map(function () { return '<i></i>'; }).join('') + '</span>' : '');
    langBtn.classList.add('mode-' + LANG_MODE);
    if (LANG_MODE === 'menu') {
      var anchor = doc.createElement('span'); anchor.className = 'pop-anchor';
      langBtn.parentNode.insertBefore(anchor, langBtn); anchor.appendChild(langBtn);
      langMenu = doc.createElement('div'); langMenu.className = 'pop lang-menu'; langMenu.id = 'lang-menu'; langMenu.setAttribute('role', 'menu'); langMenu.hidden = true;
      langMenu.innerHTML = LANGS.map(function (l) {
        return '<button type="button" role="menuitemradio" data-code="' + l.code + '"><span class="lm-code" lang="' + l.code + '-x-ui">' + esc(l.label) + '</span><span class="lm-name" lang="' + l.code + '-x-ui">' + esc(l.name) + '</span><span class="lm-chk" aria-hidden="true">\u2713</span></button>';
      }).join('');
      anchor.appendChild(langMenu);
      langItems = qsa('button', langMenu);
      langBtn.setAttribute('aria-haspopup', 'menu'); langBtn.setAttribute('aria-expanded', 'false'); langBtn.setAttribute('aria-controls', 'lang-menu');
    } else langBtn.addEventListener('click', function () { applyLang(nextLang()); });
  }

  // ---------- Theme, width, color vision deficiency ----------
  var themeBtns = qsa('[data-theme-btn]');
  function applyTheme(mode, quiet) {
    root.setAttribute('data-theme', mode);
    themeBtns.forEach(function (b) { b.setAttribute('aria-checked', String(b.getAttribute('data-theme-btn') === mode)); b.tabIndex = b.getAttribute('data-theme-btn') === mode ? 0 : -1; });
    store('theme', mode);
    if (!quiet) announce(t('theme_set', { v: t('theme' + mode[0].toUpperCase() + mode.slice(1)) }));
  }
  themeBtns.forEach(function (b) { b.addEventListener('click', function () { applyTheme(b.getAttribute('data-theme-btn')); }); });
  radioKeys($('theme'), themeBtns);

  var WIDTHS = ['standard', 'wide', 'full'];
  var widthBtn = $('btn-width');
  function widthKey(w) { return 'w' + w[0].toUpperCase() + w.slice(1); }
  function syncWidthBtn() {
    var w = root.getAttribute('data-width') || 'standard';
    var n = WIDTHS[(WIDTHS.indexOf(w) + 1) % WIDTHS.length];
    var label = t('width') + ': ' + t(widthKey(w)) + ' (' + t('next') + ': ' + t(widthKey(n)) + ')';
    widthBtn.setAttribute('aria-label', label); widthBtn.title = label;
  }
  function applyWidth(w, quiet) {
    root.setAttribute('data-width', w); store('width', w); syncWidthBtn();
    if (!quiet) announce(t('width_set', { v: t(widthKey(w)) }));
    window.dispatchEvent(new Event('resize'));
  }
  widthBtn.addEventListener('click', function () {
    var w = root.getAttribute('data-width') || 'standard';
    applyWidth(WIDTHS[(WIDTHS.indexOf(w) + 1) % WIDTHS.length]);
  });

  var cvdBtn = $('btn-cvd');
  function applyCvd(on, quiet) {
    root.classList.toggle('cvd', on); cvdBtn.setAttribute('aria-pressed', String(on)); store('cvd', on ? 'on' : 'off');
    if (!quiet) announce(t('cvd') + ': ' + t(on ? 'on' : 'off'));
    doc.dispatchEvent(new CustomEvent('docpage:cvd', { detail: on }));
  }
  cvdBtn.addEventListener('click', function () { applyCvd(!root.classList.contains('cvd')); });

  // ---------- Text size ----------
  var FONT_MIN = 50, FONT_MAX = 200, FONT_STEP = 10;
  var fontBtn = $('btn-font'), fontPop = $('font-pop'), fontRange = $('font-range'), fontNum = $('font-num');
  var fontDec = $('font-dec'), fontInc = $('font-inc'), fontReset = $('font-reset');
  function curFont() { return Math.round(parseFloat(getComputedStyle(root).getPropertyValue('--fs') || '1') * 100); }
  function applyFont(pct, quiet) {
    pct = Math.max(FONT_MIN, Math.min(FONT_MAX, Math.round(pct)));
    root.style.setProperty('--fs', String(pct / 100)); store('font', String(pct));
    fontRange.value = pct; fontNum.value = pct;
    fontDec.disabled = pct <= FONT_MIN; fontInc.disabled = pct >= FONT_MAX; fontReset.disabled = pct === 100;
    if (!quiet) announce(t('font_set', { v: pct }));
    window.dispatchEvent(new Event('resize'));
  }
  fontRange.addEventListener('input', function () { applyFont(+fontRange.value, true); });
  fontRange.addEventListener('change', function () { announce(t('font_set', { v: fontRange.value })); });
  fontDec.addEventListener('click', function () { applyFont(Math.ceil(curFont() / FONT_STEP) * FONT_STEP - FONT_STEP); });
  fontInc.addEventListener('click', function () { applyFont(Math.floor(curFont() / FONT_STEP) * FONT_STEP + FONT_STEP); });
  fontReset.addEventListener('click', function () { applyFont(100); });
  fontNum.addEventListener('input', function () { fontNum.value = fontNum.value.replace(/[^0-9]/g, ''); });
  function commitFontNum() { var v = parseInt(fontNum.value, 10); if (isNaN(v)) fontNum.value = curFont(); else applyFont(v); }
  fontNum.addEventListener('change', commitFontNum);
  // Keys while the zoom panel has the focus: left and right arrows zoom out and in, r resets.
  function stepFont(d) { var c = curFont(); applyFont(d < 0 ? Math.ceil(c / FONT_STEP) * FONT_STEP - FONT_STEP : Math.floor(c / FONT_STEP) * FONT_STEP + FONT_STEP); }
  fontPop.addEventListener('keydown', function (e) {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); stepFont(e.key === 'ArrowLeft' ? -1 : 1); }
    else if (e.key === 'r' || e.key === 'R') { e.preventDefault(); e.stopPropagation(); applyFont(100); }
  });
  fontNum.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') { e.preventDefault(); commitFontNum(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); applyFont(curFont() + 1); }
    else if (e.key === 'ArrowDown') { e.preventDefault(); applyFont(curFont() - 1); }
  });

  // ---------- Pop-ups ----------
  // A plain pop-up (the outline) closes on a click outside it. A floating panel (text size, Code view, shortcuts)
  // stays open until its close button, its toggle button, its shortcut key or Escape closes it, so a reader can use
  // the page and watch the effect of each setting. A reader can drag a floating panel by its title.
  var pops = [], opened = [];
  function popup(btn, pop, onOpen, floating) {
    var p = { btn: btn, pop: pop, floating: !!floating };
    p.open = function (focusIn) {
      pops.forEach(function (o) { if (o !== p && !(o.floating && floating)) o.close(false); });
      pop.hidden = false; btn.setAttribute('aria-expanded', 'true');
      if (floating && !pop.dataset.moved) placeFloating(p);
      var focused = onOpen ? onOpen() === true : false; // onOpen returns true when it set the focus itself
      opened = opened.filter(function (o) { return o !== p; }).concat([p]);
      // A floating panel takes the focus itself, so Escape and its keys work at once and no control changes by accident.
      if (focused) { /* done */ }
      else if (floating && !focusIn) { pop.tabIndex = -1; pop.focus({ preventScroll: true }); }
      else { var f = pop.querySelector('input, button:not([disabled]):not([data-close]), a[href]'); if (f) f.focus(); }
    };
    p.close = function (focusBtn) {
      if (pop.hidden) return;
      var hadFocus = pop.contains(doc.activeElement);
      pop.hidden = true; btn.setAttribute('aria-expanded', 'false'); opened = opened.filter(function (o) { return o !== p; });
      if (focusBtn || hadFocus) btn.focus({ preventScroll: true });
    };
    p.toggle = function (focusIn) { if (pop.hidden) p.open(focusIn); else p.close(false); };
    btn.addEventListener('click', function () { if (pop.hidden) p.open(false); else p.close(true); });
    pop.addEventListener('keydown', function (e) { if (e.key === 'Escape') { e.stopPropagation(); p.close(true); } });
    var x = pop.querySelector('[data-close]');
    if (x) x.addEventListener('click', function () { p.close(true); });
    if (floating) dragByHead(pop);
    pops.push(p);
    return p;
  }
  // Below its button, with the right edges in line, inside the window. Panels that are open already move down.
  function placeFloating(p) {
    var r = p.btn.getBoundingClientRect(), w = p.pop.offsetWidth, top = r.bottom + 8;
    pops.forEach(function (o) {
      if (o !== p && o.floating && !o.pop.hidden) {
        var or = o.pop.getBoundingClientRect(), left = Math.min(window.innerWidth - w - 8, r.right - w);
        if (left < or.right && left + w > or.left && top < or.bottom) top = or.bottom + 8;
      }
    });
    p.pop.style.top = Math.round(top) + 'px';
    p.pop.style.left = Math.round(Math.max(8, Math.min(window.innerWidth - w - 8, r.right - w))) + 'px';
  }
  function dragByHead(pop) {
    var head = pop.querySelector('.pop-head'); if (!head) return;
    head.addEventListener('pointerdown', function (e) {
      if (e.target.closest('button')) return;
      e.preventDefault(); head.setPointerCapture(e.pointerId);
      var r = pop.getBoundingClientRect(), dx = e.clientX - r.left, dy = e.clientY - r.top;
      function move(ev) {
        pop.style.left = Math.max(0, Math.min(window.innerWidth - r.width, ev.clientX - dx)) + 'px';
        pop.style.top = Math.max(0, Math.min(window.innerHeight - 40, ev.clientY - dy)) + 'px';
        pop.dataset.moved = '1';
      }
      function up() { head.removeEventListener('pointermove', move); head.removeEventListener('pointerup', up); }
      head.addEventListener('pointermove', move); head.addEventListener('pointerup', up);
    });
  }
  var fontPopup = popup(fontBtn, fontPop, null, true);
  var langPopup = langMenu ? popup(langBtn, langMenu, function () {
    var it = langItems.filter(function (x) { return x.getAttribute('data-code') === state.lang; })[0];
    if (it) { it.focus(); return true; }
  }) : null;
  if (langMenu) {
    langMenu.addEventListener('click', function (e) {
      var it = e.target.closest('button[data-code]'); if (!it) return;
      langPopup.close(true); applyLang(it.getAttribute('data-code'));
    });
    langMenu.addEventListener('keydown', function (e) {
      var i = langItems.indexOf(doc.activeElement), n = langItems.length;
      var to = e.key === 'ArrowDown' ? (i + 1) % n : e.key === 'ArrowUp' ? (i - 1 + n) % n : e.key === 'Home' ? 0 : e.key === 'End' ? n - 1 : -1;
      if (to >= 0) { e.preventDefault(); langItems[to].focus(); }
    });
  }
  var codePopup = popup($('btn-code'), $('code-pop'), null, true);
  var helpPopup = popup($('btn-help'), $('help-pop'), renderHelp, true);
  doc.addEventListener('pointerdown', function (e) {
    pops.forEach(function (p) { if (!p.floating && !p.pop.hidden && !p.pop.contains(e.target) && !p.btn.contains(e.target)) p.close(false); });
  });

  // Arrow keys move between radio buttons in a segmented control.
  function radioKeys(group, btns) {
    group.addEventListener('keydown', function (e) {
      var i = btns.indexOf(doc.activeElement);
      if (i < 0) return;
      var d = (e.key === 'ArrowRight' || e.key === 'ArrowDown') ? 1 : (e.key === 'ArrowLeft' || e.key === 'ArrowUp') ? -1 : 0;
      if (!d) return;
      e.preventDefault();
      var n = btns[(i + d + btns.length) % btns.length]; n.focus(); n.click();
    });
  }

  // ---------- Move to top ----------
  $('btn-top').addEventListener('click', function () {
    window.scrollTo({ top: 0, behavior: reduceMotion ? 'auto' : 'smooth' });
    $('content').focus({ preventScroll: true });
  });
  $('brand').addEventListener('click', function (e) { e.preventDefault(); $('btn-top').click(); });

  // ---------- Top bar height ----------
  var topbar = $('topbar');
  function syncTopbar() { root.style.setProperty('--topbar-h', topbar.offsetHeight + 'px'); }
  if (window.ResizeObserver) new ResizeObserver(syncTopbar).observe(topbar);
  syncTopbar();

  // ---------- Headings, outline, current section ----------
  var page = $('top');
  function slug(s) {
    return (s || '').toLowerCase().trim().replace(/[^\p{L}\p{N}]+/gu, '-').replace(/^-+|-+$/g, '').slice(0, 60) || 'section';
  }
  var usedIds = {};
  qsa('[id]').forEach(function (el) { usedIds[el.id] = true; });
  function uniqueId(base) { var id = base, n = 2; while (usedIds[id]) id = base + '-' + n++; usedIds[id] = true; return id; }
  var heads = [];
  function collectHeads() {
    heads = qsa('.page h2, .page h3').filter(function (h) { return !h.closest('figure, .tabs [role="tabpanel"], details:not([open]), .callout, .card') && !h.closest('[hidden]'); });
    heads.forEach(function (h) {
      if (!h.id) h.id = uniqueId(slug(h.textContent));
    });
  }
  function buildOutline(ol) {
    var html = '', open = false;
    heads.forEach(function (h) {
      var lvl = h.tagName === 'H2' ? 2 : 3;
      // The first h2 of a section links to the section id, so the address shows a short name.
      var sec = lvl === 2 && h.parentElement && h.parentElement.classList.contains('doc-section') && h.parentElement.querySelector('h2') === h ? h.parentElement.id : '';
      var a = '<a href="#' + (sec || h.id) + '" class="lvl' + lvl + '" data-target="' + h.id + '">' + h.innerHTML + '</a>';
      if (lvl === 2) { if (open) html += '</ol></li>'; html += '<li>' + a + '<ol>'; open = true; }
      else html += open ? '<li>' + a + '</li>' : '<li>' + a + '</li>';
    });
    if (open) html += '</ol></li>';
    ol.innerHTML = html;
    qsa('[id]', ol).forEach(function (el) { el.removeAttribute('id'); });
    qsa('.term', ol).forEach(function (el) { el.replaceWith(doc.createTextNode(el.textContent)); });
  }
  var outline = $('outline'), outline2 = $('outline-2');
  function currentHead() {
    var y = topbar.offsetHeight + 24, cur = null;
    for (var i = 0; i < heads.length; i++) { if (heads[i].getBoundingClientRect().top <= y) cur = heads[i]; else break; }
    return cur || heads[0] || null;
  }
  function currentSection() {
    var h = currentHead();
    var s = h && h.closest('.doc-section');
    if (!s) s = page.querySelector('.doc-section');
    return s;
  }
  var spyRaf = 0, lastCur = null;
  function spy() {
    spyRaf = 0;
    var h = currentHead();
    if (h === lastCur) return;
    lastCur = h;
    [outline, outline2].forEach(function (ol) {
      qsa('a[aria-current]', ol).forEach(function (a) { a.removeAttribute('aria-current'); });
      if (!h) return;
      var a = ol.querySelector('a[data-target="' + h.id + '"]');
      if (a) {
        a.setAttribute('aria-current', 'true');
        if (ol === outline) {
          var r = a.getBoundingClientRect(), o = ol.getBoundingClientRect();
          if (r.top < o.top || r.bottom > o.bottom) ol.scrollTop += r.top - o.top - o.height / 3;
        }
      }
    });
    syncScopeTitle();
  }
  window.addEventListener('scroll', function () { if (!spyRaf) spyRaf = requestAnimationFrame(spy); }, { passive: true });
  function flash(el) {
    if (!el) return;
    el.classList.remove('flash'); void el.offsetWidth; el.classList.add('flash');
    setTimeout(function () { el.classList.remove('flash'); }, 1700);
  }
  function revealTarget(el) {
    // Open closed details and inactive tabs that hold the target.
    for (var p = el.parentElement; p; p = p.parentElement) {
      if (p.tagName === 'DETAILS' && !p.open) p.open = true;
      if (p.getAttribute && p.getAttribute('role') === 'tabpanel' && p.hidden) {
        var tab = doc.querySelector('[aria-controls="' + p.id + '"]'); if (tab) tab.click();
      }
      if (p.getAttribute && p.getAttribute('aria-expanded') === 'false' && p.tagName === 'LI') p.setAttribute('aria-expanded', 'true');
    }
  }
  function goTo(id, push) {
    var el = $(id);
    if (!el) return;
    revealTarget(el);
    el.scrollIntoView({ behavior: reduceMotion ? 'auto' : 'smooth', block: 'start' });
    if (push !== false) history.pushState(null, '', '#' + id);
    flash(el);
  }
  doc.addEventListener('click', function (e) {
    var a = e.target.closest && e.target.closest('a[href^="#"]');
    if (!a || e.defaultPrevented || e.metaKey || e.ctrlKey || e.shiftKey) return;
    var id = decodeURIComponent(a.getAttribute('href').slice(1));
    if (!id || !$(id)) return;
    e.preventDefault();
    hideTip(true);
    if (a.closest('#outline-pop')) outlinePopup.close(false);
    goTo(id);
  });
  window.addEventListener('popstate', function () { if (location.hash) goTo(decodeURIComponent(location.hash.slice(1)), false); });

  // ---------- Sidebar ----------
  var sbResize = $('sb-resize');
  function sbWidth() { return parseInt(getComputedStyle(root).getPropertyValue('--sb-w'), 10) || 280; }
  function setSbWidth(w, save) {
    w = Math.max(180, Math.min(Math.min(640, window.innerWidth - 320), Math.round(w)));
    root.style.setProperty('--sb-w', w + 'px'); sbResize.setAttribute('aria-valuenow', w);
    if (save) store('sidebar-width', String(w));
  }
  sbResize.addEventListener('pointerdown', function (e) {
    e.preventDefault(); sbResize.setPointerCapture(e.pointerId); doc.body.classList.add('resizing');
    var startX = e.clientX, startW = sbWidth();
    function move(ev) { setSbWidth(startW + ev.clientX - startX, false); }
    function up() { sbResize.removeEventListener('pointermove', move); sbResize.removeEventListener('pointerup', up); doc.body.classList.remove('resizing'); store('sidebar-width', String(sbWidth())); window.dispatchEvent(new Event('resize')); }
    sbResize.addEventListener('pointermove', move); sbResize.addEventListener('pointerup', up);
  });
  sbResize.addEventListener('dblclick', function () { setSbWidth(280, true); });
  sbResize.addEventListener('keydown', function (e) {
    var d = e.key === 'ArrowLeft' ? -16 : e.key === 'ArrowRight' ? 16 : 0;
    if (e.key === 'Home') { e.preventDefault(); setSbWidth(280, true); }
    if (d) { e.preventDefault(); setSbWidth(sbWidth() + d, true); }
  });
  setSbWidth(sbWidth(), false);
  var outlinePopup = popup($('rail-outline'), $('outline-pop'), function () {
    var a = outline2.querySelector('a[aria-current]'); if (a) a.scrollIntoView({ block: 'center' });
  });
  function applySidebar(collapsed) {
    root.classList.toggle('sb-collapsed', collapsed); store('sidebar', collapsed ? 'collapsed' : 'expanded');
    if (!collapsed) outlinePopup.close(false);
    window.dispatchEvent(new Event('resize'));
  }
  $('sb-collapse').addEventListener('click', function () { applySidebar(true); $('rail-outline').focus(); });
  $('sb-expand').addEventListener('click', function () { applySidebar(false); $('sb-collapse').focus(); });

  // ---------- Tooltip ----------
  var tip = $('tip'), tipOwner = null, tipTimer = 0, tipPinned = false;
  function placeTip(x, y, below) {
    tip.style.left = '0px'; tip.style.top = '0px';
    var w = tip.offsetWidth, h = tip.offsetHeight, vw = window.innerWidth, vh = window.innerHeight;
    var left = Math.max(8, Math.min(vw - w - 8, x - w / 2));
    var top = below + 8;
    if (top + h > vh - 8) top = y - h - 8;
    tip.style.left = left + 'px'; tip.style.top = Math.max(8, top) + 'px';
  }
  function showTipFor(el, html, cls) {
    tip.className = 'dtip' + (cls ? ' ' + cls : '');
    tip.innerHTML = html; tip.hidden = false; tipOwner = el;
    var r = el.getBoundingClientRect();
    placeTip(r.left + r.width / 2, r.top, r.bottom);
  }
  function showTipAt(x, y, html) {
    tip.className = 'dtip data'; tip.innerHTML = html; tip.hidden = false; tipOwner = null;
    placeTip(x, y - 12, y + 12);
  }
  function hideTip(force) {
    if (tipPinned && !force) return;
    clearTimeout(tipTimer); tip.hidden = true;
    if (tipOwner) tipOwner.setAttribute('aria-expanded', 'false');
    tipOwner = null; tipPinned = false;
  }
  tip.addEventListener('pointerenter', function () { clearTimeout(tipTimer); });
  tip.addEventListener('pointerleave', function () { if (!tipPinned) tipTimer = setTimeout(hideTip, 200); });
  window.addEventListener('scroll', function () { if (!tip.hidden && !tip.classList.contains('data')) hideTip(true); }, { passive: true });
  doc.addEventListener('keydown', function (e) { if (e.key === 'Escape' && !tip.hidden) hideTip(true); });

  // ---------- Glossary ----------
  var GLOSS = PAGE.glossary || [];
  var glossById = {};
  GLOSS.forEach(function (g) { glossById[g.id] = g; });
  function escRe(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }
  var WORD = /[A-Za-z0-9_]/;
  function wrapTerms() {
    if (!GLOSS.length) return;
    var pats = [];
    GLOSS.forEach(function (g) {
      var forms = [];
      var add = function (v) { if (typeof v === 'string') forms.push(v); else if (v && typeof v === 'object') Object.keys(v).forEach(function (k) { [].concat(v[k]).forEach(function (x) { forms.push(x); }); }); };
      add(g.term); (g.match || []).forEach(add); if (g.match && !Array.isArray(g.match)) add(g.match);
      forms.forEach(function (f) { if (f && f.length) pats.push({ f: f, id: g.id, cs: g.caseSensitive != null ? g.caseSensitive : /^[^a-z]*$/.test(f) }); });
    });
    pats.sort(function (a, b) { return b.f.length - a.f.length; });
    var reCs = new RegExp(pats.filter(function (p) { return p.cs; }).map(function (p) { return escRe(p.f); }).join('|') || '(?!)', 'g');
    var reCi = new RegExp(pats.filter(function (p) { return !p.cs; }).map(function (p) { return escRe(p.f); }).join('|') || '(?!)', 'gi');
    var byForm = {}; pats.forEach(function (p) { byForm[p.cs ? p.f : p.f.toLowerCase()] = p.id; });
    var SKIP = 'pre, code, a, h1, h2, h3, h4, h5, h6, script, style, svg, button, kbd, .term, .glossary, .no-terms, figure.viz, .code, .diff, .doc-head, input, textarea, select, label';
    var walker = doc.createTreeWalker(page, NodeFilter.SHOW_TEXT, {
      acceptNode: function (n) {
        if (!n.nodeValue.trim()) return NodeFilter.FILTER_REJECT;
        var p = n.parentElement;
        return p && !p.closest(SKIP) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    });
    var nodes = []; while (walker.nextNode()) nodes.push(walker.currentNode);
    var counters = {};
    nodes.forEach(function (node) {
      var text = node.nodeValue, hits = [];
      [reCs, reCi].forEach(function (re) {
        re.lastIndex = 0; var m;
        while ((m = re.exec(text))) {
          var s = m.index, e = s + m[0].length;
          // Word edges only where the term itself starts or ends with a Latin letter or digit, so Korean particles after "RAG" still match.
          if (WORD.test(m[0][0]) && s > 0 && WORD.test(text[s - 1])) continue;
          if (WORD.test(m[0][m[0].length - 1]) && e < text.length && WORD.test(text[e])) continue;
          var id = byForm[re === reCs ? m[0] : m[0].toLowerCase()];
          if (id) hits.push({ s: s, e: e, id: id });
        }
      });
      if (!hits.length) return;
      hits.sort(function (a, b) { return a.s - b.s || b.e - a.e; });
      var frag = doc.createDocumentFragment(), pos = 0;
      hits.forEach(function (h) {
        if (h.s < pos) return;
        if (h.s > pos) frag.appendChild(doc.createTextNode(text.slice(pos, h.s)));
        var n = counters[h.id] = (counters[h.id] || 0) + 1;
        var span = doc.createElement('span');
        span.className = 'term'; span.tabIndex = 0; span.setAttribute('role', 'button');
        span.setAttribute('aria-expanded', 'false'); span.setAttribute('aria-describedby', 'tip');
        span.dataset.term = h.id; span.id = uniqueId('t-' + h.id + '-' + n);
        span.textContent = text.slice(h.s, h.e);
        frag.appendChild(span); pos = h.e;
      });
      if (pos < text.length) frag.appendChild(doc.createTextNode(text.slice(pos)));
      node.parentNode.replaceChild(frag, node);
    });
  }
  function termTipHtml(g) {
    var full = L(g.full), def = L(g.def);
    return '<div class="t-head">' + esc(L(g.term)) + (full ? ' <span class="t-full">' + esc(full) + '</span>' : '') + '</div>' +
      (def ? '<div class="t-def">' + def + '</div>' : '') +
      '<a href="#g-' + esc(g.id) + '">' + esc(t('seeGlossary')) + ' ↓</a>';
  }
  function openTerm(el, pin) {
    var g = glossById[el.dataset.term]; if (!g) return;
    clearTimeout(tipTimer);
    if (tipOwner && tipOwner !== el) tipOwner.setAttribute('aria-expanded', 'false');
    showTipFor(el, termTipHtml(g)); el.setAttribute('aria-expanded', 'true'); tipPinned = !!pin;
  }
  page.addEventListener('pointerover', function (e) {
    var el = e.target.closest && e.target.closest('.term');
    if (!el || e.pointerType === 'touch') return;
    clearTimeout(tipTimer);
    tipTimer = setTimeout(function () { if (!tipPinned) openTerm(el, false); }, 120);
  });
  page.addEventListener('pointerout', function (e) {
    var el = e.target.closest && e.target.closest('.term');
    if (!el || tipPinned) return;
    clearTimeout(tipTimer); tipTimer = setTimeout(hideTip, 250);
  });
  page.addEventListener('click', function (e) {
    var el = e.target.closest && e.target.closest('.term');
    if (!el) { if (tipPinned && !tip.contains(e.target)) hideTip(true); return; }
    if (tipOwner === el && tipPinned) hideTip(true); else openTerm(el, true);
  });
  page.addEventListener('focusin', function (e) { var el = e.target.closest && e.target.closest('.term'); if (el) openTerm(el, false); });
  page.addEventListener('focusout', function (e) { var el = e.target.closest && e.target.closest('.term'); if (el && !tipPinned) tipTimer = setTimeout(hideTip, 250); });
  page.addEventListener('keydown', function (e) {
    var el = e.target.closest && e.target.closest('.term');
    if (el && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); if (e.key === 'Enter' && tipOwner === el) goTo('g-' + el.dataset.term); else openTerm(el, true); }
  });
  function sectionLabelHtml(el) {
    // The nearest h3 or h2 above the occurrence, as HTML so that each language shows its own heading.
    var best = null;
    for (var i = 0; i < heads.length; i++) {
      if (heads[i].compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING) best = heads[i]; else break;
    }
    if (!best) return esc(L(PAGE.title));
    var c = best.cloneNode(true); qsa('[id]', c).forEach(function (x) { x.removeAttribute('id'); });
    qsa('.term', c).forEach(function (x) { x.replaceWith(doc.createTextNode(x.textContent)); });
    return c.innerHTML;
  }
  function renderGlossary() {
    if (!GLOSS.length) return;
    var sec = $('glossary'); sec.hidden = false;
    var occ = {};
    qsa('.term', page).forEach(function (el) { (occ[el.dataset.term] = occ[el.dataset.term] || []).push(el); });
    var items = GLOSS.slice().sort(function (a, b) { return L(a.term, LANGS[0].code).localeCompare(L(b.term, LANGS[0].code)); });
    $('glossary-list').innerHTML = items.map(function (g) {
      var full = langSpans(g.full), list = occ[g.id] || [];
      var seen = {};
      var links = list.map(function (el) {
        var label = sectionLabelHtml(el), key = label;
        seen[key] = (seen[key] || 0) + 1;
        return { el: el, label: label, n: seen[key] };
      }).map(function (o) {
        var many = seen[o.label] > 1;
        return '<a href="#' + o.el.id + '">' + o.label + (many ? ' ' + o.n : '') + '</a>';
      }).join('');
      var refs = (g.refs || []).map(function (r) {
        return '<a href="' + esc(r.url) + '"' + (/^https?:/.test(r.url) ? ' target="_blank" rel="noopener"' : '') + '>' + langSpans(r.title || r.url) + '</a>';
      }).join(' · ');
      return '<dt id="g-' + esc(g.id) + '">' + langSpans(g.term) + (g.full ? ' <span class="full">' + full + '</span>' : '') + '</dt>' +
        '<dd>' + langBlocks(g.def, 'p') +
        '<div class="occ"><span>' + stackHtml(function (lc) { return tIn(lc, list.length ? 'usedIn' : 'notUsed'); }) + (list.length ? ':' : '') + '</span>' + links + '</div>' +
        (refs ? '<div class="refs"><span>' + stackHtml(function (lc) { return tIn(lc, 'refs'); }) + ':</span>' + refs + '</div>' : '') + '</dd>';
    }).join('');
  }
  // Localized value as spans with lang attributes, so the language CSS shows the active one. Values may contain HTML.
  function langSpans(v) {
    if (v == null) return '';
    if (typeof v !== 'object') return String(v);
    return LANGS.filter(function (l) { return v[l.code] != null; }).map(function (l) { return '<span lang="' + l.code + '">' + v[l.code] + '</span>'; }).join('');
  }
  function langBlocks(v, tag) {
    if (v == null) return '';
    if (typeof v !== 'object') return '<' + tag + '>' + v + '</' + tag + '>';
    return LANGS.filter(function (l) { return v[l.code] != null; }).map(function (l) { return '<' + tag + ' lang="' + l.code + '">' + v[l.code] + '</' + tag + '>'; }).join('');
  }

  // ---------- Tabs (content building block) ----------
  qsa('.tabs').forEach(function (box, bi) {
    var tabs = qsa('[role="tab"]', box), panels = qsa('[role="tabpanel"]', box);
    tabs.forEach(function (tb, i) {
      var p = panels[i]; if (!p) return;
      if (!p.id) p.id = uniqueId('tabpanel-' + bi + '-' + i);
      if (!tb.id) tb.id = uniqueId('tab-' + bi + '-' + i);
      tb.setAttribute('aria-controls', p.id); p.setAttribute('aria-labelledby', tb.id);
      tb.addEventListener('click', function () {
        tabs.forEach(function (x, j) { x.setAttribute('aria-selected', String(j === i)); x.tabIndex = j === i ? 0 : -1; panels[j].hidden = j !== i; });
        window.dispatchEvent(new Event('resize'));
      });
    });
    var sel = Math.max(0, tabs.findIndex(function (x) { return x.getAttribute('aria-selected') === 'true'; }));
    if (tabs[sel]) tabs[sel].click();
    radioKeys(box.querySelector('[role="tablist"]'), tabs);
  });
  // Tables scroll inside a frame on narrow screens.
  qsa('.page table').forEach(function (tb) {
    if (tb.closest('.diff, .table-wrap, .viz')) return;
    var w = doc.createElement('div'); w.className = 'table-wrap'; tb.parentNode.insertBefore(w, tb); w.appendChild(tb);
  });

  // ---------- Search ----------
  var q = $('q'), results = $('results'), qCount = $('q-count'), searchBox = $('search');
  var scopeBtns = qsa('[data-scope]'), scope = 'page';
  var index = null, hits = [], sel = -1, curHit = -1;
  var BLOCKS = 'p, li, dt, dd, th, td, h1, h2, h3, h4, h5, figcaption, blockquote, pre, summary, .stat, .viz-title, .tl li, .tree .tn, .card > :not(div):not(ul):not(ol)';
  function buildIndex() {
    var cands = qsa(BLOCKS, page).filter(function (el) { return !el.closest('script, style, .results'); });
    var set = new Set(cands);
    index = [];
    cands.forEach(function (el) {
      // Skip an element that holds another candidate, except for its own direct text.
      var inner = el.querySelector(BLOCKS);
      var text;
      if (inner && set.has(inner) && el.tagName !== 'PRE') {
        text = Array.prototype.map.call(el.childNodes, function (n) {
          if (n.nodeType === 3) return n.nodeValue;
          if (n.nodeType === 1 && !n.matches(BLOCKS) && !n.querySelector(BLOCKS)) return visibleText(n);
          return ' ';
        }).join('');
      } else text = visibleText(el);
      text = text.replace(/\s+/g, ' ').trim();
      if (text) index.push({ el: el, text: text, low: text.toLowerCase() });
    });
  }
  function visibleText(el) {
    if (el.closest('[hidden]')) { // innerText is empty for hidden content, so read the text of the active language.
      var c = el.cloneNode(true);
      LANGS.forEach(function (l) { if (l.code !== state.lang) qsa('[lang="' + l.code + '"]', c).forEach(function (x) { x.remove(); }); });
      return c.textContent;
    }
    return el.innerText || el.textContent;
  }
  function inOtherLang(el) {
    var x = el.closest('[lang]:not(html)');
    while (x) {
      var c = x.getAttribute('lang');
      if (LANGS.some(function (l) { return l.code === c; })) return c !== state.lang;
      x = x.parentElement && x.parentElement.closest('[lang]:not(html)');
    }
    return false;
  }
  function crumbFor(el) {
    var h2 = null, h3 = null;
    for (var i = 0; i < heads.length; i++) {
      if (heads[i] === el || (heads[i].compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)) {
        if (heads[i].tagName === 'H2') { h2 = heads[i]; h3 = null; } else h3 = heads[i];
      } else break;
    }
    return [h2, h3].filter(Boolean).map(function (h) { return '<b>' + esc(visibleText(h).trim()) + '</b>'; }).join('<span>›</span>');
  }
  function snippet(text, at, len) {
    var start = Math.max(0, at - 60), end = Math.min(text.length, at + len + 90);
    if (start > 0) { var sp = text.indexOf(' ', start); if (sp > -1 && sp < at) start = sp + 1; }
    return (start > 0 ? '…' : '') + esc(text.slice(start, at)) + '<mark>' + esc(text.slice(at, at + len)) + '</mark>' + esc(text.slice(at + len, end)) + (end < text.length ? '…' : '');
  }
  var scopeSection = null;
  function runSearch() {
    var term = q.value.trim();
    searchBox.classList.toggle('has-q', !!q.value);
    clearHighlights();
    hits = []; sel = -1; curHit = -1;
    if (term.length < 2) { results.hidden = true; q.setAttribute('aria-expanded', 'false'); qCount.textContent = ''; return; }
    if (!index) buildIndex();
    var low = term.toLowerCase();
    scopeSection = scope === 'section' ? currentSection() : null;
    index.forEach(function (it) {
      if (scopeSection && !scopeSection.contains(it.el)) return;
      if (inOtherLang(it.el)) return;
      var from = 0, i, n = 0;
      while ((i = it.low.indexOf(low, from)) !== -1) { hits.push({ it: it, at: i, len: term.length, n: n++ }); from = i + low.length; }
    });
    qCount.textContent = hits.length ? (hits.length === 1 ? t('oneMatch') : t('matches', { n: hits.length })) : t('noMatch');
    renderResults();
    highlightAll(low);
  }
  var MAX_RESULTS = 60;
  function renderResults() {
    var html = '';
    if (!hits.length) html = '<div class="res-empty">' + esc(t('noMatch')) + (scopeSection ? ' (' + esc(t('inSection', { s: sectionName(scopeSection) })) + ')' : '') + '</div>';
    hits.slice(0, MAX_RESULTS).forEach(function (h, i) {
      html += '<div class="res" role="option" id="res-' + i + '" data-i="' + i + '" aria-selected="false"><div class="crumb">' + crumbFor(h.it.el) + '</div><div class="snip">' + snippet(h.it.text, h.at, h.len) + '</div></div>';
    });
    if (hits.length > MAX_RESULTS) html += '<div class="res-more">' + esc(t('moreMatches', { n: hits.length - MAX_RESULTS })) + '</div>';
    results.innerHTML = html; results.hidden = false; q.setAttribute('aria-expanded', 'true');
  }
  function sectionName(s) { var h = s && s.querySelector('h2'); return h ? visibleText(h).trim() : ''; }
  function setSel(i) {
    var opts = qsa('.res', results); if (!opts.length) return;
    sel = (i + opts.length) % opts.length;
    opts.forEach(function (o, j) { o.setAttribute('aria-selected', String(j === sel)); });
    opts[sel].scrollIntoView({ block: 'nearest' }); q.setAttribute('aria-activedescendant', opts[sel].id);
  }
  var hlSupported = !!(window.CSS && CSS.highlights && window.Highlight);
  function rangesFor(el, low, max) {
    var out = [], w = doc.createTreeWalker(el, NodeFilter.SHOW_TEXT), n;
    while ((n = w.nextNode()) && out.length < max) {
      if (!n.parentElement || inOtherLang(n.parentElement)) continue;
      var s = n.nodeValue.toLowerCase(), from = 0, i;
      while ((i = s.indexOf(low, from)) !== -1) { var r = new Range(); r.setStart(n, i); r.setEnd(n, i + low.length); out.push(r); from = i + low.length; }
    }
    return out;
  }
  function highlightAll(low) {
    if (!hlSupported || !hits.length) return;
    var els = []; hits.forEach(function (h) { if (els.indexOf(h.it.el) < 0) els.push(h.it.el); });
    var ranges = []; els.slice(0, 400).forEach(function (el) { ranges = ranges.concat(rangesFor(el, low, 50)); });
    CSS.highlights.set('doc-hit', new (Function.prototype.bind.apply(Highlight, [null].concat(ranges)))());
  }
  function clearHighlights() { if (hlSupported) { CSS.highlights.delete('doc-hit'); CSS.highlights.delete('doc-hit-cur'); } }
  function jump(i, keepOpen) {
    var h = hits[i]; if (!h) return;
    curHit = i;
    var el = h.it.el;
    revealTarget(el);
    var low = q.value.trim().toLowerCase();
    if (hlSupported) {
      var rs = rangesFor(el, low, h.n + 1), r = rs[h.n] || rs[0];
      CSS.highlights.set('doc-hit-cur', r ? new Highlight(r) : new Highlight());
      highlightAll(low);
    }
    var target = el;
    var y = target.getBoundingClientRect().top + window.scrollY - topbar.offsetHeight - window.innerHeight * 0.25;
    window.scrollTo({ top: Math.max(0, y), behavior: reduceMotion ? 'auto' : 'smooth' });
    if (!hlSupported) flash(el);
    qCount.textContent = (i + 1) + ' / ' + hits.length;
    if (!keepOpen) { results.hidden = true; q.setAttribute('aria-expanded', 'false'); }
  }
  q.addEventListener('input', function () { runSearch(); });
  q.addEventListener('focus', function () { if (q.value.trim().length >= 2) { runSearch(); } });
  q.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowDown') { e.preventDefault(); if (results.hidden && hits.length) renderResults(); setSel(sel + 1); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setSel(sel - 1); }
    else if (e.key === 'Enter') {
      e.preventDefault();
      if (!results.hidden && sel >= 0) jump(sel);
      else if (hits.length) jump(((curHit + (e.shiftKey ? -1 : 1)) + hits.length) % hits.length);
    } else if (e.key === 'Escape') {
      e.preventDefault();
      if (!results.hidden) { results.hidden = true; q.setAttribute('aria-expanded', 'false'); }
      else if (q.value) { q.value = ''; runSearch(); }
      else q.blur();
    }
  });
  results.addEventListener('mousedown', function (e) { e.preventDefault(); });
  results.addEventListener('click', function (e) { var r = e.target.closest('.res'); if (r) jump(+r.getAttribute('data-i')); });
  doc.addEventListener('pointerdown', function (e) { if (!searchBox.contains(e.target)) { results.hidden = true; q.setAttribute('aria-expanded', 'false'); } });
  $('q-clear').addEventListener('click', function () { q.value = ''; runSearch(); q.focus(); });
  function applyScope(s) {
    scope = s; store('scope', s);
    scopeBtns.forEach(function (b) { var on = b.getAttribute('data-scope') === s; b.setAttribute('aria-checked', String(on)); b.tabIndex = on ? 0 : -1; });
    if (q.value.trim().length >= 2) runSearch();
  }
  function syncScopeTitle() {
    var b = scopeBtns[1], s = currentSection();
    if (b && s) b.title = t('scopeSectionT') + ': ' + sectionName(s);
  }
  scopeBtns.forEach(function (b) { b.addEventListener('click', function () { applyScope(b.getAttribute('data-scope')); q.focus(); }); });
  radioKeys($('scope'), scopeBtns);
  // ---------- Keyboard shortcuts ----------
  function visible(el) { return !!el && !el.hidden && !el.closest('[hidden]'); }
  function shortcuts() {
    var list = [
      { key: '/', label: 'kSearch', run: function () { q.focus(); q.select(); } },
      { key: '[', label: 'kOutline', run: function () { var c = !root.classList.contains('sb-collapsed'); applySidebar(c); } },
      { key: 'v', label: 'kCvd', run: function () { cvdBtn.click(); } },
      { key: 'c', label: 'kCode', run: function () { codePopup.toggle(false); }, when: function () { return visible($('btn-code')); } },
      { key: 'z', label: 'kFont', run: function () { fontPopup.toggle(false); } },
      { key: 'w', label: 'kWidth', run: function () { widthBtn.click(); } },
      { key: 't', label: 'kTop', run: function () { $('btn-top').click(); } },
      { key: 'l', label: LANG_MODE === 'menu' ? 'kLangMenu' : 'kLang', run: function () { if (langPopup) langPopup.toggle(true); else langBtn.click(); }, when: function () { return !langBtn.hidden; } },
      { key: '?', label: 'kHelp', run: function () { helpPopup.toggle(false); } }
    ];
    return list.filter(function (k) { return !k.when || k.when(); });
  }
  function renderHelp() {
    $('help-keys').innerHTML = shortcuts().map(function (k) { return '<dt><kbd>' + esc(k.key) + '</kbd></dt><dd>' + esc(t(k.label)) + '</dd>'; }).join('') +
      '<dt><kbd>Esc</kbd></dt><dd>' + esc(t('kEsc')) + '</dd>' +
      '<dt class="group"></dt><dd class="group">' + esc(t('kZoomKeys')) + '</dd>' +
      '<dt><kbd>\u2190</kbd> <kbd>\u2192</kbd></dt><dd>' + esc(t('kZoomStep')) + '</dd>' +
      '<dt><kbd>r</kbd></dt><dd>' + esc(t('kZoomReset')) + '</dd>';
  }
  doc.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape' || e.defaultPrevented || !opened.length) return;
    var a = doc.activeElement;
    if (a && (a === q || /^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName))) return;
    e.preventDefault(); opened[opened.length - 1].close(false);
  });
  doc.addEventListener('keydown', function (e) {
    if (e.ctrlKey || e.metaKey || e.altKey || e.defaultPrevented) return;
    var a = doc.activeElement;
    if (a && (a.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName))) return;
    var k = shortcuts().filter(function (x) { return x.key === e.key; })[0];
    if (!k) return;
    e.preventDefault(); k.run();
  });
  onLang(function () { if (!$('help-pop').hidden) renderHelp(); });

  // ---------- Public helpers for figures and code ----------
  window.DocPage = {
    page: PAGE, langs: LANGS, t: t, L: L, esc: esc, lang: function () { return state.lang; }, onLang: onLang,
    showTipFor: showTipFor, showTipAt: showTipAt, hideTip: hideTip, announce: announce, store: store, load: load,
    uniqueId: uniqueId, codePopup: codePopup
  };

  // ---------- Init ----------
  var startLang = params.get('lang') || load('lang.' + PAGE.id) || PAGE.defaultLang || LANGS[0].code;
  if (!showLangBtn && !params.get('lang')) startLang = PAGE.defaultLang || LANGS[0].code;
  applyLang(startLang, true);
  applyTheme(root.getAttribute('data-theme') || 'system', true);
  syncWidthBtn();
  applyCvd(root.classList.contains('cvd'), true);
  applyFont(curFont(), true);
  if (params.get('scope') === 'section') applyScope('section'); else applyScope('page'); // Whole page is the default.
  doc.dispatchEvent(new CustomEvent('docpage:ready'));
  collectHeads();
  wrapTerms();
  renderGlossary();
  collectHeads();
  buildOutline(outline); buildOutline(outline2);
  onLang(function () { index = null; lastCur = null; renderGlossaryLabels(); if (q.value.trim().length >= 2 && doc.activeElement === q) runSearch(); else { clearHighlights(); results.hidden = true; } spy(); });
  function renderGlossaryLabels() { syncStacks(); }
  spy();
  if (location.hash) { var id = decodeURIComponent(location.hash.slice(1)); setTimeout(function () { goTo(id, false); }, 50); }
})();
