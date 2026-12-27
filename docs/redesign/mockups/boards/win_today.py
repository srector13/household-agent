import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from kit import *

# Windows · Today (final-today.md 7.5 and 4.2; design-language.md section 4).
# Same day and words as the iPhone board (today_a.py), in Fluent's idiom: 28 / 14 / 12 px type, 8 px cards,
# 4 px controls, 6 px blocks, sentence case, round 18 px rings, events in their calendar's colour.
use('light'); use_win('light')

ORANGE_CAL = T('orange')      # Emma's picture day, Piano lesson (calendar colours are data, shared with iOS)
BLUE_CAL = T('accent')        # Coffee with Jen, Book club, the list colour of "Pay the water bill"
TIP = dict(bg='#FFF4CE', border='#F3D98A')   # Fluent caution fill and its border (kit has no token; from the brief)

# Timeline grid inside the card: time column 78 (right-aligned), 36 px rail (rings, marks, the now dot), then content.
# Blocks and chips start at the content edge; every title starts 12 px in from it.
TLW = 'display: grid; grid-template-columns: 78px 36px minmax(0, 1fr)'


def wcard(inner, style=''):
    return (f'<div style="background: {W("card")}; border: 1px solid {W("stroke")}; border-radius: 8px; box-sizing: border-box; {style}">{inner}</div>')


def wbtn(label, glyph=None, accent=False, glyph_color=None):
    """Fluent button, 32 px tall, 4 px radius. accent=True is the one accent button of the page."""
    bg, fg, bd = (W('accent'), W('onAccent'), W('accent')) if accent else (W('card'), W('text'), W('stroke'))
    g = f'<span style="display: flex; color: {glyph_color or fg}">{icon(glyph, 14, stroke=2.2)}</span>' if glyph else ''
    return (f'<button style="height: 32px; padding: 0 12px; border-radius: 4px; border: 1px solid {bd}; background: {bg}; color: {fg}; font-family: inherit; '
            f'font-size: 14px; font-weight: {600 if accent else 400}; display: flex; align-items: center; gap: 8px; flex: none">{g}{label}</button>')


def wring(color):
    """Round 18 px tick ring, 2 px stroke."""
    return (f'<button aria-label="Mark done" style="width: 18px; height: 18px; border-radius: 9px; border: 2px solid {color}; background: {W("card")}; '
            f'padding: 0; box-sizing: border-box; flex: none"></button>')


def wsparkle():
    return icon('sparkle', 11, W('accent'), label='Added by Second Brain')


def wtime(text, color=None, top=0, weight=400):
    return (f'<span style="font-size: 12px; line-height: 16px; font-weight: {weight}; color: {color or W("text2")}; text-align: right; padding-top: {top}px; '
            f'font-variant-numeric: tabular-nums">{text}</span>')


def wstatus(text, kind):
    """The one coloured word of a sub line: 'Overdue' red, 'You promised' teal."""
    return f'<span style="color: {W("red") if kind == "late" else W("teal")}; font-weight: 600">{text}</span>'


def wwho(avatar_html, name):
    return f'<span style="display: flex; align-items: center; gap: 4px">{avatar_html}{name}</span>'


def wsub(*parts):
    """Sub line under a title: 12 px, sub colour, parts joined by a middle dot, wrapping whole."""
    dot = '<span aria-hidden="true">·</span>'
    return (f'<span style="display: flex; align-items: center; flex-wrap: wrap; gap: 0 4px; min-height: 20px; font-size: 12px; line-height: 16px; '
            f'color: {W("text2")}">{dot.join(parts)}</span>')


def row_allday(chips):
    out = ''
    for text, color in chips:
        out += (f'<a href="#" style="align-self: flex-start; min-height: 24px; padding: 2px 10px; box-sizing: border-box; border-radius: 12px; '
                f'background: {wash(color, W("card"), 0.15)}; display: flex; align-items: center; gap: 6px; font-size: 12px; line-height: 16px; color: {W("text")}">'
                f'<span aria-hidden="true" style="width: 6px; height: 6px; border-radius: 3px; background: {color}; flex: none"></span>{text}</a>')
    return (f'<div style="{TLW}; min-height: 32px; align-items: center">{wtime("All day")}<span></span>'
            f'<span style="display: flex; flex-direction: column; gap: 4px">{out}</span></div>')


