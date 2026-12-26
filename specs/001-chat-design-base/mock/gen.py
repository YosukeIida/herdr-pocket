import re, sys
from contextlib import contextmanager
from pathlib import Path

ROOT = next(p for p in Path(__file__).resolve().parents if (p / ".specify").is_dir())
sys.path.insert(0, str(ROOT / ".specify/extensions/screen-flow/scripts/python"))
from screen_flow import Mock


def palette(name):
    swift = (ROOT / "App/Sources/UI/Theme.swift").read_text(encoding="utf-8")
    block = re.search(rf"static let {name}: \[String: String\] = \{{(.*?)\n        \]", swift, re.S)[1]
    ansi = re.search(rf"let {name}Ansi = \[(.*?)\]", swift, re.S)[1]
    return dict(re.findall(r'"(\w+)": "(#[0-9a-f]{6,8})"', block)) | {f"ansi{i}": c for i, c in enumerate(re.findall(r"#[0-9a-f]{6}", ansi))}


DARK, LIGHT = palette("graphite"), palette("paper")
C = dict(DARK)


@contextmanager
def light():
    C.update(LIGHT)
    try:
        yield
    finally:
        C.update(DARK)


FONT = "Geist, -apple-system, system-ui, sans-serif"
MONO = "'JetBrains Mono', ui-monospace, Menlo, monospace"
W, H = 390, 844
INSET_TOP, INSET_BOTTOM = 54, 40
SIDE = 16
BTN, NAV, RING, THUMB = 36, 44, 40, 56
PAD, GAP = 10, 8
R_FIELD, R_CARD, R_SHEET, R_THUMB, R_BUBBLE, R_TILE = 28, 26, 38, 12, 18, 26
OPEN_MARGIN = 8
ROW, ROW_TALL = 52, 72
TILE = 100
FILE_W = 184
SHEET_HALF = 400
assert R_FIELD == PAD + BTN // 2
assert ROW == 2 * R_CARD

faces = "".join(
    f"@font-face{{font-family:Geist;font-weight:{w};src:url('../../../App/Resources/Fonts/Geist-{n}.ttf')}}\n"
    for w, n in [(400, "Regular"), (500, "Medium"), (600, "SemiBold")])
PW, CW = 1200, 340
m = Mock("herdr-pocket", "Chat design base",
         colors=dict(canvas=C["canvas"], fg=C["foreground"], muted=C["muted"], accent=C["accent"], border=C["border"]),
         font=FONT,
         css=faces + "@font-face{font-family:'JetBrains Mono';src:url('../../../App/Resources/Fonts/JetBrainsMono-Variable.ttf')}\n"
         f"""body{{margin:0}}
a{{color:{C["accent"]}}}
a.hot{{color:inherit;text-decoration:none}}
a.hot:hover,a.hot:focus-visible{{outline:2px solid {C["accent"]};outline-offset:2px}}
code{{font-family:{MONO};font-size:0.9em}}""",
         created="2026-12-25T08:30:00Z", size=(W, H), sheet_width=PW)

I = dict(
    back='<path d="M12.5 4 6.5 10l6 6"/>',
    chev='<path d="M7.5 4.5 13 10l-5.5 5.5"/>',
    more='<circle cx="4.5" cy="10" r="1.2"/><circle cx="10" cy="10" r="1.2"/><circle cx="15.5" cy="10" r="1.2"/>',
    plus='<path d="M10 4v12M4 10h12"/>',
    up='<path d="M10 16V4M5 9l5-5 5 5"/>',
    x='<path d="M5 5l10 10M15 5 5 15"/>',
    term='<rect x="2" y="3.5" width="16" height="13" rx="2.5"/><path d="M5.5 7.5 8 9.5l-2.5 2M10 12h4"/>',
    chat='<path d="M3 4h14v10H9l-4 3v-3H3z"/>',
    folder='<path d="M2.5 5.5a1.5 1.5 0 0 1 1.5-1.5h3.5l2 2H16a1.5 1.5 0 0 1 1.5 1.5v7A1.5 1.5 0 0 1 16 16H4a1.5 1.5 0 0 1-1.5-1.5z"/>',
    file='<path d="M4.5 2.5h7l4 4v11h-11z"/><path d="M11.5 2.5v4h4"/>',
    diff='<path d="M10 3v6M7 6h6M7 14h6"/>',
    copy='<rect x="7" y="7" width="10" height="10" rx="2"/><path d="M13 7V4.5A1.5 1.5 0 0 0 11.5 3h-7A1.5 1.5 0 0 0 3 4.5v7A1.5 1.5 0 0 0 4.5 13H7"/>',
    check='<path d="M4.5 10.5l3.5 3.5 7.5-8"/>',
    pencil='<path d="M13.5 3.5l3 3L7 16H4v-3z"/>',
    map='<path d="M2.5 5 7.5 3l5 2 5-2v12l-5 2-5-2-5 2zM7.5 3v12M12.5 5v12"/>',
    bolt='<path d="M11.5 2 4.5 11.5H10L8.5 18l7-9.5H10z"/>',
    camera='<path d="M2.5 6.5h3.5l1.5-2h5l1.5 2h3.5v9.5h-15z"/><circle cx="10" cy="11" r="3"/>',
    photo='<rect x="2.5" y="4" width="15" height="12" rx="2"/><circle cx="7.5" cy="8.5" r="1.5"/><path d="M17.5 13l-4-4-7 7"/>',
    warn='<path d="M10 3 2.5 16.5h15z"/><path d="M10 8v4M10 14.2v.1"/>',
    hand='<path d="M7 10V4.5a1.2 1.2 0 0 1 2.4 0V9M9.4 9V3.5a1.2 1.2 0 0 1 2.4 0V9M11.8 9V4.5a1.2 1.2 0 0 1 2.4 0V11c0 3.5-2 6-5 6S4 15.5 3.5 13l-1-3a1.2 1.2 0 0 1 2.2-.9L7 12"/>',
)


def svg(name, size=18, sw=1.7):
    d = re.sub(r"<(\w+)([^>]*?)\s*/>", r"<\1\2></\1>", I[name])
    return (f'<svg aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 20 20" fill="none" stroke="currentColor" '
            f'stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{d}</svg>')


def attrs(name=None, label=None):
    return (f' data-name="{name}"' if name else "") + (f' aria-label="{label}"' if label else "")


def part(inner, style, href=None, name=None, label=None):
    if href:
        return f'<a class="hot" href="{href}"{attrs(name, label)} style="{style}">{inner}</a>'
    return f'<div{attrs(name, label)} style="{style}">{inner}</div>'


