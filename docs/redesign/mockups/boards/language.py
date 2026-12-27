import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# R3Language: the design language sheet (design-language.md sections 2 and 3; board 25). One artboard, 1600 x 1200:
# Light on the left half, Dark on the right, the same grid in both.
# Half grid (800 wide): 20 | column 370 | 20 | column 370 | 20. A column is as wide as a card on the 402 pt phone
# (x 16-386), so every kit component is drawn at its real size. Down: title 16-41, columns 52-1184.
HALF_W, H = 800, 1200
COL_W, GUTTER = 370, 20
COL_TOP, COL_BOTTOM = 52, 16
LIST_COLOR = {'light': '#007AFF', 'dark': '#0A84FF'}      # Household's colour from Reminders

# State glyph the kit has no drawing for (SF wifi.exclamationmark), as drawn on the States board (boards/states.py).
ICONS['wifi-alert'] = ('s', '<path d="M1.800 9.300a13 13 0 0 1 18.400 0M5 12.700a8.500 8.500 0 0 1 12 0M8.200 16a4 4 0 0 1 5.600 0M11 19.500h.010"/>'
                            '<path d="M21.200 13.200v4.300M21.200 20.600h.010"/>')


# ---------------------------------------------------------------- sheet furniture
def caption(text):
    """The small grey label above each specimen (12 / 16 medium, secondary)."""
    return f'<span style="font-size: 12px; line-height: 16px; font-weight: 500; color: {T("label2")}">{text}</span>'


def block(label, content, gap=6):
    """One specimen: its grey label, then the component."""
    return f'<section style="display: flex; flex-direction: column; gap: {gap}px">{caption(label)}{content}</section>'


def phone(html):
    """Kit components carry the phone's 16 pt page margin; this pulls them out so cards span the column edge to edge."""
    return f'<div style="margin: 0 -16px">{html}</div>'


def hairline(left=64, right=16):
    return f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 {right}px 0 {left}px"></div>'


# ---------------------------------------------------------------- type ramp
def ramp_row(sample, size, lead, weight, spec, color=None, extra=''):
    return (f'<div style="display: flex; align-items: baseline; justify-content: space-between; gap: 12px">'
            f'<span style="font-size: {size}px; line-height: {lead}px; font-weight: {weight}; color: {color or T("label")}; {extra}">{sample}</span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {T("label2")}; font-variant-numeric: tabular-nums; flex: none">{spec}</span></div>')


def type_ramp():
    digits = 'font-variant-numeric: tabular-nums'
    rows = [
        ramp_row('Page title', 34, 41, 700, '34 / 41 bold', extra='letter-spacing: -0.02em'),
        ramp_row('Name, tile count', 28, 34, 700, '28 / 34 bold'),
        ramp_row('Section header', 20, 25, 600, '20 / 25 semibold'),
        ramp_row('Row title', 17, 22, 400, '17 / 22 regular'),
        ramp_row('Event title, bar title', 17, 22, 600, '17 / 22 semibold'),
        ramp_row('Meta, captions, counts', 15, 20, 400, '15 / 20 regular', T('label2'), digits),
        ramp_row('Label row, button, tile name', 15, 20, 600, '15 / 20 semibold'),
        ramp_row('Fold row, text button', 15, 20, 500, '15 / 20 medium', T('accentText')),
        ramp_row('Banner second line, circle label', 13, 18, 400, '13 / 18 regular', T('label2')),
        ramp_row('Chip, name under a face, offline row', 13, 18, 500, '13 / 18 medium'),
        ramp_row('Time in the gutter, 4:00 PM', 12, 16, 500, '12 / 16 medium', extra=digits),
        ramp_row('Now pill, 2:46', 12, 16, 700, '12 / 16 bold', extra=digits),
        ramp_row('WEEKDAY IN THE STRIP', 11, 13, 600, '11 / 13 semibold', T('label2')),
        ramp_row('Count badge, 2', 11, 13, 700, '11 / 13 bold', extra=digits),
    ]
    return f'<div style="display: flex; flex-direction: column; gap: 1px">{"".join(rows)}</div>'