def row_behind(time, title, color):
    return (f'<div style="{TLW}; min-height: 28px; align-items: center">{wtime(time)}'
            f'<span style="display: flex; justify-content: center"><span aria-hidden="true" style="width: 6px; height: 6px; border-radius: 1px; background: {color}"></span></span>'
            f'<a href="#" style="padding-left: 12px; font-size: 14px; line-height: 20px; color: {W("text")}">{title}</a></div>')


def row_now(time='2:46 PM'):
    return (f'<div role="img" aria-label="Now, {time}" style="{TLW}; height: 16px; margin: 4px 0; align-items: center">{wtime(time, W("red"), weight=600)}'
            f'<span style="display: flex; justify-content: center"><span style="width: 8px; height: 8px; border-radius: 4px; background: {W("red")}"></span></span>'
            f'<span style="height: 2px; margin-right: -16px; background: {W("red")}"></span></div>')


def row_todo(title, sub, color, time='', time_ahead=False, ours=False):
    t = wtime(time, W('text') if time_ahead else None, top=8) if time else '<span></span>'
    return (f'<div style="{TLW}; min-height: 50px; align-items: start">{t}'
            f'<span style="display: flex; justify-content: center; padding-top: 7px">{wring(color)}</span>'
            f'<a href="#" style="display: flex; flex-direction: column; gap: 2px; padding: 6px 0 2px 12px; color: {W("text")}">'
            f'<span style="font-size: 14px; line-height: 20px; font-weight: 600">{title}{" " + wsparkle() if ours else ""}</span>{sub}</a></div>')


def row_event(time, title, detail, color):
    """An event: a 3 px bar and a wash block in the calendar's colour, 6 px radius."""
    w = wash(color, W('card'), 0.15)
    return (f'<div style="{TLW}; min-height: 50px; padding: 2px 0; box-sizing: border-box; align-items: stretch">{wtime(time, W("text"), top=6)}<span></span>'
            f'<a href="#" style="display: flex; flex-direction: column; justify-content: center; gap: 2px; padding: 4px 12px; border-radius: 6px; '
            f'background: linear-gradient(to right, {color} 3px, {w} 3px); color: {W("text")}">'
            f'<span style="font-size: 14px; line-height: 20px; font-weight: 600">{title}</span>'
            f'<span style="font-size: 12px; line-height: 16px">{detail}</span></a></div>')


def timeline_card():
    S = avatar(20); DL = mono('DL', 20)
    rows = [
        row_allday([('Emma’s picture day', ORANGE_CAL)]),
        row_behind('11:32 AM', 'Coffee with Jen', BLUE_CAL),
        row_now('2:46 PM'),
        row_todo('Return library books', wsub(wstatus('Overdue', 'late'), 'Yesterday', 'Household'), W('red'), time='Due now'),
        row_todo('Send Sarah the photos', wsub(wstatus('You promised', 'promise'), wwho(S, 'Sarah')), W('teal'), ours=True),
        row_todo('Pack a bag for the kids', wsub('Earlier today', wwho(S, 'Sarah')), W('red'), ours=True),
        row_todo('Call back Dr. Lee’s office', wsub('Earlier today', wwho(DL, 'Dr. Lee’s office')), W('red'), ours=True),
        row_event('4:00 PM', 'Piano lesson', 'until 5:00 PM · Ms. Lee’s', ORANGE_CAL),
        row_todo('Pay the water bill', wsub(wwho(S, 'Sarah')), BLUE_CAL, time='5:00 PM', time_ahead=True, ours=True),
        row_event('7:30 PM', 'Book club', 'until 9:00 PM · Library', BLUE_CAL),
    ]
    return wcard(''.join(rows), 'width: 620px; flex: none; padding: 12px 16px 12px 8px; display: flex; flex-direction: column')


def page_header():
    buttons = (wbtn('Plan today', 'sparkle', glyph_color=W('accent')) + wbtn('Wrap up', 'check') + wbtn('New', 'plus'))
    return (f'<div style="display: flex; align-items: flex-start; justify-content: space-between">'
            f'<div style="display: flex; flex-direction: column; gap: 2px"><h1 style="margin: 0; font-size: 28px; line-height: 36px; font-weight: 600; color: {W("text")}">Today</h1>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">Saturday, December 26 · 58° rain</span></div>'
            f'<div style="display: flex; gap: 8px; padding-top: 4px">{buttons}</div></div>')


