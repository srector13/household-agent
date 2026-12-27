import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light'); use_win('light')

# Windows > Lists (final-lists.md 4.2 and board 6; design-language.md 4 and 6.3).
# R3WinLists, 1280 x 800, Light: navigation x 0-240, lists column x 240-540 (300), pane x 540-1280 (740) (R67).
# Household is open. The pane is 700 px or wider, so its cards sit in two columns (design-language 4.2, "Columns").
COLUMN = 300                    # the lists column, including its 1 px divider
PANE_PAD = 24
HOUSEHOLD = '#007AFF'           # Household's colour from Reminders: its glyph, the pane title (3.8 : 1 at 28 px), its rings
GROCERIES = T('orangeStroke')   # orange clamped for a glyph on a light pane
GREY = W('text3')               # Someday, Work, Completed


# ---------------------------------------------------------------- the lists column
def col_title(text):
    """Column and pane title: f-title, 28 semibold, 36 px line (y 48-84)."""
    return f'<h1 style="margin: 0; font-size: 28px; line-height: 36px; font-weight: 600; color: {W("text")}">{text}</h1>'


def field(lead, placeholder, hint='', top=12):
    """The Windows text box (`Field`): 32 px, 4 px radius, card fill, the darker bottom edge; glyph, placeholder, optional key hint."""
    h = f'<span style="font-size: 12px; line-height: 16px">{hint}</span>' if hint else ''
    return (f'<label style="margin-top: {top}px; height: 32px; padding: 0 10px; border-radius: 4px; background: {W("card")}; border: 1px solid {W("stroke")}; '
            f'border-bottom-color: {W("text3")}; box-sizing: border-box; display: flex; align-items: center; gap: 8px; font-size: 14px; line-height: 20px; '
            f'color: {W("text2")}">{lead}<span style="flex: 1">{placeholder}</span>{h}</label>')


def col_header(text, top=16):
    """Section header in the column: Body Strong 14/20, sentence case."""
    return (f'<h2 style="margin: {top}px 16px 4px 16px; font-size: 14px; line-height: 20px; font-weight: 600; color: {W("text")}">{text}</h2>')


def list_row(glyph, color, name, count, note='', selected=False, count_small=False):
    """A row of the lists column: 36 px, 4 px radius; 16 px glyph, name (wraps), optional red caption, count at the right.
    selected = the `sel` tint and the 3 px accent bar."""
    mark = (f'<span aria-hidden="true" style="position: absolute; left: 0; top: 10px; bottom: 10px; width: 3px; border-radius: 2px; background: {W("accent")}"></span>'
            if selected else '')
    n = f'<span style="font-size: 12px; line-height: 16px; color: {W("red")}">{note}</span>' if note else ''
    csize = 'font-size: 12px; line-height: 16px' if count_small else 'font-size: 14px; line-height: 20px'
    cur = ' aria-current="true"' if selected else ''
    return (f'<a href="#"{cur} style="position: relative; min-height: 36px; margin: 0 16px; padding: 8px; box-sizing: border-box; border-radius: 4px; '
            f'display: flex; align-items: center; gap: 12px; font-size: 14px; line-height: 20px; background: {W("sel") if selected else "transparent"}; '
            f'color: {W("text")}">{mark}<span style="display: flex; color: {color}">{icon(glyph, 16, stroke=2.0)}</span>'
            f'<span style="flex: 1; min-width: 0">{name}</span>{n}'
            f'<span style="{csize}; color: {W("text2")}; font-variant-numeric: tabular-nums; margin-left: -4px">{count}</span></a>')


def lists_column():
    search = field(icon('search', 15, stroke=2.1), 'Search', 'Ctrl+F')
    smart = ''.join([
        list_row('sun', W('accent'), 'Today', 6, note='2 overdue'),
        list_row('calendar', T('slate'), 'Upcoming', 4),
        list_row('hourglass', T('orangeStroke'), 'Waiting on', 1),
        list_row('tray', GREY, 'Someday', 3),
    ])
    yours = ''.join([
        list_row('cart', GROCERIES, 'Groceries', 3),
        list_row('list', HOUSEHOLD, 'Household', 12, selected=True),
        list_row('list', GREY, 'Work', 1),
    ])
    saved = ''.join([
        list_row('card', W('accent'), 'Things to remember', 1),
        list_row('pin', W('accent'), 'Places to try', 1),
    ])
    done = list_row('check', GREY, 'Completed', '5 today', count_small=True)
    return (f'<section aria-label="Lists" style="position: absolute; left: 0; top: 0; bottom: 0; width: {COLUMN - 1}px; box-sizing: border-box; '
            f'border-right: 1px solid {W("stroke")}; padding-top: 15px; display: flex; flex-direction: column">'
            f'<div style="padding: 0 16px; display: flex; flex-direction: column">{col_title("Lists")}{search}</div>'
            f'<div style="margin-top: 12px; display: flex; flex-direction: column">{smart}</div>'
            f'{col_header("Your lists")}{yours}{col_header("Saved")}{saved}<div style="height: 16px"></div>{done}</section>')


