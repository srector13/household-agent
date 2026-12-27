import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# Groceries is an orange Reminders list: its rings and its add glyph use the orange stroke colour (visible on white).
RING = T('orangeStroke')

# The at-rest frame follows final-lists.md 3.7 / frame 4A: fewer than 8 items = one flat card, the aisle is the row's
# meta line. Set this to True to draw the three items under aisle label rows (44 pt rows) instead.
LABELLED_AT_REST = False


# ---------------------------------------------------------------- shared parts (same row, same look, in both frames)
def struck(text):
    """A just-ticked title: struck through, still in primary colour."""
    return f'<span style="text-decoration: line-through">{text}</span>'


def grocery(title, meta=None, state='open', ours=False, lines=1):
    """One grocery row: 44 pt with a title only, 56 pt with a meta line, +22 for a second title line.
    state: 'open' (empty ring) · 'ticked' (filled ring, struck in place) · 'cart' (filled ring, plain title)."""
    lead = ring(RING, done=state != 'open')
    r = row(lead, struck(title) if state == 'ticked' else title, meta, h=56 if meta else 22 + 22 * lines, ours=ours)
    if not meta:
        # the kit row's 6 pt padding suits two-line rows; a title-only row is 44 (one line) or 66 (two lines)
        pad = 4 if lines == 1 else 11
        r = r.replace('padding: 6px 16px 6px 16px', f'padding: {pad}px 16px {pad}px 16px', 1)
    return r


def sep():
    """Hairline between rows of one group, from the title edge (x 80) to x 370: the kit card's own separator."""
    return f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'


def group(label, rows, first=False):
    """An aisle: slim label row, then its rows with hairlines between them."""
    return label_row(label, first=first) + sep().join(rows)


def finished(label, count, is_open, rows=()):
    """Finished-group row (44 pt, the whole row is a button): label + grey count, chevron up when open, down when collapsed."""
    turn = ' transform: rotate(180deg);' if is_open else ''
    chevron = (f'<span aria-hidden="true" style="display: flex;{turn}">{icon("chevron-down", 14, T("label3"), stroke=2.6)}</span>')
    head = (f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}"></div>'
            f'<button aria-expanded="{"true" if is_open else "false"}" style="width: 100%; min-height: 44px; padding: 0 16px; border: none; background: none; '
            f'box-sizing: border-box; display: flex; align-items: center; justify-content: space-between; font-family: inherit; text-align: left; color: {T("label")}">'
            f'<span style="display: flex; align-items: baseline; gap: 6px; font-size: 15px; line-height: 20px; font-weight: 600">{label}'
            f'<span style="font-weight: 400; color: {T("label2")}; font-variant-numeric: tabular-nums">{count}</span></span>{chevron}</button>')
    return head + sep().join(rows)


def add_field(placeholder, top=12):
    """The add field of a list page: the kit's 44 pt capsule, a plus in the list's stroke colour, grey placeholder."""
    return (f'<div role="textbox" aria-label="{placeholder}" style="margin: {top}px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; '
            f'display: flex; align-items: center; gap: 8px; padding: 0 16px; box-sizing: border-box">{icon("plus", 18, RING, stroke=2.4)}'
            f'<span style="font-size: 17px; line-height: 22px; color: {T("label2")}">{placeholder}</span></div>')


def scrolled_header(title, top=62):
    """Title row once the page name has scrolled away: glass back, the name inline (17 semibold, centred), glass More."""
    return (f'<div style="position: relative; padding: {top}px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: space-between">'
            f'{glassbtn("Back", "chevron-left", 22, T("label"))}'
            f'<h1 style="margin: 0; font-size: 17px; line-height: 22px; font-weight: 600; color: {T("label")}">{title}</h1>'
            f'{glassbtn("More", "ellipsis")}</div>')


SARAH = who(avatar(20), 'Sarah')      # Sarah asked for the avocados in a message: sparkle + her photo and name

# ---------------------------------------------------------------- frame 4A: Groceries at rest
rest = [('Bananas', 'Produce'), ('Coffee beans', 'Pantry'), ('Paper towels', 'Household')]
if LABELLED_AT_REST:
    rest_card = card(''.join(group(aisle, [grocery(name)], first=i == 0) for i, (name, aisle) in enumerate(rest)), top=12)
else:
    rest_card = card([grocery(name, aisle) for name, aisle in rest], top=12)
body_a = pushed_header('Groceries', more=True) + add_field('Add to Groceries') + rest_card + bar(2)
print(board('R3Groceries', 'Lists › Groceries', body_a))

# ---------------------------------------------------------------- frame 4B: mid-shop, scrolled, bar collapsed
# The list of frame 4B at 44 pt rows, plus one illustrative two-line item, so that the card still reaches the bar's band:
# "Yogurt" is centred on the two circles (y 810) and reads in the gap between them; "Bought Earlier" clears them below.
CARD_TOP = 10                         # the card starts at y 116, under the title row (62-106)
groups = [group('Produce', [grocery('Bananas'), grocery('Avocados', SARAH, ours=True), grocery('Spinach', state='ticked')], first=True),
          group('Dairy & eggs', [grocery('Eggs')]),
          group('Pantry', [grocery('Coffee beans'), grocery('Olive oil'),
                           grocery('Peanut butter, the crunchy kind Emma likes', lines=2)]),
          group('Household', [grocery('Paper towels')]),
          finished('In Cart', 3, True, [grocery(n, state='cart') for n in ('Milk', 'Bread', 'Yogurt')]),
          finished('Bought Earlier', 12, False)]
body_b = scrolled_header('Groceries') + card(''.join(groups), top=CARD_TOP) + bar(2, collapsed=True)
print(board('R3GroceriesShop', 'Groceries, mid-shop', body_b))
