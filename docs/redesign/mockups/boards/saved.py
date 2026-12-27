import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *
use('light')

# Saved things (Lists 3.8 and 3.10, design-language 6.3): compact rows instead of banners, the big picture in the sheet.
# Three frames share the rows below, so the same saved thing looks the same on each.


def photo_glyph(size, color):
    """A plain 'picture' glyph for a picture slot (mockups never carry a real photo)."""
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" '
            f'stroke-linejoin="round" aria-hidden="true" style="color: {color}; flex: none"><rect x="3" y="4.5" width="18" height="15" rx="3.5"/>'
            f'<circle cx="8.6" cy="9.8" r="1.7"/><path d="M3.5 17l5-4.6 3.6 3.2 3.1-2.7 5.3 4.6"/></svg>')


def picture_slot(w, h, radius, bg, glyph):
    """Where the link's own picture goes: 56 x 56 (radius 10) on a row, the wide one (radius 24) in the sheet."""
    width = f'width: {w}px; ' if w else ''
    return (f'<span role="img" aria-label="Picture" style="{width}height: {h}px; border-radius: {radius}px; background: {bg}; display: flex; '
            f'align-items: center; justify-content: center; flex: none">{photo_glyph(glyph, T("label3"))}</span>')


def heart(loved):
    """The heart at the trailing edge of a done row: 20px glyph in a 44px button; grey outline, or filled pink when loved."""
    paint = (f'fill="{T("pink")}" stroke="{T("pink")}"' if loved else f'fill="none" stroke="{T("label2")}"')
    label = 'Loved' if loved else 'Mark loved'
    return (f'<button aria-label="{label}" aria-pressed="{"true" if loved else "false"}" style="width: 44px; height: 44px; margin-right: -12px; padding: 0; '
            f'border: none; background: none; display: flex; align-items: center; justify-content: center; flex: none">'
            f'<svg width="20" height="20" viewBox="0 0 24 24" {paint} stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            f'{ICONS["heart"][1]}</svg></button>')


def saved_row(title, who_html, site=None, quote=None, picture=False, state='open'):
    """A saved thing as a row, on the kit row's grid (|16| 36 lead |12| text |12| trailing |16|, title 17/22, meta 15/20):
    accent ring (filled when done), title, who + site, the sender's words whole underneath, and at the trailing edge
    the link's 56px picture (open rows) or the heart (done rows only). state: 'open' | 'done' | 'loved'."""
    done = state != 'open'
    lead = (f'<span style="width: 36px; height: 44px; display: flex; align-items: center; justify-content: center; flex: none">'
            f'{ring(T("accent"), done=done)}</span>')
    meta = who_html + (f' · {site}' if site else '')
    q = (f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}; text-wrap: pretty">“{quote}”</span>' if quote and not done else '')
    trailing = heart(state == 'loved') if done else (picture_slot(56, 56, 10, T('fill2'), 24) if picture else '')
    return (f'<a href="#" style="display: flex; align-items: flex-start; gap: 12px; min-height: 56px; padding: 6px 16px; box-sizing: border-box; color: {T("label")}">'
            f'{lead}<span style="flex: 1; display: flex; flex-direction: column; gap: 2px; min-width: 0">'
            f'<span style="font-size: 17px; line-height: 22px; color: {T("label")}">{title}</span>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{meta}</span>{q}</span>{trailing}</a>')


def rows(items):
    """Rows of one group, with the kit card's hairline (inset to the text edge) between them."""
    sep = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'
    return sep.join(items)


def finished_row(text, count, is_open=False):
    """The finished group's label row (44px): 'Done' + grey count, chevron at the trailing edge (up when open)."""
    d = 'M6 15l6-6 6 6' if is_open else 'M6 9l6 6 6-6'
    chevron = (f'<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" '
               f'stroke-linejoin="round" aria-hidden="true" style="color: {T("label3")}; flex: none"><path d="{d}"/></svg>')
    return (f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}"></div>'
            f'<a href="#" aria-expanded="{"true" if is_open else "false"}" style="min-height: 44px; padding: 0 16px; display: flex; align-items: center; '
            f'justify-content: space-between; font-size: 15px; font-weight: 600; color: {T("label")}"><span>{text}'
            f'<span style="font-weight: 400; color: {T("label2")}; font-variant-numeric: tabular-nums"> {count}</span></span>{chevron}</a>')


