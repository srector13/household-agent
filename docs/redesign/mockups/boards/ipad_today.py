import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# iPad landscape, 1210 x 834. Sidebar column 0-280. Timeline column x 304-822 (518 pt), side column x 846-1186 (340 pt).
# The kit's iPhone pieces carry their own 16 pt margins, so each column is a wrapper 16 pt wider on both sides:
# the timeline wrapper spans x 288-838 (the phone guides land on 350 / 368 / 386 / 398), the side wrapper x 830-1202.
W_BOARD, H_BOARD, SIDEBAR = 1210, 834, 280
COL_X, COL_W = 304, 518
SIDE_X, SIDE_W = 846, 340
BLUE, ORANGE = T('accent'), T('orange')
SELECTED = 'Send Sarah the photos'

TODO = dict(title=SELECTED, kicker='Promise', due='Today', list='Household', person='Sarah',
            quote='“Can you send me the photos from Thanksgiving?”', said='Sarah · Yesterday, 8:14 PM')
WEEK = [('Sat', 'rain', '58°', '70%'), ('Sun', 'sun', '61°', '49°'), ('Mon', 'rain', '54°', '70%'),
        ('Tue', 'sun', '63°', '51°'), ('Wed', 'sun', '66°', '54°')]

# wand.and.stars, drawn like the kit's stroke icons (the same glyph the iPhone to-do sheet uses)
WAND = ('<path d="m21.64 3.64-1.28-1.28a1.21 1.21 0 0 0-1.72 0L2.36 18.64a1.21 1.21 0 0 0 0 1.72l1.28 1.28a1.2 1.2 0 0 0 1.72 0L21.64 5.36a1.2 1.2 0 0 0 0-1.72"/>'
        '<path d="m14 7 3 3"/><path d="M5 6v4"/><path d="M19 14v4"/><path d="M10 2v2"/><path d="M7 8H3"/><path d="M21 16h-4"/><path d="M11 3H9"/>')


# ---------------------------------------------------------------- the timeline (the iPhone board's rows, one builder)
def rain_note(text):
    """The weather heads-up inside an event card: cloud.rain in secondary + 13 medium primary text."""
    cloud = (f'<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="{T("label2")}" stroke-width="2" stroke-linecap="round" '
             f'stroke-linejoin="round" aria-hidden="true" style="flex: none">{ICONS["rain-cloud"][1]}{ICONS["rain-drops"][1]}</svg>')
    return (f'<span style="display: flex; align-items: center; gap: 5px; font-size: 13px; line-height: 18px; font-weight: 500; '
            f'color: {T("label")}">{cloud}{text}</span>')


def selected(row_html):
    """The open row on iPad: the accent wash behind it from the block edge to the column's right edge, radius 14."""
    return (f'<div style="position: relative"><div aria-hidden="true" style="position: absolute; left: 98px; right: 16px; top: 3px; bottom: -5px; '
            f'border-radius: 14px; background: {wash(T("accent"))}"></div><div style="position: relative">{row_html}</div></div>')


def today_rows(open_title=None):
    S = avatar(20); DL = mono('DL', 20)
    todos = [
        ('Return library books', tl_todo('Return library books', f'{status("Overdue", "late")} · Yesterday · Household', T('red'), gutter='Due now')),
        (SELECTED, tl_todo(SELECTED, f'{status("You promised", "promise")} · {who(S, "Sarah")}', T('teal'), ours=True)),
        ('Pack a bag for the kids', tl_todo('Pack a bag for the kids', f'Earlier today · {who(S, "Sarah")}', T('red'), ours=True)),
        ('Call back Dr. Lee’s office', tl_todo('Call back Dr. Lee’s office', f'Earlier today · {who(DL, "Dr. Lee’s office")}', T('red'), ours=True)),
    ]
    return ([tl_allday([chip('Emma’s picture day', ORANGE)]),
             tl_behind('Coffee with Jen', ('11:32', 'AM'), BLUE),
             tl_now('2:46')]
            + [selected(r) if t == open_title else r for t, r in todos]
            + [tl_event('Piano lesson', 'until 5:00 PM · Ms. Lee’s', ('4:00', 'PM'), ORANGE),
               tl_todo('Pay the water bill', who(S, 'Sarah'), BLUE, time=('5:00', 'PM'), ours=True),
               tl_event('Book club', 'until 9:00 PM · Library', ('7:30', 'PM'), BLUE, h=68),
               tl_event('Soccer practice', 'until 11:45 PM · Riverside Park', ('11:00', 'PM'), ORANGE, ours=True, h=80,
                        extra=rain_note('70% rain at 11 PM')),
               tl_todo('Submit expense report', 'Work', None, time=('11:30', 'PM'))])