# ---------------------------------------------------------------- colour roles
def swatch(name, color):
    return (f'<span style="display: flex; align-items: center; gap: 8px; min-height: 24px">'
            f'<span aria-hidden="true" style="width: 24px; height: 24px; border-radius: 12px; background: {color}; '
            f'box-shadow: inset 0 0 0 1px {T("sep")}; flex: none"></span>'
            f'<span style="font-size: 13px; line-height: 18px; font-weight: 500; color: {T("label")}">{name}</span></span>')


def colour_roles():
    roles = [
        ('Page', T('page')), ('Surface', T('surface')), ('Fill', T('fill')),
        ('Hairline', T('sep')), ('Primary', T('label')), ('Secondary', T('label2')),
        ('Tertiary', T('label3')), ('Accent', T('accent')), ('Link ink', T('accentText')),
        ('Now and late', T('red')), ('Promise', T('teal')), ('Needs you', T('orange')),
        ('Dates, gifts', T('pink')), ('Done', T('green')), ('Selection', wash(T('accent'))),
        ('Slate', T('slate')), ('Grey', T('gray')), ('Monogram', T('monoBg')),
    ]
    return (f'<div style="display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 6px 12px">'
            + ''.join(swatch(n, c) for n, c in roles) + '</div>')


# ---------------------------------------------------------------- chip, badges, tiles
def chip_and_badges():
    on_photo = f'<span style="position: relative; display: flex">{avatar(36)}{badge(2)}</span>'
    return (f'<div style="display: flex; align-items: center; gap: 20px; min-height: 40px">'
            f'<span style="display: flex">{chip("Emma’s picture day", T("orange"))}</span>'
            f'{count_badge(2)}{on_photo}{count_badge(2, "red")}</div>')


def tiles():
    overdue = f'<span style="font-size: 15px; line-height: 20px; font-weight: 600; color: {T("redText")}">2 overdue</span>'
    smart = (f'<div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
             + tile('sun', T('accent'), 6, 'Today', overdue) + tile('hourglass', T('orange'), 1, 'Waiting On', avatar(20)) + '</div>')
    solid = (icon_tile('cart', T('orange')) + icon_tile('list', LIST_COLOR[T('name')]) + icon_tile('calendar', T('orange'))
             + icon_tile('gift', T('pink')) + icon_tile('pin', T('accent')))
    neutral = icon_tile('message') + icon_tile('phone') + icon_tile('check')
    on_card = f'background: {T("surface")}; border-radius: 24px; padding: 10px 16px; display: flex; align-items: center; gap: 8px'
    icons = (f'<div style="display: flex; gap: 12px"><span style="{on_card}; flex: 1">{solid}</span>'
             f'<span style="{on_card}">{neutral}</span></div>')
    return f'<div style="display: flex; flex-direction: column; gap: 12px">{smart}{icons}</div>'


# ---------------------------------------------------------------- buttons
def buttons():
    text_btn = (f'<a href="#" style="min-height: 44px; display: flex; align-items: center; font-size: 15px; font-weight: 500; '
                f'color: {T("accentText")}">Edit</a>')
    close = (f'<button aria-label="Dismiss" style="width: 28px; height: 28px; border-radius: 14px; border: none; padding: 0; background: {T("fill2")}; '
             f'color: {T("label2")}; display: flex; align-items: center; justify-content: center">{icon("x", 12, stroke=3)}</button>')
    in_card = (f'<div style="background: {T("surface")}; border-radius: 24px; padding: 6px 16px; display: flex; align-items: center; '
               f'justify-content: space-between"><span style="display: flex; align-items: center; gap: 8px">{capsule("Move It", prominent=True)}'
               f'{capsule("Keep")}</span><span style="display: flex; align-items: center; gap: 16px">{text_btn}{close}</span></div>')
    circles = action_circles([('Message', 'message', True), ('Call', 'phone', False), ('Ask', 'ask', False), ('Gifts', 'gift', False)], top=0)
    floating = (f'<div style="display: flex; align-items: flex-start; justify-content: space-between">'
                f'<div style="width: 232px">{phone(circles)}</div>'
                f'<span style="display: flex; gap: 12px; padding-top: 2px">{glassbtn("Ask your brain", "ask")}{glassbtn("Search", "search")}</span></div>')
    return f'<div style="display: flex; flex-direction: column; gap: 12px">{in_card}{phone(big_pair())}{floating}</div>'


