import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# iPad landscape, 1210 x 834: sidebar x 0-280, People column x 280-630, detail (Sarah) x 630-1210.
W_BOARD, H_BOARD, SIDEBAR, COLUMN = 1210, 834, 280, 350
DETAIL = W_BOARD - SIDEBAR - COLUMN          # 580
ORANGE_CAL = '#FF9500'                       # the calendar Soccer practice is on (as on Today and the iPhone person page)


# ---------------------------------------------------------------- helpers this board needs on top of the kit
def meta(html):
    """One inline run for a meta line, so the dots are evenly spaced and an inline sparkle sits on the text line."""
    return f'<span>{html}</span>'


def selected_face(avatar_html, name, count=None, d=56):
    """The kit face with the selection mark of 4.1: a 3px accent ring around the photo with a 2px gap."""
    ringed = (f'<span style="display: flex; border-radius: {d / 2:g}px; box-shadow: 0 0 0 2px {T("page")}, 0 0 0 5px {T("accent")}">'
              f'{avatar_html}</span>')
    html = face(ringed, name, count)
    return html.replace('<a href="#"', '<a href="#" aria-current="true"', 1)


def faces(items):
    """The pinned grid of the iPhone tab in the 350 column: four equal columns (73.5 each), 8px gutters, 16px margins."""
    return ('<div style="margin: 16px 16px 0 16px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 8px">'
            + ''.join(items) + '</div>')


def tight(text):
    """A meta line that may reach 8px into the 12px gap before the row's button, so it stays on one line in the narrow column
    with the wider fallback font too (it never touches the button)."""
    return f'<span style="margin-right: -8px">{text}</span>'


def ipad_person_header(name, caption):
    """Top of the detail pane: 80px photo, name 34 bold (wraps), caption 15 grey."""
    return (f'<div style="margin: 16px 16px 0 16px; display: flex; align-items: center; gap: 16px">{avatar(80)}'
            f'<span style="display: flex; flex-direction: column; gap: 4px; min-width: 0">'
            f'<h1 style="margin: 0; font-size: 34px; line-height: 41px; font-weight: 700; letter-spacing: -0.02em; color: {T("label")}">{name}</h1>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{caption}</span></span></div>')


def action_capsules(items, top=16):
    """The four actions on iPad: 44px labelled capsules, symbol + word (15 semibold), 8px apart, under the name.
    items = [(word, icon_name, prominent)]. Only Message is prominent; Ask carries the logo mark in accent."""
    out = f'<div style="margin: {top}px 16px 0 16px; display: flex; flex-wrap: wrap; gap: 8px">'
    for word, ic, prom in items:
        bg, fg = (T('accent'), T('onAccent')) if prom else (T('fill'), T('label'))
        glyph_col = fg if prom or ic != 'ask' else T('accent')
        out += (f'<button style="height: 44px; padding: 0 20px 0 16px; border-radius: 22px; border: none; background: {bg}; color: {fg}; '
                f'font-family: inherit; font-size: 15px; font-weight: 600; display: flex; align-items: center; gap: 8px">'
                f'{icon(ic, 20, glyph_col, stroke=2.0)}{word}</button>')
    return out + '</div>'


def sidebar_people(shell):
    """The sidebar's PEOPLE group lists the pins: Sarah (open, so highlighted with the accent wash) and Family group
    (a group disc, not a photo). The kit draws every name with the photo avatar, so the two rows are adjusted here."""
    base = (f'style="min-height: 40px; padding: 4px 14px; display: flex; align-items: center; gap: 12px; font-size: 15px; '
            f'color: {T("label")}">')
    sarah = base + avatar(24) + '<span>Sarah</span>'
    group = base + avatar(24) + '<span>Family group</span>'
    assert sarah in shell and group in shell, 'kit sidebar markup changed'
    sel = (f'aria-current="true" style="min-height: 40px; padding: 4px 14px; border-radius: 20px; background: {wash(T("accent"), "#FFFFFF")}; '
           f'display: flex; align-items: center; gap: 12px; font-size: 15px; font-weight: 600; color: {T("label")}">'
           + avatar(24) + '<span>Sarah</span>')
    return shell.replace(sarah, sel, 1).replace(group, base + group_avatar(24) + '<span>Family group</span>', 1)


