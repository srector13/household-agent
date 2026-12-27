import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# Windows · People (final-people.md 7.5 and 4.2; design-language.md sections 4 and 6.2).
# 1280 x 800: navigation 240, People column x 240-540, Sarah's page x 540-1280 (content x 564-1256, two 338 px columns).
# Fluent idiom: 28 / 20 / 14 / 12 px type, 8 px cards with a 1 px border, 4 px controls, 32 px buttons, sentence case,
# round 18 px rings. The kit's title bar is 32 px (the brief drew 40), so the brief's y values are not used as given.
use('light'); use_win('light')

ORANGE_CAL = T('orange')      # the calendar Soccer practice is on (calendar colours are data, shared with iOS and Windows Today)
BLUE_CAL = T('accent')        # Dentist's calendar, and the list colour of the Household to-dos
PINK = T('pinkText')          # dates and gifts
WAITING = T('orangeStroke')   # the waiting ring (R23)

COLUMN = 299                  # main's content box starts at x 241; the divider sits at x 540
GAP = 16                      # a card to the next heading (s4); a heading to its card is 8 (s2)


# ---------------------------------------------------------------- Fluent parts (same recipes as the Windows Today board)
def wcard(inner, style=''):
    return (f'<div style="background: {W("card")}; border: 1px solid {W("stroke")}; border-radius: 8px; box-sizing: border-box; '
            f'overflow: hidden; {style}">{inner}</div>')


def wbtn(label, min_w=60):
    """Standard Fluent button: 32 px tall, 4 px radius, one word (or two) that says what it does."""
    return (f'<button style="height: 32px; min-width: {min_w}px; padding: 0 12px; border-radius: 4px; border: 1px solid {W("stroke")}; '
            f'background: {W("card")}; color: {W("text")}; font-family: inherit; font-size: 14px; display: flex; align-items: center; '
            f'justify-content: center; flex: none">{label}</button>')


def wmore(label, bordered=False):
    """The 32 px "more" button: three dots. Bordered in a header, quiet inside a row."""
    bd = f'1px solid {W("stroke")}' if bordered else 'none'
    bg = W('card') if bordered else 'transparent'
    return (f'<button aria-label="{label}" style="width: 32px; height: 32px; border-radius: 4px; border: {bd}; background: {bg}; '
            f'color: {W("text") if bordered else W("text2")}; padding: 0; display: flex; align-items: center; justify-content: center; '
            f'flex: none">{icon("ellipsis", 16)}</button>')


def wring(color):
    """Round 18 px tick ring, 2 px stroke."""
    return (f'<button aria-label="Mark done" style="width: 18px; height: 18px; border-radius: 9px; border: 2px solid {color}; '
            f'background: {W("card")}; padding: 0; box-sizing: border-box; flex: none"></button>')


def wglyph(name, color):
    """A 16 px row glyph in the 18 px lead slot, tinted (Windows has no icon tile)."""
    return (f'<span aria-hidden="true" style="width: 18px; height: 18px; display: flex; align-items: center; justify-content: center; '
            f'color: {color}; flex: none">{icon(name, 16, stroke=2.0)}</span>')


def wsparkle():
    return icon('sparkle', 11, W('accent'), label='Added by Second Brain')


def wstatus(text, kind):
    """The one coloured word of a sub line: 'You promised' teal, 'Overdue' red."""
    return f'<span style="color: {W("red") if kind == "late" else W("teal")}; font-weight: 600">{text}</span>'


def wsection(title, count=None, action=None, top=GAP):
    """Section heading: 14 px semibold, a 12 px count beside it, an optional accent text action at the right."""
    c = (f'<span style="font-size: 12px; font-weight: 400; color: {W("text2")}; font-variant-numeric: tabular-nums">{count}</span>'
         if count is not None else '')
    a = f'<a href="#" style="font-size: 14px; line-height: 20px; color: {W("accentText")}">{action}</a>' if action else ''
    return (f'<div style="margin: {top}px 0 8px 0; display: flex; align-items: baseline; justify-content: space-between">'
            f'<h2 style="margin: 0; display: flex; align-items: baseline; gap: 6px; font-size: 14px; line-height: 20px; font-weight: 600; '
            f'color: {W("text")}">{title}{c}</h2>{a}</div>')


def _line(first):
    return '' if first else f' border-top: 1px solid {W("stroke")};'


