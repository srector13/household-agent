import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# ---------------------------------------------------------------- shared data and helpers (all three frames)
def list_fill(name):
    """A list's own colour, as the fill of its icon tile or label dot."""
    dark = T('name') == 'dark'
    return {'Household': '#0A84FF' if dark else '#007AFF', 'Groceries': T('orange'), 'Work': T('gray')}[name]


def list_stroke(name):
    """The same colour as a 2px ring (orange is darkened on a light card so the ring stays visible)."""
    return T('orangeStroke') if name == 'Groceries' else list_fill(name)


def todo(title, on='Household', when=None, person=False, ours=False):
    """The one to-do row: ring in the list's colour, title, optional meta (when · who). Nothing at the trailing edge."""
    parts = ([when] if when else []) + ([who(avatar(20), 'Sarah')] if person else [])
    meta = ' · '.join(parts) or None
    return row(ring(list_stroke(on)), title, meta, h=56 if meta else 44, ours=ours)


def row_sep():
    """Hairline between two rows of the same group, from the text edge (x 80) to x 370: the one card() draws."""
    return f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'


def list_label(name, first=False):
    """Label row that names a list: 10px dot in the list's colour, then the name."""
    dot = (f'<span aria-hidden="true" style="width: 10px; height: 10px; border-radius: 5px; background: {list_fill(name)}; '
           f'flex: none"></span>')
    return label_row(f'<span style="display: inline-flex; align-items: center; gap: 8px">{dot}{name}</span>', first=first)


def search_row(typed):
    """The open search field (the kit's capsule, x 16–312) with typed text, a caret and a clear button, and Cancel beside it."""
    clear = (f'<button aria-label="Clear" style="width: 18px; height: 18px; border-radius: 9px; border: none; padding: 0; '
             f'background: {T("label2")}; color: {T("fill")}; display: flex; align-items: center; justify-content: center; flex: none">'
             f'{icon("x", 10, stroke=3.4)}</button>')
    caret = f'<span aria-hidden="true" style="width: 2px; height: 22px; border-radius: 1px; background: {T("accent")}; margin-left: 2px"></span>'
    field = (f'<label style="width: 296px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; align-items: center; '
             f'gap: 8px; padding: 0 12px 0 14px; box-sizing: border-box; color: {T("label2")}; flex: none">{icon("search", 18, stroke=2.1)}'
             f'<span role="searchbox" aria-label="Search" style="flex: 1; display: flex; align-items: center; font-size: 17px; line-height: 22px; '
             f'color: {T("label")}">{typed}{caret}</span>{clear}</label>')
    cancel = (f'<a href="#" style="min-height: 44px; display: flex; align-items: center; font-size: 17px; line-height: 22px; '
              f'color: {T("accentText")}">Cancel</a>')
    return (f'<div style="margin: 12px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: space-between">'
            f'{field}{cancel}</div>')


def lists_home():
    """The Lists home, the same content as boards/lists_a.py, in whichever theme is in use."""
    overdue = f'<span style="font-size: 15px; line-height: 20px; font-weight: 600; color: {T("redText")}">2 overdue</span>'
    tiles = ('<div style="margin: 12px 16px 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
             + tile('sun', T('accent'), 6, 'Today', overdue) + tile('calendar', T('slate'), 4, 'Upcoming')
             + tile('hourglass', T('orange'), 1, 'Waiting On', avatar(20)) + tile('tray', T('gray'), 3, 'Someday') + '</div>')
    yours = card([
        row(icon_tile('cart', list_fill('Groceries')), 'Groceries', None, count_chev('3'), h=52),
        row(icon_tile('list', list_fill('Household')), 'Household', None, count_chev('12'), h=52),
        row(icon_tile('list', list_fill('Work')), 'Work', None, count_chev('1'), h=52),
    ])
    saved = card([
        row(icon_tile('card', T('accent')), 'Things to remember', None, count_chev('1'), h=52),
        row(icon_tile('pin', T('accent')), 'Places to try', None, count_chev('1'), h=52),
    ])
    done = card([row(icon_tile('check', T('gray')), 'Completed', None, count_chev('5 today'), h=52)], top=12)
    return (header('Lists', glassbtn('Search', 'search')) + tiles + section('Your Lists', action='Edit') + yours
            + section('Saved') + saved + done + bar(2))


# ---------------------------------------------------------------- R3Upcoming: Lists › Upcoming (light)
use('light')
upcoming = card(
    label_row('Tomorrow', 'Dec 27', first=True)
    + todo('Pick up eggs', person=True, ours=True)
    + label_row('Monday', 'Dec 28')
    + todo('Mow the lawn') + row_sep() + todo('Renew passport')
    + label_row('Friday', 'Jan 1')
    + todo('Do our taxes', person=True, ours=True),
    top=12)
print(board('R3Upcoming', 'Lists › Upcoming', pushed_header('Upcoming', more=True) + upcoming + bar(2)))

# ---------------------------------------------------------------- R3ListsSearch: Lists, searching (light, keyboard up, no bar)
use('light')
results = card(
    list_label('Household', first=True)
    + todo('Renew passport', when='Monday')
    + list_label('Groceries')
    + todo('Paper towels', on='Groceries'),
    top=12)
print(board('R3ListsSearch', 'Lists, searching', header('Lists') + search_row('pa') + results))

# ---------------------------------------------------------------- R3ListsDark: the Lists home in Dark Mode
use('dark')
print(board('R3ListsDark', 'Lists in Dark Mode', lists_home()))
