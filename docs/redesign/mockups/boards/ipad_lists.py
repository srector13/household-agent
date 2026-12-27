import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# iPad landscape, 1210 x 834 (final-lists.md 4.1 and board 5; design-language.md 6.3, R64: the sidebar groups stay).
# Sidebar x 0-280, Lists column x 280-630 (content 296-614), detail x 630-1210 (content 646-1194).
# Household is selected in the column and open in the detail pane: a list is open on arrival, never "Pick a list".
W_BOARD, H_BOARD, SIDEBAR, COLUMN = 1210, 834, 280, 350
DETAIL = W_BOARD - SIDEBAR - COLUMN          # 580
HOUSEHOLD = '#007AFF'                        # Household's colour from Reminders (tile fill, rings, add glyph)
SELECTION = wash(T('accent'), '#FFFFFF')     # the shared selection wash on a card (#D9EDFF)


# ---------------------------------------------------------------- the Lists column (the iPhone home, 350 wide)
def smart_tiles():
    """The four smart-list tiles, two by two, 12 apart, each 80 tall (153 wide in this column)."""
    overdue = f'<span style="font-size: 15px; line-height: 20px; font-weight: 600; color: {T("redText")}">2 overdue</span>'
    return ('<div style="margin: 12px 16px 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
            + tile('sun', T('accent'), 6, 'Today', overdue) + tile('calendar', T('slate'), 4, 'Upcoming')
            + tile('hourglass', T('orange'), 1, 'Waiting On', avatar(20)) + tile('tray', T('gray'), 3, 'Someday') + '</div>')


def list_row(icon_name, color, name, count, selected=False):
    """A list in the column: icon tile, name, count and chevron (the iPhone row, 52 pt). The open list carries the
    selection wash as its background, edge to edge inside the card; its count is drawn in primary so it keeps its
    contrast on the wash. No leading bar."""
    if not selected:
        return row(icon_tile(icon_name, color), name, None, count_chev(count), h=52)
    trailing = (f'<span style="font-size: 15px; color: {T("label")}; font-variant-numeric: tabular-nums">{count}</span>'
                f'{icon("chevron-right", 14, T("label2"), stroke=2.6)}')
    html = row(icon_tile(icon_name, color), name, None, trailing, h=52)
    return f'<div style="background: {SELECTION}">' + html.replace('<a href="#"', '<a href="#" aria-current="true"', 1) + '</div>'


def lists_card(rows, selected=None, top=0):
    """The kit card with its inset hairlines; the two hairlines that touch the selected row are left out (their 1 pt of
    height stays), so the wash meets clean white above and below."""
    out = ''
    for i, r in enumerate(rows):
        if i:
            touching = selected is not None and selected in (i - 1, i)
            out += (f'<div aria-hidden="true" style="height: 1px; margin: 0 16px 0 64px; '
                    f'background: {"transparent" if touching else T("sep")}"></div>')
        out += r
    return card(out, top=top)


def lists_column():
    yours = lists_card([
        list_row('cart', T('orange'), 'Groceries', '3'),
        list_row('list', HOUSEHOLD, 'Household', '12', selected=True),
        list_row('list', T('gray'), 'Work', '1'),
    ], selected=1)
    saved = lists_card([
        list_row('card', T('accent'), 'Things to remember', '1'),
        list_row('pin', T('accent'), 'Places to try', '1'),
    ])
    done = lists_card([list_row('check', T('gray'), 'Completed', '5 today')], top=12)
    return (header('Lists', glassbtn('Search', 'search'), top=32) + smart_tiles()
            + section('Your Lists', action='Edit') + yours
            + section('Saved') + saved + done)


# ---------------------------------------------------------------- the detail pane: Household (the rows of the iPhone page)
def hair():
    """Hairline between two rows of the same group, from the text edge to the card's inner edge. Takes no height."""
    return f'<div aria-hidden="true" style="height: 1px; margin: 0 16px -1px 64px; background: {T("sep")}"></div>'


def label(text, second=None, first=False, color=None, right='', h=36):
    """The kit's label row at an exact height (36, or 44 when it carries a button); its hairline takes no height."""
    html = label_row(text, second, color=color, first=first, right=right)
    if h != 36:
        assert 'min-height: 36px' in html
        html = html.replace('min-height: 36px', f'min-height: {h}px', 1)
    return html if first else f'<div style="margin-top: -1px">{html}</div>'