def week_strip(selected=6, dots=(5, 6), rain=(1,)):
    days = [('Sun', 20), ('Mon', 21), ('Tue', 22), ('Wed', 23), ('Thu', 24), ('Fri', 25), ('Sat', 26)]

    def arrow(label, ic):
        return (f'<button aria-label="{label}" style="width: 32px; height: 32px; border-radius: 4px; border: 1px solid {W("stroke")}; background: {W("card")}; '
                f'color: {W("text")}; padding: 0; display: flex; align-items: center; justify-content: center; flex: none">{icon(ic, 14, stroke=2.2)}</button>')
    cells = ''
    for i, (d, n) in enumerate(days):
        sel = i == selected
        bg, bd, fg, fg2 = (W('accent'), W('accent'), W('onAccent'), W('onAccent')) if sel else (W('card'), W('stroke'), W('text'), W('text2'))
        dot = (f'<span aria-hidden="true" style="position: absolute; left: 50%; bottom: 4px; margin-left: -2px; width: 4px; height: 4px; border-radius: 2px; '
               f'background: {fg2}"></span>' if i in dots else '')
        glyph = f'<span style="position: absolute; right: 10px; top: 8px; display: flex">{rain_glyph(16)}</span>' if i in rain else ''
        cells += (f'<a href="#"{" aria-current=\"date\"" if sel else ""} style="position: relative; flex: 1; height: 52px; border-radius: 4px; border: 1px solid {bd}; '
                  f'background: {bg}; box-sizing: border-box; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 0; color: {fg}">'
                  f'<span style="font-size: 12px; line-height: 16px; color: {fg2}">{d}</span>'
                  f'<span style="font-size: 14px; line-height: 18px; font-weight: 600; font-variant-numeric: tabular-nums">{n}</span>{dot}{glyph}</a>')
    return (f'<div style="margin-top: 14px; height: 52px; display: flex; align-items: center; gap: 6px">{arrow("Earlier week", "chevron-left")}{cells}'
            f'{arrow("Later week", "chevron-right")}</div>')


def weather_tip():
    return (f'<div style="margin-top: 12px; min-height: 66px; padding: 12px 16px; box-sizing: border-box; border-radius: 8px; background: {TIP["bg"]}; '
            f'border: 1px solid {TIP["border"]}; display: flex; align-items: center; gap: 12px; color: {W("text")}">'
            f'<span style="width: 28px; display: flex; justify-content: center; flex: none">{rain_glyph(24)}</span>'
            f'<span style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
            f'<span style="font-size: 14px; line-height: 20px">Move “Mow the lawn” to tomorrow?</span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">Rain 70% Monday · Tomorrow dry, 61°</span></span>'
            f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}; margin-right: 4px; font-variant-numeric: tabular-nums; flex: none">1 of 3</span>'
            f'{wbtn("Move it", accent=True)}{wbtn("Keep")}</div>')


def review_card():
    return wcard(
        f'<h2 style="margin: 0; font-size: 14px; line-height: 20px; font-weight: 600; color: {W("text")}">Needs a look '
        f'<span style="font-weight: 400; color: {W("text2")}">· 2</span></h2>'
        f'<div style="margin-top: 12px; display: flex; align-items: flex-start; gap: 12px">{avatar(32)}'
        f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px">'
        f'<span style="font-size: 14px; line-height: 20px; font-weight: 600; color: {W("text")}">Call the plumber about the sink</span>'
        f'<span style="font-size: 12px; line-height: 16px; color: {W("text2")}">Sarah: “maybe get the plumber to look at the sink”</span>'
        f'<div style="margin-top: 10px; display: flex; gap: 8px">{wbtn("Add")}{wbtn("Edit")}{wbtn("Skip")}</div></div></div>',
        'padding: 16px')


def add_card():
    return wcard(
        f'<input type="text" placeholder="Add a to-do" aria-label="Add a to-do" style="width: 100%; height: 32px; padding: 0 10px; box-sizing: border-box; '
        f'border-radius: 4px; border: 1px solid {W("stroke")}; border-bottom-color: {W("text3")}; background: {W("card")}; outline: none; font-family: inherit; '
        f'font-size: 14px; color: {W("text")}">',
        'padding: 12px; min-height: 56px')


content = (f'<div style="padding: 16px 32px 24px 32px">{page_header()}{week_strip()}{weather_tip()}'
           f'<div style="margin-top: 16px; display: flex; align-items: flex-start; gap: 16px">{timeline_card()}'
           f'<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 16px">{review_card()}{add_card()}</div></div></div>')

print(board('R3WinToday', 'Windows · Today', win_shell('Today', content), w=1280, h=800, bg=W('bg'), font=WIN_FONT))