def timeline_column(buttons='', open_title=None):
    """Title, date, week strip and timeline at x 304-822. Identical in both frames; only the title row's buttons differ."""
    date = (f'<div style="margin: 6px 16px 0 16px; font-size: 15px; line-height: 20px; color: {T("label2")}">Saturday, December 26</div>')
    return (f'<div style="position: absolute; left: {COL_X - 16 - SIDEBAR}px; top: 0; bottom: 0; width: {COL_W + 32}px">'
            + header('Today', buttons, top=34) + date + weekstrip(top=12)
            + timeline(today_rows(open_title), top=16, spine_top=50) + '</div>')


# ---------------------------------------------------------------- toolbar
ASK, CALENDARS = glassbtn('Ask your brain', 'ask'), glassbtn('Calendars', 'calendar')


def review_button(n=2):
    """Shown only while the cards are hidden: the tray in a glass circle with the orange count."""
    return (f'<span style="position: relative; display: flex">{glassbtn(f"To Review, {n}", "tray")}'
            f'<span style="position: absolute; top: -3px; right: -3px; display: flex; border-radius: 10px; box-shadow: 0 0 0 2px {T("page")}">{count_badge(n)}</span></span>')


# ---------------------------------------------------------------- side column: review, weather, This Week
def forecast_card(top=0):
    """This Week: five equal cells. Rainy days sit on the orange wash and show the chance of rain in primary text."""
    cells = ''
    for day, kind, hi, second in WEEK:
        rainy = kind == 'rain'
        glyph_html = rain_glyph(24) if rainy else icon('sun', 24, T('orange'), stroke=2.0, label='Sunny')
        bg = wash(T('orange'), base=T('surface')) if rainy else 'transparent'
        second_style = f'font-weight: 600; color: {T("label")}' if rainy else f'color: {T("label2")}'
        cells += (f'<div style="border-radius: 14px; background: {bg}; padding: 6px 0; display: flex; flex-direction: column; align-items: center; gap: 2px">'
                  f'<span style="font-size: 13px; line-height: 18px; font-weight: 600; color: {T("label2")}">{day}</span>{glyph_html}'
                  f'<span style="font-size: 17px; line-height: 22px; font-weight: 600; color: {T("label")}; font-variant-numeric: tabular-nums">{hi}</span>'
                  f'<span style="font-size: 13px; line-height: 18px; {second_style}; font-variant-numeric: tabular-nums">{second}</span></div>')
    return card(f'<div style="display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 4px; padding: 0 12px">{cells}</div>', top=top, pad=12)


def side_column():
    return (f'<div style="position: absolute; left: {SIDE_X - 16 - SIDEBAR}px; top: 104px; width: {SIDE_W + 32}px">'
            + review_card(top=12) + weather_card(top=12) + section('This Week', top=24) + forecast_card() + '</div>')


# ---------------------------------------------------------------- the inspector (the to-do sheet's content in a pane)
def glyph(name, size=22):
    if name == 'wand':
        return (f'<svg width="{size - 2}" height="{size - 2}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" '
                f'stroke-linejoin="round" aria-hidden="true" style="color: {T("accent")}; flex: none">{WAND}</svg>')
    return icon(name, size, T('accent'))


def group(rows, inset=64, top=12):
    """A sheet group: the kit card with hairlines inset to the row's own text edge (16 for plain rows, 64 behind a lead)."""
    sep = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 {inset}px"></div>'
    return card(sep.join(rows), top=top)