def todo(title, meta=None, color=None, ours=False):
    """A to-do row: ring 24 in the 36 pt lead slot, level with the title's first line; the title starts 64 pt inside the
    card (x 710); nothing at the trailing edge; 44 pt with a title only, 56 with a meta line."""
    pad = 0 if meta else 5
    mark = f'<span style="position: absolute; left: 22px; top: {pad + 5}px; display: flex">{ring(color or HOUSEHOLD)}</span>'
    if ours:                                                  # the sparkle stays joined to the title's last word
        head, last = title.rsplit(' ', 1)
        title = f'{head} <span style="display: inline-block">{last}&nbsp;{sparkle()}</span>'
    title = f'<span style="display: block">{title}</span>'
    meta = f'<span>{meta}</span>' if meta else None
    return f'<div style="position: relative; padding: {pad}px 0">{mark}{row("", title, meta, h=0, pad_left=64)}</div>'


def group(label_html, rows):
    return label_html + hair().join(rows)


def detail_header(title):
    """Top of the detail pane: the glass More button alone in the title row (no back chevron at the root of the detail),
    then the list's name as the first content row."""
    return (f'<div style="padding: 32px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: flex-end">'
            f'{glassbtn("More", "ellipsis")}</div>'
            f'<h1 style="margin: 12px 16px 0 16px; font-size: 34px; line-height: 41px; font-weight: 700; letter-spacing: -0.02em; '
            f'color: {T("label")}">{title}</h1>')


def add_field(name, top=8):
    """The add field: the 44 pt field-grey capsule, a plus in the list's colour."""
    return (f'<label style="margin: {top}px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; align-items: center; '
            f'gap: 8px; padding: 0 16px; box-sizing: border-box"><span style="display: flex; color: {HOUSEHOLD}">{icon("plus", 18, stroke=2.6)}</span>'
            f'<span style="font-size: 17px; line-height: 22px; color: {T("label2")}">Add to {name}</span></label>')


def household_card(top=8):
    """One card, grouped by day, the same rows, rings and metas as the iPhone page; it runs on past the bottom edge.
    The add field and the card sit 8 pt apart here (12 on iPhone): with 12 the "No Date" label would touch the frame's
    bottom edge and read as cut off; with 8 the label is whole, with clear space under it (name 88-129, field 137-181,
    card from 189, "No Date" 801-837)."""
    sarah = who(avatar(20), 'Sarah')
    red, teal = T('red'), T('teal')
    inner = ''.join([
        group(label('Overdue', first=True, color=T('redText'), right=capsule('Move All', h=30), h=44), [
            todo('Return library books', 'Thu, Dec 24', red),
            todo('Return the package', 'Yesterday', red, ours=True),
        ]),
        group(label('Today'), [
            todo('Call the plumber', f'3:00 PM · {sarah}', ours=True),
        ]),
        group(label('Tomorrow', 'Dec 27'), [
            todo('Pick up eggs', sarah, ours=True),
            todo('Send Sarah the photos', f'{status("You promised", "promise")} · {sarah}', teal, ours=True),
        ]),
        group(label('Monday', 'Dec 28'), [
            todo('Mow the lawn'),
            todo('Renew passport'),
        ]),
        group(label('Friday', 'Jan 1'), [
            todo('Do our taxes', sarah, ours=True),
        ]),
        group(label('No Date'), [
            todo('Paint the fence'),
            todo('Clean the gutters'),
        ]),
    ])
    # the card continues below the frame: square bottom corners at the cut, as a scrolling card has
    return card(inner, top=top, extra_style='border-radius: 24px 24px 0 0')


def household_detail():
    return detail_header('Household') + add_field('Household') + household_card()


# ---------------------------------------------------------------- the frame
content = (
    f'<section aria-label="Lists" style="position: absolute; left: 0; top: 0; bottom: 0; width: {COLUMN}px">{lists_column()}</section>'
    f'<div aria-hidden="true" style="position: absolute; left: {COLUMN}px; top: 0; bottom: 0; width: 1px; background: {T("sep")}"></div>'
    f'<section aria-label="Household" style="position: absolute; left: {COLUMN}px; top: 0; bottom: 0; width: {DETAIL}px">{household_detail()}</section>'
)
print(board('R3iPadLists', 'iPad · Lists', ipad_shell('Lists', content, sidebar_w=SIDEBAR), w=W_BOARD, h=H_BOARD))