# ---------------------------------------------------------------- the pane: a to-do list
def check_ring(color=None, done=False):
    """Windows `CheckRing`: an 18 px circle, 2 px border; done = filled with a white check."""
    color = color or HOUSEHOLD
    if done:
        return (f'<button aria-label="Mark not done" style="width: 18px; height: 18px; border-radius: 9px; border: none; padding: 0; background: {color}; '
                f'color: #FFFFFF; display: flex; align-items: center; justify-content: center; flex: none">{icon("check", 12, stroke=3)}</button>')
    return (f'<button aria-label="Mark done" style="width: 18px; height: 18px; border-radius: 9px; border: 2px solid {color}; background: transparent; '
            f'padding: 0; box-sizing: border-box; flex: none"></button>')


def spark():
    return (f'<span style="display: inline-flex; vertical-align: -2px">'
            f'{icon("sparkle", 12, W("accent"), label="Added by Second Brain")}</span>')


def person(name):
    """The 'who' of a meta line: a 20 px photo, then the name; always last."""
    return f'<span style="display: inline-flex; align-items: center; gap: 4px; vertical-align: bottom">{avatar(20)}{name}</span>'


def promised():
    return f'<span style="color: {W("teal")}">You promised</span>'


def todo(title, meta=None, color=None, ours=False):
    """`ItemLine`: |16| ring 18 |12| title Body 14/20 (wraps) with the sparkle joined to its last word; the meta line (Caption 12,
    status · when · who) under the title. 40 px with a title only, 52 with a meta line, +20 for every further title line."""
    pad = 5 if meta else 10
    if ours:
        head, last = title.rsplit(' ', 1)
        title = f'{head} <span style="display: inline-block">{last}&nbsp;{spark()}</span>'
    m = (f'<span style="display: block; margin-top: 2px; font-size: 12px; line-height: 20px; color: {W("text2")}">{meta}</span>' if meta else '')
    return (f'<div style="display: flex; align-items: flex-start; gap: 12px; padding: {pad}px 16px; min-height: 40px; box-sizing: border-box">'
            f'<span style="display: flex; padding-top: 1px">{check_ring(color)}</span>'
            f'<a href="#" style="flex: 1; min-width: 0; display: block; color: {W("text")}">'
            f'<span style="display: block; font-size: 14px; line-height: 20px">{title}</span>{m}</a></div>')


def hair():
    """Hairline between two rows of one group, from the title edge; takes no height."""
    return f'<div aria-hidden="true" style="height: 1px; margin: 0 16px -1px 46px; background: {W("stroke")}"></div>'


def group_label(text, second=None, color=None, right='', first=False, h=28):
    """`GroupLabel`: 28 px, Caption 12 semibold, a line above it except at the top of a card."""
    line = '' if first else f'<div aria-hidden="true" style="height: 1px; margin-bottom: -1px; background: {W("stroke")}"></div>'
    s = f'<span style="font-weight: 400; color: {W("text2")}"> {second}</span>' if second else ''
    return (f'{line}<div style="min-height: {h}px; padding: 0 16px; display: flex; align-items: center; justify-content: space-between; font-size: 12px; '
            f'line-height: 16px; font-weight: 600; color: {color or W("text")}"><span>{text}{s}</span>{right}</div>')


def group(label_html, rows):
    return label_html + hair().join(rows)


def win_card(inner):
    """Windows card: card fill, 1 px border, 8 px radius."""
    return (f'<div style="background: {W("card")}; border: 1px solid {W("stroke")}; border-radius: 8px; box-sizing: border-box; overflow: hidden; '
            f'display: flex; flex-direction: column; padding-bottom: 4px">{inner}</div>')


