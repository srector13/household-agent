import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')
HOUSEHOLD = '#007AFF'
overdue = f'<span style="font-size: 15px; line-height: 20px; font-weight: 600; color: {T("redText")}">2 overdue</span>'
tiles = ('<div style="margin: 12px 16px 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
         + tile('sun', T('accent'), 6, 'Today', overdue) + tile('calendar', T('slate'), 4, 'Upcoming')
         + tile('hourglass', T('orange'), 1, 'Waiting On', avatar(20)) + tile('tray', T('gray'), 3, 'Someday') + '</div>')
yours = card([
    row(icon_tile('cart', T('orange')), 'Groceries', None, count_chev('3'), h=52),
    row(icon_tile('list', HOUSEHOLD), 'Household', None, count_chev('12'), h=52),
    row(icon_tile('list', T('gray')), 'Work', None, count_chev('1'), h=52),
])
saved = card([
    row(icon_tile('card', T('accent')), 'Things to remember', None, count_chev('1'), h=52),
    row(icon_tile('pin', T('accent')), 'Places to try', None, count_chev('1'), h=52),
])
done = card([row(icon_tile('check', T('gray')), 'Completed', None, count_chev('5 today'), h=52)], top=12)
body = (header('Lists', glassbtn('Search', 'search')) + tiles + section('Your Lists', action='Edit') + yours
        + section('Saved') + saved + done + bar(2))
print(board('R3ListsA', 'Lists, redesigned (iPhone)', body))