def text(t, size, color="foreground", weight=400, extra="", name=None):
    return f'<div{attrs(name)} style="font-size:{size}px;font-weight:{weight};color:{C[color]};{extra}">{t}</div>'


def circle(icon, size, bg, color="foreground", href=None, name=None, isize=18, sw=1.7, extra=""):
    return part(svg(icon, isize, sw), f"width:{size}px;height:{size}px;border-radius:{size // 2}px;background:{bg};color:{C[color]};"
                f"display:flex;align-items:center;justify-content:center;flex:none;box-sizing:border-box;{extra}", href, name, name)


def glass():
    return f"background:{C['raised']};border:1px solid {C['border']};box-sizing:border-box"


def ring(pct, href=None):
    color = C["blocked"] if pct >= 95 else C["working"] if pct >= 80 else C["accent"]
    r, circ = 16.5, 103.67
    s = (f'<svg aria-hidden="true" width="{RING}" height="{RING}" viewBox="0 0 40 40" style="position:absolute;left:0;top:0">'
         f'<circle cx="20" cy="20" r="{r}" fill="none" stroke="{C["border"]}" stroke-width="3"></circle>'
         f'<circle cx="20" cy="20" r="{r}" fill="none" stroke="{color}" stroke-width="3" stroke-linecap="round" '
         f'stroke-dasharray="{circ * pct / 100:.1f} {circ}" transform="rotate(-90 20 20)"></circle></svg>'
         f'<span style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-size:12.5px;'
         f'font-weight:600;font-variant-numeric:tabular-nums;color:{C["foreground"]}">{pct}</span>')
    return part(s, f"position:relative;display:block;width:{RING}px;height:{RING}px;flex:none", href, "Context ring", f"Context {pct} percent used")


def header(title="Time slider", place="webapp › dashboard", pct=52, status="idle", ring_href=None, switch="term",
           switch_href=None, more_href=None, top=INSET_TOP):
    mark = f'<span data-name="Status" style="width:7px;height:7px;border-radius:4px;border:1.5px solid {C[status]};background:{C[status] if status != "idle" else "transparent"};box-sizing:border-box"></span>'
    t = (f'<div data-name="Title" style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px">'
         f'<div style="display:flex;align-items:center;gap:7px;font-size:15.5px;font-weight:600;color:{C["foreground"]};white-space:nowrap">{title}{mark}</div>'
         f'{text(place, 12, "muted", extra="white-space:nowrap")}</div>')
    slot = f"width:52px;height:{NAV}px;display:flex;align-items:center;justify-content:center;color:{C['accent']}"
    tools = (f'<div data-name="Tools" style="display:flex;border-radius:{NAV // 2}px;{glass()};height:{NAV}px;align-items:center;flex:none">'
             f'{part(svg(switch, 21), slot, switch_href, label="Show terminal" if switch == "term" else "Show chat")}'
             f'{part(svg("more", 20, 2.2), slot, more_href, label="More")}</div>')
    return (f'<div data-name="Header" style="display:flex;align-items:center;gap:10px;padding:{top}px {SIDE}px 10px;border-bottom:1px solid {C["border"]}">'
            f'{circle("back", NAV, C["raised"], name="Back", isize=20, sw=2, extra="border:1px solid " + C["border"])}{t}'
            f'{ring(pct, ring_href) if pct is not None else ""}{tools}</div>')


def bubble(t):
    return (f'<div data-name="User message" style="align-self:flex-end;max-width:310px;padding:10px 14px;border-radius:{R_BUBBLE}px;font-size:15.5px;line-height:1.35;'
            f'background:{C["accent"]}29;border:1px solid {C["accent"]}40;color:{C["foreground"]}">{t}</div>')


def answer(html):
    return f'<div data-name="Answer" style="font-size:15.5px;line-height:1.4;color:{C["foreground"]}">{html}</div>'


def fold(t, href=None, open_=False, failed=None):
    f = f' <span style="color:{C["blocked"]}">({failed} failed)</span>' if failed else ""
    inner = (f'<span style="display:flex;{"transform:rotate(90deg);" if open_ else ""}">{svg("chev", 13, 2.4)}</span>'
             f'<span>{t[0]}{f}{t[1]}</span>')
    return part(inner, f"display:flex;gap:6px;align-items:center;min-height:22px;font-size:13px;color:{C['muted']}", href, "Fold row",
                "Hide the steps" if open_ else "Show the steps")


def step(icon, name, summary, err=False):
    bad = f'<span style="margin-left:auto;color:{C["blocked"]};display:flex">{svg("warn", 13, 2)}</span>' if err else ""
    return (f'<div data-name="Step" style="display:flex;gap:8px;align-items:center;font-size:13px;min-height:28px">'
            f'<span style="color:{C["muted"]};display:flex">{svg(icon, 15)}</span>'
            f'<span style="font-size:13.5px;font-weight:600;color:{C["foreground"]}">{name}</span>'
            f'<span style="color:{C["muted"]};white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{summary}</span>{bad}</div>')


def steps(*rows):
    return (f'<div data-name="Steps" style="border-left:1.5px solid {C["border"]};padding-left:10px;display:flex;flex-direction:column;gap:2px">'
            + "".join(rows) + "</div>")


def working():
    dots = "".join(f'<span style="width:5px;height:5px;border-radius:3px;background:{C["working"]};opacity:{o}"></span>' for o in (1, .6, .3))
    return (f'<div data-name="Working" style="display:flex;gap:8px;align-items:center;font-size:13px;color:{C["working"]}">'
            f'<span style="display:flex;gap:3px">{dots}</span><span style="font-family:{MONO};font-size:12.5px">0:17</span>Working</div>')


def changes(href=None):
    return part(f'<span style="font-weight:600">Changes</span><span style="width:1px;height:18px;background:{C["border"]}"></span>'
                f'<span style="color:{C["ansi2"]}">+102</span><span style="color:{C["blocked"]};margin-left:-4px">−13</span>',
                f"align-self:flex-start;display:flex;align-items:center;gap:{PAD}px;height:{BTN}px;padding:0 {SIDE}px;border-radius:{BTN // 2}px;"
                f"background:{C['popover']};color:{C['foreground']};font-size:13.5px", href, "Changes pill", "Changes, 102 added, 13 removed")


