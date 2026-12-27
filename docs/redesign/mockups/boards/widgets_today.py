import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# One artboard: every widget in the nothing-left-today state, and one normal afternoon beside it for comparison.
WHITE = T('onAccent')
WALL = 'linear-gradient(168deg, #5F7187 0%, #526378 52%, #46566A 100%)'   # quiet grey-blue wallpaper
LOCK = '#1D2530'                                                           # the dark Lock Screen block
ROUND = "ui-rounded, 'SF Pro Rounded', " + FONT                            # the widget's existing day numeral
ORANGE_CAL, BLUE_CAL = T('orange'), T('accent')

# The three ladders of design-language 5.2
S_FULL, S_SHORT, ALL_CLEAR = 'The rest of today is yours', 'Today is yours', 'All Clear'
D_FULL = 'Nothing Due Today'


# ---------------------------------------------------------------- parts shared by every tile
def caption(text):
    return f'<div style="font-size: 13px; line-height: 18px; font-weight: 500; color: {WHITE}">{text}</div>'


def cell(x, y, text, tile_html, w):
    """A captioned crop: 13px white caption, 8px, then the tile."""
    return (f'<div style="position: absolute; left: {x}px; top: {y}px; width: {w}px; display: flex; flex-direction: column; gap: 8px">'
            f'{caption(text)}{tile_html}</div>')


def date_header(weekday_size=11):
    """SATURDAY / 26 (DateHeader, the small form)."""
    lh = round(weekday_size * 1.2)
    return (f'<div style="display: flex; flex-direction: column"><span style="font-size: {weekday_size}px; line-height: {lh}px; font-weight: 700; '
            f'color: {T("redText")}">SATURDAY</span><span style="font-family: {ROUND}; font-size: 24px; line-height: 26px; '
            f'font-weight: 600; font-variant-numeric: tabular-nums; color: {T("label")}">26</span></div>')


def headline(text, size=17, color=None, max_w=None):
    """The widget headline (17 semibold); it wraps, it is never cut."""
    mw = f'max-width: {max_w}px; ' if max_w else ''
    return (f'<span style="{mw}font-size: {size}px; line-height: {round(size * 1.29)}px; font-weight: 600; letter-spacing: -0.01em; '
            f'color: {color or T("label")}">{text}</span>')


def quiet(text):
    """A nothing-here line (.subheadline, secondary)."""
    return f'<span style="font-size: 15px; line-height: 20px; letter-spacing: -0.015em; color: {T("label2")}">{text}</span>'


def sec_title(icon_name, title, count=None, more=None):
    """SCHEDULE 3 ...... 2 more > (11 bold, secondary). A count of zero is not drawn."""
    c = f'<span style="font-weight: 600; font-variant-numeric: tabular-nums">{count}</span>' if count else ''
    m = f'<span style="font-weight: 600">{more} more ›</span>' if more else ''
    return (f'<div style="display: flex; align-items: center; gap: 5px; font-size: 11px; line-height: 13px; font-weight: 700; color: {T("label2")}">'
            f'{icon(icon_name, 12, stroke=2.4)}<span>{title}</span>{c}<span style="flex: 1"></span>{m}</div>')


def wchip(text, kind, glyph=''):
    """A count chip: 11 semibold in the colour's ink on a 14% capsule of the colour."""
    col, ink = {'accent': (T('accent'), T('accentText')), 'red': (T('red'), T('redText')), 'orange': (T('orange'), T('orangeText'))}[kind]
    g = {'circle': '<span aria-hidden="true" style="width: 9px; height: 9px; border-radius: 5px; border: 1.5px solid currentColor; box-sizing: border-box"></span>',
         'bang': '<span aria-hidden="true" style="font-weight: 800">!</span>',
         'review': icon('message', 11, stroke=2.4), '': ''}[glyph]
    return (f'<span style="display: flex; align-items: center; gap: 4px; padding: 3px 7px; border-radius: 10px; background: {wash(col, T("surface"), 0.14)}; '
            f'color: {ink}; font-size: 11px; line-height: 13px; font-weight: 600; font-variant-numeric: tabular-nums">{g}{text}</span>')


