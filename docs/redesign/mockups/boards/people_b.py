import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')


def family_tile(avatar_html, name, line, count=None):
    """Option B's Family tile: a card (radius 24, padding 12, at least 76 tall) with a 52px photo and its count badge,
    the name in 17 semibold and one 13px grey line; both wrap."""
    b = badge(count, on='surface') if count else ''
    return (f'<a href="#" style="background: {T("surface")}; border-radius: 24px; padding: 12px; min-height: 76px; box-sizing: border-box; '
            f'display: flex; align-items: center; gap: 12px; color: {T("label")}">'
            f'<span style="position: relative; display: flex; flex: none">{avatar_html}{b}</span>'
            f'<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
            f'<span style="font-size: 17px; line-height: 22px; font-weight: 600">{name}</span>'
            f'<span style="font-size: 13px; line-height: 18px; color: {T("label2")}">{line}</span></span></a>')


def family_grid(tiles, top=0):
    """Two columns, 8px gutter, inside the 16px page margin (each tile 181 wide)."""
    return (f'<div style="margin: {top}px 16px 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px">'
            + ''.join(tiles) + '</div>')


attention = card([
    row(mono('DL'), 'Call back Dr. Lee’s office', 'Missed call · 36 min ago', capsule('Call')),
    row(avatar(), 'Sarah’s birthday in 9 days', 'Jan 4', capsule('Gifts')),
])
family = family_grid([
    family_tile(avatar(52), 'Sarah', 'Talked 21 min ago', 2),
    family_tile(mono('N', 52), 'Nick', 'Brother-in-law'),
])
others = card([
    row(group_avatar(), 'Family group', 'Group chat · Talked 41 min ago', chev()),
    row(mono('DL'), 'Dr. Lee’s office', 'Provider', count_chev('1 open')),
])
body = (header('People', glassbtn('Search', 'search') + glassbtn('Add Someone', 'person-add'))
        + section('Needs Attention', 2, top=12) + attention
        + section('Family') + family
        + section('Others') + others + bar(1))
print(board('R3PeopleB', 'People, Option B: sections kept', body))
