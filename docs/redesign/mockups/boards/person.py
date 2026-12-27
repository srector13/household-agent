import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# ---------------------------------------------------------------- helpers this group needs on top of the kit
SEP_LEAD = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'   # x 80–370
SEP_PLAIN = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px"></div>'          # x 32–370


def topbar(center=''):
    """Title row of a pushed page (y 62–106): glass back circle, optional centred inline title, glass More circle."""
    return (f'<div style="padding: 62px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: space-between">'
            f'{glassbtn("Back", "chevron-left", 22, T("label"))}{center}{glassbtn("More", "ellipsis")}</div>')


def bar_title(name):
    """Inline title once the header has scrolled away: 20px photo + the name, 17 semibold."""
    return (f'<span style="display: flex; align-items: center; gap: 6px; font-size: 17px; line-height: 22px; font-weight: 600; '
            f'color: {T("label")}">{avatar(20)}{name}</span>')


def meta(html):
    """One inline run for a meta line, so the dots are evenly spaced and an inline sparkle sits on the text line."""
    return f'<span>{html}</span>'


def plain_row(left, right='', trail=''):
    """A row with no lead (44px): text at the card's inner edge (x 32); optional value in secondary at the right."""
    r = (f'<span style="display: flex; align-items: center; gap: 6px; font-size: 17px; line-height: 22px; color: {T("label2")}; '
         f'text-align: right">{right}{trail}</span>' if right else '')
    return (f'<a href="#" style="min-height: 44px; padding: 11px 16px; box-sizing: border-box; display: flex; flex-wrap: wrap; align-items: center; '
            f'justify-content: space-between; gap: 2px 12px; color: {T("label")}"><span style="font-size: 17px; line-height: 22px">{left}</span>{r}</a>')


def add_row(text):
    """'+ Add Idea' / '+ Add a Date': the last row of a card, plus and words in link ink."""
    return (f'<a href="#" style="min-height: 44px; padding: 0 16px; display: flex; align-items: center; gap: 8px; font-size: 17px; line-height: 22px; '
            f'color: {T("accentText")}">{icon("plus", 16, stroke=2.4)}{text}</a>')


def updown():
    """The small up/down chevron of a menu row."""
    return (f'<svg width="12" height="16" viewBox="6 3 12 18" fill="none" stroke="{T("label3")}" stroke-width="2.4" stroke-linecap="round" '
            f'stroke-linejoin="round" aria-hidden="true" style="flex: none"><path d="M8 9.5l4-4 4 4M8 14.5l4 4 4-4"/></svg>')


def plain_card(rows, top=0):
    return card(SEP_PLAIN.join(rows), top=top)


def likes_card(top=0):
    """The Gift Ideas card (same view on her page and in the Gifts sheet). No idea is saved in the demo: likes only."""
    likes = (f'<div style="padding: 0 16px 12px 16px; font-size: 17px; line-height: 22px; color: {T("label")}">'
             f'Insulated water bottles · Pottery</div>')
    return card(label_row('Likes', first=True) + likes + SEP_PLAIN + add_row('Add Idea'), top=top)


def history_row(quote, when, made=None, review=False):
    """One text in History: neutral bubble tile, the text whole in curly quotes, 'time · ✦ Added …', chevron."""
    m = when + (f' · {sparkle(11)} Added {made}' if made else '') + (' · To Review' if review else '')
    return row(icon_tile('message'), f'“{quote}”', meta(m), chev())


# ---------------------------------------------------------------- Sarah's data, shared by the three frames
ACTIONS = [('Message', 'message', True), ('Call', 'phone', False), ('Ask', 'ask', False), ('Add', 'plus', False)]
ORANGE_CAL = '#FF9500'          # the calendar Soccer practice is on (as on Today)
BLUE_CAL = T('accent')


def between_you():
    return card([
        row(ring(T('teal')), 'Send Sarah the photos', meta(status('You promised', 'promise') + ' · Today'), ours=True),
        row(ring(T('orangeStroke')), 'Babysitter answer', meta('Waiting · Monday')),
    ])


def coming_up():
    return card([
        row(icon_tile('calendar', ORANGE_CAL), 'Soccer practice', meta('Today, 11:00 PM'), ours=True),
        row(icon_tile('calendar', BLUE_CAL), 'Dentist', meta('Monday, 3:30 PM'), ours=True),
        row(icon_tile('gift', T('pink')), 'Birthday', meta('Jan 4 · In 9 days'), capsule('Gifts')),
    ])


def todos_top():
    """The first rows of To-Dos 7; the card runs on beneath the bar and off the canvas."""
    return card([
        row(ring(T('red')), 'Pack a bag for the kids', meta('Earlier today'), ours=True),
        row(ring(T('accent')), 'Pay the water bill', meta('Today, 5:00 PM'), ours=True),
        row(ring(T('accent')), 'Pick up eggs', meta('Tomorrow'), ours=True),
        row(ring(T('accent')), 'Do our taxes', meta('Friday'), ours=True),
    ])


def page_top():
    """Sarah's page at rest: header, action circles, Between You, Coming Up, the start of To-Dos."""
    return (topbar() + person_header(avatar(64), 'Sarah', 'Wife · Talked 19 min ago') + action_circles(ACTIONS)
            + section('Between You', 2) + between_you()
            + section('Coming Up') + coming_up()
            + section('To-Dos', 7) + todos_top())


def page_scrolled():
    """Further down: About, Things to Remember, Saved, History. The name has joined the title row."""
    about = plain_card([
        plain_row('Loves the outdoors and good coffee.'),
        plain_row('Relationship', 'Wife'),
        plain_row('Birthday', 'Jan 4'),
        plain_row('Keep in Touch', 'Off', updown()),
        add_row('Add a Date'),
    ])
    remember = plain_card([
        plain_row(f'Ring size 6 {sparkle()}'),
        add_row('Add'),
    ])
    saved = card([row(ring(T('accent')), 'Taqueria El Sol on Main St', meta('Places to try'))])
    history = card(label_row('Today', first=True) + SEP_LEAD.join([
        history_row('Alex’s brother is really into fly fishing now', '2:27 PM', 'Loves fly fishing'),
        history_row('The gutters are overflowing again', '2:22 PM', 'Clean the gutters'),
        history_row('we should do our taxes before the end of the month', '2:17 PM', 'Do our taxes'),
    ]))
    return (topbar(bar_title('Sarah'))
            + section('About', action='Edit', top=10) + about
            + section('Things to Remember', 1) + remember
            + section('Saved', 1) + saved
            + section('History') + history)


def gifts_sheet():
    """3.5: her birthday, the Gift Ideas card (likes only in the demo), the Ask row with the logo mark."""
    birthday = card([row(icon_tile('gift', T('pink')), 'Birthday', meta('Jan 4 · In 9 days'), href=False)], top=12)
    ask = card([row(icon('ask', 26, T('accent')), 'What would Sarah like as a gift?', h=52)], top=12)
    return sheet(birthday + likes_card(top=12) + ask, title='Gifts for Sarah')


# ---------------------------------------------------------------- the three frames
print(board('R3Person', 'Sarah’s page', page_top() + bar(1)))
print(board('R3PersonScrolled', 'Sarah’s page, scrolled', page_scrolled() + bar(1, collapsed=True)))
print(board('R3Gifts', 'Gifts sheet', page_top() + gifts_sheet()))