def chip(model="Opus 5.6", effort="Medium", href=None):
    e = f'<span style="color:{C["muted"]};font-weight:400">{effort}</span>' if effort else ""
    return part(f"<span>{model}</span>{e}", f"display:flex;gap:6px;align-items:center;height:{BTN}px;padding:0 {SIDE}px;border-radius:{BTN // 2}px;"
                f"background:{C['field_button']};color:{C['foreground']};font-size:13.5px;font-weight:500;white-space:nowrap;box-sizing:border-box",
                href, "Model chip", f"Model {model}, effort {effort}" if effort else "Model")


def thumb(i, x_href=None, x=True, progress=None, failed=False):
    grad = ["linear-gradient(135deg,#3d6b8f,#9cc3a1)", "linear-gradient(135deg,#c98b5a,#e9d39b)"][i % 2]
    over = ""
    if progress:
        over = (f'<span data-name="Progress" style="position:absolute;left:6px;right:6px;bottom:6px;height:4px;border-radius:2px;background:rgba(0,0,0,0.4)">'
                f'<span style="display:block;height:4px;border-radius:2px;width:{progress}%;background:#eeeeef"></span></span>')
    if failed:
        over = (f'<span data-name="Failed" style="position:absolute;inset:0;border-radius:{R_THUMB}px;background:rgba(0,0,0,0.45);display:flex;'
                f'align-items:center;justify-content:center;color:{C["blocked"]}">{svg("warn", 20)}</span>')
    if x and not progress:
        over += part(svg("x", 11, 2.6), f"position:absolute;top:-6px;right:-6px;width:22px;height:22px;border-radius:11px;background:{C['foreground']};"
                     f"color:{C['background']};display:flex;align-items:center;justify-content:center", x_href, "Remove", "Remove image")
    return f'<div data-name="Thumbnail" style="position:relative;width:{THUMB}px;height:{THUMB}px;border-radius:{R_THUMB}px;background:{grad};flex:none">{over}</div>'


def file_tile(x_href=None):
    x = part(svg("x", 11, 2.6), f"position:absolute;top:-6px;right:-6px;width:22px;height:22px;border-radius:11px;background:{C['foreground']};"
             f"color:{C['background']};display:flex;align-items:center;justify-content:center", x_href, "Remove", "Remove Report 2026.pdf")
    return (f'<div data-name="File" style="position:relative;width:{FILE_W}px;height:{THUMB}px;border-radius:{R_THUMB}px;background:{C["field_button"]};flex:none;'
            f'display:flex;align-items:center;gap:10px;padding:0 12px;box-sizing:border-box"><span style="display:flex;color:{C["muted"]}">{svg("file", 20)}</span>'
            f'<div style="display:flex;flex-direction:column;gap:2px">{text("Report 2026.pdf", 13.5, weight=500)}{text("20 MB", 12, "muted")}</div>{x}</div>')


def composer(open_=False, draft="", placeholder="Message Time slider", caret=False, state="idle", mode="pencil", model="Opus 5.6", effort="Medium",
             thumbs=0, file=False, progress=None, failed=False, field_href=None, plus_href=None, mode_href=None, chip_href=None, send_href=None, x_href=None, bottom=INSET_BOTTOM):
    fill = C["field_button"]
    plus = circle("plus", BTN, fill, href=plus_href, name="Add", isize=19, sw=2)
    ready = bool(draft or thumbs or file)
    if state == "sending":
        send = part(f'<span style="width:16px;height:16px;border-radius:8px;border:2px solid {C["accent_foreground"]};border-right-color:transparent;box-sizing:border-box"></span>',
                    f"width:{BTN}px;height:{BTN}px;border-radius:{BTN // 2}px;background:{C['accent']};display:flex;align-items:center;justify-content:center;flex:none",
                    name="Send", label="Send, sending")
    elif state == "working" and not ready:
        send = part(f'<span style="width:13px;height:13px;border-radius:3px;background:{C["blocked"]}"></span>',
                    f"width:{BTN}px;height:{BTN}px;border-radius:{BTN // 2}px;background:{fill};display:flex;align-items:center;justify-content:center;flex:none",
                    send_href, "Stop", "Stop")
    else:
        send = circle("up", BTN, C["accent"] if ready else fill, "accent_foreground" if ready else "dim", send_href if ready else None, "Send", 19, 2.3)
    cur = f'<span style="display:inline-block;width:2px;height:20px;background:{C["accent"]};vertical-align:-4px"></span>' if caret else ""
    shown = draft + cur if draft else f'{cur}<span style="color:{C["muted"]}">{placeholder}</span>'
    pad = "4px 4px 20px" if open_ else "0 4px"
    field = part(shown, f"flex:1;min-width:0;padding:{pad};font-size:17px;line-height:22px;color:{C['foreground']};display:block", field_href, "Text")
    att = ""
    if thumbs or file:
        att = (f'<div data-name="Images" style="display:flex;gap:10px;padding:7px 7px 10px">'
               + "".join(thumb(i, x_href, True, progress, failed) for i in range(thumbs)) + (file_tile(x_href) if file else "") + "</div>")
    if open_:
        md = circle(mode, BTN, fill, href=mode_href, name="Mode", isize=17) if mode else ""
        inner = (f'{att}<div style="display:flex">{field}</div><div data-name="Controls" style="display:flex;align-items:center;gap:{GAP}px">'
                 f'{plus}{md}{chip(model, effort, chip_href)}<span style="flex:1"></span>{send}</div>')
    else:
        inner = f'<div data-name="Controls" style="display:flex;align-items:center;gap:{GAP}px">{plus}{field}{send}</div>'
    margin = OPEN_MARGIN if open_ else SIDE
    return (f'<div data-name="Composer" style="display:flex;flex-direction:column;margin:0 {margin}px {bottom}px;padding:{PAD}px;border-radius:{R_FIELD}px;'
            f'background:{C["field"]};box-shadow:inset 0 0 0 1px {C["border"]}">{inner}</div>')


def toast(title, body="", href=None, icon="check", tint="ansi2"):
    b = text(body, 12.5, "muted", extra="line-height:1.35") if body else ""
    return part(f'<span style="display:flex;color:{C[tint]}">{svg(icon, 17, 2)}</span><div style="display:flex;flex-direction:column;gap:1px">{text(title, 14.5, weight=600)}{b}</div>',
                f"position:absolute;left:{SIDE}px;right:{SIDE}px;top:{INSET_TOP + 4}px;z-index:3;display:flex;align-items:center;gap:10px;{glass()};"
                f"border-radius:30px;padding:11px 16px;box-shadow:0 12px 30px rgba(0,0,0,0.35)", href, "Toast", "Dismiss" if href else None)


