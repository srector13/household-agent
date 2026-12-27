import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ------------------------------------------------------------------ shared data
TODO = dict(title='Send Sarah the photos', due='Today', list='Household', person='Sarah',
            quote='“Can you send me the photos from Thanksgiving?”', said='Sarah · Yesterday, 8:14 PM')
EVENT = dict(title='Piano lesson', when='Today, 4:00 PM – 5:00 PM', place='Ms. Lee’s', calendar='Family')
MOVES = [('history', 'Later Today', '5:30 PM'), ('moon', 'This Evening', '7:00 PM'), ('sunrise', 'Tomorrow', 'Sun, 7:30 AM'),
         ('calendar', 'Next Week', 'Mon, Dec 28'), ('tray', 'No Date', ''), ('calendar-clock', 'Pick a Date', '')]

# Glyphs the kit lacks (same 24-box stroke style as kit.icon): clock.arrow.circlepath, sunrise, calendar.badge.clock, wand.and.stars
EXTRA = {
    'history': '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/><path d="M12 7v5l4 2"/>',
    'sunrise': '<path d="M12 2v8"/><path d="m4.93 10.93 1.41 1.41"/><path d="M2 18h2"/><path d="M20 18h2"/><path d="m19.07 10.93-1.41 1.41"/>'
               '<path d="M22 22H2"/><path d="m8 6 4-4 4 4"/><path d="M16 18a4 4 0 0 0-8 0"/>',
    'calendar-clock': '<path d="M21 7.5V6a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h3.5"/><path d="M16 2v4"/><path d="M8 2v4"/><path d="M3 10h5"/>'
                      '<path d="M17.5 17.5 16 16.3V14"/><circle cx="16" cy="16" r="6"/>',
    'wand': '<path d="m21.64 3.64-1.28-1.28a1.21 1.21 0 0 0-1.72 0L2.36 18.64a1.21 1.21 0 0 0 0 1.72l1.28 1.28a1.2 1.2 0 0 0 1.72 0L21.64 5.36a1.2 1.2 0 0 0 0-1.72"/>'
            '<path d="m14 7 3 3"/><path d="M5 6v4"/><path d="M19 14v4"/><path d="M10 2v2"/><path d="M7 8H3"/><path d="M21 16h-4"/><path d="M11 3H9"/>',
}


def glyph(name, size=22):
    """An accent glyph for a row's 36px lead slot: a kit icon, or one of EXTRA drawn the same way."""
    if name in EXTRA:
        return (f'<svg width="{size - 2}" height="{size - 2}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" '
                f'stroke-linejoin="round" aria-hidden="true" style="color: {T("accent")}; flex: none">{EXTRA[name]}</svg>')
    return icon(name, size, T('accent'))


def group(rows, inset=64, top=12):
    """A sheet group: the kit card with hairlines inset to the row's own text edge (16 for plain rows, 64 behind a lead)."""
    sep = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 {inset}px"></div>'
    return card(sep.join(rows), top=top)


def value(text, size=17):
    """The trailing value of a row, secondary, tabular digits."""
    return f'<span style="font-size: {size}px; line-height: 22px; color: {T("label2")}; font-variant-numeric: tabular-nums">{text}</span>'


def kv(label, val):
    """Plain label–value row (44px): label 17 primary at the card's text edge, value 17 secondary at the right."""
    return row('', label, None, value(val), h=44)


def action(glyph_name, label, trailing='', val=''):
    """One-line row (44px) with an accent glyph in the lead slot and a primary label; optional value or chevron."""
    return row(glyph(glyph_name), label, None, (value(val, 15) if val else '') + trailing, h=44)


def item_header(lead, title, meta, ours=False, top=8, right=16, center=False):
    """The thing a sheet is about: lead in the 36px slot (x 32), title 20 semibold at x 80 (wraps), its meta line (15) under it."""
    sp = (' ' + sparkle()) if ours else ''
    return (f'<div style="margin: {top}px {right}px 0 16px; padding-left: 16px; display: flex; gap: 12px; align-items: {"center" if center else "flex-start"}">'
            f'<span style="width: 36px; min-height: 25px; display: flex; align-items: center; justify-content: center; flex: none">{lead}</span>'
            f'<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
            f'<span style="font-size: 20px; line-height: 25px; font-weight: 600; color: {T("label")}">{title}{sp}</span>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{meta}</span></span></div>')


