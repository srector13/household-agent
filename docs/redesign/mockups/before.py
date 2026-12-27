import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
use('light')
for name, title, blob, alt in (
    ('R3BeforeToday', 'Today, as it is now', '3636340022cf369a64e04d9711a21cf6', 'Screenshot of the current Today screen'),
    ('R3BeforePeople', 'People, as it is now', '84efc077c615fb39c7a6f26676e7c5c0', 'Screenshot of the current People screen'),
    ('R3BeforeLists', 'Lists, as it is now', '0c002daa90757c071aff1432e4a05842', 'Screenshot of the current Lists screen')):
    body = f'<img src="/_blob/{blob}" alt="{alt}" style="width: 402px; height: 874px; display: block; object-fit: cover">'
    print(board(name, title, body))