def scrim(href):
    return part("", "position:absolute;inset:0;z-index:1;background:rgba(0,0,0,0.45);display:block", href, label="Close")


def card(*rows):
    line = f'<div style="height:1px;margin:0 20px;background:{C["border"]}"></div>'
    return f'<div data-name="Card" style="display:flex;flex-direction:column;border-radius:{R_CARD}px;background:{C["popover"]}">' + line.join(rows) + "</div>"


def row(title, detail="", href=None, on=False, value=None, link=False, icon=None, trailing="", off=False):
    ic = f'<span style="display:flex;color:{C["muted"]};width:23px">{svg(icon, 21)}</span>' if icon else ""
    d = text(detail, 14, "muted") if detail else ""
    end = trailing
    if value:
        end += text(value, 16, "muted")
    if on:
        end += f'<span style="display:flex;color:{C["accent"]}">{svg("check", 21, 2.2)}</span>'
    if link:
        end += f'<span style="display:flex;color:{C["dim"]}">{svg("chev", 16, 2.2)}</span>'
    return part(f'{ic}<div style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px">{text(title, 17, weight=500)}{d}</div>{end}',
                f"display:flex;align-items:center;gap:12px;padding:12px 20px;min-height:{ROW_TALL if detail else ROW}px;box-sizing:border-box;{'opacity:0.5;' if off else ''}",
                None if off else href, "Row")


def note(t):
    return text(t, 13.5, "muted", extra="padding:0 20px;line-height:1.4", name="Note")


def switch(on=False, href=None):
    return part(f'<span style="width:39px;height:24px;border-radius:12px;background:#ffffff"></span>',
                f"width:64px;height:28px;border-radius:14px;padding:2px;box-sizing:border-box;display:flex;justify-content:{'flex-end' if on else 'flex-start'};"
                f"background:{C['accent'] if on else C['dim']};flex:none", href, "Switch", f"Ultracode, {'on' if on else 'off'}")


def sheet(title, body, close, back=False, top=INSET_TOP + 6, trailing="", dim=True):
    head = (f'<div data-name="Sheet header" style="position:relative;display:flex;align-items:center;justify-content:space-between;height:{NAV}px;margin:14px {SIDE}px 0">'
            f'{circle("back" if back else "x", NAV, C["raised"], href=close, name="Back" if back else "Close", isize=20, sw=2, extra="border:1px solid " + C["border"])}'
            f'{text(title, 17, weight=600, extra="position:absolute;left:60px;right:60px;text-align:center;pointer-events:none")}{trailing}</div>')
    grab = f'<div data-name="Grabber" style="position:absolute;top:5px;left:50%;width:36px;height:5px;margin-left:-18px;border-radius:3px;background:{C["dim"]}"></div>'
    return (f'<div data-name="Sheet" style="position:absolute;left:0;right:0;top:{top}px;bottom:0;z-index:2;background:{C["canvas"]};'
            f'border-radius:{R_SHEET}px {R_SHEET}px 0 0;display:flex;flex-direction:column;box-shadow:0 -1px 0 {C["border"]}">{grab}{head}'
            f'<div data-name="Sheet body" style="display:flex;flex-direction:column;gap:{SIDE}px;padding:26px {SIDE}px {SIDE}px">{body}</div></div>')


def menu(sections, pos, width=262):
    out = []
    for i, sec in enumerate(sections):
        rows = []
        for t, icon, sub, href in sec:
            s = text(sub, 12.5, "muted", extra="overflow-wrap:anywhere;line-height:1.35") if sub else ""
            rows.append(part(f'<span style="display:flex;color:{C["muted"]}">{svg(icon, 18)}</span><div style="flex:1;min-width:0">{text(t, 16)}{s}</div>',
                             "display:flex;align-items:center;gap:12px;padding:10px 16px;min-height:44px;box-sizing:border-box", href, "Item"))
        out.append(f'<div style="{"border-top:1px solid " + C["border"] + ";" if i else ""}padding:4px 0">' + "".join(rows) + "</div>")
    return (f'<div data-name="Menu" style="position:absolute;{pos};z-index:2;width:{width}px;background:{C["popover"]};border:1px solid {C["border"]};'
            f'border-radius:{R_CARD}px;overflow:hidden;box-shadow:0 12px 30px rgba(0,0,0,0.35)">' + "".join(out) + "</div>")


def screen(head, body, comp, overlay=""):
    return (f'<div style="width:{W}px;height:{H}px;position:relative;overflow:hidden;background:{C["canvas"]};color:{C["foreground"]};font-family:{FONT};'
            f'display:flex;flex-direction:column">{head}'
            f'<div style="flex:1;min-height:0;overflow:hidden;padding:12px {SIDE}px;display:flex;flex-direction:column;justify-content:flex-end;gap:12px">{body}</div>{comp}{overlay}</div>')


def after(href, label):
    return part("", "position:absolute;inset:0;z-index:4;display:block", href, label=label)


ASK = "Add a global time slider so every chart shares one range"
FOLD = ("Edited 2 files, ran 3 commands", " · 5m 18s")
SAID = ("Every chart on the dashboard now follows <b style=\"font-weight:600\">one shared time range</b>. Tests pass (42/42).<br><br>"
        "Want me to keep the range in the URL?")
SENT = "Yes, put it in the URL"
WORK = [step("file", "Read", "src/dashboard/Dashboard.tsx"), step("pencil", "Edit", "src/dashboard/useTimeRange.ts"),
        step("term", "Bash", "npm run typecheck", err=True), step("term", "Bash", "npm test")]


def turn(fold_href=None, changes_href=None):
    return bubble(ASK) + fold(FOLD, fold_href, failed=1) + answer(SAID) + changes(changes_href)


BUSY = bubble(SENT) + steps(step("pencil", "Edit", "src/dashboard/useTimeRange.ts")) + working()
HEAD = dict(ring_href="#Chat-Context", switch_href="#Terminal", more_href="#Chat-More")
HEAD_LINKS = [("context ring", "#Chat-Context"), ("terminal button", "#Terminal"), ("•••", "#Chat-More"), ("Back", None, "Home, outside this mock")]
OPEN = dict(open_=True, plus_href="#Add", mode_href="#Mode", chip_href="#Model")
OPEN_LINKS = [("+", "#Add"), ("mode button", "#Mode"), ("model chip", "#Model")]
BACK_CHAT = [("× or outside", "#Chat-Focused", "back")]