def wrow(lead, title, sub, trailing='', ours=False, first=False):
    """A two-line row in a card (52 px with its hairline): |12| 18 px lead |12| title 14 (wraps) over sub 12 (wraps) | button |12|."""
    t = f'<span style="display: flex; align-items: center; gap: 8px; flex: none">{trailing}</span>' if trailing else ''
    return (f'<div style="min-height: 52px; padding: 7px 12px 8px 12px; box-sizing: border-box; display: flex; align-items: center; gap: 12px;{_line(first)}">'
            f'<span style="align-self: flex-start; padding-top: 1px; display: flex; flex: none">{lead}</span>'
            f'<a href="#" style="flex: 1; min-width: 0; display: flex; flex-direction: column; color: {W("text")}">'
            f'<span style="font-size: 14px; line-height: 20px">{title}{" " + wsparkle() if ours else ""}</span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">{sub}</span></a>{t}</div>')


def wplain(left, right='', first=False, ours=False, h=36):
    """A one-line row with no lead (36 px): text at the card's inner edge, an optional value or control at the right."""
    r = right if right.startswith('<') else (f'<span style="font-size: 14px; line-height: 20px; color: {W("text2")}; text-align: right">{right}</span>' if right else '')
    return (f'<div style="min-height: {h}px; padding: 4px 12px; box-sizing: border-box; display: flex; align-items: center; justify-content: space-between; '
            f'gap: 12px;{_line(first)}"><span style="font-size: 14px; line-height: 20px; color: {W("text")}">{left}{" " + wsparkle() if ours else ""}</span>{r}</div>')


def wadd(text, first=False):
    """'+ Add idea': the last row of a card, plus and words in accent ink."""
    return (f'<a href="#" style="min-height: 36px; padding: 0 12px; box-sizing: border-box; display: flex; align-items: center; gap: 8px; font-size: 14px; '
            f'line-height: 20px; color: {W("accentText")};{_line(first)}">{icon("plus", 12, stroke=2.4)}{text}</a>')


def wcombo(value):
    """A Fluent drop-down, 32 px tall, showing its current value."""
    return (f'<button aria-label="Keep in touch, {value}" style="height: 32px; min-width: 84px; padding: 0 10px 0 12px; border-radius: 4px; '
            f'border: 1px solid {W("stroke")}; border-bottom-color: {W("text3")}; background: {W("card")}; color: {W("text")}; font-family: inherit; '
            f'font-size: 14px; display: flex; align-items: center; justify-content: space-between; gap: 12px; flex: none">{value}'
            f'<span style="display: flex; color: {W("text2")}">{icon("chevron-down", 12, stroke=2.2)}</span></button>')


def wfield(placeholder, hint='', glyph=None):
    """A 32 px text box: white, 1 px border with the darker Fluent bottom edge, grey placeholder, optional key hint at the right."""
    g = f'<span style="display: flex; color: {W("accentText") if glyph == "ask" else W("text2")}">{icon(glyph, 15, stroke=2.0)}</span>' if glyph else ''
    k = f'<span style="font-size: 12px; line-height: 16px; color: {W("text3")}">{hint}</span>' if hint else ''
    return (f'<label style="height: 32px; padding: 0 10px; border-radius: 4px; background: {W("card")}; border: 1px solid {W("stroke")}; '
            f'border-bottom-color: {W("text3")}; box-sizing: border-box; display: flex; align-items: center; gap: 8px; font-size: 14px; '
            f'line-height: 20px; color: {W("text2")}">{g}<span style="flex: 1">{placeholder}</span>{k}</label>')


# ---------------------------------------------------------------- the People column (x 240-540)
def wbadge(n):
    """Count badge on a face: 18 px dark pill, 12 px semibold digit, a 2 px ring in the pane colour."""
    return (f'<span style="position: absolute; top: -5px; right: -7px; min-width: 18px; height: 18px; padding: 0 5px; box-sizing: border-box; '
            f'border-radius: 9px; background: {W("text")}; color: {W("card")}; font-size: 12px; line-height: 18px; font-weight: 600; text-align: center; '
            f'box-shadow: 0 0 0 2px {W("pane")}; font-variant-numeric: tabular-nums">{n}</span>')