# ---------------------------------------------------------------- the People column (the iPhone tab, 350 wide)
def people_column():
    attention = card([
        row(mono('DL'), 'Call back<br>Dr. Lee’s office', tight('Missed call · 36 min ago'), capsule('Call'), h=78),
        row(avatar(), 'Sarah’s birthday<br>in 9 days', 'Jan 4', capsule('Gifts'), h=78),
    ])
    everyone = card([
        row(mono('DL'), 'Dr. Lee’s office', 'Provider', count_chev('1 open')),
        row(mono('N'), 'Nick', 'Brother-in-law', chev()),
    ])
    return (header('People', glassbtn('Search', 'search') + glassbtn('Add Someone', 'person-add'), top=32)
            + faces([selected_face(avatar(56), 'Sarah', 2), face(group_avatar(56), 'Family group')])
            + section('Needs Attention', 2) + attention
            + section('Everyone Else') + everyone)


# ---------------------------------------------------------------- the detail pane: Sarah, one column 540 wide
ACTIONS = [('Message', 'message', True), ('Call', 'phone', False), ('Ask', 'ask', False), ('Add', 'plus', False)]


def sarah_detail():
    more = (f'<div style="padding: 32px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: flex-end">'
            f'{glassbtn("More", "ellipsis")}</div>')
    between = card([
        row(ring(T('teal')), 'Send Sarah the photos', meta(status('You promised', 'promise') + ' · Today'), ours=True),
        row(ring(T('orangeStroke')), 'Babysitter answer', meta('Waiting · Monday')),
    ])
    coming = card([
        row(icon_tile('calendar', ORANGE_CAL), 'Soccer practice', meta('Today, 11:00 PM'), ours=True),
        row(icon_tile('calendar', T('accent')), 'Dentist', meta('Monday, 3:30 PM'), ours=True),
        row(icon_tile('gift', T('pink')), 'Birthday', meta('Jan 4 · In 9 days'), capsule('Gifts')),
    ])
    todos = card([
        row(ring(T('red')), 'Pack a bag for the kids', meta('Earlier today'), ours=True),
        row(ring(T('accent')), 'Pay the water bill', meta('Today, 5:00 PM'), ours=True),
        row(ring(T('accent')), 'Pick up eggs', meta('Tomorrow'), ours=True),
        row(ring(T('accent')), 'Do our taxes', meta('Friday'), ours=True),
    ])
    return (more + ipad_person_header('Sarah', 'Wife · Talked 19 min ago') + action_capsules(ACTIONS)
            + section('Between You', 2) + between
            + section('Coming Up') + coming
            + section('To-Dos', 7) + todos)


# ---------------------------------------------------------------- the frame
content = (
    f'<section aria-label="People" style="position: absolute; left: 0; top: 0; bottom: 0; width: {COLUMN}px">{people_column()}</section>'
    f'<div aria-hidden="true" style="position: absolute; left: {COLUMN}px; top: 0; bottom: 0; width: 1px; background: {T("sep")}"></div>'
    # the kit's cards carry a 16px margin; 4px of padding gives the detail its 20px margins (cards x 650-1190)
    f'<section aria-label="Sarah" style="position: absolute; left: {COLUMN}px; top: 0; bottom: 0; width: {DETAIL}px; padding: 0 4px; '
    f'box-sizing: border-box">{sarah_detail()}</section>'
)
shell = sidebar_people(ipad_shell('People', content, people=('Sarah', 'Family group'), sidebar_w=SIDEBAR))
print(board('R3iPadPeople', 'iPad · People', shell, w=W_BOARD, h=H_BOARD))
