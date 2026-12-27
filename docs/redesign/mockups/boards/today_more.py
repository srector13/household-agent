import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ---------------------------------------------------------------- the day (Saturday, December 26), one builder per row
BLUE, ORANGE = T('accent'), T('orange')
TITLE_BUTTONS = glassbtn('Ask your brain', 'ask') + glassbtn('Calendars', 'calendar')


def rain_note(text):
    """The weather heads-up inside an event card: cloud.rain in secondary + 13 medium primary text."""
    cloud = (f'<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="{T("label2")}" stroke-width="2" stroke-linecap="round" '
             f'stroke-linejoin="round" aria-hidden="true" style="flex: none">{ICONS["rain-cloud"][1]}{ICONS["rain-drops"][1]}</svg>')
    return (f'<span style="display: flex; align-items: center; gap: 5px; font-size: 13px; line-height: 18px; font-weight: 500; '
            f'color: {T("label")}">{cloud}{text}</span>')


def inline_header(title, buttons):
    """The scrolled title row: centred 17 semibold inline title, the same glass circles at the right (y 62–106)."""
    return (f'<div style="position: relative; margin: 62px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: flex-end">'
            f'<h1 style="position: absolute; left: 0; right: 0; top: 11px; margin: 0; text-align: center; font-size: 17px; line-height: 22px; '
            f'font-weight: 600; color: {T("label")}">{title}</h1><span style="position: relative; display: flex; gap: 12px">{buttons}</span></div>')


def allday():
    return tl_allday([chip('Emma’s picture day', ORANGE)])


def coffee():
    return tl_behind('Coffee with Jen', ('11:32', 'AM'), BLUE)


def due_rows():
    S = avatar(20); DL = mono('DL', 20)
    return [
        tl_todo('Return library books', f'{status("Overdue", "late")} · Yesterday · Household', T('red'), gutter='Due now'),
        tl_todo('Send Sarah the photos', f'{status("You promised", "promise")} · {who(S, "Sarah")}', T('teal'), ours=True),
        tl_todo('Pack a bag for the kids', f'Earlier today · {who(S, "Sarah")}', T('red'), ours=True),
        tl_todo('Call back Dr. Lee’s office', f'Earlier today · {who(DL, "Dr. Lee’s office")}', T('red'), ours=True),
    ]


def piano():
    return tl_event('Piano lesson', 'until 5:00 PM · Ms. Lee’s', ('4:00', 'PM'), ORANGE)


def evening_rows():
    return [
        tl_todo('Pay the water bill', who(avatar(20), 'Sarah'), BLUE, time=('5:00', 'PM'), ours=True),
        tl_event('Book club', 'until 9:00 PM · Library', ('7:30', 'PM'), BLUE, h=68),
        tl_event('Soccer practice', 'until 11:45 PM · Riverside Park', ('11:00', 'PM'), ORANGE, ours=True, h=80,
                 extra=rain_note('70% rain at 11 PM')),
        tl_todo('Submit expense report', 'Work', None, time=('11:30', 'PM')),
    ]


# ---------------------------------------------------------------- R3TodayEnd: scrolled to the end, bar collapsed
# Rows from y 136: Coffee 44, now 30, four due rows 224, Piano 66, Pay 56, Book club 74, Soccer 86, Submit 56 = 636 -> ends at y 772,
# 10 pt above the glass (782). The spine runs from the first rail mark's centre to the centre of the last ring.
rows = [coffee(), tl_now('2:46')] + due_rows() + [piano()] + evening_rows()
body = inline_header('Today', TITLE_BUTTONS) + timeline(rows, top=30, spine_top=22, spine_bottom=34) + bar(0, collapsed=True)
print(board('R3TodayEnd', 'Today, scrolled to the end, bar collapsed', body))

# ---------------------------------------------------------------- R3TodayDuring: 4:30 PM, Piano lesson in progress
# The lesson has started and not ended, so it keeps its full block directly above the now line; only Coffee with Jen is behind.
rows = [allday(), coffee(), piano(), tl_now('4:30')] + due_rows() + evening_rows()
body = (header('Today', TITLE_BUTTONS) + weekstrip() + review_card() + weather_card()
        + timeline(rows, spine_top=50) + bar(0))
print(board('R3TodayDuring', 'Today at 4:30 PM, during Piano lesson', body))

# ---------------------------------------------------------------- R3TodayNothing: nothing waiting, nothing left
# No cards, so the timeline starts at y 186. Three one-line rows behind you, the now line, then the quiet line 16 pt under it.
rows = [
    coffee(),
    tl_behind('Pick up eggs', ('12:30', 'PM'), ORANGE, done_todo=True),
    tl_behind('Lunch with Nick', ('1:15', 'PM'), BLUE),
    tl_now('2:46'),
    '<div aria-hidden="true" style="height: 8px"></div>',
    tl_line('The rest of today is yours'),
]
body = header('Today', TITLE_BUTTONS) + weekstrip() + timeline(rows, spine_top=22, spine_bottom=59) + bar(0)
print(board('R3TodayNothing', 'Today with nothing waiting and nothing left', body))