def sched_row(time, color, title, sub):
    """A schedule line: time, a 4px bar in the calendar's colour, title 15 semibold, detail 11 secondary."""
    return (f'<div style="display: grid; grid-template-columns: 34px 4px minmax(0, 1fr); column-gap: 8px; align-items: center">'
            f'<span style="font-size: 12px; line-height: 16px; font-weight: 600; color: {T("label2")}; text-align: right; font-variant-numeric: tabular-nums">{time}</span>'
            f'<span aria-hidden="true" style="width: 4px; height: 30px; border-radius: 2px; background: {color}"></span>'
            f'<span style="display: flex; flex-direction: column"><span style="font-size: 15px; line-height: 20px; font-weight: 600; color: {T("label")}">{title}</span>'
            f'<span style="font-size: 11px; line-height: 13px; color: {T("label2")}">{sub}</span></span></div>')


def todo_row(title, color):
    """A to-do line with the ring you can tick from the Home Screen: the same row as on the List widget (20 pt ring, 15/20 title)."""
    return (f'<div style="display: flex; align-items: flex-start; gap: 8px">{ring(color, size=20)}'
            f'<span style="min-width: 0; font-size: 15px; line-height: 20px; color: {T("label")}">{title}</span></div>')


def gap(px):
    return f'<span aria-hidden="true" style="height: {px}px; flex: none"></span>'


SPACER = '<span aria-hidden="true" style="flex: 1"></span>'
DIVIDER = f'<div aria-hidden="true" style="height: 1px; margin: 2px 0; background: {T("sep")}; flex: none"></div>'


def day_header(chips=''):
    """SAT, DEC 26, the weather (grey cloud, cyan rain) and the day's chips."""
    return (f'<div style="display: flex; align-items: center; gap: 6px; min-height: 19px; padding-bottom: 2px">'
            f'<span style="font-size: 12px; line-height: 16px; font-weight: 700; color: {T("redText")}">SAT, DEC 26</span>'
            f'<span style="display: flex; align-items: center; gap: 2px; font-size: 12px; line-height: 16px; font-weight: 500; color: {T("label2")}">'
            f'{rain_glyph(15)}58°</span><span style="flex: 1"></span><span style="display: flex; gap: 4px">{chips}</span></div>')


# ---------------------------------------------------------------- the widgets
def today_small_empty(sentence=S_FULL, size=17, weekday=11):
    """Today, small, nothing left: date, the sentence whole, and no chip (a count of zero draws none)."""
    return widget(date_header(weekday) + gap(6) + headline(sentence, size))


def today_small_busy():
    count = (f'<span style="font-size: 12px; line-height: 16px; font-weight: 700; color: {T("orangeText")}; font-variant-numeric: tabular-nums">IN 1 hr, 14 min</span>')
    sub = f'<span style="font-size: 12px; line-height: 16px; color: {T("label2")}">until 5:00 PM</span>'
    chips = f'<span style="display: flex; gap: 4px">{wchip("6", "accent", "circle")}{wchip("3", "red", "bang")}</span>'
    return widget(date_header() + gap(6) + count + gap(2) + headline('Piano lesson') + gap(2) + sub + SPACER + chips)


