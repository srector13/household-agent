import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ---------------------------------------------------------------- the one to-do (shared by all three crops)
TITLE = 'Send Sarah the photos'
HOUSEHOLD = '#007AFF'          # the Household list's colour, as on the Lists boards
CROP_W, CROP_H = 402, 200      # every crop is one phone width; the to-do's title sits at y 77 in each


def promise():
    return status('You promised', 'promise')


def sarah():
    return who(avatar(20), 'Sarah')


def meta(*parts):
    """The meta line's parts in the one order (status · when · list · who), joined the same way in every place."""
    return ' · '.join(parts)


def card_todo(title, meta_html, color, ours=False):
    """The kit's row with a ring and a meta line: the to-do as it is drawn inside any card. The meta goes in as one
    span so the card sets the line exactly as the timeline does (plain inline text, the photo riding on the line)."""
    return row(ring(color), title, f'<span>{meta_html}</span>', ours=ours)


# ---------------------------------------------------------------- the three places
def on_today():
    """Today's rail: the to-do between its two neighbours from the Today board, spine running through the crop."""
    rows = [
        tl_todo('Return library books', meta(status('Overdue', 'late'), 'Yesterday', 'Household'), T('red'), gutter='Due now'),
        tl_todo(TITLE, meta(promise(), sarah()), T('teal'), ours=True),
        tl_todo('Pack a bag for the kids', meta('Earlier today', sarah()), T('red'), ours=True),
    ]
    return timeline(rows, top=11, spine_top=-11)


def in_a_list():
    """Lists › Today: one card, the day label, then the rows. The day is left out (it is the label); the list is named."""
    return card(
        label_row('Today', first=True)
        + card_todo(TITLE, meta(promise(), 'Household', sarah()), T('teal'), ours=True)
        + f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'
        + card_todo('Pay the water bill', meta('5:00 PM', 'Household', sarah()), HOUSEHOLD, ours=True),
        top=35)


def on_sarahs_page():
    """Sarah's page, Between You: the person is left out (it is her page); the day is named instead."""
    return (section('Between You', 2, top=37)
            + card([
                card_todo(TITLE, meta(promise(), 'Today'), T('teal'), ours=True),
                card_todo('Babysitter answer', meta('Waiting', 'Monday'), T('orangeStroke')),
            ]))


# ---------------------------------------------------------------- the comparison board
def crop(caption, inner):
    """A 402-wide crop of a screen with its 13px grey caption above it (captions are allowed on comparison boards only)."""
    return (f'<figure style="margin: 0; width: {CROP_W}px; display: flex; flex-direction: column; gap: 10px">'
            f'<figcaption style="padding-left: 16px; font-size: 13px; line-height: 18px; font-weight: 500; color: {T("label2")}">{caption}</figcaption>'
            f'<div style="position: relative; width: {CROP_W}px; height: {CROP_H}px; overflow: hidden; border-radius: 24px; '
            f'background: {T("page")}; box-shadow: 0 0 0 1px {T("sep")}">{inner}</div></figure>')


W_BOARD, H_BOARD = 1280, 420
GAP = 18
left = (W_BOARD - 3 * CROP_W - 2 * GAP) // 2          # 19
top = (H_BOARD - (18 + 10 + CROP_H)) // 2             # caption 18 + gap 10 + crop
body = (f'<div style="position: absolute; left: {left}px; top: {top}px; display: flex; gap: {GAP}px">'
        + crop('On Today', on_today())
        + crop('In a list', in_a_list())
        + crop('On Sarah’s page', on_sarahs_page())
        + '</div>')
print(board('R3OneTodo', 'One to-do, everywhere', body, w=W_BOARD, h=H_BOARD))
