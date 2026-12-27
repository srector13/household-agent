import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *


# ---- shared pieces: the same face, attention row and person row in both frames (call after use())
def faces(items):
    """The pinned grid: four equal columns, 8px gutters, inside the 16px page margins."""
    return ('<div style="margin: 12px 16px 0 16px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 8px">'
            + ''.join(items) + '</div>')


def toolbar():
    return glassbtn('Search', 'search') + glassbtn('Add Someone', 'person-add')


def attn_callback():
    return row(mono('DL'), 'Call back Dr. Lee’s office', 'Missed call · 36 min ago', capsule('Call'))


def attn_birthday(meta='Jan 4'):
    return row(avatar(), 'Sarah’s birthday in 9 days', meta, capsule('Gifts'))


def attn_reply():
    # a question, shown short, in curly quotes: the title takes two lines beside the button (78px row)
    return row(avatar(), '“Can you get Emma from piano at 5?”', 'Sarah asked · 2 h ago', capsule('Reply'), h=78)


def person(lead, name, caption, open_n=None):
    return row(lead, name, caption, count_chev(f'{open_n} open') if open_n else chev())


def dr_lee():
    return person(mono('DL'), 'Dr. Lee’s office', 'Provider', 1)


def nick():
    return person(mono('N'), 'Nick', 'Brother-in-law')


# ---- frame 1: a fuller household on a busy day (light)
use('light')
full = (header('People', toolbar())
        + faces([face(avatar(64), 'Sarah', 2), face(mono('E', 64), 'Emma'), face(mono('N', 64), 'Nick'),
                 face(group_avatar(64), 'Family group')])
        + section('Needs Attention', 5)
        + card([attn_callback(), attn_reply(), attn_birthday('Jan 4 · 1 gift idea'), fold_row('Show All 5')])
        + section('Everyone Else')
        + card([person(mono('J'), 'Jen', 'Friend · Talked 3 days ago'),
                person(mono('ML'), 'Ms. Lee', 'Piano teacher · Talked 5 days ago'),
                dr_lee()])
        + bar(1))
print(board('R3PeopleFull', 'People, a fuller household on a busy day', full))

# ---- frame 2: the content of boards/people_a.py, in Dark Mode
use('dark')
dark = (header('People', toolbar())
        + faces([face(avatar(64), 'Sarah', 2), face(group_avatar(64), 'Family group')])
        + section('Needs Attention', 2) + card([attn_callback(), attn_birthday()])
        + section('Everyone Else') + card([dr_lee(), nick()])
        + bar(1))
print(board('R3PeopleDark', 'People in Dark Mode', dark))