m.screen("Chat", "Chat, box closed",
         screen(header(**HEAD), turn("#Chat-FoldOpen", "#Changes"), composer(field_href="#Chat-Focused", plus_href="#Add")),
         [("fold row", "#Chat-FoldOpen"), ("Changes pill", "#Changes"), ("text field", "#Chat-Focused"), ("+", "#Add")] + HEAD_LINKS)
m.screen("Chat-FoldOpen", "Steps open",
         screen(header(**HEAD), bubble(ASK) + fold(FOLD, "#Chat", open_=True, failed=1) + steps(*WORK) + answer(SAID) + changes("#Changes"),
                composer(field_href="#Chat-Focused", plus_href="#Add")),
         [("fold row", "#Chat"), ("Changes pill", "#Changes"), ("text field", "#Chat-Focused"), ("+", "#Add")] + HEAD_LINKS)
m.screen("Chat-New", "New session, no message yet",
         screen(header(title="New agent", place="webapp › 1", pct=None, switch_href="#Terminal", more_href="#Chat-More"),
                f'<div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;text-align:center">'
                f'<span style="display:flex;color:{C["dim"]}">{svg("chat", 30, 1.3)}</span>{text("Claude Code is ready in webapp. Send a message to start.", 15, weight=500)}'
                f'{text("Open the terminal to see the screen.", 13, "muted")}</div>',
                composer(placeholder="Message New agent", field_href="#Chat-Focused", plus_href="#Add")),
         [("text field", "#Chat-Focused"), ("+", "#Add"), ("terminal button", "#Terminal"), ("•••", "#Chat-More"), ("Back", None, "Home, outside this mock")])
CONTEXT = (f'<div data-name="Context popover" style="position:absolute;top:{INSET_TOP + 52}px;right:70px;z-index:2;width:236px;box-sizing:border-box;background:{C["popover"]};'
           f'border:1px solid {C["border"]};border-radius:{R_CARD}px;padding:14px 16px;display:flex;flex-direction:column;gap:6px;box-shadow:0 12px 30px rgba(0,0,0,0.35)">'
           f'{text("Context", 15, weight=600)}{text("260,120 of 500,000 tokens", 14)}'
           f'{text("Window assumed for Claude Code: the transcript does not record it.", 12.5, "muted", extra="line-height:1.35")}</div>')
m.screen("Chat-Context", "Context popover", screen(header(), turn(), composer(), scrim("#Chat") + CONTEXT), [("outside", "#Chat", "back")])

m.screen("Chat-Focused", "Box open",
         screen(header(**HEAD), turn(), composer(caret=True, field_href="#Chat-Typing", **OPEN)),
         [("typing", "#Chat-Typing")] + OPEN_LINKS + HEAD_LINKS[:3] + [("scroll down, keyboard leaves (by itself)", None, "Chat, box closed; a draft keeps it open")])
m.screen("Chat-Typing", "Draft ready",
         screen(header(), turn(), composer(draft=SENT, caret=True, send_href="#Chat-Sending", **OPEN)),
         [("Send", "#Chat-Sending")] + OPEN_LINKS)
m.screen("Chat-Sending", "Sending",
         screen(header(), turn(), composer(open_=True, draft=SENT, state="sending"), after("#Chat-Working", "Continue when the message is sent")),
         [("message sent (by itself)", "#Chat-Working"), ("send fails (by itself)", None, "toast Not sent; the text stays in the box")])
m.screen("Chat-Working", "Agent working",
         screen(header(pct=56, status="working", **HEAD), answer(SAID) + BUSY,
                composer(state="working", send_href="#Chat", plus_href="#Add", field_href="#Chat-Focused"),
                part("", "position:absolute;left:0;right:0;top:120px;height:480px;z-index:1;display:block", "#Chat-Blocked", label="Continue when the agent asks")),
         [("Stop", "#Chat"), ("the agent asks (by itself)", "#Chat-Blocked"), ("+", "#Add"), ("text field", "#Chat-Focused")] + HEAD_LINKS
         + [("the turn ends (by itself)", None, "Chat with the new answer")])
OPTIONS = [("1", "Yes", "#Chat-Working"), ("2", "Yes, and don’t ask again for npm test", "#Chat-Working"), ("3", "No, and tell Claude what to do", "#Chat")]


def blocked(live=True):
    rows = "".join(part(f'<span style="font-family:{MONO};font-size:13px;font-weight:600;color:{C["muted"]};width:16px">{k}</span>{text(t, 14.5)}',
                        f"display:flex;gap:10px;align-items:center;min-height:44px;padding:0 12px;border-radius:{R_THUMB}px;background:{C['raised']}",
                        h if live else None, "Option") for k, t, h in OPTIONS)
    return (f'<div data-name="Question" style="margin:0 8px 8px;padding:14px;border-radius:22px;background:linear-gradient({C["blocked"]}1f,{C["blocked"]}1f),{C["raised"]};'
            f'border:1px solid {C["border"]};display:flex;flex-direction:column;gap:10px"><div style="display:flex;gap:8px;align-items:center">'
            f'<span style="display:flex;color:{C["foreground"]}">{svg("hand", 18)}</span>{text("Do you want to run npm test?", 14.5, weight=600)}</div>{rows}</div>')


m.screen("Chat-Blocked", "Agent asks",
         screen(header(pct=57, status="blocked", **HEAD), answer(SAID) + bubble(SENT) + steps(step("pencil", "Edit", "src/dashboard/useTimeRange.ts")),
                blocked() + composer(placeholder="Reply to Time slider", field_href="#Chat-Focused", plus_href="#Add")),
         [("1 or 2", "#Chat-Working"), ("3", "#Chat"), ("text field", "#Chat-Focused"), ("+", "#Add")] + HEAD_LINKS)

UNDER = (header(), turn(), composer(open_=True))
MODELS = [("Opus 5.6", "For complex work and everyday tasks"), ("Fable 5.2", "For your toughest challenges"),
          ("Sonnet 5.6", "Most efficient for simpler tasks"), ("Haiku 5.5", "Fastest for quick answers")]
MODEL_NOTE = "Sends /model or /effort to the agent. Claude Code also keeps it as the default for new sessions."
EFFORT_NOTE = "Higher effort gives more thorough responses, but takes longer and uses your limits faster."
EFFORTS = ["Low", "Medium", "High", "Xhigh", "Max"]


