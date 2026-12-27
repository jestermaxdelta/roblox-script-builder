"""Pictures of the whole panel without Roblox: every tab in several window sizes, on a phone and in every theme, for the script as it is right now.

    python ui_preview/render.py                                 everything: assembles, plays the scene, draws, checks
    python ui_preview/render.py --sizes=1280x720 --tabs=Home    only this (sizes and tabs separated by commas)
    python ui_preview/render.py --themes=Ocean --sheet          one theme; --sheet also puts nine pictures each onto one, _sheet1.png
    python ui_preview/render.py --draw problem small            draws the last export again, only names with one of these words
    more: --style=Classic (another UI style)  --extra=0 (no lists, search, themes, problem line)  --seconds=60  --script=build/script.luau  --to=folder
    The pictures are in ui_preview/out/pictures unless --to says otherwise. Every run deletes the old ones first.

Needs lune, and once: pip install playwright. The browser is Edge or Chrome as installed, or one that Playwright has downloaded.
A small layout engine in the page works out UDim2, AnchorPoint, UIScale, UIListLayout, UIPadding, AutomaticSize, clipping and ZIndex like
Roblox does, with the Builder Sans files of the installed Roblox player. Every picture is checked: cut or overlapping text, letters under
11 px, contrast under 4.5, buttons that are too small or off the panel. Exit code 1 when something was found, also
for a NOTE (a section that did not load, an option that is not drawn).
Grey outlines are the game's own screen (GAME.hud). See references/ui-preview.md for how to judge the pictures."""
import glob, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(HERE, "out")


def fonts():  # the folder with BuilderSans-*.otf of the newest Roblox player, or None
    local = os.environ.get("LOCALAPPDATA", "")
    places = [local + "/*/Versions/*", "C:/Program Files (x86)/Roblox/Versions/*", "/Applications/Roblox.app/Contents/Resources", os.path.expanduser("~/Applications/Roblox.app/Contents/Resources")]
    found = [f for p in places for f in glob.glob(p + "/content/fonts/BuilderSans-Bold.otf")]
    return os.path.dirname(max(found, key=os.path.getmtime)).replace("\\", "/") if found else None


