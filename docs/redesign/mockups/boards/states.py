import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ---------------------------------------------------------------- R3States: one comparison artboard, 1270 x 960, Light
# Six crops of the top half of the phone (402 x 437, the title row at y 62 as on every iPhone board), 3 x 2.
# Board grid: 16 | 402 | 16 | 402 | 16 | 402 | 16 across; 12 | caption 18 | 6 | crop 437 | 14 | caption 18 | 6 | crop 437 | 12 down.
CROP_W, CROP_H = 402, 437
HOUSEHOLD = '#007AFF'
BLUE, ORANGE = T('accent'), T('orange')

# State glyphs the kit has no drawing for (SF checkmark.circle, person.2, wifi.exclamationmark, wifi.slash), in the kit's
# own 24-unit outline style so state_block() and icon() draw them like every other glyph.
_WIFI = '<path d="M1.800 9.300a13 13 0 0 1 18.400 0M5 12.700a8.500 8.500 0 0 1 12 0M8.200 16a4 4 0 0 1 5.600 0M11 19.500h.010"/>'
ICONS['check-circle'] = ('s', '<circle cx="12" cy="12" r="8.800"/><path d="M8 12.300l2.800 2.800 5.300-5.600"/>')
ICONS['people-outline'] = ('s', '<circle cx="9" cy="8" r="3.500"/><path d="M2.500 19.500c.500-3.700 3-5.700 6.500-5.700s6 2 6.500 5.700M15.600 4.700a3.500 3.500 0 0 1 0 6.600'
                                'M17.600 13.900c2.200.700 3.600 2.600 3.900 5.600"/>')
ICONS['wifi-alert'] = ('s', _WIFI + '<path d="M21.200 13.200v4.300M21.200 20.600h.010"/>')
ICONS['wifi-slash'] = ('s', '<path d="M2.600 9.600a13.300 13.300 0 0 1 18.800 0M7.200 14.300a6.800 6.800 0 0 1 9.600 0M12 19h.010"/>'
                            f'<path d="M5.200 4.400l13.600 15.800" stroke="{T("page")}" stroke-width="6.500" stroke-linecap="butt"/><path d="M5 4.200l14 16.200"/>')


# ---------------------------------------------------------------- shared pieces
def crop(caption, body):
    """One crop: a 13px grey caption at the title edge, then the rounded page-colour panel that holds the screen's top half."""
    return (f'<figure style="margin: 0; display: flex; flex-direction: column; gap: 6px">'
            f'<figcaption style="padding-left: 16px; font-size: 13px; line-height: 18px; font-weight: 500; color: {T("label2")}">{caption}</figcaption>'
            f'<div style="position: relative; width: {CROP_W}px; height: {CROP_H}px; border-radius: 24px; overflow: hidden; '
            f'background: {T("page")}; color: {T("label")}">{body}</div></figure>')


def today_header():
    return header('Today', glassbtn('Ask your brain', 'ask') + glassbtn('Calendars', 'calendar'))


def coffee():
    return tl_behind('Coffee with Jen', ('11:32', 'AM'), BLUE)


def add_field(list_name, color, top=12):
    """The add field on a list page: the kit's 44px fill capsule (as search_field), a plus in the list's colour, grey placeholder."""
    return (f'<label style="margin: {top}px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; align-items: center; '
            f'gap: 8px; padding: 0 14px; box-sizing: border-box">{icon("plus", 18, color, stroke=2.6)}'
            f'<span role="textbox" aria-label="Add to {list_name}" style="flex: 1; font-size: 17px; line-height: 22px; color: {T("label2")}">Add to {list_name}</span></label>')


def bar_shape(w, h, top_bottom):
    """One grey placeholder bar standing in for a line of text (width w, height h, centred in the text's own line height)."""
    return (f'<span aria-hidden="true" style="display: block; width: {w}px; height: {h}px; margin: {top_bottom}px 0; border-radius: {h / 2:g}px; '
            f'background: {T("fill")}"></span>')


def placeholder_row(title_w, meta_w):
    """The kit's 56px row with its ring, title and meta each replaced by a grey shape of the same size and place."""
    dot = f'<span aria-hidden="true" style="width: 24px; height: 24px; border-radius: 12px; background: {T("fill")}; display: block"></span>'
    return row(dot, bar_shape(title_w, 12, 5), bar_shape(meta_w, 10, 5), href=False)


# ---------------------------------------------------------------- the six crops
# 1. Today with nothing left: the rows of boards/today_more.py (R3TodayNothing), the now line, then the quiet line.
today_nothing = today_header() + weekstrip() + timeline([
    coffee(),
    tl_behind('Pick up eggs', ('12:30', 'PM'), ORANGE, done_todo=True),
    tl_behind('Lunch with Nick', ('1:15', 'PM'), BLUE),
    tl_now('2:46'),
    '<div aria-hidden="true" style="height: 8px"></div>',
    tl_line('The rest of today is yours'),
], spine_top=22, spine_bottom=59)

# 2. A list with nothing open: the add field stays; the state block is centred in the room under it (y 215–437).
list_empty = pushed_header('Work', more=True) + add_field('Work', T('gray')) + state_block('check-circle', 'All Clear', top=80)

# 3. People, nobody yet: the state block centred in the room under the title row (y 118–437), with the one prominent button.
people_empty = (header('People', glassbtn('Search', 'search') + glassbtn('Add Someone', 'person-add'))
                + state_block('people-outline', 'No One Yet', 'Add Someone', top=108))

# 4. Cannot load and nothing saved: the same block and place on every tab; shown on Lists.
cannot_load = header('Lists', glassbtn('Search', 'search')) + state_block('wifi-alert', 'Can’t Reach Your Brain', 'Try Again', top=108)

# 5. Offline with a saved copy: the offline row is the first row of the scroll content (y 118–162); the day follows unchanged.
S = avatar(20)
offline_text = (f'<span style="display: flex; align-items: center; gap: 4px">{icon("wifi-slash", 16, stroke=2.2)}Offline · 2:41 PM</span>')
offline = today_header() + offline_row(offline_text) + weekstrip() + timeline([
    coffee(),
    tl_now('2:46'),
    tl_todo('Return library books', f'{status("Overdue", "late")} · Yesterday · Household', T('red'), gutter='Due now'),
    tl_todo('Send Sarah the photos', f'{status("You promised", "promise")} · {who(S, "Sarah")}', T('teal'), ours=True),
], spine_top=22)

# 6. Loading a list for the first time: title and add field at once, then the real card with three rows as grey shapes.
loading = (pushed_header('Household', more=True) + add_field('Household', HOUSEHOLD)
           + card([placeholder_row(176, 104), placeholder_row(128, 72), placeholder_row(204, 118)], top=12))

crops = [
    crop('Today, nothing left', today_nothing),
    crop('A list, empty', list_empty),
    crop('People, nobody yet', people_empty),
    crop('Cannot load, nothing saved', cannot_load),
    crop('Offline, saved copy', offline),
    crop('Loading', loading),
]
body = (f'<div style="position: absolute; left: 16px; top: 12px; display: grid; grid-template-columns: repeat(3, {CROP_W}px); '
        f'gap: 14px 16px">{"".join(crops)}</div>')
print(board('R3States', 'States', body, w=1270, h=960, bg=T('surface')))