def value(text):
    return f'<span style="font-size: 17px; line-height: 22px; color: {T("label2")}; font-variant-numeric: tabular-nums">{text}</span>'


def kv(label, val):
    return row('', label, None, value(val), h=44)


def action(glyph_name, label, trailing=''):
    return row(glyph(glyph_name), label, None, trailing, h=44)


def inspector_header(kicker, lead, title, meta, ours=False, top=12):
    """Kicker (13 semibold, secondary) over the title (20 semibold, wraps) and its meta line; the ring sits beside the title."""
    sp = (' ' + sparkle()) if ours else ''
    return (f'<div style="margin: {top}px 16px 0 16px; padding-left: 16px; display: flex; gap: 12px; align-items: flex-start">'
            f'<span style="width: 36px; height: 25px; margin-top: 20px; display: flex; align-items: center; justify-content: center; flex: none">{lead}</span>'
            f'<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
            f'<span style="font-size: 13px; line-height: 18px; font-weight: 600; color: {T("label2")}">{kicker}</span>'
            f'<span style="font-size: 20px; line-height: 25px; font-weight: 600; color: {T("label")}">{title}{sp}</span>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{meta}</span></span></div>')


def inspector():
    """The pane that takes the side column's place: inspector column x 822-1210 (388 pt), drawn as a floating panel like the sidebar.
    Its groups sit at x 846-1186, exactly where the cards were."""
    edit = (f'<a href="#" style="font-size: 17px; color: {T("accentText")}; min-width: 44px; min-height: 44px; display: flex; align-items: center">Edit</a>')
    top_bar = (f'<div style="display: flex; align-items: center; justify-content: space-between; padding: 24px 16px 0 32px; min-height: 44px">'
               f'{edit}{glassbtn("Close", "x", 16)}</div>')
    meta = f'{status("You promised", "promise")} · {who(avatar(20), TODO["person"])}'
    body = (top_bar
            + inspector_header(TODO['kicker'], ring(T('teal'), bg=T('page')), TODO['title'], meta, ours=True)
            + group([kv('Due', TODO['due']), kv('List', TODO['list']), row(avatar(36), TODO['person'], None, chev(), h=52)], inset=16, top=16)
            + group([action('focus', 'Focus on This'), action('wand', 'Break It Down')])
            + section('Where It Came From', top=24)
            + group([row(avatar(36), TODO['quote'], TODO['said'], href=False), action('message', 'Show Message', chev())], top=0))
    foot = f'<div style="position: absolute; left: 0; right: 0; bottom: 20px">{big_pair("Move", "Mark Done")}</div>'
    return (f'<aside aria-label="{TODO["title"]}" style="position: absolute; right: 10px; top: 10px; bottom: 10px; width: 368px; border-radius: 26px; '
            f'background: {T("page")}; border: 1px solid rgba(255,255,255,0.9); box-shadow: 0 6px 22px rgba(0,0,0,0.10); box-sizing: border-box; overflow: hidden">'
            f'<div style="position: absolute; left: -3px; right: -3px; top: -1px; bottom: -1px">{body}{foot}</div></aside>')


# ---------------------------------------------------------------- frames
# 4A: two columns. The toolbar circles sit at the page's right margin (x 1186), on the title's row.
toolbar = f'<span style="position: absolute; right: 24px; top: 34px; display: flex; gap: 12px">{ASK}{CALENDARS}</span>'
print(board('R3iPadToday', 'iPad · Today', ipad_shell('Today', timeline_column() + side_column() + toolbar), w=W_BOARD, h=H_BOARD))

# 4B: the inspector takes the side column's place; the timeline column has not moved. The cards are hidden, so the
# tray button with the orange count joins the toolbar, which now ends at the timeline column's right edge.
content = timeline_column(review_button(2) + ASK + CALENDARS, open_title=SELECTED) + inspector()
print(board('R3iPadTodayInspector', 'iPad · Today, inspector open', ipad_shell('Today', content), w=W_BOARD, h=H_BOARD))