PAGE = """<!doctype html><meta charset=utf-8><style>
%s
html,body{margin:0;overflow:hidden}
#world{position:absolute;inset:0;background:linear-gradient(#7fa9cf 0 38%%,#6d8f63 38%% 100%%)}
#world div{position:absolute;box-sizing:border-box;border:1px solid #ffffff66;color:#fff9;font:10px sans-serif;padding:2px;overflow:hidden}
#world .now{border-style:dashed;border-color:#ffffff33;color:#fff6}
#root,#root *{position:absolute;box-sizing:border-box}
.t{white-space:pre;overflow:visible}
</style><div id=world></div><div id=root></div><script>%s</script>"""
JS = r"""
const EM = 1/1.26;
const css = (c, a=1) => `rgba(${c[0]},${c[1]},${c[2]},${a})`;
const kid = (n, c) => n.k.find(x => x.c === c);
const GUI = new Set(['Frame','TextLabel','TextButton','TextBox','ScrollingFrame']);
const texts = [], buttons = [], problems = [], rects = {};
let probe, longer = 0;
// the game puts small letters further apart than the browser: 0.33 px each at sizes 16 and 20, 0.14 at 40 (measured on a screenshot of a running game)
const gap = (p, s) => (p.TextSize*s < 30 ? .34 : .15);
function textBox(p, s, width, wrap) { // natural size of a text
  probe.style.cssText = `position:absolute;visibility:hidden;font-family:${p.FontFace||p.Font};font-size:${p.TextSize*s*EM}px;line-height:${p.TextSize*s}px;letter-spacing:${gap(p,s)}px;` + (wrap ? `width:${width}px;white-space:pre-wrap;overflow-wrap:break-word` : 'white-space:pre');
  probe.textContent = p.Text || p.PlaceholderText || ' ';
  const r = document.createRange(); r.selectNodeContents(probe);
  const b = r.getBoundingClientRect();
  return [b.width, probe.getBoundingClientRect().height];
}
function pad(n, s, w, h) {
  const u = kid(n, 'UIPadding'); const v = (k, full) => u && u.p[k] ? u.p[k][0]*full + u.p[k][1]*s : 0;
  return [v('PaddingLeft', w), v('PaddingTop', h), v('PaddingRight', w), v('PaddingBottom', h)];
}
const shown = n => GUI.has(n.c) && n.p.Visible !== false;
const isText = n => n.c === 'TextLabel' || n.c === 'TextButton' || n.c === 'TextBox';
function order(n) { return n.k.filter(shown).map((c, i) => [c, i]).sort((a, b) => (a[0].p.LayoutOrder||0) - (b[0].p.LayoutOrder||0) || a[1]-b[1]).map(x => x[0]); }
const sizes = new Map(); // nested automatic heights are asked for again and again
function size(n, s, pw, ph) { // width, height in px
  const key = s + ' ' + pw + ' ' + ph; let m = sizes.get(n); if (!m) sizes.set(n, m = {});
  return m[key] || (m[key] = sizeNow(n, s, pw, ph));
}
function sizeNow(n, s, pw, ph) {
  const z = n.p.Size || [0,0,0,0]; const own = kid(n, 'UIScale'); const q = own ? s*own.p.Scale : s;
  const w = Math.max(0, z[0]*pw + z[1]*q); let h = z[2]*ph + z[3]*q;
  if (n.p.AutomaticSize === 'Y') {
    const [l,t,r,b] = pad(n, q, w, h); let need = 0;
    if (isText(n)) need = textBox(n.p, q, w-l-r, n.p.TextWrapped)[1];
    const list = kid(n, 'UIListLayout');
    const kids = order(n);
    if (list && list.p.FillDirection === 'Horizontal') kids.forEach(c => need = Math.max(need, size(c, q, w-l-r, 0)[1]));
    else if (list) { kids.forEach(c => need += size(c, q, w-l-r, 0)[1]); need += Math.max(0, kids.length-1) * (list.p.Padding ? list.p.Padding[1]*q : 0); }
    else kids.forEach(c => { const cs = size(c, q, w-l-r, 0), at = c.p.Position || [0,0,0,0]; need = Math.max(need, at[3]*q + cs[1]); });
    h = Math.max(h, need+t+b);
  }
  return [w, h, q];
}
function lum(c) { const f = v => { v/=255; return v<=.03928 ? v/12.92 : ((v+.055)/1.055)**2.4 }; return .2126*f(c[0])+.7152*f(c[1])+.0722*f(c[2]); }
const contrast = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x,y)+.05)/(Math.min(x,y)+.05); };
const mix = (a, b, t) => a.map((v, i) => v*(1-t)+b[i]*t);
// UIGradient: multiplies the colour, adds to the transparency. -> CSS background and the mean colour and strength, for the contrast check
function shade(n) { const g = kid(n, 'UIGradient'); return g && g.p.Enabled !== false ? g.p : null; }
function gradient(g, color, alpha) {
  const at = (list, t, i) => { if (!list) return i ? 1 : 0; let k = 0; while (k < list.length-2 && list[k+1][0] < t) k++; const a = list[k], b = list[k+1] || a, f = b[0] > a[0] ? Math.min(1, Math.max(0, (t-a[0])/(b[0]-a[0]))) : 0; return a[i||1] + (b[i||1]-a[i||1])*f; };
  const cs = Array.isArray(g.Color) && Array.isArray(g.Color[0]) ? g.Color : null, ts = Array.isArray(g.Transparency) ? g.Transparency : null;
  const times = [...new Set([0, 1, ...(cs||[]).map(k => k[0]), ...(ts||[]).map(k => k[0])])].sort((a, b) => a-b), rot = g.Rotation || 0, o = g.Offset || [0,0];
  const move = o[0]*Math.cos(rot*Math.PI/180) + o[1]*Math.sin(rot*Math.PI/180), sum = [0,0,0]; let strong = 0;
  const stops = times.map(t => { const c = cs ? color.map((v, i) => v*at(cs, t, i+1)) : color, a = alpha*(1 - (ts ? at(ts, t) : 0)); c.forEach((v, i) => sum[i] += v/times.length); strong += a/times.length; return `${css(c, a)} ${(t+move)*100}%`; });
  return { css: `linear-gradient(${90+rot}deg, ${stops.join(',')})`, color: sum, alpha: strong };
}
function cut(a, b) { return [Math.max(a[0],b[0]), Math.max(a[1],b[1]), Math.min(a[2],b[2]), Math.min(a[3],b[3])]; }
const area = r => Math.max(0, r[2]-r[0]) * Math.max(0, r[3]-r[1]);
// parent: DOM element whose origin is (ox, oy); (px,py,pw,ph) content area of the parent; clip in screen px; back = colour behind
function draw(n, dom, ox, oy, px, py, pw, ph, s, clip, back, z, path, forced) {
  const [w, h, q] = size(n, s, pw, ph); const at = n.p.Position || [0,0,0,0]; const an = n.p.AnchorPoint || [0,0];
  let x = px + (forced ? forced[0] : at[0]*pw + at[1]*s - an[0]*w), y = forced ? forced[1] : py + at[2]*ph + at[3]*s - an[1]*h;
  if (n.n === 'List' && path.endsWith('/Popup') && DATA.anchor && rects[DATA.anchor]) { // the script places it from AbsolutePosition, which the test bench knows only roughly
    const a = rects[DATA.anchor]; x = Math.max(8, Math.min(a[2] - w, pw - w - 8)); y = a[3] + 6; if (y + h > ph - 8) y = a[1] - 6 - h >= 8 ? a[1] - 6 - h : Math.max(8, ph - 8 - h);
  }
  const e = document.createElement('div'); dom.appendChild(e); path += '/' + n.n;
  const corner = kid(n, 'UICorner'), stroke = kid(n, 'UIStroke'), alpha = 1 - (n.p.BackgroundTransparency || 0);
  e.style.cssText = `left:${x-ox}px;top:${y-oy}px;width:${w}px;height:${h}px;z-index:${n.p.ZIndex??1};isolation:isolate`;
  const light = shade(n);
  if (alpha > 0 && n.p.BackgroundColor3) {
    const g = light && gradient(light, n.p.BackgroundColor3, alpha);
    e.style.background = g ? g.css : css(n.p.BackgroundColor3, alpha); back = mix(back, g ? g.color : n.p.BackgroundColor3, g ? g.alpha : alpha);
  }
  if (n.p.Rotation) e.style.transform = `rotate(${n.p.Rotation}deg)`;
  if (corner) e.style.borderRadius = Math.min(corner.p.CornerRadius[1]*q + corner.p.CornerRadius[0]*Math.min(w, h), w/2, h/2) + 'px';
  if (stroke && !(stroke.p.Transparency >= 1)) { // outside of the edge, like Roblox draws it
    const t = stroke.p.Thickness*q, g = shade(stroke), a = 1 - (stroke.p.Transparency || 0), line = document.createElement('div'), r = corner ? Math.min(corner.p.CornerRadius[1]*q + corner.p.CornerRadius[0]*Math.min(w, h), w/2, h/2) : 0;
    line.style.cssText = `position:absolute;inset:${-t}px;padding:${t}px;border-radius:${r+t}px;background:${g ? gradient(g, stroke.p.Color, a).css : css(stroke.p.Color, a)};-webkit-mask:linear-gradient(#000 0 0) content-box exclude,linear-gradient(#000 0 0);pointer-events:none`;
    e.appendChild(line);
  }
  const rect = [x, y, x+w, y+h]; rects[path] = rect;
  if (n.c === 'TextButton') buttons.push({ path, rect: cut(rect, clip), w, h, q });
  if (isText(n)) {
    const empty = !n.p.Text, str = n.p.Text || n.p.PlaceholderText;
    if (str) {
      const [l,t,r,b] = pad(n, q, w, h), tw = w-l-r, color = empty ? n.p.PlaceholderColor3 : n.p.TextColor3;
      const [nw, nh] = textBox(n.p, q, tw, n.p.TextWrapped);
      const o = document.createElement('div'); o.className = 't'; e.appendChild(o);
      const al = n.p.TextXAlignment === 'Right' ? 'right' : (n.p.TextXAlignment === 'Left' ? 'left' : 'center'), top = n.p.TextYAlignment === 'Top';
      const over = nw > tw + .5;
      o.style.cssText = `left:${l}px;width:${tw}px;top:${top ? t : t+(h-t-b-nh)/2}px;height:${nh}px;color:${css(color, 1-(n.p.TextTransparency||0))};text-align:${al};font-family:${n.p.FontFace||n.p.Font};font-size:${n.p.TextSize*q*EM}px;line-height:${n.p.TextSize*q}px;letter-spacing:${gap(n.p,q)}px;` + (n.p.TextWrapped ? 'white-space:pre-wrap;overflow-wrap:break-word;' : '') + (over ? 'overflow:hidden;text-overflow:ellipsis;' : '');
      o.textContent = str;
      if (light) { o.style.background = gradient(light, color, 1).css; o.style.webkitBackgroundClip = 'text'; o.style.color = 'transparent'; if (al === 'right') { o.style.left = 'auto'; o.style.right = r + 'px'; o.style.width = Math.min(nw + 1, tw) + 'px'; } }
      const gx = al === 'right' ? x+w-r-nw : al === 'left' ? x+l : x+l+(tw-nw)/2, gy = top ? y+t : y+t+(h-t-b-nh)/2;
      const box = cut([Math.max(gx, x), gy, Math.min(gx+nw, x+w), gy+nh], clip);
      if (area(box) > 0) {
        texts.push({ path, str, rect: box, z });
        if (over && !n.p.TextWrapped) problems.push(['cut text', path, str, Math.round(nw) + ' > ' + Math.round(tw)]);
        if (nh > h - t - b + 1) problems.push(['text too tall', path, str, Math.round(nh) + ' > ' + Math.round(h)]);
        const em = n.p.TextSize*q*EM; if (em < 11) problems.push(['small text', path, str, em.toFixed(1)]);
        const c = contrast(color, back); if (c < 4.5 && !DATA.faint.some(f => f.every((v, i) => v === color[i]))) problems.push(['contrast', path, str, c.toFixed(2)]);
      }
    }
  }
  let inner = clip, host = e;
  if (n.p.ClipsDescendants || n.c === 'ScrollingFrame') { // Roblox clips to the rectangle, not to the rounded corners
    host = document.createElement('div'); e.appendChild(host); host.style.cssText = 'inset:0;overflow:hidden'; inner = cut(clip, rect);
  }
  let cw = w, ch = h, cy = y;
  if (n.c === 'ScrollingFrame') {
    const cs = n.p.CanvasSize || [0,0,0,0], body = n.k.find(c => c.n === 'Content');
    if (body && kid(body, 'UIListLayout')) cs[3] = size({ ...body, p: { ...body.p, AutomaticSize: 'Y' } }, q, w, 0)[1]/q + 32; // the script sets this from AbsoluteContentSize, which the test bench does not have
    ch = Math.max(h, cs[2]*h + cs[3]*q); if (n.n === 'Scroll' && path.includes('/Pages/')) longer = Math.max(longer, ch - h); cy = y - (ch-h)*(n.n === 'Scroll' && path.includes('/Pages/') ? DATA.scroll||0 : 0) - (n.n === 'Nav' && n.p.CanvasPosition ? Math.min(n.p.CanvasPosition[1], ch-h) : 0);
    if (ch > h) { const bar = document.createElement('div'); host.appendChild(bar); bar.style.cssText = `right:0;width:${n.p.ScrollBarThickness*q}px;top:${(y-cy)/ch*h}px;height:${h*h/ch}px;background:${css(n.p.ScrollBarImageColor3)};border-radius:2px;z-index:9`; }
  }
  const [l,t,r,b] = pad(n, q, w, h), list = kid(n, 'UIListLayout'), across = list && list.p.FillDirection === 'Horizontal'; let run = cy+t, runX = 0;
  (list ? order(n) : n.k.filter(shown)).forEach(c => {
    const space = list && list.p.Padding ? list.p.Padding[1]*q : 0;
    if (across) { draw(c, host, x, y, x+l, run, cw-l-r, ch-t-b, q, inner, back, z, path, [runX, run]); runX += size(c, q, cw-l-r, ch-t-b)[0] + space; }
    else if (list) { draw(c, host, x, y, x+l, run, cw-l-r, ch-t-b, q, inner, back, z, path, [0, run]); run += size(c, q, cw-l-r, ch-t-b)[1] + space; }
    else draw(c, host, x, y, x+l, cy+t, cw-l-r, ch-t-b, q, inner, back, z + (c.p.ZIndex > 7 ? c.p.ZIndex : 0), path);
  });
}
async function go(data) {
  longer = 0; texts.length = buttons.length = problems.length = 0; sizes.clear(); for (const k in rects) delete rects[k]; document.getElementById('world').innerHTML = document.getElementById('root').innerHTML = '';
  window.DATA = data; await Promise.all(['BuilderSans','BuilderSansMedium','BuilderSansBold','BuilderSansExtraBold','BuilderExtendedBold'].map(f => document.fonts.load('20px ' + f)));
  probe = document.createElement('div'); document.body.appendChild(probe);
  const world = document.getElementById('world');
  for (const [name, cx, cy, w, h, weight] of data.hud) { const d = document.createElement('div'); d.textContent = name.split('/').pop(); if (weight < 10) d.className = 'now'; const H = data.h - data.bar;
    d.style.cssText = `left:${(cx-w/2)*data.w}px;top:${data.bar+(cy-h/2)*H}px;width:${w*data.w}px;height:${h*H}px`; world.appendChild(d); }
  const root = document.getElementById('root'); root.style.cssText = `left:0;top:${data.bar}px;width:${data.w}px;height:${data.h-data.bar}px`;
  const H = data.h - data.bar;
  data.tree.k.filter(shown).forEach(c => draw(c, root, 0, 0, 0, 0, data.w, H, 1, [0,0,data.w,H], [110,140,110], (c.p.ZIndex||0) > 9 ? c.p.ZIndex : 0, ''));
  for (let i = 0; i < texts.length; i++) for (let j = i+1; j < texts.length; j++) {
    const a = texts[i], b = texts[j]; if (a.z !== b.z) continue; const r = cut(a.rect, b.rect);
    if (r[2]-r[0] > 1 && r[3]-r[1] > 2) problems.push(['overlap', a.path, a.str, b.path.split('/').pop() + ': ' + b.str]);
  }
  const seen = b => area(b.rect) > 0;
  for (const b of buttons.filter(seen)) if (Math.min(b.w, b.h) / b.q < (b.path.endsWith('/Status') ? 26 : b.path.includes('/Swatch') || b.path.includes('HubAccent') ? 24 : data.w < 500 ? 34 : 30) - .01) problems.push(['small button', b.path, '', Math.round(b.w) + 'x' + Math.round(b.h)]);
  for (const t of texts) if (t.rect[0] < 0 || t.rect[2] > data.w || t.rect[1] < 0 || t.rect[3] > H) problems.push(['off screen', t.path, t.str, '']);
  probe.remove();
  return { problems, longer };
}
"""



