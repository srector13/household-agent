import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# Board 2, "Bottom bar: content scrolls beneath it" (design-language.md 3.9). Four frames of Lists › Household, one list
# drawn once and moved up by a scroll offset, so the same row is the same row in every frame.

# ---------------------------------------------------------------- geometry (pt, from the top of the page at scroll 0)
NAME_Y, NAME_H = 118, 41          # page name, first content row
FIELD_Y = NAME_Y + NAME_H + 12    # add field, 171–215
CARD_Y = FIELD_Y + 44 + 12        # the one card, from 227
BAR_TOP = 782                     # bar(…, bottom=36) on the 874 pt phone
END_AIR = 10                      # the last row rests 10 pt above the bar


# ---------------------------------------------------------------- helpers (theme-aware: call after use())
def household():
    """Household's own colour (its rings and the add field's plus)."""
    return '#0A84FF' if T('name') == 'dark' else '#007AFF'


def page_rgba(a):
    """The page colour at an opacity (for the top edge effect)."""
    h = T('page').lstrip('#')
    return 'rgba(%d,%d,%d,%s)' % (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def todo(title, when=None, person=False, ours=False, color=None):
    """The one to-do row and its height: ring, title, optional meta (status · when · who). Nothing at the trailing edge.
    A title that needs more than one line is given as its lines, so it breaks at the same words in SF and in Inter.
    Heights are the kit row's own: 48 for one line beside a ring, 56 with a meta line, 22 more for each further title line."""
    lines = 1 if isinstance(title, str) else len(title)
    title = title if isinstance(title, str) else '<br>'.join(title)
    parts = ([when] if when else []) + ([who(avatar(20), 'Sarah')] if person else [])
    meta = ' · '.join(parts) or None
    h = max(48, 12 + 22 * lines + (22 if meta else 0))
    return row(ring(color or household()), title, meta, h=56 if meta else 44, ours=ours), h


def sep():
    """Hairline between two rows of one group, from the text edge (x 80) to x 370."""
    return f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>', 1


def label(text, second=None, first=False):
    """Day label inside the card (36 pt, hairline above unless first)."""
    return label_row(text, second, first=first), 36 + (0 if first else 1)


def overdue_label():
    """The Overdue label (44 pt): the word in red, and the one button a label can carry."""
    html = label_row('Overdue', color=T('redText'), first=True, right=capsule('Move All'))
    return html.replace('min-height: 36px', 'min-height: 44px', 1), 44


def finished(text, n):
    """Finished-group row (44 pt, last row of the card): name, grey count, chevron at the trailing edge."""
    html = label_row(text, n, right=icon('chevron-down', 14, T('label3'), stroke=2.6))
    return html.replace('min-height: 36px', 'min-height: 44px', 1), 45


def add_field(list_name):
    """The add field: the kit's 44 pt capsule with a plus in the list's colour and its placeholder."""
    return (f'<label style="margin: 12px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; '
            f'align-items: center; gap: 8px; padding: 0 16px; box-sizing: border-box; color: {household()}">{icon("plus", 18, stroke=2.4)}'
            f'<input type="text" placeholder="Add to {list_name}" aria-label="Add to {list_name}" style="flex: 1; border: none; '
            f'background: none; outline: none; font-family: inherit; font-size: 17px; color: {T("label")}"></label>')


def household_items():
    """Household, twelve to-dos grouped by day (final-lists.md Board 3), as (html, height) pairs with a name for some."""
    promised = status('You promised', 'promise')
    return [
        ('overdue', overdue_label()),
        ('library', todo('Return library books', 'Thu, Dec 24', color=T('red'))), ('', sep()),
        ('package', todo('Return the package', 'Yesterday', ours=True, color=T('red'))),
        ('today', label('Today')),
        ('plumber', todo('Call the plumber', '3:00 PM', person=True, ours=True)),
        ('tomorrow', label('Tomorrow', 'Dec 27')),
        ('eggs', todo('Pick up eggs', person=True, ours=True)), ('', sep()),
        ('photos', todo('Send Sarah the photos', promised, person=True, ours=True, color=T('teal'))),
        ('monday', label('Monday', 'Dec 28')),
        ('mow', todo('Mow the lawn')), ('', sep()),
        ('passport', todo('Renew passport')),
        ('friday', label('Friday', 'Jan 1')),
        ('taxes', todo('Do our taxes', person=True, ours=True)),
        ('nodate', label('No Date')),
        ('fence', todo('Paint the fence')), ('', sep()),
        ('gutters', todo('Clean the gutters')), ('', sep()),
        ('checkup', todo(['Book Emma’s checkup with', 'Dr. Lee'], person=True, ours=True)), ('', sep()),
        ('records', todo(['Ask Dr. Lee’s office to send', 'Emma’s records to the new', 'school'], ours=True)),
        ('completed', finished('Completed', 2)),
    ]


def tops():
    """Where each named row starts on the page at scroll 0, and where the card ends."""
    y, out = CARD_Y, {}
    for name, (_, h) in household_items():
        if name:
            out[name] = y
        y += h
    out['end'] = y
    return out


def page(scroll=None, end_y=None):
    """The whole Household page, taller than the screen; the frame clips it like a scroll view.
    scroll: how far it has been moved up. end_y: instead, where the card's last row ends (the end of the list)."""
    name = (f'<h1 style="margin: {NAME_Y}px 16px 0 16px; font-size: 34px; line-height: {NAME_H}px; font-weight: 700; '
            f'letter-spacing: -0.02em; color: {T("label")}">Household</h1>')
    rows = ''.join(html for _, (html, _) in household_items())
    at = f'top: {-scroll}px' if end_y is None else f'bottom: {874 - end_y}px'
    return (f'<div style="position: absolute; left: 0; right: 0; {at}">{name}{add_field("Household")}'
            f'{card(rows, top=12)}</div>')


def top_edge():
    """The system's top scroll edge effect, which the top keeps (3.9): rows blur and dissolve into the page colour as they
    pass under the title row. There is no counterpart at the bottom."""
    mask = 'linear-gradient(to bottom, #000 0px, #000 92px, transparent 120px)'
    tint = f'linear-gradient(to bottom, {page_rgba(1)} 0px, {page_rgba(1)} 54px, {page_rgba(0.96)} 64px, {page_rgba(0.96)} 120px)'
    return (f'<div aria-hidden="true" style="position: absolute; left: 0; right: 0; top: 0; height: 120px; background: {tint}; '
            f'backdrop-filter: blur(8px); -webkit-mask-image: {mask}; mask-image: {mask}"></div>')


def nav_row(title):
    """The pushed page's title row once the page name has scrolled away: glass back, the whole name inline, glass More."""
    return (f'<div style="position: absolute; left: 16px; right: 16px; top: 62px; height: 44px; display: flex; align-items: center; '
            f'justify-content: space-between">{glassbtn("Back", "chevron-left", 22, T("label"))}'
            f'<h1 style="margin: 0; font-size: 17px; line-height: 22px; font-weight: 600; color: {T("label")}">{title}</h1>'
            f'{glassbtn("More", "ellipsis")}</div>')


def frame(scroll=None, collapsed=False, end_y=None):
    """One phone frame: the scrolled page, the top edge effect, the title row, and the bar LAST with nothing behind it."""
    return page(scroll, end_y) + top_edge() + nav_row('Household') + bar(2, collapsed=collapsed)


# ---------------------------------------------------------------- scroll positions
use('light')
Y = tops()
# Mid-scroll: the three-line to-do lies in the bar's band. Its first two lines pass under the capsule and read plainly in
# the gap, its last line sits just below the bar, the row above ends just above it, and the card runs on past the screen.
MID = Y['records'] - (BAR_TOP + 4)
# The very end: the card's last row ends 10 pt above the bar (y 772); below it only the page colour.
END_Y = BAR_TOP - END_AIR

# ---------------------------------------------------------------- the four frames
use('light')
print(board('R3BarOpen', 'Mid-scroll, bar expanded', frame(MID)))
print(board('R3BarCollapsed', 'Mid-scroll, bar collapsed', frame(MID, collapsed=True)))
print(board('R3BarEnd', 'End of the list', frame(end_y=END_Y)))
use('dark')
print(board('R3BarDark', 'Mid-scroll, Dark Mode', frame(MID)))