def models(live=True, ultra=False, off=False):
    h = lambda x: x if live else None
    return (card(*[row(n, d, h("#Chat-Focused" if n == "Opus 5.6" else "#Model-Switched"), on=n == "Opus 5.6", off=off) for n, d in MODELS])
            + card(row("Effort", value="Medium", link=True, href=h("#Model-Effort")))
            + f'<div style="display:flex;flex-direction:column;gap:8px">'
            + card(row("Ultracode", trailing=switch(ultra, h("#Model" if ultra else "#Model-Ultracode")), off=off))
            + note("For large tasks, in this session only. Not available on older models. Shows what this app last set.") + "</div>"
            + card(row("More models", link=True, href=h("#Model-More")))
            + note("Available after you answer the agent." if off else MODEL_NOTE))


def efforts(live=True):
    return card(*[row(e, on=e == "Medium", href=("#Chat-Focused" if e == "Medium" else "#Model-Switched") if live else None) for e in EFFORTS]) + note(EFFORT_NOTE)


OLDER = [("Opus 5.5", "Previous Opus"), ("Sonnet 5.5", "Previous Sonnet")]
MODEL_LINKS = [("another model", "#Model-Switched"), ("the current model", "#Chat-Focused", "back"), ("Effort", "#Model-Effort"), ("More models", "#Model-More")]
m.screen("Model", "Model sheet", screen(*UNDER, scrim("#Chat-Focused") + sheet("Model", models(), "#Chat-Focused")),
         MODEL_LINKS + [("Ultracode switch", "#Model-Ultracode")] + BACK_CHAT)
m.screen("Model-Ultracode", "Ultracode on", screen(*UNDER, scrim("#Chat-Focused") + sheet("Model", models(ultra=True), "#Chat-Focused")),
         MODEL_LINKS + [("Ultracode switch", "#Model")] + BACK_CHAT)
m.screen("Model-Effort", "Effort", screen(*UNDER, sheet("Effort", efforts(), "#Model", back=True)),
         [("another effort", "#Model-Switched"), ("the current effort", "#Chat-Focused", "back"), ("Back", "#Model", "back")])
m.screen("Model-More", "More models", screen(*UNDER, sheet("More models", card(*[row(n, d, "#Model-Switched") for n, d in OLDER]), "#Model", back=True)),
         [("a model", "#Model-Switched"), ("Back", "#Model", "back")])
m.screen("Model-Switched", "Model switched",
         screen(header(), turn(), composer(open_=True, model="Fable 5.2"), toast("Model set to Fable 5.2", "New Claude Code sessions start with it too.", "#Chat-Focused")),
         [("the toast, or after 4 s", "#Chat-Focused", "back")])
MODES = [("hand", "Manual", "Asks before edits and most commands"), ("pencil", "Accept edits", "Edits and deletes project files without asking"),
         ("map", "Plan", "Researches first, then shows a plan"), ("bolt", "Auto", "Runs what it judges low risk and blocks the rest. Rarely asks")]


def modes(live=True):
    return card(*[row(t, d, "#Chat-Focused" if live else None, on=t == "Accept edits", icon=i) for i, t, d in MODES])


m.screen("Mode", "Mode sheet", screen(*UNDER, scrim("#Chat-Focused") + sheet("Mode", modes(), "#Chat-Focused", top=SHEET_HALF)),
         [("a mode", "#Chat-Focused", "back")] + BACK_CHAT)

PHOTOS = ["linear-gradient(135deg,#3d6b8f,#9cc3a1)", "linear-gradient(135deg,#c98b5a,#e9d39b)", "linear-gradient(135deg,#5a5f8f,#b59cc3)"]


def tile(inner, bg, href=None, name=None, picked=False):
    mark = (f'<span style="position:absolute;top:8px;right:8px;width:24px;height:24px;border-radius:12px;background:{C["accent"]};color:{C["accent_foreground"]};'
            f'display:flex;align-items:center;justify-content:center">{svg("check", 14, 2.6)}</span>') if picked else ""
    return part(inner + mark, f"position:relative;width:{TILE}px;height:{TILE}px;border-radius:{R_TILE}px;background:{bg};color:{C['foreground']};display:flex;"
                "flex-direction:column;align-items:center;justify-content:center;gap:7px;flex:none", href, name, name)


def add(live=True, picked=False):
    h = lambda x: x if live else None
    strip = (f'<div data-name="Recent photos" style="display:flex;gap:{GAP}px;margin-right:-{SIDE}px;overflow:hidden">'
             + tile(svg("camera", 24) + text("Camera", 15), C["popover"], h("#Chat-Attached"), "Camera")
             + "".join(tile("", g, h("#Add" if picked and i == 0 else "#Add-Picked") if i == 0 else None, f"Photo {i + 1}", picked and i == 0) for i, g in enumerate(PHOTOS)) + "</div>")
    done = part("Add 1 photo", f"height:48px;border-radius:24px;background:{C['solid']};color:{C['solid_foreground']};font-size:17px;font-weight:600;"
                "display:flex;align-items:center;justify-content:center", h("#Chat-Attached"), "Add photos") if picked else ""
    return strip + card(row("All photos", icon="photo", link=True, href=h("#Add-Photos")), row("Files", icon="file", link=True, href=h("#Add-Files"))) + done


m.screen("Add", "Add sheet", screen(*UNDER, scrim("#Chat-Focused") + sheet("Add to message", add(), "#Chat-Focused", top=SHEET_HALF)),
         [("Camera", "#Chat-Attached"), ("a recent photo", "#Add-Picked"), ("All photos", "#Add-Photos"), ("Files", "#Add-Files")] + BACK_CHAT)
m.screen("Add-Picked", "A photo picked", screen(*UNDER, scrim("#Chat-Focused") + sheet("Add to message", add(picked=True), "#Chat-Focused", top=SHEET_HALF)),
         [("Camera", "#Chat-Attached"), ("the picked photo", "#Add"), ("Add 1 photo", "#Chat-Attached"), ("All photos", "#Add-Photos"), ("Files", "#Add-Files")] + BACK_CHAT)


def system(title, what, chosen="#Chat-Attached"):
    return sheet(title, f'<div style="display:flex;flex-direction:column;align-items:center;gap:12px;padding:120px 24px 0;text-align:center">'
                 f'<span style="display:flex;color:{C["dim"]}">{svg("photo" if title == "Photos" else "folder", 34, 1.3)}</span>{text(what, 15, "muted", extra="line-height:1.4")}'
                 + part("Choose", f"color:{C['accent']};font-size:17px;font-weight:600;min-height:44px;display:flex;align-items:center", chosen) + "</div>", "#Add")


m.screen("Add-Photos", "System photo picker", screen(*UNDER, system("Photos", "Stand-in for the iOS photo picker.")),
         [("Choose", "#Chat-Attached"), ("×", "#Add", "back")])