def faces(folder):
    if not folder:
        return "".join("@font-face{font-family:%s;font-weight:%s;src:local('Segoe UI'),local('Arial')}" % n for n in
                       [("BuilderSans", 400), ("BuilderSansMedium", 500), ("BuilderSansBold", 700), ("BuilderSansExtraBold", 800), ("BuilderExtendedBold", 700)])
    return "".join("@font-face{font-family:%s;src:url('file:///%s/%s.otf')}" % (n, folder, f) for n, f in
                   [("BuilderSans", "BuilderSans-Regular"), ("BuilderSansMedium", "BuilderSans-Medium"), ("BuilderSansBold", "BuilderSans-Bold"), ("BuilderSansExtraBold", "BuilderSans-ExtraBold"),
                    ("BuilderExtendedBold", "BuilderExtended-Bold")])


def lists(node):  # Lune writes an empty table as {}
    node["k"] = [lists(c) for c in node["k"]] if node["k"] else []
    node["p"] = node["p"] or {}
    return node


def launch(p):
    why = None
    for how in ({}, {"channel": "msedge"}, {"channel": "chrome"}):
        try:
            return p.chromium.launch(**how)
        except Exception as e:
            why = e
    for exe in sorted(glob.glob(os.environ.get("LOCALAPPDATA", "") + "/ms-playwright/chromium*/*/chrome*.exe"), reverse=True):
        try:  # downloaded for another version of Playwright, good enough
            return p.chromium.launch(executable_path=exe)
        except Exception as e:
            why = e
    sys.exit("no browser found: install Edge or Chrome, or run: playwright install chromium\n%s" % why)