def household_cards():
    sarah = person('Sarah')
    red, teal = W('red'), W('teal')
    move_all = f'<a href="#" style="font-size: 12px; line-height: 16px; font-weight: 600; color: {W("accentText")}">Move all</a>'
    soon = win_card(''.join([
        group(group_label('Overdue', color=red, right=move_all, first=True, h=32), [
            todo('Return library books', 'Thu, Dec 24', red),
            todo('Return the package', 'Yesterday', red, ours=True),
        ]),
        group(group_label('Today'), [
            todo('Call the plumber', f'3:00 PM · {sarah}', ours=True),
        ]),
        group(group_label('Tomorrow', 'Dec 27'), [
            todo('Pick up eggs', sarah, ours=True),
            todo('Send Sarah the photos', f'{promised()} · {sarah}', teal, ours=True),
        ]),
    ]))
    chevron = f'<span style="display: flex; color: {W("text2")}">{icon("chevron-down", 12, stroke=2.2, label="Show")}</span>'
    later = win_card(''.join([
        group(group_label('Monday', 'Dec 28', first=True, h=32), [
            todo('Mow the lawn'),
            todo('Renew passport'),
        ]),
        group(group_label('Friday', 'Jan 1'), [
            todo('Do our taxes', sarah, ours=True),
        ]),
        group(group_label('No date'), [
            todo('Paint the fence'),
            todo('Clean the gutters'),
            todo('Book Emma’s checkup with Dr. Lee', sarah, ours=True),
            todo('Ask Dr. Lee’s office to send Emma’s records to the new school', ours=True),
        ]),
    ]))
    done = (f'<a href="#" style="margin-top: 12px; min-height: 40px; padding: 0 16px; background: {W("card")}; border: 1px solid {W("stroke")}; border-radius: 8px; '
            f'box-sizing: border-box; display: flex; align-items: center; justify-content: space-between; font-size: 14px; line-height: 20px; font-weight: 600; '
            f'color: {W("text")}"><span>Completed<span style="font-weight: 400; color: {W("text2")}"> 2</span></span>{chevron}</a>')
    return (f'<div style="margin-top: 12px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 16px; align-items: start">'
            f'{soon}<div style="display: flex; flex-direction: column">{later}{done}</div></div>')


def pane():
    group_by = (f'<span style="display: flex; align-items: center; gap: 8px; font-size: 14px; line-height: 20px; color: {W("text2")}">Group by'
                f'<button style="height: 32px; min-width: 88px; padding: 0 10px 0 12px; border-radius: 4px; background: {W("card")}; border: 1px solid {W("stroke")}; '
                f'border-bottom-color: {W("text3")}; box-sizing: border-box; font-family: inherit; font-size: 14px; color: {W("text")}; display: flex; '
                f'align-items: center; justify-content: space-between; gap: 12px">Day<span style="display: flex; color: {W("text2")}">'
                f'{icon("chevron-down", 12, stroke=2.2)}</span></button></span>')
    more = (f'<button aria-label="More" style="width: 32px; height: 32px; border-radius: 4px; border: none; background: transparent; padding: 0; '
            f'color: {W("text")}; display: flex; align-items: center; justify-content: center">{icon("ellipsis", 16)}</button>')
    head = (f'<div style="height: 36px; display: flex; align-items: center; justify-content: space-between">'
            f'<h1 style="margin: 0; font-size: 28px; line-height: 36px; font-weight: 600; color: {HOUSEHOLD}">Household</h1>'
            f'<span style="display: flex; align-items: center; gap: 8px">{group_by}{more}</span></div>')
    add = field(f'<span style="display: flex; color: {HOUSEHOLD}">{icon("plus", 14, stroke=2.4)}</span>', 'Add to Household')
    return (f'<section aria-label="Household" style="position: absolute; left: {COLUMN - 1}px; top: 0; right: 0; bottom: 0; padding: 15px {PANE_PAD}px 0 {PANE_PAD}px; '
            f'box-sizing: border-box; display: flex; flex-direction: column">{head}{add}{household_cards()}</section>')


body = win_shell('Lists', lists_column() + pane())
print(board('R3WinLists', 'Windows · Lists', body, w=1280, h=800, bg=W('bg'), font=WIN_FONT))