def today_medium_empty():
    left = f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column">{date_header()}{gap(6)}{headline(S_FULL)}</div>'
    right = (f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 7px">{sec_title("list", "TO-DOS")}{quiet(D_FULL)}</div>')
    return widget(f'<div style="display: flex; gap: 14px; flex: 1">{left}{right}</div>', w=338)


def today_large(schedule, todos, total=0, chips=''):
    """Today, large: header, SCHEDULE, divider, TO-DOS. Rows that do not fit are counted as 'N more ›' in the header."""
    more = total - len(todos)
    s = ''.join(sched_row(*r) for r in schedule) if schedule else quiet(S_FULL)
    t = ''.join(todo_row(*r) for r in todos) if todos else quiet(D_FULL)
    col = 'display: flex; flex-direction: column; gap: 8px'
    return widget(f'<div style="{col}">{day_header(chips)}{sec_title("today", "SCHEDULE", len(schedule))}{s}{DIVIDER}'
                  f'{sec_title("list", "TO-DOS", total, more if more > 0 else None)}{t}</div>', w=338, h=354)


def upnext_small_empty():
    day = f'<span style="font-size: 11px; line-height: 13px; font-weight: 700; color: {T("label2")}; font-variant-numeric: tabular-nums">SAT 26</span>'
    return widget(day + SPACER + headline(S_FULL))


def todos_small_empty():
    return widget(headline('To-Dos', color=T('accentText')) + gap(6) + quiet(D_FULL))


def lock_rect(text):
    """Lock Screen rectangular, 160 x 72: white text straight on the wallpaper, no plate."""
    return (f'<div style="width: 160px; height: 72px; display: flex; flex-direction: column; justify-content: center">'
            f'{headline(text, color=WHITE, max_w=150)}</div>')


def lock_block():
    inline = (f'<div style="height: 72px; display: flex; align-items: center"><span style="font-size: 16px; line-height: 21px; font-weight: 600; '
              f'color: {WHITE}">{ALL_CLEAR}</span></div>')
    def col(text, w, inner):
        return f'<div style="width: {w}px; display: flex; flex-direction: column; gap: 8px">{caption(text)}{inner}</div>'
    return (f'<div style="width: 518px; height: 158px; border-radius: 24px; background: {LOCK}; box-shadow: 0 8px 24px rgba(0,0,0,0.18); box-sizing: border-box; '
            f'padding: 0 20px; display: flex; align-items: center; gap: 20px">'
            f'{col("Today · rectangular", 160, lock_rect(ALL_CLEAR))}{col("Up Next · rectangular", 160, lock_rect(S_FULL))}'
            f'{col("Today · inline", 118, inline)}</div>')


# ---------------------------------------------------------------- the one normal afternoon (the same day as Today on the phone)
SCHEDULE = [
    ('4:00', ORANGE_CAL, 'Piano lesson', 'in 1 hr, 14 min · until 5:00 PM · Ms. Lee’s'),
    ('7:30', BLUE_CAL, 'Book club', 'until 9:00 PM · Library'),
    ('11:00', ORANGE_CAL, 'Soccer practice', '70% rain at 11 PM'),
]
TODOS = [
    ('Return library books', T('red')),
    ('Send Sarah the photos', T('teal')),
    ('Pack a bag for the kids', T('red')),
    ('Call back Dr. Lee’s office', T('red')),
    ('5:00 Pay the water bill', BLUE_CAL),
    ('11:30 Submit expense report', T('gray')),
]

# ---------------------------------------------------------------- layout: a 158px slot grid, 22px gutters, three rows
X = [111, 291, 471, 651]          # slot left edges; a medium or large tile spans two slots (338)
Y = [32, 240, 448]                # caption tops; tiles start 26px lower

body = (
    cell(X[0], Y[0], 'Today · small', today_small_empty(), 158)
    + cell(X[1], Y[0], 'Larger text', today_small_empty(S_SHORT, 22, 13), 158)
    + cell(X[2], Y[0], 'Largest text', today_small_empty(ALL_CLEAR, 30, 15), 158)
    + cell(X[3], Y[0], 'Today · medium', today_medium_empty(), 338)
    + cell(X[0], Y[1], 'Up Next · small', upnext_small_empty(), 158)
    + cell(X[1], Y[1], 'To-Dos · small', todos_small_empty(), 158)
    + cell(X[2], Y[1], 'Lock Screen', lock_block(), 518)
    + cell(X[0], Y[2], 'Today · large', today_large([], []), 338)
    + cell(X[2], Y[2], 'A normal afternoon', today_small_busy(), 158)
    + cell(X[3], Y[2], 'A normal afternoon · large',
           today_large(SCHEDULE, TODOS[:4], total=len(TODOS), chips=wchip('3 overdue', 'red', 'bang') + wchip('2 to review', 'orange', 'review')), 338)
)
print(board('R3WidgetsToday', 'Widgets · nothing left today', body, w=1100, h=860, bg=WALL))