def sheet(browser, folder, names):  # up to nine pictures on one, small enough for a phone and for a first look
    page = browser.new_page(viewport={"width": 1640, "height": 100})
    for n in range(0, len(names), 9):
        cells = "".join("<figure><img src='file:///%s/%s.png'><figcaption>%s</figcaption></figure>" % (folder.replace("\\", "/"), x, x) for x in names[n:n + 9])
        path = os.path.join(OUT, "sheet.html")
        with open(path, "w", encoding="utf-8") as f:
            f.write("<!doctype html><meta charset=utf-8><style>body{margin:10px;background:#333;display:flex;flex-wrap:wrap;gap:10px;font:14px sans-serif;color:#ddd}"
                    "figure{margin:0}img{max-width:530px;max-height:520px;display:block}</style>" + cells)
        page.goto("file:///" + path.replace("\\", "/"))
        page.screenshot(path=os.path.join(folder, "_sheet%d.png" % (n // 9 + 1)), full_page=True)
    page.close()


def main():
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        sys.exit("Playwright is missing: pip install playwright")
    want = [a for a in sys.argv[1:] if not a.startswith("--")]
    given = dict((a[2:] + "=").split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    unknown = set(given) - {"sizes", "tabs", "themes", "style", "extra", "seconds", "script", "draw", "sheet", "to"}
    if unknown:
        sys.exit("unknown: --%s\n\n%s" % (", --".join(sorted(unknown)), __doc__))
    to = os.path.abspath(given.get("to", "").rstrip("=") or os.path.join(OUT, "pictures"))
    if "draw" not in given:
        call = ["lune", "run", os.path.join(HERE, "export.luau")]
        for k in ("sizes", "tabs", "themes", "style", "extra", "seconds", "script"):
            if given.get(k):
                v = given[k].rstrip("=")
                call.append("%s=%s" % (k, os.path.abspath(v) if k == "script" else v))
        if subprocess.run(call, cwd=ROOT).returncode:
            sys.exit("the export failed, no pictures")
        for old in glob.glob(os.path.join(to, "*.png")):  # an old picture must never pass for a new one
            os.remove(old)
    for old in glob.glob(os.path.join(to, "_sheet*.png")):
        os.remove(old)
    os.makedirs(to, exist_ok=True)
    with open(os.path.join(OUT, "index.json"), encoding="utf-8") as f:
        index = json.load(f)
    names = [n for n in index["names"] or [] if not want or any(w in n for w in want)]
    folder = fonts()
    if not folder:
        print("NOTE no Roblox player on this PC: drawn with another font, so widths and cut texts are only a guess")
    html = os.path.join(OUT, "page.html")
    with open(html, "w", encoding="utf-8") as f:
        f.write(PAGE % (faces(folder), JS))
    count, done = 0, []
    with sync_playwright() as p:
        browser = launch(p)
        views = {}
        for name in names:
            with open(os.path.join(OUT, name + ".json"), encoding="utf-8") as f:
                data = json.load(f)
            data["hud"] = data.get("hud") or []
            lists(data["tree"])
            size = (data["w"], data["h"])
            if size not in views:
                views[size] = browser.new_page(viewport={"width": size[0], "height": size[1]}, device_scale_factor=2 if min(size) < 500 else 1)
                views[size].goto("file:///" + html.replace("\\", "/"))
            page, told = views[size], set()
            for part in ("", "_end"):  # a page longer than the window gets a second picture, scrolled to its end
                data["scroll"] = 1 if part else 0
                r = page.evaluate("d => go(d)", data)
                page.screenshot(path=os.path.join(to, name + part + ".png"))
                done.append(name + part)
                new = [x for x in r["problems"] if str(x) not in told]
                told.update(str(x) for x in new)
                count += len(new)
                print("%-30s %s" % (name + part, "" if new else "ok"))
                for x in new:
                    print("    " + " | ".join(str(v)[-90:] for v in x))
                if r["longer"] < 24 or part or "_".join(name.split("_")[1:]) in ("small", "menu", "search", "problem", "stopped") or "_list_" in name or "_theme_" in name:
                    break
        if "sheet" in given and done:
            sheet(browser, to, done)
        browser.close()
    notes = index["notes"] or []
    for n in notes:
        print("NOTE " + n)
    print("%d pictures in %s, %d problems, %d notes" % (len(done), to, count, len(notes)))
    sys.exit(1 if count or notes or not done else 0)


if __name__ == "__main__":
    main()