m.screen("Add-Files", "System file picker", screen(*UNDER, system("Files", "Stand-in for the iOS file picker.", "#Chat-File")),
         [("Choose", "#Chat-File"), ("×", "#Add", "back")])
IMG = "The chart overlaps here"
m.screen("Chat-Attached", "Images attached", screen(header(), turn(), composer(draft=IMG, thumbs=2, send_href="#Chat-Uploading", x_href="#Chat-Focused", **OPEN)),
         [("Send", "#Chat-Uploading"), ("× on an image", "#Chat-Focused")] + OPEN_LINKS)
m.screen("Chat-File", "File attached", screen(header(), turn(), composer(draft="Read this", file=True, send_href="#Chat-Working", x_href="#Chat-Focused", **OPEN)),
         [("Send", "#Chat-Working"), ("× on the file", "#Chat-Focused")] + OPEN_LINKS)
m.screen("Chat-Uploading", "Uploading",
         screen(header(), turn(), composer(open_=True, draft=IMG, thumbs=2, state="sending", progress=60), after("#Chat-Working", "Continue when the upload finishes")),
         [("upload done (by itself)", "#Chat-Working"), ("upload fails (by itself)", None, "Upload failed")])
m.screen("Chat-UploadFailed", "Upload failed",
         screen(header(), turn(), composer(draft=IMG, thumbs=2, failed=True, send_href="#Chat-Uploading", x_href="#Chat-Focused", **OPEN),
                toast("Not sent", "An attachment could not be written to the Mac. Your text and attachments are still in the box.", icon="warn", tint="blocked")),
         [("Send again", "#Chat-Uploading"), ("× on an image", "#Chat-Focused")] + OPEN_LINKS)

PATH = "~/…/webapp/dashboard"


def more(live=True):
    h = lambda x: x if live else None
    return [[("New agent in this space", "plus", "", None)], [("Copy folder path", "copy", PATH, h("#Chat-Copied"))],
            [("Files", "folder", "", h("#Files")), ("Changes", "diff", "", h("#Changes"))]]


m.screen("Chat-More", "More menu", screen(header(), turn(), composer(), scrim("#Chat") + menu(more(), f"right:12px;top:{INSET_TOP}px")),
         [("Copy folder path", "#Chat-Copied"), ("Files", "#Files"), ("Changes", "#Changes"), ("New agent in this space", None, "existing sheet, unchanged"), ("outside", "#Chat", "back")])
m.screen("Chat-Copied", "Folder path copied", screen(header(), turn(), composer(), toast("Copied", PATH, "#Chat")), [("the toast, or after 4 s", "#Chat", "back")])


def existing(title, icon):
    return sheet(title, f'<div style="display:flex;flex-direction:column;align-items:center;gap:12px;padding:160px 24px 0;text-align:center">'
                 f'<span style="display:flex;color:{C["dim"]}">{svg(icon, 34, 1.3)}</span>{text("Stand-in for the existing sheet, which this design does not change.", 15, "muted", extra="line-height:1.4")}</div>', "#Chat")


for n, ic in [("Files", "folder"), ("Changes", "diff")]:
    m.screen(n, f"{n} sheet", screen(header(), turn(), composer(), scrim("#Chat") + existing(n, ic)), [("× or outside", "#Chat", "back")])
TERM = ("$ npm run typecheck\n\n&gt; tsc --noEmit\n\nsrc/dashboard/useTimeRange.ts:41:9\n  error TS2322: Type 'string' is not\n  assignable to type 'Range'.\n\n❯ ")
m.screen("Terminal", "Terminal",
         screen(header(pct=None, switch="chat", switch_href="#Chat"),
                f'<div style="flex:1;font-family:{MONO};font-size:13px;line-height:1.5;color:{C["terminal_foreground"]};white-space:pre">{TERM}</div>',
                text("Stand-in for the existing terminal page.", 13, "muted", extra=f"padding:0 {SIDE}px {INSET_BOTTOM}px")),
         [("chat button", "#Chat"), ("the rest of the page", None, "existing terminal page, unchanged")])

m.question("SQ-1", "The transcript does not record Ultracode. What does the switch show?", screens=["Model", "Model-Ultracode"],
           decision="Off until this app turns it on, remembered per agent process (owner, 2026-12-25).")
m.question("SQ-2", "Does + open this sheet, or the photo picker directly as today?", screens=["Add", "Add-Picked"],
           decision="This sheet: + is for photos and files (owner, 2026-12-25).")
m.question("SQ-3", "Which files can be attached, and how large?", screens=["Add-Files", "Chat-File"],
           decision="Any file up to 20 MB (owner, 2026-12-25).")
m.question("SQ-4", "Does the chat show a Changes pill after an answer?", screens=["Chat", "Chat-FoldOpen"],
           decision="Yes, when files have uncommitted changes (owner, 2026-12-25).")
m.question("SQ-5", "Does the mode button stay in the box? The Claude app shows none.", screens=["Chat-Focused", "Mode"],
           decision="It stays (owner's design, 2026-12-25).")

USES = dict(canvas="chat and sheet background", popover="cards in sheets, menus, Changes pill", raised="header buttons, toast, question options",
            field="message box", field_button="buttons and chip inside the box", border="1 px edges and rules", foreground="text",
            muted="secondary text, placeholder", dim="chevrons, disabled Send, switch off", accent="Send, checks, links, ring under 80 %",
            accent_foreground="icon on accent", solid="main button in a sheet", solid_foreground="text on solid", working="working row, ring from 80 %",
            blocked="questions, failures, Stop, ring from 95 %")
m.set_tokens(
    intro="Read from App/Sources/UI/Theme.swift each time the page is built: Graphite is dark, Paper is light. Change a colour there, not here.",
    color=[(f"{k} · {t}", p[k], u) for t, p in (("dark", DARK), ("light", LIGHT)) for k, u in USES.items()],
    type=[("Message box, sheet row", "17 / 22; rows medium"), ("Sheet title", "17 semibold"), ("Messages, header title", "15.5; title semibold"),
          ("Row value", "16"), ("Toast title, question", "14.5"), ("Row description", "14"), ("Chip, sheet note, tool name", "13.5"),
          ("Fold row, steps", "13"), ("Toast body, ring, timer", "12.5"), ("Place under the title", "12")],
    spacing=[("8", "margin of the open box; gap between its controls"), ("10", "inset of the box"), ("12", "gap in rows, turn spacing"),
             ("16", "screen sides, closed box, between cards, chip sides"), ("20", "row sides; text to controls in the open box"),
             ("36 · 44", "buttons in the box · header and sheet buttons"), ("52 · 72", "row height · with a description")],
    radius=[("12", "thumbnail, question option"), ("18", "user message; 36 px buttons and the chip"), ("22", "question card; 44 px buttons"),
            ("26", "cards, menus, photo tiles; half of a 52 px row"), ("28", "message box: inset 10 + button 18"), ("38", "top corners of a sheet")])