def saved_pair():
    """The pinned pair of the saved sheet, on the kit's big_pair() metrics. Both are neutral toggles (they fill when on);
    the sheet's one accent button is Open Link, further down."""
    def b(word, ic):
        return (f'<button aria-pressed="false" style="height: 50px; border-radius: 25px; border: none; background: {T("fill")}; color: {T("label")}; font-family: inherit; '
                f'font-size: 17px; font-weight: 600; display: flex; align-items: center; justify-content: center; gap: 8px">{icon(ic, 19, stroke=2.4)}{word}</button>')
    return (f'<div style="margin: 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
            f'{b("Done", "check")}{b("Loved", "heart")}</div>')


# ---------------------------------------------------------------- demo data
SARAH, NICK, JEN = who(avatar(20), 'Sarah'), who(mono('N', 20), 'Nick'), who(mono('J', 20), 'Jen')
TAQUERIA = dict(title='Taqueria El Sol on Main St', who_html=SARAH, site='example.com', quote='We should try the new taco place on Main')
BEAR = dict(title='The Bear', who_html=SARAH, site='FX', quote='You have to watch The Bear', picture=True)


def places_page():
    return pushed_header('Places to try') + card(saved_row(**TAQUERIA), top=12)


def watch_page():
    still_open = rows([
        saved_row(**BEAR),
        saved_row('Project Hail Mary', NICK, quote='Best book I read all year'),
    ])
    loved = rows([
        saved_row('Severance', SARAH, state='loved'),
        saved_row('Lessons in Chemistry', JEN, state='loved'),
    ])
    done = rows([
        saved_row('Ted Lasso', SARAH, state='done'),
        saved_row('Abbott Elementary', JEN, state='done'),
        saved_row('Atomic Habits', NICK, state='done'),
    ])
    return (pushed_header('Watch &amp; read')
            + card(still_open + label_row('Loved') + loved + finished_row('Done', 3, is_open=True) + done, top=12))


def bear_sheet():
    """The saved-thing sheet at the medium detent: picture, title, who and when, the whole message; Done / Loved pinned.
    Open Link, Open Sarah’s Message and Delete follow further down the sheet."""
    body = (f'<div style="margin: 4px 16px 0 16px; display: flex; flex-direction: column; flex: none">{picture_slot(None, 190, 24, T("fill"), 44)}</div>'
            f'<h3 style="margin: 12px 16px 0 16px; font-size: 20px; line-height: 25px; font-weight: 600; color: {T("label")}; flex: none">{BEAR["title"]}</h3>'
            f'<div style="margin: 2px 16px 0 16px; font-size: 15px; line-height: 20px; color: {T("label2")}; flex: none">{SARAH} · Dec 20</div>'
            f'<div style="margin: 8px 16px 0 16px; display: flex; gap: 10px; flex: none">'
            f'<span aria-hidden="true" style="width: 3px; border-radius: 2px; background: {T("label3")}; flex: none"></span>'
            f'<span style="font-size: 17px; line-height: 22px; color: {T("label")}">“{BEAR["quote"]}”</span></div>')
    return sheet(body, height=437, edit=True, foot=saved_pair())


print(board('R3Places', 'Lists › Places to try', places_page() + bar(2)))
print(board('R3WatchRead', 'Lists › a saved list with Loved and Done', watch_page() + bar(2)))
print(board('R3SavedSheet', 'Saved thing sheet', watch_page() + bear_sheet()))
