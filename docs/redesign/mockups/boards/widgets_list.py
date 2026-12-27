import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ---------------------------------------------------------------- R3WidgetsList: one artboard, 900 x 520, Light, on the widget boards' wallpaper
# final-lists.md 4.3 (List widget, Add to List control), design-language.md 5.1 and R73 (sizes 158 x 158 and 338 x 158).
# Board grid across: 91 | 158 | 32 | 338 | 32 | 158 | 91.  Down: 54 | caption 18 | 8 | tile 158 | 44 | caption 18 | 8 | tile 158 | 54.
W_BOARD, H_BOARD = 900, 520
COL = (91, 281, 651)
ROW = (54, 282)

# The same quiet grey-blue wallpaper and white 13 px captions as the Today widget board (R3WidgetsToday).
WALLPAPER = 'linear-gradient(168deg, #5F7187 0%, #526378 52%, #46566A 100%)'
WALL_MID = '#526378'
CAPTION = T('onAccent')

# A list's colour is a ring through the stroke clamp (3 : 1) and small text through the text clamp (4.5 : 1).
ROUNDED = "ui-rounded, 'SF Pro Rounded', " + FONT        # the widgets' existing rounded numeral (R17)

GROCERIES = dict(name='Groceries', ring=T('orangeStroke'), ink=T('orangeText'), total=7,
                 # open items of the mid-shop list, aisle by aisle; a long title is drawn in its short form
                 items=['Bananas', 'Avocados', 'Eggs', 'Coffee beans', 'Olive oil', 'Peanut butter', 'Paper towels'])
HARDWARE = dict(name='Hardware store run', ring=T('purple'), ink=T('purple'), total=3,
                items=['Furnace filter', 'Picture hooks', 'Wood glue'])

# SF cart.badge.plus in the kit's outline style: the kit's cart, set down and left, with a plus at its top-right corner.
ICONS['cart-plus'] = ('s', f'<g transform="translate(0 3.6) scale(0.84)">{ICONS["cart"][1]}</g><path d="M19 2.600v5.800M16.100 5.500h5.800"/>')


# ---------------------------------------------------------------- shared widget parts (the same row in every widget)
def wrow(title, color):
    """A widget to-do row: the tickable ring (20 pt in a widget), then the title, 15/20, wrapping whole."""
    return (f'<div style="display: flex; align-items: flex-start; gap: 8px">{ring(color, size=20)}'
            f'<span style="min-width: 0; font-size: 15px; line-height: 20px; color: {T("label")}">{title}</span></div>')


def wcolumn(titles, color, gap):
    return (f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: {gap}px">'
            f'{"".join(wrow(t, color) for t in titles)}</div>')


def wmore(n):
    """'4 more ›': 12 semibold, secondary. Opens the list."""
    return f'<a href="#" style="flex: none; font-size: 12px; line-height: 16px; font-weight: 600; color: {T("label2")}">{n} more ›</a>'


def wheader(lst, more=''):
    """The list name (17 semibold, the list's colour, wrapping to two lines) with the count on its first line, at the trailing edge."""
    return (f'<div style="display: flex; align-items: baseline; gap: 8px">'
            f'<span style="flex: 1; min-width: 0; font-size: 17px; line-height: 22px; font-weight: 600; color: {lst["ink"]}">{lst["name"]}</span>{more}'
            f'<span style="flex: none; font-family: {ROUNDED}; font-size: 22px; line-height: 24px; font-weight: 700; color: {T("label")}; '
            f'font-variant-numeric: tabular-nums">{lst["total"]}</span></div>')


def list_small(lst, rows=3):
    """List widget, small: header, one column of rows, and 'N more ›' at the foot when the list is longer."""
    shown = lst['items'][:rows]
    left = lst['total'] - len(shown)
    foot = f'<span style="flex: 1; min-height: 6px"></span>{wmore(left)}' if left > 0 else ''
    return widget(wheader(lst) + f'<span style="height: 6px; flex: none"></span>' + wcolumn(shown, lst['ring'], 6).replace('flex: 1; ', 'flex: none; ', 1) + foot)


def list_medium(lst, per_column=3):
    """List widget, medium: two columns filled in order; what does not fit is counted beside the total, as on the To-Dos widget."""
    shown = lst['items'][:per_column * 2]
    left = lst['total'] - len(shown)
    cols = wcolumn(shown[:per_column], lst['ring'], 7) + wcolumn(shown[per_column:], lst['ring'], 7)
    return widget(wheader(lst, wmore(left) if left > 0 else '') +
                  f'<div style="margin-top: 8px; display: flex; align-items: flex-start; gap: 12px">{cols}</div>', w=338)


# ---------------------------------------------------------------- Control Center: the Add to List control
CC_FILL = 'rgba(255,255,255,0.16)'
CC_EDGE = 'inset 0 0 0 1px rgba(255,255,255,0.10)'


def control_round():
    """The control at its small size: a 64 pt circle, glyph only."""
    return (f'<button aria-label="Add to Groceries" style="width: 64px; height: 64px; border-radius: 32px; border: none; padding: 0; background: {CC_FILL}; '
            f'box-shadow: {CC_EDGE}; color: #FFFFFF; display: flex; align-items: center; justify-content: center">{icon("cart-plus", 30, stroke=1.9)}</button>')


def control_wide():
    """The same control at the two-wide size: glyph, then its label, wrapping whole."""
    return (f'<button style="width: 148px; height: 64px; border-radius: 32px; border: none; padding: 0 12px 0 17px; box-sizing: border-box; background: {CC_FILL}; '
            f'box-shadow: {CC_EDGE}; color: #FFFFFF; font-family: inherit; display: flex; align-items: center; gap: 10px; text-align: left">'
            f'{icon("cart-plus", 30, stroke=1.9)}<span style="min-width: 0; font-size: 14px; line-height: 17px; font-weight: 600">Add to Groceries</span></button>')


def control_center():
    """A 338 x 158 piece of Control Center: the wallpaper blurred and dimmed, the control at both of its sizes."""
    return (f'<div style="width: 338px; height: 158px; border-radius: 24px; background: rgba(14,16,24,0.58); backdrop-filter: blur(24px) saturate(1.4); '
            f'box-shadow: 0 8px 24px rgba(0,0,0,0.18); display: flex; align-items: center; justify-content: center; gap: 20px; font-family: {FONT}">'
            f'{control_wide()}{control_round()}</div>')


# ---------------------------------------------------------------- the board
def crop(caption, tile, x, y):
    """A captioned crop: 13 px white caption at the tile's left edge, 8 px, then the tile at its true size."""
    return (f'<figure style="position: absolute; left: {x}px; top: {y}px; margin: 0; display: flex; flex-direction: column; gap: 8px">'
            f'<figcaption style="font-size: 13px; line-height: 18px; font-weight: 500; color: {CAPTION}">{caption}</figcaption>{tile}</figure>')


body = (f'<div aria-hidden="true" style="position: absolute; inset: 0; background: {WALLPAPER}"></div>'
        + crop('List · small', list_small(GROCERIES), COL[0], ROW[0])
        + crop('List · medium', list_medium(GROCERIES), COL[1], ROW[0])
        + crop('A long list name', list_small(HARDWARE), COL[2], ROW[0])
        + crop('Control Center · Add to List', control_center(), COL[1], ROW[1]))
print(board('R3WidgetsList', 'Widgets · Groceries and Add to List', body, w=W_BOARD, h=H_BOARD, bg=WALL_MID))