def wface(avatar_html, name, count=None, selected=False):
    """A pinned person: 40 px photo, the name under it (12 px, wraps at spaces). Selected = a 2 px accent ring."""
    ring_ = f' box-shadow: 0 0 0 2px {W("pane")}, 0 0 0 4px {W("accent")};' if selected else ''
    cur = ' aria-current="true"' if selected else ''
    return (f'<a href="#"{cur} style="display: flex; flex-direction: column; align-items: center; gap: 8px; color: {W("text")}">'
            f'<span style="position: relative; display: flex; border-radius: 20px;{ring_}">{avatar_html}{wbadge(count) if count else ""}</span>'
            f'<span style="font-size: 12px; line-height: 16px; font-weight: {600 if selected else 400}; text-align: center">{name}</span></a>')


def attention_row(avatar_html, title, sub, button, first=False):
    """Needs attention row (88 px): 32 px photo, title 14 (wraps), sub line 12 (wraps), then the row's "more" and its one
    32 px button at the bottom right. The button does its word: Done ticks the reminder, Gifts opens Gift ideas."""
    return (f'<div style="min-height: 88px; padding: 10px 12px 8px 12px; box-sizing: border-box; display: flex; align-items: flex-start; gap: 12px;{_line(first)}">'
            f'<span style="padding-top: 2px; display: flex; flex: none">{avatar_html}</span>'
            f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column">'
            f'<a href="#" style="display: flex; flex-direction: column; color: {W("text")}">'
            f'<span style="font-size: 14px; line-height: 20px">{title}</span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">{sub}</span></a>'
            f'<div style="margin-top: 2px; display: flex; justify-content: flex-end; gap: 4px">{wmore("Snooze or dismiss")}{wbtn(button)}</div></div></div>')


def person_row(avatar_html, name, caption):
    """Everyone else row (52 px): 32 px photo, name 14 semibold, caption 12."""
    return (f'<a href="#" style="min-height: 52px; margin: 0 8px; padding: 4px 13px; box-sizing: border-box; border-radius: 4px; display: flex; '
            f'align-items: center; gap: 12px; color: {W("text")}">{avatar_html}<span style="display: flex; flex-direction: column">'
            f'<span style="font-size: 14px; line-height: 20px; font-weight: 600">{name}</span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">{caption}</span></span></a>')


def people_column():
    faces = (f'<div style="margin: 16px 16px 0 16px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 8px">'
             + wface(avatar(40), 'Sarah', 2, selected=True) + wface(group_avatar(40), 'Family group') + '</div>')
    attention = wcard(
        attention_row(mono('DL', 32), 'Call back Dr. Lee’s office', 'Missed call · 36 min ago', 'Done', first=True)
        + attention_row(avatar(32), 'Sarah’s birthday in 9 days', 'Jan 4', 'Gifts'),
        'margin: 0 8px')
    everyone = (person_row(mono('DL', 32), 'Dr. Lee’s office', 'Provider · 1 open')
                + person_row(mono('N', 32), 'Nick', 'Brother-in-law'))
    return (f'<h1 style="margin: 19px 16px 0 16px; font-size: 20px; line-height: 28px; font-weight: 600; color: {W("text")}">People</h1>'
            f'<div style="margin: 12px 16px 0 16px">{wfield("Search", "Ctrl+F", "search")}</div>'
            + faces
            + f'<div style="margin: 0 16px">{wsection("Needs attention", 2, top=24)}</div>' + attention
            + f'<div style="margin: 0 16px">{wsection("Everyone else")}</div>' + everyone)


# ---------------------------------------------------------------- Sarah's page (x 540-1280)
def detail_header():
    """64 px photo, name 28 semibold (wraps), caption 14; at the right the buttons Windows can really do."""
    return (f'<div style="display: flex; align-items: flex-start; gap: 16px; min-height: 64px">{avatar(64)}'
            f'<div style="flex: 1; min-width: 0; padding-top: 3px; display: flex; flex-direction: column; gap: 2px">'
            f'<h1 style="margin: 0; font-size: 28px; line-height: 36px; font-weight: 600; color: {W("text")}">Sarah</h1>'
            f'<span style="font-size: 14px; line-height: 20px; color: {W("text2")}">Wife · Talked 19 min ago</span></div>'
            f'<div style="padding-top: 8px; display: flex; gap: 8px; flex: none">{wbtn("Remind me")}{wbtn("Add")}{wmore("More", bordered=True)}</div></div>')