# ---------------------------------------------------------------- rows and cards
def row_variants():
    S = avatar(20)
    return phone(card([
        row(ring(T('teal')), 'Send Sarah the photos', f'{status("You promised", "promise")} · Household · {who(S, "Sarah")}', ours=True),
        row(icon_tile('calendar', T('orange')), 'Soccer practice', 'Today, 11:00 PM', ours=True),
        row(mono('DL'), 'Dr. Lee’s office', 'Provider', count_chev('1 open')),
        row(icon_tile('cart', T('orange')), 'Groceries', None, count_chev('3'), h=52),
        row(mono('N'), 'Loves fly fishing', 'Nick', ours=True),
    ]))


def group_rows():
    down = icon('chevron-down', 14, T('label3'), stroke=2.6)
    finished = label_row('Completed', '2', right=down)
    assert 'min-height: 36px' in finished
    finished = finished.replace('min-height: 36px', 'min-height: 44px', 1)
    inner = (label_row('Monday', 'Dec 28', first=True) + row(ring(LIST_COLOR[T('name')]), 'Mow the lawn', h=44)
             + hairline() + fold_row('Show All 7') + finished)
    return phone(section('Needs Attention', 2, action='Edit', top=0, x=32) + card(inner))


def banner_cards():
    return phone(review_card(top=0) + weather_card(top=12))


def bars():
    def stage(html):
        return f'<div style="position: relative; height: 56px; margin: 0 -20px">{html}</div>'
    return f'<div style="display: flex; flex-direction: column; gap: 12px">{stage(bar(0, bottom=0))}{stage(bar(0, collapsed=True, bottom=0))}</div>'


# ---------------------------------------------------------------- one half
def half(theme, x):
    use(theme)
    left = [
        block('Type ramp: size / leading, weight', type_ramp()),
        block('Colour roles', colour_roles()),
        block('Chip · count badges: to review, with a person, attention', chip_and_badges()),
        block('Smart tiles · icon tiles: solid, neutral', tiles()),
        block('Buttons: in a card · large pair · action circles, glass circles', buttons()),
        block('Search field', phone(search_field('Search', top=0))),
    ]
    right = [
        block('The row in a list card: to-do, event, person, list, fact', row_variants()),
        block('Section header · label row, fold row, finished group', group_rows()),
        block('Banner cards: review (the only outline), weather', banner_cards()),
        block('State block', state_block('wifi-alert', 'Can’t Reach Your Brain', 'Try Again', top=0)),
        block('Bottom bar, glass: expanded, collapsed', bars()),
    ]

    def column(blocks, left_px):
        return (f'<div style="position: absolute; left: {left_px}px; top: {COL_TOP}px; bottom: {COL_BOTTOM}px; width: {COL_W}px; display: flex; '
                f'flex-direction: column; justify-content: space-between">{"".join(blocks)}</div>')

    title = (f'<h2 style="position: absolute; left: {GUTTER}px; top: 16px; margin: 0; font-size: 20px; line-height: 25px; font-weight: 600; '
             f'color: {T("label")}">{"Dark" if theme == "dark" else "Light"}</h2>')
    return (f'<div style="position: absolute; left: {x}px; top: 0; width: {HALF_W}px; height: {H}px; background: {T("page")}; color: {T("label")}; '
            f'overflow: hidden">{title}{column(left, GUTTER)}{column(right, GUTTER + COL_W + GUTTER)}</div>')


body = half('light', 0) + half('dark', HALF_W)
use('light')
print(board('R3Language', 'Design language', body, w=2 * HALF_W, h=H))
