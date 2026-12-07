# /// script
# requires-python = ">=3.10"
# dependencies = ["playwright>=1.49"]
# ///
"""Browser checks for a page built by gen-doc-page. Run through test-gen-doc-page.sh.

usage: uv run test_gen_doc_page.py <page.html> [screenshot folder]
"""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

page_path = Path(sys.argv[1]).resolve()
shots = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else None
url = page_path.as_uri()
failures = 0


def check(name, ok, detail=""):
    global failures
    if not ok:
        failures += 1
    print(f"{'PASS' if ok else 'FAIL'}: {name}{'' if ok or not detail else ' (' + str(detail) + ')'}")


with sync_playwright() as p:
    try:
        browser = p.chromium.launch(channel="chrome", args=["--host-resolver-rules=MAP * ~NOTFOUND"])
    except Exception:
        browser = p.chromium.launch(args=["--host-resolver-rules=MAP * ~NOTFOUND"])
    ctx = browser.new_context(viewport={"width": 1400, "height": 900}, color_scheme="light")
    pg = ctx.new_page()
    errors = []
    pg.on("pageerror", lambda e: errors.append(str(e)))
    pg.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
    pg.goto(url)
    pg.wait_for_timeout(400)
    check("no script errors on load", not errors, errors)
    check("search scope defaults to Whole page", pg.get_attribute('[data-scope="page"]', "aria-checked") == "true")
    check("outline lists the sections and the glossary", pg.locator("#outline a").count() >= 3 and pg.locator('#outline a[href="#glossary"]').count() == 1)
    figs = pg.locator("figure.viz").count()
    rendered = pg.evaluate("Array.from(document.querySelectorAll('figure.viz')).filter(f => f.querySelector('svg, ol.tl, ul.tree')).length")
    check("every figure renders", figs == rendered, f"{rendered} of {figs}")
    if shots:
        shots.mkdir(parents=True, exist_ok=True)
        pg.screenshot(path=str(shots / "light-full.png"), full_page=True)

    # Search: "/" focuses the input, results show context, Enter jumps.
    pg.locator("body").click(position={"x": 700, "y": 600})
    pg.keyboard.press("/")
    check("/ focuses the search input", pg.evaluate("document.activeElement.id") == "q")
    pg.keyboard.type("passage")
    pg.wait_for_timeout(150)
    n_page = pg.locator("#results .res").count()
    check("search shows results with context", n_page > 0 and pg.locator("#results .res .crumb b").count() > 0, n_page)
    pg.click('[data-scope="section"]')
    pg.wait_for_timeout(150)
    n_sec = pg.locator("#results .res").count()
    check("Current section scope gives fewer or equal results", n_sec <= n_page, f"{n_sec} vs {n_page}")
    pg.click('[data-scope="page"]')
    pg.locator("#q").press("ArrowUp")  # the last result, far down the page
    pg.locator("#q").press("Enter")
    pg.wait_for_timeout(800)
    check("Enter on a result scrolls the page", pg.evaluate("window.scrollY") > 200)
    check("the result list closes after the jump", not pg.is_visible("#results"))
    pg.locator("#q").press("Escape")
    pg.locator("#q").press("Escape")

    # Top bar controls.
    pg.click("#btn-top")
    try:
        pg.wait_for_function("window.scrollY < 5", timeout=4000)
    except Exception:
        pass
    check("Move to top scrolls to the top", pg.evaluate("window.scrollY") < 5, pg.evaluate("window.scrollY"))
    pg.click("#btn-width")
    check("width toggle goes to wide", pg.get_attribute("html", "data-width") == "wide")
    pg.click("#btn-width")
    pg.click("#btn-width")
    check("width toggle cycles back to standard", pg.get_attribute("html", "data-width") == "standard")
    pg.click('[data-theme-btn="dark"]')
    check("theme Dark sets data-theme", pg.get_attribute("html", "data-theme") == "dark")
    pg.click('[data-theme-btn="system"]')
    pg.click("#btn-font")
    check("zoom pop-up opens", pg.is_visible("#font-pop"))
    fig = pg.locator("figure.viz svg").first
    fig_w0 = fig.bounding_box()["width"]
    text_h0 = pg.locator(".page p").first.bounding_box()["height"]
    pg.click("#font-inc")
    check("+ sets the zoom to 110%", pg.input_value("#font-num") == "110")
    pg.click("#font-inc"); pg.click("#font-inc"); pg.click("#font-inc")
    pg.wait_for_timeout(300)
    check("zoom makes the text bigger", pg.locator(".page p").first.bounding_box()["height"] > text_h0 * 1.2)
    check("zoom makes the figures bigger too", pg.locator("figure.viz svg").first.bounding_box()["width"] > fig_w0 * 1.05, (fig_w0, pg.locator("figure.viz svg").first.bounding_box()["width"]))
    check("zoom keeps the top bar size", abs(pg.locator("#btn-top").bounding_box()["width"] - 36) < 1)
    ol_h = pg.locator("#outline a").first.bounding_box()["height"]
    pg.click("#font-reset")
    check("zoom applies to the outline", ol_h > pg.locator("#outline a").first.bounding_box()["height"] * 1.2)
    pg.fill("#font-num", "135")
    pg.press("#font-num", "Enter")
    check("typed value sets 135%", abs(float(pg.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--fs')")) - 1.35) < 0.001)
    pg.click("#font-reset")
    check("reset goes back to 100%", pg.input_value("#font-num") == "100")
    pg.click('#outline a[href="#performance"]')
    pg.wait_for_timeout(300)
    check("zoom panel stays open while the reader uses the page", pg.is_visible("#font-pop"))
    pg.click("#font-pop [data-close]")
    check("close button closes the zoom panel", not pg.is_visible("#font-pop"))
    pg.click("#btn-cvd")
    check("color vision deficiency toggle", pg.evaluate("document.documentElement.classList.contains('cvd')") and pg.get_attribute("#btn-cvd", "aria-pressed") == "true")
    pg.click("#btn-cvd")

    # Sidebar: collapse to a rail, open the outline pop-up, resize.
    pg.click("#sb-collapse")
    check("sidebar collapses to a rail", pg.is_visible("#rail") and not pg.is_visible("#sidebar"))
    ex, ol = pg.locator("#sb-expand").bounding_box(), pg.locator("#rail-outline").bounding_box()
    check("expand button is on the rail, above the outline button", pg.is_visible("#sb-expand") and ex["y"] < ol["y"])
    pg.click("#rail-outline")
    check("rail icon opens the outline pop-up", pg.is_visible("#outline-pop") and pg.locator("#outline-2 a").count() > 0)
    pg.click("#sb-expand")
    check("pin button opens the sidebar again", pg.is_visible("#sidebar"))
    box = pg.locator("#sb-resize").bounding_box()
    pg.mouse.move(box["x"] + 4, box["y"] + 200)
    pg.mouse.down()
    pg.mouse.move(box["x"] + 84, box["y"] + 200, steps=5)
    pg.mouse.up()
    w = pg.evaluate("document.getElementById('sidebar').offsetWidth")
    check("sidebar can be resized", w > 320, w)

    # Glossary: tooltip on hover, entries link to every occurrence.
    terms = pg.locator(".page .term").count()
    term = pg.locator(".page .term").first
    term.scroll_into_view_if_needed()
    term.hover()
    pg.wait_for_timeout(300)
    check("term tooltip shows on hover", pg.is_visible("#tip") and pg.locator("#tip a[href^='#g-']").count() == 1)
    occ = pg.locator("#glossary .occ a").count()
    check("glossary links every occurrence", terms > 0 and occ == terms, f"{occ} links, {terms} terms")
    pg.mouse.move(5, 500)

    # Figures.
    flow = pg.locator('figure[data-viz="flow"]').first
    if flow.count():
        flow.locator(".node").nth(1).click()
        check("flow node click shows details", flow.locator(".viz-detail b").count() == 1 and flow.locator(".node.hot").count() >= 2)
        if flow.locator('.viz-steps button[data-a="next"]').count():
            flow.locator('.viz-steps button[data-a="next"]').click()
            check("flow steps show the step text", "1 /" in flow.locator(".viz-steps .count").inner_text())
    seq = pg.locator('figure[data-viz="sequence"]').first
    if seq.count():
        seq.locator('.viz-steps button[data-a="next"]').click()
        check("sequence Next highlights a message", seq.locator(".msg.cur").count() == 1)
    bar = pg.locator('figure[data-viz="bar"]').first
    if bar.count():
        bar.locator(".viz-acts .sbtn").first.click()
        check("Table button shows the data table", bar.locator(".viz-table table").is_visible())
        bar.locator(".viz-acts .sbtn").first.click()
        cat = bar.locator("g.cat").first
        cat.scroll_into_view_if_needed()
        bb = cat.bounding_box()
        pg.mouse.move(bb["x"] + bb["width"] / 2, bb["y"] + bb["height"] - 5)
        pg.wait_for_timeout(150)
        check("bar hover shows a tooltip", pg.is_visible("#tip"))
        pg.mouse.move(5, 500)

    # Code and diff toggles are global.
    if pg.locator(".code, .diff").count():
        check("code view button is shown", pg.is_visible("#btn-code"))
        pg.click("#btn-code")
        pg.click('[data-toggle="wrap"]')
        check("line wrap is global", pg.evaluate("document.documentElement.classList.contains('wrap')"))
        if pg.locator(".diff").count():
            split_before = pg.locator(".diff.split").count()
            pg.click('[data-toggle="split"]')
            check("side by side toggles every diff", pg.locator(".diff.split").count() != split_before)
            pg.click('[data-toggle="full"]')
            check("show whole files removes the gaps", pg.locator(".diff tr.gap").count() == 0)
            rows = pg.locator(".diff tr").count()
            check("diff has rows", rows > 0, rows)
        check("Code view panel stays open after a toggle", pg.is_visible("#code-pop"))
        pg.click("#code-pop [data-close]")
        check("close button closes the Code view panel", not pg.is_visible("#code-pop"))
        check("copy buttons on every block", pg.locator(".code .copy").count() == pg.locator(".code").count())
        n_diff = pg.locator(".diff").count()
        check("each diff has a copy button for the original and the new code", pg.locator(".diff .copy.old").count() == n_diff and pg.locator(".diff .copy.new").count() == n_diff)

    # Language: the button morphs, and the top bar controls do not move.
    if pg.is_visible("#btn-lang"):
        before = pg.evaluate("['#search','#btn-top','#btn-lang','#scope'].map(s => { const r = document.querySelector(s).getBoundingClientRect(); return [Math.round(r.left), Math.round(r.width)]; })")
        pg.click("#btn-lang")
        pg.wait_for_timeout(350)
        after = pg.evaluate("['#search','#btn-top','#btn-lang','#scope'].map(s => { const r = document.querySelector(s).getBoundingClientRect(); return [Math.round(r.left), Math.round(r.width)]; })")
        check("language change keeps the top bar layout", before == after, f"{before} -> {after}")
        check("language change switches data-lang", pg.get_attribute("html", "data-lang") != "en")
        if shots:
            pg.screenshot(path=str(shots / "lang2.png"))
        pg.click("#btn-lang")
    # Help pop-up and shortcuts.
    pg.locator("body").click(position={"x": 700, "y": 700})
    tools_right = pg.evaluate("Math.max(...Array.from(document.querySelectorAll('.tools > *')).filter(e => e.offsetParent).map(e => e.getBoundingClientRect().right))")
    check("help button is at the very right of the top bar", abs(pg.locator("#btn-help").bounding_box()["x"] + pg.locator("#btn-help").bounding_box()["width"] - tools_right) < 1)
    pg.click("#btn-help")
    keys = pg.locator("#help-keys kbd").all_inner_texts()
    check("help lists the shortcuts", all(k in keys for k in ["/", "[", "v", "c", "z", "w", "t", "?"]), keys)
    check("help lists l only when the language button shows", ("l" in keys) == pg.is_visible("#btn-lang"))
    pg.click("#help-pop [data-close]")
    pg.locator("body").click(position={"x": 700, "y": 700})
    pg.keyboard.press("[")
    check("[ collapses the outline", pg.evaluate("document.documentElement.classList.contains('sb-collapsed')"))
    pg.keyboard.press("[")
    check("[ expands the outline", not pg.evaluate("document.documentElement.classList.contains('sb-collapsed')"))
    pg.keyboard.press("v")
    check("v turns on color vision deficiency colors", pg.evaluate("document.documentElement.classList.contains('cvd')"))
    pg.keyboard.press("v")
    pg.keyboard.press("w")
    check("w changes the page width", pg.get_attribute("html", "data-width") == "wide")
    pg.keyboard.press("w"); pg.keyboard.press("w")
    pg.keyboard.press("z")
    check("z shows the zoom panel", pg.is_visible("#font-pop"))
    pg.keyboard.press("ArrowRight")
    check("right arrow in the zoom panel zooms in", pg.input_value("#font-num") == "110")
    pg.keyboard.press("ArrowRight"); pg.keyboard.press("ArrowRight"); pg.keyboard.press("ArrowLeft")
    check("left arrow in the zoom panel zooms out", pg.input_value("#font-num") == "120")
    pg.keyboard.press("r")
    check("r in the zoom panel resets the zoom", pg.input_value("#font-num") == "100")
    pg.keyboard.press("z")
    check("z hides the zoom panel", not pg.is_visible("#font-pop"))
    pg.evaluate("document.documentElement.style.setProperty('--fs', '1.3')")
    pg.keyboard.press("r")
    check("r outside the zoom panel does nothing", pg.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--fs')").strip() == "1.3")
    pg.evaluate("document.documentElement.style.setProperty('--fs', '1')")
    pg.click("#btn-font")
    pg.keyboard.press("Escape")
    check("Esc closes a panel opened with its button", not pg.is_visible("#font-pop"))
    pg.click("#btn-help")
    pg.locator(".page p").first.click()
    pg.keyboard.press("Escape")
    check("Esc closes the last opened panel when the focus is on the page", not pg.is_visible("#help-pop"))
    check("f does nothing", (pg.keyboard.press("f") or True) and not pg.is_visible("#font-pop"))
    if pg.is_visible("#btn-code"):
        pg.keyboard.press("c")
        check("c shows the Code view panel", pg.is_visible("#code-pop"))
        pg.keyboard.press("c")
        check("c hides the Code view panel", not pg.is_visible("#code-pop"))
    if pg.is_visible("#btn-lang"):
        lang0 = pg.get_attribute("html", "data-lang")
        pg.keyboard.press("l")
        check("l changes the language", pg.get_attribute("html", "data-lang") != lang0)
        pg.keyboard.press("l")
    pg.keyboard.press("?")
    check("? shows the help", pg.is_visible("#help-pop"))
    pg.keyboard.press("?")
    pg.evaluate("window.scrollTo(0, 2000)")
    pg.keyboard.press("t")
    try:
        pg.wait_for_function("window.scrollY < 5", timeout=4000)
    except Exception:
        pass
    check("t moves to the top", pg.evaluate("window.scrollY") < 5)
    pg.locator("#q").focus()
    pg.keyboard.press("w")
    check("shortcuts do nothing while typing in the search box", pg.get_attribute("html", "data-width") == "standard" and pg.input_value("#q") == "w")
    pg.fill("#q", "")
    check("no script errors after the checks", not errors, errors)
    keys = pg.evaluate("Object.keys(localStorage)")
    check("preferences use the docpage. prefix in localStorage", keys and all(k.startswith("docpage.") for k in keys), keys)

    # 3 languages: a click goes to the next language, dots show the position.
    three = page_path.with_name("three.html")
    if three.exists():
        tp = ctx.new_page()
        tp.goto(three.as_uri()); tp.wait_for_timeout(300)
        check("3 languages: the button has 3 dots", tp.locator("#btn-lang .lang-dots i").count() == 3)
        langs = []
        for _ in range(3):
            tp.click("#btn-lang"); tp.wait_for_timeout(50)
            langs.append(tp.get_attribute("html", "data-lang"))
        check("3 languages: clicks go through every language and back", langs == ["ko", "ja", "en"], langs)
        dot = tp.locator("#btn-lang .lang-dots i.on")
        check("3 languages: one dot marks the active language", dot.count() == 1 and tp.evaluate("[...document.querySelectorAll('#btn-lang .lang-dots i')].findIndex(i => i.classList.contains('on'))") == 0)
        tp.locator("body").click(position={"x": 700, "y": 700})
        tp.keyboard.press("l")
        check("3 languages: l goes to the next language", tp.get_attribute("html", "data-lang") == "ko")
        tp.close()
    # 4 or more languages: a click or l opens a menu.
    five = page_path.with_name("five.html")
    if five.exists():
        fp = ctx.new_page()
        ferr = []
        fp.on("pageerror", lambda e: ferr.append(str(e)))
        fp.goto(five.as_uri()); fp.wait_for_timeout(300)
        before = fp.locator("#btn-lang").bounding_box()
        fp.click("#btn-lang")
        check("5 languages: a click opens the language menu", fp.is_visible("#lang-menu") and fp.locator("#lang-menu button").count() == 5)
        check("5 languages: the menu shows native names", "简体中文" in fp.locator("#lang-menu").inner_text())
        fp.click('#lang-menu button[data-code="ja"]')
        check("5 languages: a choice changes the language and closes the menu", fp.get_attribute("html", "data-lang") == "ja" and not fp.is_visible("#lang-menu"))
        after = fp.locator("#btn-lang").bounding_box()
        check("5 languages: the button keeps its place and size", before == after, (before, after))
        fp.locator("body").click(position={"x": 700, "y": 700})
        fp.keyboard.press("l")
        check("5 languages: l opens the menu", fp.is_visible("#lang-menu"))
        fp.keyboard.press("ArrowDown")
        fp.keyboard.press("Enter")
        check("5 languages: arrow keys and Enter choose", fp.get_attribute("html", "data-lang") == "zh-Hans", fp.get_attribute("html", "data-lang"))
        fp.keyboard.press("l")
        check("5 languages: l opens the menu again", fp.is_visible("#lang-menu"))
        fp.keyboard.press("l")
        check("5 languages: l closes the menu", not fp.is_visible("#lang-menu"))
        fp.keyboard.press("l"); fp.keyboard.press("Escape")
        check("5 languages: Esc closes the menu", not fp.is_visible("#lang-menu"))
        fp.click("#btn-help")
        check("5 languages: help says l opens the menu", any(w in fp.locator("#help-keys").inner_text() for w in ["menu", "메뉴"]))
        if shots:
            fp.click("#help-pop [data-close]"); fp.click("#btn-lang"); fp.wait_for_timeout(100)
            fp.screenshot(path=str(shots / "lang-menu.png"))
        check("5 languages: no script errors", not ferr, ferr)
        fp.close()

    # Without lang-mode=on, a page with "langButton": "param" has no language button and no l shortcut.
    hidden_src = page_path.with_name("param.html")
    if hidden_src.exists():
        hp = ctx.new_page()
        hp.goto(hidden_src.as_uri())
        hp.wait_for_timeout(300)
        hp.click("#btn-help")
        hk = hp.locator("#help-keys kbd").all_inner_texts()
        check("param page: no language button and no l in the help", not hp.is_visible("#btn-lang") and "l" not in hk, hk)
        hp.goto(hidden_src.as_uri() + "?lang-mode=on")
        hp.wait_for_timeout(300)
        check("param page: ?lang-mode=on shows the language button", hp.is_visible("#btn-lang"))

    # A page without lang-mode=on hides the button when doc-page.json says "param".
    mobile = browser.new_context(viewport={"width": 400, "height": 860}, color_scheme="dark")
    mp = mobile.new_page()
    mp.goto(url)
    mp.wait_for_timeout(300)
    wide = mp.evaluate("document.documentElement.scrollWidth > window.innerWidth + 1")
    check("no horizontal page scroll at 400 px", not wide)
    for w, z in [("full", 200), ("standard", 200), ("standard", 50)]:
        zp = ctx.new_page()
        zp.goto(url + f"?width={w}&zoom={z}")
        zp.wait_for_timeout(400)
        over = zp.evaluate("document.documentElement.scrollWidth - window.innerWidth")
        check(f"no horizontal page scroll at {z}% zoom, {w} width", over <= 1, over)
        if shots and z == 200 and w == "standard":
            zp.screenshot(path=str(shots / "zoom-200.png"))
        zp.close()
    if shots:
        mp.screenshot(path=str(shots / "mobile-dark.png"))
    browser.close()

print(f"{failures} check(s) failed" if failures else "all checks passed")
sys.exit(1 if failures else 0)