def cell(t, inner, w=CW, pad=0):
    return (f'<div style="width:{w}px;flex:none">{text(t, 13, "muted", extra="margin-bottom:8px;color:" + DARK["muted"])}<div style="background:{C["canvas"]};border:1px solid {C["border"]};'
            f'border-radius:16px;padding:{pad}px;position:relative;overflow:hidden">{inner}</div></div>')


def parts(id, title, intro, groups, h):
    g = "".join(f'<div style="display:flex;flex-direction:column;gap:12px">{text(t, 17, weight=600)}<div style="display:flex;flex-wrap:wrap;gap:24px;align-items:flex-start">'
                + "".join(cells) + "</div></div>" for t, cells in groups)
    m.sheet(id, title, f'<div style="width:{PW}px;height:{h}px;box-sizing:border-box;background:{C["canvas"]};color:{C["foreground"]};font-family:{FONT};padding:48px;'
            f'display:flex;flex-direction:column;gap:32px"><div><h1 style="margin:0;font-size:32px;font-weight:600">{title}</h1>'
            f'<p style="margin:8px 0 0;color:{C["muted"]};font-size:15px;line-height:1.45;max-width:75ch">{intro}</p></div>{g}</div>', h)


def box(t, **k):
    return cell(t, f'<div style="padding-top:12px">{composer(bottom=12, **k)}</div>', 390)


def rows_cell(t, inner, w=CW):
    return cell(t, f'<div style="display:flex;flex-direction:column;gap:{SIDE}px">{inner}</div>', w, SIDE)


parts("Parts-Composer", "Message box",
      f"One row until it is focused, holds a draft or an image, or a sheet opened from it is up. The corner radius ({R_FIELD}) is the inset ({PAD}) plus the radius of the {BTN} px "
      f"buttons in its corners ({BTN // 2}). The side margin goes from {SIDE} to {OPEN_MARGIN} px when it opens. No microphone. Hit areas reach 44 px around the {BTN} px buttons.", [
          ("Closed", [box("At rest"), box("Agent working: Stop replaces Send", state="working"), box("Agent asks", placeholder="Reply to Time slider")]),
          ("Open", [box("Focused, empty", open_=True, caret=True), box("Draft: Send turns accent", open_=True, draft=SENT, caret=True),
                    box("Sending", open_=True, draft=SENT, state="sending"), box("No model known yet", open_=True, model="Model", effort=None, caret=True)]),
          ("Images and files", [box("Attached; × removes one", open_=True, draft=IMG, thumbs=2), box("Uploading", open_=True, draft=IMG, thumbs=2, state="sending", progress=60),
                      box("Upload failed; all kept", open_=True, draft=IMG, thumbs=2, failed=True),
                      box("A file: name and size", open_=True, draft="Read this", file=True)])], 1700)
parts("Parts-Sheets", "Sheets and rows",
      f"Every sheet is a stack of cards {SIDE} px apart. A one-line row is {ROW} px high, so a card with one row is a capsule (radius {R_CARD}); a row with a description is {ROW_TALL} px. "
      "Rules between rows start and end with the text.", [
          ("Model sheet", [rows_cell("Models, Effort, Ultracode, More models", models(live=False), 390), rows_cell("Waiting for an answer: choices off", models(live=False, off=True), 390)]),
          ("Pages and other sheets", [rows_cell("Effort", efforts(live=False), 390), rows_cell("Mode", modes(live=False), 390),
                                      rows_cell("Add to message", add(live=False), 390), rows_cell("Add to message, one photo picked", add(live=False, picked=True), 390)]),
          ("Switch", [rows_cell("Off", card(row("Ultracode", trailing=switch()))), rows_cell("On", card(row("Ultracode", trailing=switch(True))))])], 2300)
parts("Parts-Chat", "Header and turns", "The title grows; the ring and the buttons keep their size. A finished turn folds its steps above the answer.", [
    ("Header", [cell("Idle", header(top=10), 390), cell("Working, 80 % or more", header(top=10, pct=86, status="working"), 390),
                cell("Agent asks, 95 % or more", header(top=10, pct=97, status="blocked"), 390), cell("No message yet: no ring", header(top=10, pct=None, title="New agent"), 390)]),
    ("Turn", [rows_cell("Finished", turn(), 390), rows_cell("Steps open", fold(FOLD, open_=True, failed=1) + steps(*WORK), 390), rows_cell("Working", BUSY, 390)]),
    ("Agent asks", [cell("Its own options; a tap sends the number", f'<div style="padding-top:8px">{blocked(live=False)}</div>', 390)])], 1300)
with light():
    light_cells = [("Message box", [box("At rest"), box("Focused", open_=True, caret=True), box("Draft", open_=True, draft=SENT, caret=True), box("Working", state="working")]),
                   ("Sheets", [rows_cell("Model", models(live=False), 390), rows_cell("Add to message", add(live=False), 390)]),
                   ("Chat", [cell("Header", header(top=10), 390), rows_cell("Turn", turn(), 390), cell("Agent asks", f'<div style="padding-top:8px">{blocked(live=False)}</div>', 390)])]
parts("Parts-Light", "Light theme", "The same parts with the Paper colours. Only colours change.", light_cells, 1700)

m.build([
    ("Reading", [
        ["Chat", "Chat-FoldOpen"],
        ["Chat-New", "Chat-Context"],
    ]),
    ("Sending a message", [
        ["Chat-Focused", "Chat-Typing", "Chat-Sending", "Chat-Working", "Chat-Blocked"],
        ["Mode"],
    ]),
    ("Choosing a model", [
        ["Model", "Model-Switched"],
        ["Model-Effort"],
        ["Model-Ultracode"],
        ["Model-More"],
    ]),
    ("Attaching", [
        ["Add", "Add-Picked", "Chat-Attached", "Chat-Uploading"],
        [None, "Add-Photos", None, "Chat-UploadFailed"],
        [None, "Add-Files", "Chat-File"],
    ]),
    ("More menu and terminal", [
        ["Chat-More", "Chat-Copied"],
        ["Terminal", "Files"],
        [None, "Changes"],
    ]),
], __file__)
