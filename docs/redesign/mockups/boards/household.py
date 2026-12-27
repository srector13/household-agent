import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# Lists > Household (final-lists.md 3.6, board 3; design-language.md 6.3).
# R3Household: the page at rest, Light.  R3HouseholdDark: the same list scrolled, bar collapsed, Dark.
LIST_COLOR = {'light': '#007AFF', 'dark': '#0A84FF'}      # Household's colour from Reminders (tile fill, rings, add glyph)


def list_color():
    return LIST_COLOR[T('name')]


def hair():
    """Hairline between two rows of the same group (x 80-370). Takes no height of its own."""
    return f'<div aria-hidden="true" style="height: 1px; margin: 0 16px -1px 64px; background: {T("sep")}"></div>'


def label(text, second=None, first=False, color=None, right='', h=36):
    """The kit's label row at an exact height (36, or 44 when it carries a button); its hairline takes no height."""
    html = label_row(text, second, color=color, first=first, right=right)
    if h != 36:
        assert 'min-height: 36px' in html
        html = html.replace('min-height: 36px', f'min-height: {h}px', 1)
    return html if first else f'<div style="margin-top: -1px">{html}</div>'


def todo(title, meta=None, color=None, ours=False):
    """A to-do row: the kit row as it is on every other board (ring 24 centred in the 36 pt lead slot and in the row),
    title x 80-370 (nothing at the trailing edge); 44 pt with a title only, 56 with a meta line, +22 for each extra
    title line."""
    if ours:                                                  # the sparkle stays joined to the title's last word
        head, last = title.rsplit(' ', 1)
        title = f'{head} <span style="display: inline-block">{last}&nbsp;{sparkle()}</span>'
    title = f'<span style="display: block; margin-right: -12px">{title}</span>'
    meta = f'<span>{meta}</span>' if meta else None
    return row(ring(color or list_color()), title, meta, h=56 if meta else 44)


def group(label_html, rows):
    return label_html + hair().join(rows)


def add_field(name, top=12):
    """The add field: the same 44 pt field-grey capsule as the search field, a plus in the list's colour."""
    return (f'<label style="margin: {top}px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; align-items: center; '
            f'gap: 8px; padding: 0 16px; box-sizing: border-box"><span style="display: flex; color: {list_color()}">{icon("plus", 18, stroke=2.6)}</span>'
            f'<span style="font-size: 17px; line-height: 22px; color: {T("label2")}">Add to {name}</span></label>')


def household_card(top=12):
    S = avatar(20)
    sarah = who(S, 'Sarah')
    red, teal = T('red'), T('teal')
    down = icon('chevron-down', 14, T('label3'), stroke=2.6)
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
            todo('Book Emma’s checkup with Dr.&nbsp;Lee', sarah, ours=True),
            todo('Ask Dr. Lee’s office to send Emma’s records to the new school', ours=True),
        ]),
        label('Completed', '2', right=down, h=44),
    ])
    return card(inner, top=top)


def top_edge(solid=97, h=110):
    """The system's top edge effect on a scrolled page: rows soften into the page colour as they pass beneath the title row."""
    r, g, b = (int(T('page')[i:i + 2], 16) for i in (1, 3, 5))
    return (f'<div aria-hidden="true" style="position: absolute; left: 0; right: 0; top: 0; height: {h}px; pointer-events: none; '
            f'background: linear-gradient(to bottom, {T("page")} 0, {T("page")} {solid}px, rgba({r},{g},{b},0) {h}px)"></div>')


def inline_header(title):
    """Title row of a scrolled pushed page: glass back, the page name inline (17 semibold, centred), glass More."""
    return (f'<div style="position: absolute; left: 0; right: 0; top: 62px; height: 44px; padding: 0 16px; box-sizing: border-box; display: flex; '
            f'align-items: center; justify-content: space-between">{glassbtn("Back", "chevron-left", 22, T("label"))}'
            f'<h1 style="margin: 0; font-size: 17px; line-height: 22px; font-weight: 600; color: {T("label")}">{title}</h1>{glassbtn("More", "ellipsis")}</div>')


# Frame 3A: at rest, Light. Name 118-159, add field 171-215, card from 227 and on past the bottom edge.
use('light')
body = pushed_header('Household', more=True) + add_field('Household') + household_card() + bar(2)
print(board('R3Household', 'Lists › Household', body))

# Frame 3B: the same list scrolled up, Dark, bar collapsed. The name row has scrolled away; the list is held by its
# end (the card stops 3 pt above the bottom edge, "Completed" just clear of the bar), so the frame is the same whether the
# long titles wrap as in Inter (scrolled 280 pt) or fit as in SF (258 pt).
use('dark')
scrolled = f'<div style="position: absolute; left: 0; right: 0; bottom: 3px">{add_field("Household", top=0)}{household_card()}</div>'
body = scrolled + top_edge() + inline_header('Household') + bar(2, collapsed=True)
print(board('R3HouseholdDark', 'Household, scrolled, Dark Mode', body))
