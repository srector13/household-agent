import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

def today_rows():
    S = avatar(20); DL = mono('DL', 20)
    return [
        tl_allday([chip('Emma’s picture day', T('orange'))]),
        tl_behind('Coffee with Jen', ('11:32', 'AM'), T('accent')),
        tl_now('2:46'),
        tl_todo('Return library books', f'{status("Overdue", "late")} · Yesterday · Household', T('red'), gutter='Due now'),
        tl_todo('Send Sarah the photos', f'{status("You promised", "promise")} · {who(S, "Sarah")}', T('teal'), ours=True),
        tl_todo('Pack a bag for the kids', f'Earlier today · {who(S, "Sarah")}', T('red'), ours=True),
        tl_todo('Call back Dr. Lee’s office', f'Earlier today · {who(DL, "Dr. Lee’s office")}', T('red'), ours=True),
        tl_event('Piano lesson', 'until 5:00 PM · Ms. Lee’s', ('4:00', 'PM'), T('orange')),
        tl_todo('Pay the water bill', who(S, 'Sarah'), T('accent'), time=('5:00', 'PM'), ours=True),
        tl_event('Book club', 'until 9:00 PM · Library', ('7:30', 'PM'), T('accent'), h=68),
    ]

for theme, name in (('light', 'R3TodayA'), ('dark', 'R3TodayDark')):
    use(theme)
    body = (header('Today', glassbtn('Ask your brain', 'ask') + glassbtn('Calendars', 'calendar')) + weekstrip()
            + review_card() + weather_card() + timeline(today_rows(), spine_top=50) + bar(0))
    print(board(name, 'Today, redesigned (iPhone' + (', Dark Mode)' if theme == 'dark' else ')'), body))