def pivot(tabs, selected=0):
    """Overview | History: the selected tab is semibold with a 2 px accent underline."""
    out = '<div role="tablist" style="margin-top: 4px; height: 32px; display: flex; gap: 24px">'
    for i, name in enumerate(tabs):
        sel = i == selected
        line = f'<span aria-hidden="true" style="position: absolute; left: 0; right: 0; bottom: 0; height: 2px; border-radius: 1px; background: {W("accent")}"></span>' if sel else ''
        out += (f'<a href="#" role="tab" aria-selected="{"true" if sel else "false"}" style="position: relative; height: 32px; display: flex; align-items: center; '
                f'font-size: 14px; line-height: 20px; font-weight: {600 if sel else 400}; color: {W("text") if sel else W("text2")}">{name}{line}</a>')
    return out + '</div>'


def left_column():
    between = wcard(
        wrow(wring(W('teal')), 'Send Sarah the photos', f'{wstatus("You promised", "promise")} · Today', ours=True, first=True)
        + wrow(wring(WAITING), 'Babysitter answer', 'Waiting · Monday'))
    coming = wcard(
        wrow(wglyph('calendar', ORANGE_CAL), 'Soccer practice', 'Today, 11:00 PM', ours=True, first=True)
        + wrow(wglyph('calendar', BLUE_CAL), 'Dentist', 'Monday, 3:30 PM', ours=True)
        + wrow(wglyph('gift', PINK), 'Birthday', 'Jan 4 · In 9 days', wbtn('Gifts')))
    # To-dos 7: the card runs on past the window edge (no bottom border or corners inside the window).
    todos = wcard(
        wrow(wring(W('red')), 'Pack a bag for the kids', 'Earlier today', ours=True, first=True)
        + wrow(wring(BLUE_CAL), 'Pay the water bill', 'Today, 5:00 PM', ours=True)
        + wrow(wring(BLUE_CAL), 'Pick up eggs', 'Tomorrow', ours=True)
        + wrow(wring(BLUE_CAL), 'Do our taxes', 'Friday', ours=True),
        'border-bottom: none; border-radius: 8px 8px 0 0; padding-bottom: 24px')
    return (wsection('Between you', 2, top=0) + between + wsection('Coming up') + coming + wsection('To-dos', 7) + todos)


def right_column():
    likes = (f'<div style="padding: 8px 12px 4px 12px; font-size: 12px; line-height: 16px; font-weight: 600; color: {W("text")}">Likes</div>'
             f'<div style="padding: 0 12px 8px 12px; font-size: 14px; line-height: 20px; color: {W("text")}">Insulated water bottles · Pottery</div>')
    gifts = wcard(likes + wadd('Add idea'))
    about = wcard(
        wplain('Loves the outdoors and good coffee.', first=True)
        + wplain('Relationship', 'Wife')
        + wplain('Birthday', 'Jan 4')
        + wplain('Keep in touch', wcombo('Off'), h=40)
        + wadd('Add a date'))
    remember = wcard(wplain('Ring size 6', first=True, ours=True) + wadd('Add'))
    saved = wcard(wrow(wring(BLUE_CAL), 'Taqueria El Sol on Main St', 'Places to try', first=True))
    return (wsection('Gift ideas', top=0) + gifts + wsection('About', action='Edit') + about
            + wsection('Things to remember', 1) + remember + wsection('Saved', 1) + saved)


def sarah_page():
    cols = (f'<div style="margin-top: 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 16px; align-items: start">'
            f'<div>{left_column()}</div><div>{right_column()}</div></div>')
    return (detail_header() + f'<div style="margin-top: 16px">{wfield("Ask about Sarah", glyph="ask")}</div>'
            + pivot(['Overview', 'History']) + cols)


# ---------------------------------------------------------------- the frame
content = (
    f'<section aria-label="People" style="position: absolute; left: 0; top: 0; bottom: 0; width: {COLUMN}px">{people_column()}</section>'
    f'<section aria-label="Sarah" style="position: absolute; left: {COLUMN}px; top: 0; right: 0; bottom: 0; border-left: 1px solid {W("stroke")}; '
    f'padding: 19px 24px 0 23px; box-sizing: border-box">{sarah_page()}</section>'
)
print(board('R3WinPeople', 'Windows · People', win_shell('People', content), w=1280, h=800, bg=W('bg'), font=WIN_FONT))