def today_behind():
    """The Today screen exactly as on board R3TodayA, without the bar (the bar hides under a sheet)."""
    S = avatar(20); DL = mono('DL', 20)
    rows = [
        tl_allday([chip('Emma’s picture day', T('orange'))]),
        tl_behind('Coffee with Jen', ('11:32', 'AM'), T('accent')),
        tl_now('2:46'),
        tl_todo('Return library books', f'{status("Overdue", "late")} · Yesterday · Household', T('red'), gutter='Due now'),
        tl_todo(TODO['title'], f'{status("You promised", "promise")} · {who(S, "Sarah")}', T('teal'), ours=True),
        tl_todo('Pack a bag for the kids', f'Earlier today · {who(S, "Sarah")}', T('red'), ours=True),
        tl_todo('Call back Dr. Lee’s office', f'Earlier today · {who(DL, "Dr. Lee’s office")}', T('red'), ours=True),
        tl_event(EVENT['title'], 'until 5:00 PM · Ms. Lee’s', ('4:00', 'PM'), T('orange')),
        tl_todo('Pay the water bill', who(S, 'Sarah'), T('accent'), time=('5:00', 'PM'), ours=True),
        tl_event('Book club', 'until 9:00 PM · Library', ('7:30', 'PM'), T('accent'), h=68),
    ]
    # its own stacking layer, so the timeline's raised rows stay under the dim and the sheet
    return ('<div style="position: absolute; inset: 0; z-index: 0; overflow: hidden">'
            + header('Today', glassbtn('Ask your brain', 'ask') + glassbtn('Calendars', 'calendar')) + weekstrip()
            + review_card() + weather_card() + timeline(rows, spine_top=50) + '</div>')


# ------------------------------------------------------------------ R3TodoSheet
def todo_sheet():
    meta = f'{status("You promised", "promise")} · {who(avatar(20), TODO["person"])}'
    body = (item_header(ring(T('teal'), bg=T('page')), TODO['title'], meta, ours=True, top=12)
            + group([kv('Due', TODO['due']), kv('List', TODO['list']), row(avatar(36), TODO['person'], None, chev(), h=52)], inset=16, top=16)
            + group([action('focus', 'Focus on This'), action('wand', 'Break It Down')])
            + section('Where It Came From', top=24)
            + group([row(avatar(36), TODO['quote'], TODO['said'], href=False), action('message', 'Show Message', chev())]))
    return sheet(body, edit=True, height=692, foot=big_pair('Move', 'Mark Done'))


# ------------------------------------------------------------------ R3MoveSheet
def move_sheet():
    body = group([action(g, label, val=v) for g, label, v in MOVES])
    html = sheet(body, title='Move', height=446)
    # the Move page is pushed inside the to-do sheet: a glass back circle takes the top bar's leading place
    spacer = '<span style="width: 44px"></span>'
    assert html.count(spacer) == 1
    return html.replace(spacer, glassbtn('Back', 'chevron-left', 22, T('label')))


# ------------------------------------------------------------------ R3EventSheet
def event_sheet():
    color = T('orange')
    bar_mark = f'<span aria-hidden="true" style="width: 6px; height: 40px; border-radius: 3px; background: {color}"></span>'
    dot = f'<span role="img" aria-label="Calendar colour" style="width: 12px; height: 12px; border-radius: 6px; background: {color}"></span>'
    # the header shares the top bar's row with the glass close button (76px kept clear at the right)
    head = (f'<div style="margin-top: -44px">{item_header(bar_mark, EVENT["title"], EVENT["when"], top=0, right=76, center=True)}</div>')
    body = (head
            + group([row(glyph('pin'), EVENT['place'], None, chev(), h=44), row(dot, EVENT['calendar'], None, h=44, href=False)])
            + group([action('calendar', 'Open Calendar')]))
    return sheet(body, height=262)


print(board('R3TodoSheet', 'To-do sheet (tap a to-do)', today_behind() + todo_sheet()))
print(board('R3MoveSheet', 'Move sheet', today_behind() + move_sheet()))
print(board('R3EventSheet', 'Event sheet (tap an event)', today_behind() + event_sheet()))
