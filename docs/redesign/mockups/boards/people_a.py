import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')
faces = ('<div style="margin: 12px 16px 0 16px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 8px">'
         + face(avatar(64), 'Sarah', 2) + face(group_avatar(64), 'Family group') + '</div>')
attention = card([
    row(mono('DL'), 'Call back Dr. Lee’s office', 'Missed call · 36 min ago', capsule('Call')),
    row(avatar(), 'Sarah’s birthday in 9 days', 'Jan 4', capsule('Gifts')),
])
everyone = card([
    row(mono('DL'), 'Dr. Lee’s office', 'Provider', count_chev('1 open')),
    row(mono('N'), 'Nick', 'Brother-in-law', chev()),
])
body = (header('People', glassbtn('Search', 'search') + glassbtn('Add Someone', 'person-add')) + faces
        + section('Needs Attention', 2) + attention + section('Everyone Else') + everyone + bar(1))
print(board('R3PeopleA', 'People, redesigned (iPhone)', body))
