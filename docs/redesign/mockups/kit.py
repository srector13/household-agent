"""Mockup kit for the Second Brain redesign boards (static .dc.html artboards).

Usage (a board script, run with: python3 boards/board_x.py):

    import os, sys; sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    from kit import *
    use('light')                                  # or use('dark'); call before building anything
    body = header('Today', glassbtn('Ask your brain', 'ask') + glassbtn('More', 'ellipsis')) + ...
    board('R3TodayA', 'Today, redesigned (iPhone)', body + bar(0))     # writes project/R3TodayA.dc.html
    # then: node render_dc.js project/R3TodayA.dc.html preview/R3TodayA.png

Every helper returns an HTML string with inline styles only. Compose them; add your own inline-styled
markup where a board needs something the kit lacks, using T() colours so Dark Mode works.
Rules the kit enforces and you must keep: no ellipsis / nowrap / clipped text, no emoji, no fake status bar,
real <button>/<a> elements, 44px touch targets, text contrast >= 4.5:1.
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = "-apple-system, 'SF Pro Text', 'SF Pro Display', Inter, system-ui, sans-serif"
WIN_FONT = "'Segoe UI Variable Text', 'Segoe UI', Inter, system-ui, sans-serif"

_LIGHT = dict(
    name='light', page='#F2F2F7', surface='#FFFFFF', fill='#E3E3E9', fill2='#EFEFF0',
    label='#000000', label2='#6B6B72', label3='#B4B4BA', sep='#DCDCE0', spine='#CFCFD4',
    accent='#0088FF', accentText='#0066CC', onAccent='#FFFFFF',
    red='#D70015', redText='#D70015', teal='#006F80', tealText='#006F80',
    orange='#FF9500', orangeStroke='#C96D00', orangeText='#9A5200', green='#1E7B34', greenText='#1E7B34',
    pink='#FF2D55', pinkText='#C4143A', slate='#333D52', gray='#8E8E93', purple='#7D5CE6',
    eventMeta='#000000', selPill='rgba(0,0,0,0.10)', dim='rgba(0,0,0,0.32)',
    glass=("border: 1px solid rgba(255,255,255,0.9); background: rgba(255,255,255,0.72); "
           "box-shadow: 0 6px 22px rgba(0,0,0,0.10), inset 0 1px 0 rgba(255,255,255,0.9); "
           "backdrop-filter: blur(14px) saturate(1.6)"),
    washK=0.15, monoBg='#6C6C70', onRed='#FFFFFF',
)
_DARK = dict(
    name='dark', page='#000000', surface='#1C1C1E', fill='#1C1C1F', fill2='#323236',
    label='#FFFFFF', label2='#98989F', label3='#5A5A5E', sep='#38383A', spine='#38383A',
    accent='#0091FF', accentText='#4DA3FF', onAccent='#FFFFFF',
    red='#FF6961', redText='#FF6961', teal='#40C8E0', tealText='#40C8E0',
    orange='#FF9F0A', orangeStroke='#FF9F0A', orangeText='#FFB340', green='#1E7B34', greenText='#4ADE80',
    pink='#FF375F', pinkText='#FF8FB3', slate='#6B7690', gray='#8E8E93', purple='#9F86FF',
    eventMeta='#FFFFFF', selPill='rgba(255,255,255,0.14)', dim='rgba(0,0,0,0.55)',
    glass=("border: 1px solid rgba(255,255,255,0.14); background: rgba(44,44,46,0.72); "
           "box-shadow: 0 6px 22px rgba(0,0,0,0.5), inset 0 1px 0 rgba(255,255,255,0.10); "
           "backdrop-filter: blur(14px) saturate(1.6)"),
    washK=0.26, monoBg='#636366', onRed='#000000',
)
_T = dict(_LIGHT)


def use(theme='light'):
    """Switch every later helper call to the light or dark palette."""
    _T.clear(); _T.update(_DARK if theme == 'dark' else _LIGHT)


def T(key):
    """A colour (or CSS fragment) of the current theme, e.g. T('label2'), T('glass')."""
    return _T[key]


def _rgb(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def wash(color, base=None, k=None):
    """A calendar/list colour mixed into the page (15% light, 26% dark): the fill of event cards, chips, icon washes."""
    k = _T['washK'] if k is None else k
    c, b = _rgb(color), _rgb(base or _T['page'])
    return '#%02X%02X%02X' % tuple(round(b[i] * (1 - k) + c[i] * k) for i in range(3))


# ---------------------------------------------------------------- icons
ICONS = {
    'today': ('s', '<rect x="3" y="4.5" width="18" height="15" rx="3.5"/><path d="M7 9.5h.01M7 14.5h.01M10.5 9.5H17M10.5 14.5H17"/>'),
    'people': ('f', '<circle cx="8.6" cy="8" r="3.6"/><path d="M1.8 19.4c.5-3.9 3.2-6 6.8-6s6.3 2.1 6.8 6c.1.6-.4 1.1-1 1.1H2.8c-.6 0-1.1-.5-1-1.1z"/><circle cx="17.2" cy="8.8" r="2.9"/><path d="M16.9 13.2c3 .1 4.9 1.9 5.3 5.1.1.6-.4 1.2-1 1.2h-3.6c.1-.3.1-.7 0-1.1-.3-2.1-1.1-3.8-2.4-4.9.5-.2 1.1-.3 1.7-.3z"/>'),
    'lists': ('f', '<rect x="3.5" y="3.5" width="7.5" height="7.5" rx="2"/><rect x="13" y="3.5" width="7.5" height="7.5" rx="2"/><rect x="3.5" y="13" width="7.5" height="7.5" rx="2"/><rect x="13" y="13" width="7.5" height="7.5" rx="2"/>'),
    'gear': ('s', '<circle cx="12" cy="12" r="3.2"/><path d="M19.4 13.5a7.6 7.6 0 0 0 0-3l2-1.5-2-3.4-2.3 1a7.6 7.6 0 0 0-2.6-1.5L14.1 2.5h-4.2L9.5 5.1a7.6 7.6 0 0 0-2.6 1.5l-2.3-1-2 3.4 2 1.5a7.6 7.6 0 0 0 0 3l-2 1.5 2 3.4 2.3-1a7.6 7.6 0 0 0 2.6 1.5l.4 2.6h4.2l.4-2.6a7.6 7.6 0 0 0 2.6-1.5l2.3 1 2-3.4z"/>'),
    'plus': ('s', '<path d="M12 5v14M5 12h14"/>'),
    'chevron-right': ('s', '<path d="M9 6l6 6-6 6"/>'),
    'chevron-left': ('s', '<path d="M15 6l-6 6 6 6"/>'),
    'chevron-down': ('s', '<path d="M6 9l6 6 6-6"/>'),
    'ellipsis': ('f', '<circle cx="5.5" cy="12" r="1.9"/><circle cx="12" cy="12" r="1.9"/><circle cx="18.5" cy="12" r="1.9"/>'),
    'search': ('s', '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>'),
    'calendar': ('s', '<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/>'),
    'ask': ('s', '<path d="M19.5 12a7.5 7.5 0 1 1-3.2-6.15"/><circle cx="12" cy="12" r="2.2" fill="currentColor" stroke="none"/>'),
    'sparkle': ('f', '<path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z"/>'),
    'check': ('s', '<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
    'clock': ('s', '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>'),
    'move': ('s', '<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4M9.5 15h5M12.5 13l2 2-2 2"/>'),
    'trash': ('s', '<path d="M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 12.5h9l1-12.5M10 11v5M14 11v5"/>'),
    'sun': ('s', '<circle cx="12" cy="12" r="3.8"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M18.4 5.6L17 7M7 17l-1.4 1.4"/>'),
    'moon': ('s', '<path d="M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10z"/>'),
    'gift': ('s', '<rect x="4" y="10" width="16" height="10" rx="2"/><path d="M3 7.5h18V10H3zM12 7.5V20M12 7.5c-1.5-3.5-5.5-3.5-5.5-1s3 1 5.5 1zm0 0c1.5-3.5 5.5-3.5 5.5-1s-3 1-5.5 1z"/>'),
    'message': ('s', '<path d="M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5v7a2.5 2.5 0 0 1-2.5 2.5H11l-4.5 3.5V16A2.5 2.5 0 0 1 4 13.5z"/>'),
    'phone': ('s', '<path d="M6.5 3.5h3l1.5 4-2 1.5a11 11 0 0 0 5 5l1.5-2 4 1.5v3a2 2 0 0 1-2.2 2A16.5 16.5 0 0 1 4.5 5.7a2 2 0 0 1 2-2.2z"/>'),
    'hourglass': ('s', '<path d="M7 3.5h10M7 20.5h10M8 3.5c0 4 4 5 4 8.5s-4 4.5-4 8.5M16 3.5c0 4-4 5-4 8.5s4 4.5 4 8.5"/>'),
    'tray': ('s', '<path d="M4 13.5l2.2-7A2 2 0 0 1 8.1 5h7.8a2 2 0 0 1 1.9 1.5l2.2 7v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"/><path d="M4 13.5h4.5a3.5 3.5 0 0 0 7 0H20"/>'),
    'cart': ('s', '<path d="M3 4.5h2.5l2.2 10.2a1.5 1.5 0 0 0 1.5 1.2h7.9a1.5 1.5 0 0 0 1.5-1.2L20 8H6.6"/><circle cx="9.8" cy="19.3" r="1.3"/><circle cx="16.8" cy="19.3" r="1.3"/>'),
    'list': ('s', '<path d="M4.5 7h.01M4.5 12h.01M4.5 17h.01M8.5 7H20M8.5 12H20M8.5 17H20"/>'),
    'bookmark': ('s', '<path d="M7 4h10a1 1 0 0 1 1 1v15l-6-4-6 4V5a1 1 0 0 1 1-1z"/>'),
    'mic': ('s', '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/>'),
    'pin': ('s', '<path d="M12 21s6.5-5.6 6.5-11a6.5 6.5 0 0 0-13 0c0 5.4 6.5 11 6.5 11z"/><circle cx="12" cy="10" r="2.4"/>'),
    'person-add': ('s', '<circle cx="10" cy="8" r="3.6"/><path d="M3 20c.6-3.8 3.3-5.8 7-5.8 1.4 0 2.7.3 3.8.9M18 13.5v6M15 16.5h6"/>'),
    'group': ('f', '<circle cx="12" cy="8.2" r="3.3"/><path d="M5.6 19.5c.5-3.6 3-5.6 6.4-5.6s5.9 2 6.4 5.6c.1.5-.3 1-.9 1H6.5c-.6 0-1-.5-.9-1z"/><circle cx="5" cy="9.6" r="2.3"/><circle cx="19" cy="9.6" r="2.3"/><path d="M1.2 18.3c.3-2.6 1.8-4.2 3.9-4.4.4 0 .8 0 1.200.2-1.300 1.200-2.100 2.800-2.400 4.800-.100.200-.100.300 0 .500H2c-.500 0-.900-.500-.800-1.100zM22.800 18.300c-.3-2.600-1.800-4.200-3.900-4.400-.4 0-.8 0-1.200.2 1.300 1.200 2.100 2.800 2.400 4.800.1.200.1.300 0 .5H22c.5 0 .9-.5.8-1.100z"/>'),
    'sidebar': ('s', '<rect x="3" y="4.5" width="18" height="15" rx="3.5"/><path d="M9.5 4.5v15"/>'),
    'heart': ('s', '<path d="M12 20s-7.5-4.6-7.5-10A4.3 4.3 0 0 1 12 7.4 4.3 4.3 0 0 1 19.5 10c0 5.4-7.5 10-7.5 10z"/>'),
    'bell': ('s', '<path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15zM10 20.500a2.200 2.200 0 0 0 4 0"/>'),
    'flag': ('s', '<path d="M5.5 21V4M5.5 4.5h11l-2 4 2 4h-11"/>'),
    'arrow-up-right': ('s', '<path d="M8 16L16 8M9.5 8H16v6.5"/>'),
    'card': ('s', '<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><circle cx="8.5" cy="11" r="1.8"/><path d="M5.800 16c.400-1.400 1.400-2.100 2.700-2.100s2.300.7 2.700 2.100M14 10h4M14 13.500h3"/>'),
    'brain': ('s', '<path d="M9.500 4.500a2.500 2.500 0 0 0-2.500 2.500 3 3 0 0 0-2 5.200A3 3 0 0 0 7 17.500a2.500 2.500 0 0 0 5 0V7a2.500 2.500 0 0 0-2.500-2.500zM14.500 4.500A2.500 2.500 0 0 1 17 7a3 3 0 0 1 2 5.200 3 3 0 0 1-2 5.300 2.500 2.500 0 0 1-5 0"/>'),
    'focus': ('s', '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="4"/><circle cx="12" cy="12" r="0.8" fill="currentColor"/>'),
    'pencil': ('s', '<path d="M4 20l1-4.500L16.500 4a1.800 1.800 0 0 1 2.500 0l1 1a1.800 1.800 0 0 1 0 2.500L8.500 19z"/>'),
    'map': ('s', '<path d="M9 4.500L3.500 6.500v13L9 17.500l6 2 5.500-2v-13L15 6.500zM9 4.500v13M15 6.500v13"/>'),
    'x': ('s', '<path d="M6 6l12 12M18 6L6 18"/>'),
    'undo': ('s', '<path d="M8 5L4 9l4 4M4 9h10a6 6 0 0 1 0 12H9"/>'),
    'rain-cloud': ('s', '<path d="M7 15.500a4 4 0 0 1 .600-7.960 5.500 5.500 0 0 1 10.600 1.500A3.250 3.250 0 0 1 17.500 15.500z"/>'),
    'rain-drops': ('s', '<path d="M9 18.500l-.8 2M12.500 18.500l-.8 2M16 18.500l-.8 2"/>'),
    'fork': ('s', '<path d="M7 3.500v7a2.500 2.500 0 0 0 5 0v-7M9.500 3.500v17M17 20.500v-17c-2 1.500-3 4-3 7.500h3"/>'),
    'play': ('s', '<rect x="3.500" y="5" width="17" height="12" rx="2.500"/><path d="M10.500 8.500l4 2.500-4 2.500zM8 20.500h8"/>'),
    'bulb': ('s', '<path d="M9 17.500h6M10 20.500h4M12 3.500a6 6 0 0 0-3.500 10.900c.6.500 1 1.200 1 2v.100h5v-.100c0-.800.400-1.500 1-2A6 6 0 0 0 12 3.500z"/>'),
    'minus': ('s', '<path d="M5 12h14"/>'),
    'square': ('s', '<rect x="5" y="5" width="14" height="14" rx="1"/>'),
}


def icon(name, size=22, color=None, stroke=1.9, label=None):
    """Inline SVG for an icon in ICONS. color defaults to currentColor. label => accessible name, else decorative."""
    kind, inner = ICONS[name]
    paint = 'fill="currentColor"' if kind == 'f' else (
        f'fill="none" stroke="currentColor" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"')
    acc = f'role="img" aria-label="{label}"' if label else 'aria-hidden="true"'
    st = f'color: {color}; ' if color else ''
    return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" {paint} {acc} style="{st}flex: none">{inner}</svg>'


def sparkle(size=13):
    """The 'added by Second Brain' mark, placed directly after a title."""
    return icon('sparkle', size, T('accent'), label='Added by Second Brain')


def rain_glyph(size=28):
    """Two-tone rain cloud for the weather card (cloud in grey, rain in cyan)."""
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke-width="1.9" stroke-linecap="round" '
            f'stroke-linejoin="round" role="img" aria-label="Rain" style="flex: none"><g stroke="{T("label2")}" fill="{T("fill")}">'
            f'{ICONS["rain-cloud"][1]}</g><g stroke="{T("teal")}">{ICONS["rain-drops"][1]}</g></svg>')


# ---------------------------------------------------------------- avatars
_TINTS = {}


def avatar(d=36):
    """Sarah's (or any photo person's) avatar: warm gradient + person glyph. Mockups never use real photos."""
    g = round(d * 0.78)
    return (f'<span aria-hidden="true" style="width: {d}px; height: {d}px; border-radius: {d / 2:g}px; '
            f'background: linear-gradient(160deg, #F6C9A8, #D9865E); display: flex; align-items: flex-end; justify-content: center; '
            f'overflow: hidden; flex: none"><svg width="{g}" height="{g}" viewBox="0 0 24 24" fill="#FFF6EE" aria-hidden="true">'
            f'<circle cx="12" cy="9.5" r="4.6"/><path d="M3 24c.6-5.4 4.2-8.200 9-8.200s8.400 2.800 9 8.200z"/></svg></span>')


def mono(text, d=36, bg=None):
    """Monogram avatar for people without a photo (Nick 'N', Dr. Lee's office 'DL', Jen 'J', Emma 'E')."""
    bg = bg or _TINTS.get(text, T('monoBg'))
    return (f'<span aria-hidden="true" style="width: {d}px; height: {d}px; border-radius: {d / 2:g}px; background: {bg}; '
            f'color: #FFFFFF; font-size: {round(d * 0.4)}px; font-weight: 600; display: flex; align-items: center; '
            f'justify-content: center; flex: none">{text}</span>')


def group_avatar(d=36):
    """Avatar for a group chat."""
    return (f'<span aria-hidden="true" style="width: {d}px; height: {d}px; border-radius: {d / 2:g}px; background: {T("monoBg")}; '
            f'color: #FFFFFF; display: flex; align-items: center; justify-content: center; flex: none">{icon("group", round(d * 0.6))}</span>')


def badge(n, on='page'):
    """Count badge that sits top-right on an avatar (wrap the avatar and this in a position: relative span)."""
    ring = T('page') if on == 'page' else T('surface')
    fg, bg = (T('page'), T('label'))
    return (f'<span style="position: absolute; top: -3px; right: -3px; min-width: 20px; height: 20px; padding: 0 6px; box-sizing: border-box; '
            f'border-radius: 10px; background: {bg}; color: {fg}; font-size: 11px; font-weight: 700; display: flex; align-items: center; '
            f'justify-content: center; box-shadow: 0 0 0 2px {ring}">{n}</span>')


# ---------------------------------------------------------------- glass controls and the bottom bar
def glassbtn(label, icon_name, size=20, color=None):
    """44px round glass button (toolbar buttons, back button)."""
    sw = 2.4 if icon_name.startswith('chevron') or icon_name == 'x' else 2.0
    col = color or (T('accent') if icon_name == 'ask' else T('label'))
    size = 26 if icon_name == 'ask' else size
    return (f'<button aria-label="{label}" style="width: 44px; height: 44px; border-radius: 22px; padding: 0; {T("glass")}; display: flex; '
            f'align-items: center; justify-content: center; color: {col}">{icon(icon_name, size, stroke=sw)}</button>')


def glassgroup(items):
    """Two or three symbols sharing one glass capsule. items = [(label, icon_name), ...]."""
    inner = ''.join(f'<button aria-label="{l}" style="width: 44px; height: 44px; padding: 0; border: none; background: none; display: flex; '
                    f'align-items: center; justify-content: center; color: {T("label")}">{icon(i, 20, stroke=2.0)}</button>' for l, i in items)
    return f'<span style="height: 44px; border-radius: 22px; padding: 0 4px; {T("glass")}; display: flex; align-items: center">{inner}</span>'


def bar(selected=0, collapsed=False, bottom=36, badge_n=2):
    """The iPhone bottom bar (4 tab icons in a glass pill) + the round Capture button.
    selected: 0 Today, 1 People, 2 Lists, 3 Settings. collapsed=True draws the scrolled state (one icon).
    Place it LAST in the board body. Nothing is drawn behind it: content shows around and through it."""
    tabs = [('Today', 'today', 25), ('People', 'people', 25), ('Lists', 'lists', 23), (f'Settings, {badge_n} need attention', 'gear', 24)]
    plus = (f'<button aria-label="Capture" style="position: absolute; right: 20px; bottom: {bottom}px; width: 56px; height: 56px; '
            f'border-radius: 28px; padding: 0; {T("glass")}; display: flex; align-items: center; justify-content: center; '
            f'color: {T("accent")}">{icon("plus", 26, stroke=2.4)}</button>')
    if collapsed:
        _, ic, s = tabs[selected]
        return (f'<button aria-label="Show all tabs" style="position: absolute; left: 20px; bottom: {bottom}px; width: 56px; height: 56px; '
                f'border-radius: 28px; padding: 0; {T("glass")}; display: flex; align-items: center; justify-content: center; '
                f'color: {T("accent")}">{icon(ic, s)}</button>' + plus)
    out = (f'<nav aria-label="Tabs" style="position: absolute; left: 20px; bottom: {bottom}px; height: 56px; width: 250px; padding: 0 6px; '
           f'border-radius: 28px; {T("glass")}; display: flex; align-items: center; gap: 2px; box-sizing: border-box">')
    for i, (l, ic, s) in enumerate(tabs):
        sel = i == selected
        b = (f'<span style="position: absolute; top: 3px; right: 9px; min-width: 16px; height: 16px; border-radius: 8px; background: {T("red")}; '
             f'color: {T("onRed")}; font-size: 11px; font-weight: 700; display: flex; align-items: center; justify-content: center">{badge_n}</span>'
             if i == 3 and badge_n else '')
        cur = ' aria-current="page"' if sel else ''
        bg = f' background: {T("selPill")};' if sel else ''
        out += (f'<a href="#" aria-label="{l}"{cur} style="position: relative; width: 58px; height: 44px; border-radius: 22px;{bg} display: flex; '
                f'align-items: center; justify-content: center; color: {T("accent") if sel else T("label")}">{icon(ic, s)}{b}</a>')
    return out + '</nav>' + plus


# ---------------------------------------------------------------- screen headers
def header(title, buttons='', top=62):
    """Root-screen header: large title at the left (34px bold), glass buttons at the right, one 44px row at y=62."""
    return (f'<div style="padding: {top}px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: space-between">'
            f'<h1 style="margin: 0; font-size: 34px; line-height: 41px; font-weight: 700; letter-spacing: -0.02em; color: {T("label")}">{title}</h1>'
            f'<span style="display: flex; gap: 12px">{buttons}</span></div>')


def pushed_header(title, more=False, top=62, extra=''):
    """Header of a pushed page: glass back button (and optional glass More) at y=62, then the large title below it."""
    right = glassbtn('More', 'ellipsis') if more else extra
    return (f'<div style="padding: {top}px 16px 0 16px; height: 44px; display: flex; align-items: center; justify-content: space-between">'
            f'{glassbtn("Back", "chevron-left", 22, T("label"))}<span style="display: flex; gap: 12px">{right}</span></div>'
            f'<h1 style="margin: 12px 16px 0 16px; font-size: 34px; line-height: 41px; font-weight: 700; letter-spacing: -0.02em; color: {T("label")}">{title}</h1>')


def section(title, count=None, action=None, top=24, x=32):
    """Section header: 20px semibold, optional grey count beside it, optional blue text action at the right."""
    c = f'<span style="font-size: 15px; font-weight: 400; color: {T("label2")}; font-variant-numeric: tabular-nums">{count}</span>' if count is not None else ''
    a = (f'<a href="#" style="font-size: 15px; font-weight: 500; color: {T("accentText")}; min-height: 44px; display: flex; align-items: center">{action}</a>' if action else '')
    return (f'<div style="margin: {top}px 16px 8px {x}px; min-height: 25px; display: flex; align-items: center; justify-content: space-between">'
            f'<h2 style="margin: 0; display: flex; align-items: baseline; gap: 8px; font-size: 20px; line-height: 25px; font-weight: 600; color: {T("label")}">{title}{c}</h2>{a}</div>')


def search_field(placeholder='Search', top=12):
    """44px capsule search field."""
    return (f'<label style="margin: {top}px 16px 0 16px; height: 44px; border-radius: 22px; background: {T("fill")}; display: flex; align-items: center; '
            f'gap: 8px; padding: 0 14px; box-sizing: border-box; color: {T("label2")}">{icon("search", 18, stroke=2.1)}'
            f'<input type="text" placeholder="{placeholder}" aria-label="{placeholder}" style="flex: 1; border: none; background: none; outline: none; '
            f'font-family: inherit; font-size: 17px; color: {T("label")}"></label>')


# ---------------------------------------------------------------- cards and rows (People, Lists, sheets)
def card(rows, top=0, pad=0, extra_style=''):
    """Opaque card (radius 24) that holds rows. rows: list of row() strings; hairlines are added between them,
    inset to the text edge (64px). Pass a single string for free-form content."""
    if isinstance(rows, str):
        inner = rows
    else:
        sep = f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}; margin: 0 16px 0 64px"></div>'
        inner = sep.join(rows)
    return (f'<div style="margin: {top}px 16px 0 16px; background: {T("surface")}; border-radius: 24px; padding: {pad}px 0; overflow: hidden; {extra_style}">{inner}</div>')


def row(lead, title, meta=None, trailing='', h=56, ours=False, href=True, title_weight=400, done=False, pad_left=16):
    """The one list row: |16| 36px lead |12| title (17px, wraps) + meta (15px grey, wraps) |8| trailing |16|.
    Heights: 56 with a meta line (default), 52 one line with a photo or tile, 44 one line with a ring or no lead.
    Meta order: status · when · list · who (who = a 20px avatar, then the name, always last).
    lead: avatar()/mono()/ring()/icon_tile() or '' ; trailing: capsule()/count_chev()/chev()/''.
    meta may contain status() spans. done=True strikes the title in grey."""
    tstyle = f'color: {T("label2")}; text-decoration: line-through' if done else f'color: {T("label")}'
    m = (f'<span style="display: flex; align-items: center; flex-wrap: wrap; gap: 4px 6px; font-size: 15px; line-height: 20px; color: {T("label2")}">{meta}</span>' if meta else '')
    lead_html = f'<span style="width: 36px; min-height: 36px; display: flex; align-items: center; justify-content: center; flex: none">{lead}</span>' if lead != '' else ''
    tag = 'a href="#"' if href else 'div'
    return (f'<{tag} style="display: flex; align-items: center; gap: 12px; min-height: {h}px; padding: 6px 16px 6px {pad_left}px; box-sizing: border-box; color: {T("label")}">'
            f'{lead_html}<span style="flex: 1; display: flex; flex-direction: column; gap: 2px; min-width: 0">'
            f'<span style="font-size: 17px; line-height: 22px; font-weight: {title_weight}; {tstyle}">{title}{" " + sparkle() if ours else ""}</span>{m}</span>'
            f'<span style="display: flex; align-items: center; gap: 8px; flex: none">{trailing}</span></{tag.split()[0]}>')


def ring(color=None, done=False, size=24, bg=None):
    """Check ring (24px, 2px stroke). color: T('red') late, T('teal') promise, T('orange') waiting, a list colour, or grey.
    done=True fills it with a white check."""
    color = color or T('gray')
    if done:
        return (f'<button aria-label="Mark not done" style="width: {size}px; height: {size}px; border-radius: {size / 2:g}px; border: none; background: {color}; padding: 0; '
                f'display: flex; align-items: center; justify-content: center; color: #FFFFFF">{icon("check", round(size * 0.62), stroke=3)}</button>')
    return (f'<button aria-label="Mark done" style="width: {size}px; height: {size}px; border-radius: {size / 2:g}px; border: 2px solid {color}; '
            f'background: {bg or "transparent"}; padding: 0; box-sizing: border-box"></button>')


def icon_tile(name, color=None, size=30):
    """Rounded-square icon tile (30px, radius 10) for list rows: white glyph on a solid colour, or, with color=None,
    the neutral tile (grey fill, primary glyph). There is no tinted/washed tile."""
    bg, fg = (color, '#FFFFFF') if color else (T('fill2'), T('label'))
    return (f'<span aria-hidden="true" style="width: {size}px; height: {size}px; border-radius: 10px; background: {bg}; color: {fg}; display: flex; '
            f'align-items: center; justify-content: center; flex: none">{icon(name, round(size * 0.58), stroke=2.1)}</span>')


def capsule(label, prominent=False, h=34):
    """One-word capsule button inside a row or card. prominent=True is the single blue button on a screen."""
    bg, fg = (T('accent'), T('onAccent')) if prominent else (T('fill2'), T('label'))
    return (f'<button style="height: {h}px; min-width: 60px; padding: 0 14px; border-radius: {h / 2:g}px; border: none; background: {bg}; color: {fg}; '
            f'font-family: inherit; font-size: 15px; font-weight: 600">{label}</button>')


def chev():
    return icon('chevron-right', 14, T('label3'), stroke=2.6)


def count_chev(text):
    """Trailing '3 ›' or '1 open ›'."""
    return f'<span style="font-size: 15px; color: {T("label2")}; font-variant-numeric: tabular-nums">{text}</span>{chev()}'


def status(text, kind):
    """The one coloured status word in a meta line: status('Overdue', 'late') is red, status('You promised', 'promise') is teal.
    Nothing else in a meta line is coloured ('Waiting on Sarah' and 'Earlier today' are plain grey)."""
    c = {'late': T('redText'), 'promise': T('tealText')}[kind]
    return f'<span style="color: {c}">{text}</span>'


def label_row(text, second=None, color=None, first=False, right=''):
    """A slim group label inside a card (36px): 'Monday' + grey 'Dec 28'. A hairline sits above it unless first=True."""
    line = '' if first else f'<div aria-hidden="true" style="height: 1px; background: {T("sep")}"></div>'
    s = f'<span style="font-weight: 400; color: {T("label2")}"> {second}</span>' if second else ''
    return (f'{line}<div style="min-height: 36px; padding: 0 16px; display: flex; align-items: center; justify-content: space-between; font-size: 15px; '
            f'font-weight: 600; color: {color or T("label")}"><span>{text}{s}</span>{right}</div>')


def fold_row(text):
    """'Show All 5' row at the end of a card (44px, blue)."""
    return (f'<a href="#" style="min-height: 44px; padding: 0 16px; display: flex; align-items: center; gap: 12px; font-size: 15px; font-weight: 500; color: {T("accentText")}">'
            f'<span style="width: 36px; display: flex; justify-content: center">{icon("chevron-down", 14, stroke=2.6)}</span>{text}</a>')


def tile(icon_name, color, count, name, status_html='', w=None):
    """Smart-list tile (Lists home): icon circle + count on the first line, name + status on the second."""
    return (f'<a href="#" style="background: {T("surface")}; border-radius: 24px; padding: 12px; min-height: 80px; box-sizing: border-box; display: flex; '
            f'flex-direction: column; justify-content: space-between; gap: 6px; color: {T("label")}">'
            f'<span style="display: flex; align-items: center; justify-content: space-between"><span aria-hidden="true" style="width: 30px; height: 30px; '
            f'border-radius: 15px; background: {color}; color: #FFFFFF; display: flex; align-items: center; justify-content: center">{icon(icon_name, 17, stroke=2.1)}</span>'
            f'<span style="font-size: 28px; line-height: 34px; font-weight: 700; font-variant-numeric: tabular-nums">{count}</span></span>'
            f'<span style="display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 2px 8px"><span style="font-size: 15px; '
            f'line-height: 20px; font-weight: 600">{name}</span>{status_html}</span></a>')


def face(avatar_html, name, count=None):
    """A pinned person (People tab): 64px avatar, optional count badge, name below (13px medium, wraps)."""
    b = badge(count) if count else ''
    return (f'<a href="#" style="display: flex; flex-direction: column; align-items: center; gap: 8px; color: {T("label")}">'
            f'<span style="position: relative; display: flex">{avatar_html}{b}</span>'
            f'<span style="font-size: 13px; line-height: 18px; font-weight: 500; text-align: center">{name}</span></a>')


def chip(text, color, ours=False):
    """All-day / tag chip: 7px dot in the calendar colour on its wash."""
    return (f'<a href="#" style="display: flex; align-items: center; gap: 6px; font-size: 13px; line-height: 18px; font-weight: 500; padding: 4px 10px; '
            f'border-radius: 13px; background: {wash(color)}; color: {T("label")}"><span style="width: 7px; height: 7px; border-radius: 4px; background: {color}; flex: none"></span>'
            f'{text}{" " + sparkle(11) if ours else ""}</a>')


# ---------------------------------------------------------------- Today: week strip, cards, timeline
def weekstrip(selected=6, today=6, top=12, dots=(5, 6)):
    """Week strip Sun 20 … Sat 26 (56px tall). The selected day is a 34px black disc with a white number
    (white disc, black number in Dark). Today, when another day is selected, has a red number. dots: indexes with a dot."""
    days = [('SUN', 20), ('MON', 21), ('TUE', 22), ('WED', 23), ('THU', 24), ('FRI', 25), ('SAT', 26)]
    out = f'<div style="margin: {top}px 16px 0 16px; height: 56px; display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); text-align: center">'
    for i, (d, n) in enumerate(days):
        if i == selected:
            num = (f'<span style="width: 34px; height: 34px; border-radius: 17px; background: {T("label")}; color: {T("page")}; font-size: 17px; font-weight: 600; '
                   f'display: flex; align-items: center; justify-content: center">{n}</span>')
        else:
            col = T('redText') if i == today else T('label'); wt = 600 if i == today else 500
            num = f'<span style="width: 34px; height: 34px; font-size: 17px; font-weight: {wt}; color: {col}; display: flex; align-items: center; justify-content: center">{n}</span>'
        out += (f'<a href="#" aria-label="{d} {n}" style="display: flex; flex-direction: column; align-items: center; color: {T("label")}">'
                f'<span style="font-size: 11px; line-height: 13px; font-weight: 600; color: {T("label2")}">{d}</span><span style="height: 3px"></span>{num}'
                f'<span style="height: 2px"></span><span style="width: 4px; height: 4px; border-radius: 2px; background: {T("label2") if i in dots else "transparent"}"></span></a>')
    return out + '</div>'


def count_badge(n, tone='orange'):
    """Small count capsule (20px): tone 'orange' (to review: black digits on orange), 'neutral' (grey), 'red'."""
    bg, fg = {'orange': (T('orange'), '#000000'), 'neutral': (T('fill2'), T('label2')), 'red': (T('red'), T('onRed'))}[tone]
    return (f'<span style="min-width: 20px; height: 20px; padding: 0 6px; box-sizing: border-box; border-radius: 10px; background: {bg}; color: {fg}; font-size: 11px; '
            f'font-weight: 700; display: flex; align-items: center; justify-content: center; font-variant-numeric: tabular-nums; flex: none">{n}</span>')


def banner_card(lead, title, second=None, trailing='', buttons='', top=12, outline=False, label=None):
    """Today's banner card (review, weather, plan, learned): |16| 36px lead |12| title 15 semibold + second line 13 grey | trailing |16|,
    optional row of buttons underneath. outline=True draws the review card's thin orange outline (only that card has one)."""
    o = ' box-shadow: inset 0 0 0 1.5px rgba(255,149,0,0.8);' if outline else ''
    sec = f'<span style="font-size: 13px; line-height: 18px; color: {T("label2")}">{second}</span>' if second else ''
    btn = f'<div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px">{buttons}</div>' if buttons else ''
    aria = f' aria-label="{label}"' if label else ''
    return (f'<div{aria} style="margin: {top}px 16px 0 16px; background: {T("surface")}; border-radius: 24px; padding: 12px 16px; box-sizing: border-box;{o} '
            f'display: flex; flex-direction: column; gap: 10px; color: {T("label")}"><div style="display: flex; align-items: center; gap: 12px">'
            f'<span style="width: 36px; height: 36px; display: flex; align-items: center; justify-content: center; flex: none">{lead}</span>'
            f'<span style="flex: 1; display: flex; flex-direction: column; gap: 2px; min-width: 0"><span style="font-size: 15px; line-height: 20px; font-weight: 600">{title}</span>{sec}</span>'
            f'<span style="display: flex; align-items: center; gap: 8px; flex: none">{trailing}</span></div>{btn}</div>')


def review_card(title='Call the plumber about the sink', second='Sarah: “maybe get the plumber to look at the sink”', count=2, top=12):
    """Today's review card: avatar, the proposal's title whole, the sender's words whole (wrapping), orange count, chevron."""
    return banner_card(avatar(36), title, second, (count_badge(count) if count and count > 1 else '') + chev(), top=top, outline=True,
                       label=f'To review, {count}. {title}.')


def weather_card(top=12):
    """Today's weather suggestion card with its sentence and two equal capsule buttons."""
    title = 'Move <strong style="font-weight: 700">Mow the lawn</strong> to tomorrow?'
    card_html = banner_card(rain_glyph(26), title, 'Rain 70% Monday · Tomorrow dry, 61°', buttons=capsule('Move It', prominent=True) + capsule('Keep'), top=top)
    return card_html.replace('font-weight: 600">Move <strong', 'font-weight: 400">Move <strong', 1)


# Timeline grid (402pt phone): time labels right-aligned to x=62; the rail (rings, capsules, now dot, spine) is centred
# on x=80 in a 36px slot (62–98); blocks start at x=98; every title starts at x=110; right margin 16.
TL_ROW = "display: grid; grid-template-columns: 62px 36px minmax(0, 1fr); padding-right: 16px"


def timeline(rows, top=12, spine_top=50, spine_bottom=-200):
    """Wrap timeline rows; draws the 2px spine at x=80 from spine_top (px below the wrapper's top) down past the bottom edge.
    The spine sits BEHIND the rows, so rings, capsules and the now dot cover it."""
    return (f'<div style="position: relative; isolation: isolate; margin-top: {top}px">'
            f'<div aria-hidden="true" style="position: absolute; z-index: 0; left: 79px; top: {spine_top}px; bottom: {spine_bottom}px; width: 2px; background: {T("spine")}"></div>'
            f'<div style="position: relative; z-index: 1; display: flex; flex-direction: column">{"".join(rows)}</div></div>')


def tl_time(t, ampm=None, top=0, primary=False):
    """A time or a word in the gutter: tl_time('4:00', 'PM') or tl_time('Due now'). primary=True for what is still ahead."""
    a = f'<span style="font-size: 11px"> {ampm}</span>' if ampm else ''
    return (f'<span style="font-size: 12px; line-height: 16px; font-weight: 500; color: {T("label") if primary else T("label2")}; text-align: right; padding-top: {top}px; '
            f'font-variant-numeric: tabular-nums">{t}{a}</span>')


def tl_allday(chips):
    """All-day row: 'All day' in the gutter, chips wrapping from x=98."""
    return (f'<div style="{TL_ROW}; min-height: 28px; align-items: center">{tl_time("All day")}<span></span>'
            f'<span style="display: flex; flex-wrap: wrap; gap: 8px">{"".join(chips)}</span></div>')


def tl_behind(title, time, color, done_todo=False):
    """One-line row (44px) for what is already behind you: an ended event = small quiet capsule on the rail;
    a ticked to-do = small filled ring. The title stays in primary colour, regular weight, not struck through."""
    mark = ring(color, done=True, size=20) if done_todo else f'<span style="width: 10px; height: 22px; border-radius: 5px; background: {wash(color, k=0.45)}"></span>'
    return (f'<div style="{TL_ROW}; min-height: 44px; align-items: center">{tl_time(*time)}<span style="display: flex; justify-content: center">{mark}</span>'
            f'<a href="#" style="font-size: 15px; line-height: 20px; padding-left: 12px; color: {T("label")}">{title}</a></div>')


def tl_now(time='2:46'):
    """The red now line (30px): pill, dot with halo, rule. One red."""
    return (f'<div style="{TL_ROW}; height: 30px; align-items: center" role="img" aria-label="Now, {time} PM">'
            f'<span style="display: flex; justify-content: flex-end"><span style="font-size: 12px; line-height: 16px; font-weight: 700; color: {T("onRed")}; background: {T("red")}; '
            f'padding: 3px 7px; border-radius: 11px; font-variant-numeric: tabular-nums">{time}</span></span>'
            f'<span style="display: flex; justify-content: center"><span style="width: 12px; height: 12px; border-radius: 6px; background: {T("red")}; '
            f'box-shadow: 0 0 0 4px {wash(T("red"), k=0.2)}"></span></span><span style="height: 2px; background: {T("red")}; border-radius: 1px"></span></div>')


def tl_todo(title, meta='', color=None, time=None, ours=False, done=False, gutter=None):
    """A to-do on the timeline (56px with meta, 44px without): ring on the rail, title at x=110, grey meta line.
    time=('5:00','PM') puts its due time in the gutter; gutter='Due now' puts that word there (first carried row only).
    Meta order: status · when · list · who, e.g. status('You promised','promise') + ' · ' + who(avatar(20), 'Sarah')."""
    t = tl_time(*time, top=9, primary=True) if time else (tl_time(gutter, top=9) if gutter else '<span></span>')
    m = (f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{meta}</span>' if meta else '')
    tstyle = 'text-decoration: line-through' if done else ''
    return (f'<div style="{TL_ROW}; min-height: {56 if meta else 44}px; align-items: start; padding-top: 4px; box-sizing: border-box">{t}'
            f'<span style="display: flex; justify-content: center; padding-top: 6px">{ring(color, done=done, bg=T("page"))}</span>'
            f'<a href="#" style="display: flex; flex-direction: column; gap: 2px; padding: 6px 0 0 12px; color: {T("label")}">'
            f'<span style="font-size: 17px; line-height: 22px; {tstyle}">{title}{" " + sparkle() if ours else ""}</span>{m}</a></div>')


def who(avatar_html, name):
    """The 'who' part of a meta line: a 20px photo, then the name, kept together. Always the last part."""
    return f'<span style="display: inline-flex; align-items: center; gap: 4px; vertical-align: bottom">{avatar_html}{name}</span>'


def tl_event(title, detail, time, color, ours=False, h=60, extra='', past=False):
    """An event on the timeline: fat 24px capsule on the rail + tinted card from x=98 (radius 14, text inset 12).
    detail reads 'until 5:00 PM · Ms. Lee’s' in primary colour. h = card height (60 up to an hour, +8 per half hour, max 100)."""
    return (f'<div style="{TL_ROW}; min-height: {h + 6}px; align-items: stretch; padding-top: 3px; padding-bottom: 3px; box-sizing: border-box">{tl_time(*time, top=11, primary=True)}'
            f'<span style="display: flex; justify-content: center"><span style="width: 24px; border-radius: 12px; background: {color}"></span></span>'
            f'<a href="#" style="display: flex; flex-direction: column; gap: 2px; justify-content: center; padding: 8px 12px; border-radius: 14px; '
            f'background: {wash(color)}; color: {T("label")}"><span style="font-size: 17px; line-height: 22px; font-weight: 600">{title}{" " + sparkle() if ours else ""}</span>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("eventMeta")}">{detail}</span>{extra}</a></div>')


def tl_fold(text):
    """'Show All 22' / 'Show Earlier' on the timeline: chevron on the rail, label at x=110 in link ink."""
    return (f'<a href="#" style="{TL_ROW}; min-height: 44px; align-items: center; color: {T("accentText")}"><span></span>'
            f'<span style="display: flex; justify-content: center">{icon("chevron-down", 14, stroke=2.6)}</span>'
            f'<span style="padding-left: 12px; font-size: 15px; font-weight: 500">{text}</span></a>')


def tl_line(text):
    """A quiet one-line note at the title edge of the timeline ('The rest of today is yours')."""
    return (f'<div style="{TL_ROW}; min-height: 36px; align-items: center"><span></span><span></span>'
            f'<span style="padding-left: 12px; font-size: 15px; line-height: 20px; color: {T("label2")}">{text}</span></div>')


# ---------------------------------------------------------------- person page, states
def person_header(avatar_html, name, caption, top=12):
    """Top of a person's page: 64px photo, name (28 bold), caption (15 grey), from y=118 on a pushed page."""
    return (f'<div style="margin: {top}px 16px 0 16px; display: flex; align-items: center; gap: 16px">{avatar_html}'
            f'<span style="display: flex; flex-direction: column; gap: 2px"><span style="font-size: 28px; line-height: 34px; font-weight: 700; color: {T("label")}">{name}</span>'
            f'<span style="font-size: 15px; line-height: 20px; color: {T("label2")}">{caption}</span></span></div>')


def action_circles(items, top=16):
    """Row of action circles on a person's page. items = [(word, icon_name, prominent_bool), ...]; 48px circle, 13px word under it.
    Only Message is prominent (accent); the rest are grey with a primary glyph."""
    out = f'<div style="margin: {top}px 16px 0 16px; display: grid; grid-template-columns: repeat({len(items)}, minmax(0, 1fr))">'
    for word, ic, prom in items:
        bg, fg = (T('accent'), '#FFFFFF') if prom else (T('fill'), T('label'))
        out += (f'<a href="#" style="display: flex; flex-direction: column; align-items: center; gap: 4px; color: {T("label")}">'
                f'<span style="width: 48px; height: 48px; border-radius: 24px; background: {bg}; color: {fg if ic != "ask" or prom else T("accent")}; display: flex; '
                f'align-items: center; justify-content: center">{icon(ic, 22, stroke=2.0)}</span><span style="font-size: 13px; line-height: 18px">{word}</span></a>')
    return out + '</div>'


def state_block(icon_name, title, button=None, prominent=True, top=120):
    """Centred empty/error state: 28px grey glyph, 20px semibold title, optional capsule button. No second sentence."""
    b = (f'<span style="margin-top: 12px; display: flex">{capsule(button, prominent=prominent, h=44)}</span>' if button else '')
    return (f'<div style="margin-top: {top}px; display: flex; flex-direction: column; align-items: center; gap: 8px">'
            f'<span style="color: {T("label3")}; display: flex">{icon(icon_name, 30)}</span>'
            f'<span style="font-size: 20px; line-height: 25px; font-weight: 600; color: {T("label")}">{title}</span>{b}</div>')


def offline_row(text='Offline · 2:41 PM', top=12):
    """The offline row (44px), first row of the scroll content: grey 13px text + 'Retry' in link ink."""
    return (f'<div style="margin: {top}px 16px 0 16px; min-height: 44px; display: flex; align-items: center; justify-content: space-between; font-size: 13px; '
            f'font-weight: 500; color: {T("label2")}"><span>{text}</span><a href="#" style="font-size: 15px; font-weight: 500; color: {T("accentText")}">Retry</a></div>')


def big_pair(left='Move', right='Mark Done'):
    """The pinned pair of 50px capsules at the foot of a to-do sheet: left neutral, right prominent."""
    return (f'<div style="margin: 0 16px; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">'
            f'<button style="height: 50px; border-radius: 25px; border: none; background: {T("fill")}; color: {T("label")}; font-family: inherit; font-size: 17px; font-weight: 600">{left}</button>'
            f'<button style="height: 50px; border-radius: 25px; border: none; background: {T("accent")}; color: #FFFFFF; font-family: inherit; font-size: 17px; font-weight: 600">{right}</button></div>')


def swipe_action(word, icon_name, kind='neutral', w=74, h=56):
    """A revealed swipe action tile: kind 'done' (green), 'delete' (red), 'neutral' (grey). White icon over a 13px word."""
    bg = {'done': '#1E7B34', 'delete': '#D70015', 'neutral': '#6C6C70'}[kind]
    return (f'<span style="width: {w}px; min-height: {h}px; background: {bg}; color: #FFFFFF; display: flex; flex-direction: column; align-items: center; justify-content: center; '
            f'gap: 2px; font-size: 13px; font-weight: 500">{icon(icon_name, 20, stroke=2.2)}{word}</span>')


# ---------------------------------------------------------------- sheets, toasts
def sheet(body, title=None, height=437, edit=False, foot=''):
    """A bottom sheet over a dimmed screen (medium detent = 437px on the 874 phone; large = 820). Put it after the screen content
    and INSTEAD of the bar (the bar hides under a sheet). Top bar: optional leading 'Edit', centred 17px semibold title,
    trailing glass close button. foot: HTML pinned at the bottom (e.g. big_pair())."""
    lead = (f'<a href="#" style="font-size: 17px; color: {T("accentText")}; min-width: 44px; min-height: 44px; display: flex; align-items: center">Edit</a>' if edit
            else '<span style="width: 44px"></span>')
    head = (f'<div style="display: flex; align-items: center; justify-content: space-between; padding: 6px 16px 0 16px; min-height: 44px">{lead}'
            f'<h2 style="margin: 0; font-size: 17px; line-height: 22px; font-weight: 600; color: {T("label")}">{title or ""}</h2>{glassbtn("Close", "x", 16)}</div>')
    sheet_bg = T('page') if _T['name'] == 'light' else '#1C1C1E'
    f = f'<div style="position: absolute; left: 0; right: 0; bottom: 34px">{foot}</div>' if foot else ''
    return (f'<div aria-hidden="true" style="position: absolute; inset: 0; background: {T("dim")}"></div>'
            f'<div role="dialog" aria-label="{title or "Sheet"}" style="position: absolute; left: 0; right: 0; bottom: 0; height: {height}px; background: {sheet_bg}; '
            f'border-radius: 34px 34px 0 0; box-shadow: 0 -8px 40px rgba(0,0,0,0.18); display: flex; flex-direction: column; overflow: hidden">'
            f'<div aria-hidden="true" style="width: 36px; height: 5px; border-radius: 3px; background: {T("label3")}; margin: 6px auto 0 auto"></div>{head}{body}{f}</div>')


def toast(text, action='Undo', bottom=100):
    """Glass toast above the bar: 'Done' + Undo."""
    a = f'<a href="#" style="font-weight: 600; color: {T("accentText")}">{action}</a>' if action else ''
    return (f'<div role="status" style="position: absolute; left: 50%; transform: translateX(-50%); bottom: {bottom}px; height: 44px; padding: 0 18px; border-radius: 22px; '
            f'{T("glass")}; display: flex; align-items: center; gap: 14px; font-size: 15px; font-weight: 500; color: {T("label")}">{text}{a}</div>')


# ---------------------------------------------------------------- boards
_SKEL = '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>__TITLE__</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&amp;display=swap" rel="stylesheet">
<style>
body{margin:0}
a{color:#0062CC;text-decoration:none}a:hover{color:#004A99}
</style>
</helmet>
<div style="width: __W__px; height: __H__px; position: relative; overflow: hidden; background: __BG__; font-family: __FONT__; color: __FG__">
__BODY__
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":__W__,"height":__H__}}'>
class Component extends DCLogic {
  renderVals() {
    return {};
  }
}
</script>
</body>
</html>
'''


def board(name, title, body, w=402, h=874, bg=None, font=None, out_dir=None):
    """Write project/<name>.dc.html (root w×h, page colour of the current theme). Returns the path."""
    html = (_SKEL.replace('__TITLE__', title).replace('__W__', str(w)).replace('__H__', str(h))
            .replace('__BG__', bg or T('page')).replace('__FONT__', font or FONT).replace('__FG__', T('label')).replace('__BODY__', body))
    for bad in ('text-overflow', 'white-space: nowrap', '\u2026'):
        if bad in body:
            raise ValueError(f'board {name}: "{bad}" is not allowed (no truncated text, no ellipsis character)')
    path = os.path.join(out_dir or os.path.join(HERE, 'project'), name + '.dc.html')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(html)
    return path


# ---------------------------------------------------------------- iPad (1194 × 834, landscape) and Windows (1280 × 800) shells
def ipad_shell(selected, content, saved=(('Things to remember', 1), ('Places to try', 1)), people=('Sarah',), review=2, sidebar_w=280):
    """iPad landscape frame: glass sidebar (app name, 5 destinations, Saved Lists, People, Ask field, Capture) + content area.
    selected: 'Today' | 'People' | 'Lists' | 'Review' | 'Settings'. content: HTML for the area right of the sidebar
    (it is placed in a div at left = sidebar_w, top 0, right 0, bottom 0; give it your own padding/columns).
    Use with board(name, title, ipad_shell(...), w=1194, h=834). There is no bottom bar on iPad."""
    dest = [('Today', 'today'), ('People', 'people'), ('Lists', 'lists'), ('Review', 'tray'), ('Settings', 'gear')]
    rows = ''
    for name, ic in dest:
        sel = name == selected
        cnt = (f'<span style="font-size: 15px; color: {"#FFFFFF" if sel else T("label2")}">{review}</span>' if name == 'Review' and review else '')
        rows += (f'<a href="#"{" aria-current=\"page\"" if sel else ""} style="height: 44px; border-radius: 22px; padding: 0 14px; display: flex; align-items: center; gap: 12px; '
                 f'font-size: 17px; font-weight: {600 if sel else 400}; background: {T("accent") if sel else "transparent"}; color: {"#FFFFFF" if sel else T("label")}">'
                 f'<span style="color: {"#FFFFFF" if sel else T("accentText")}; display: flex">{icon(ic, 22)}</span><span style="flex: 1">{name}</span>{cnt}</a>')
    def group(title, items):
        if not items:
            return ''
        return (f'<div style="margin-top: 18px; display: flex; flex-direction: column; gap: 2px"><span style="padding: 0 14px 4px 14px; font-size: 12px; font-weight: 600; '
                f'letter-spacing: 0.04em; color: {T("label2")}">{title}</span>{"".join(items)}</div>')
    saved_rows = [(f'<a href="#" style="min-height: 40px; padding: 4px 14px; display: flex; align-items: center; gap: 12px; font-size: 15px; line-height: 20px; color: {T("label")}">'
                   f'<span style="color: {T("accentText")}; display: flex">{icon("bookmark", 18)}</span><span style="flex: 1">{n}</span>'
                   f'<span style="color: {T("label2")}">{c}</span></a>') for n, c in saved]
    people_rows = [(f'<a href="#" style="min-height: 40px; padding: 4px 14px; display: flex; align-items: center; gap: 12px; font-size: 15px; color: {T("label")}">{avatar(24)}<span>{p}</span></a>')
                   for p in people]
    side = (f'<aside aria-label="Sidebar" style="position: absolute; left: 10px; top: 10px; bottom: 10px; width: {sidebar_w - 20}px; border-radius: 26px; {T("glass")}; '
            f'padding: 18px 10px 14px 10px; box-sizing: border-box; display: flex; flex-direction: column">'
            f'<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 8px 14px 12px"><span style="display: flex; align-items: center; gap: 8px; '
            f'font-size: 17px; font-weight: 700; color: {T("label")}"><span style="color: {T("accentText")}; display: flex">{icon("ask", 22)}</span>Second Brain</span>'
            f'<button aria-label="Hide sidebar" style="width: 36px; height: 36px; border: none; background: none; padding: 0; color: {T("label2")}; display: flex; align-items: center; justify-content: center">{icon("sidebar", 20)}</button></div>'
            f'<nav aria-label="Sections" style="display: flex; flex-direction: column; gap: 2px">{rows}</nav>{group("SAVED LISTS", saved_rows)}{group("PEOPLE", people_rows)}'
            f'<span style="flex: 1"></span>'
            f'<label style="height: 40px; border-radius: 20px; background: {T("fill")}; display: flex; align-items: center; gap: 8px; padding: 0 12px; color: {T("label2")}; font-size: 15px">'
            f'<span style="color: {T("accentText")}; display: flex">{icon("ask", 18)}</span><span style="flex: 1">Ask your brain</span><span style="font-size: 13px">⌘K</span></label>'
            f'<button style="margin-top: 8px; height: 44px; border-radius: 22px; border: none; background: {T("accent")}; color: #FFFFFF; font-family: inherit; font-size: 17px; font-weight: 600; '
            f'display: flex; align-items: center; justify-content: center; gap: 8px">{icon("plus", 18, stroke=2.6)}Capture</button></aside>')
    return side + f'<main style="position: absolute; left: {sidebar_w}px; top: 0; right: 0; bottom: 0; overflow: hidden">{content}</main>'


_WIN = dict(
    light=dict(bg='#F3F3F3', pane='#F9F9F9', card='#FFFFFF', stroke='#E5E5E5', text='#1B1B1B', text2='#5C5C5C', text3='#8A8A8A', accent='#0067C0', accentText='#005A9E',
               onAccent='#FFFFFF', hover='#EAEAEA', sel='#E0EEFA', red='#C42B1C', teal='#006F80', orange='#9A5200', green='#0F7B0F', late='#C42B1C'),
    dark=dict(bg='#202020', pane='#272727', card='#2D2D2D', stroke='#3A3A3A', text='#FFFFFF', text2='#C5C5C5', text3='#9A9A9A', accent='#4CC2FF', accentText='#60CDFF',
              onAccent='#00344E', hover='#333333', sel='#16364B', red='#FF99A4', teal='#40C8E0', orange='#FFB340', green='#6CCB5F'),
)
_W = dict(_WIN['light'])


def use_win(theme='light'):
    """Pick the Windows palette (light or dark) for W() and win_shell()."""
    _W.clear(); _W.update(_WIN[theme])


def W(key):
    """A Windows 11 colour of the current Windows palette: bg, pane, card, stroke, text, text2, text3, accent, accentText,
    onAccent, hover, sel, red, teal, orange, green."""
    return _W[key]


def win_shell(selected, content, review=2, nav_w=240):
    """Windows 11 app frame, 1280 × 800: 32px title bar, a 240px navigation pane (Today, People, Lists, Review, Settings, with
    a search box above and 'Capture' below), then the content area from x=240 (give it padding and columns; on People and Lists
    the first 300px is the list column and the detail pane starts at x=540).
    Windows style: cards = W('card') with a 1px W('stroke') border and 8px radius; 14px body text; rows at least 36px; controls 32px tall,
    4px radius; sentence case; round 18px check rings. Use with
    board(name, title, win_shell(...), w=1280, h=800, bg=W('bg'), font=WIN_FONT)."""
    dest = [('Today', 'today'), ('People', 'people'), ('Lists', 'lists'), ('Review', 'tray'), ('Settings', 'gear')]
    rows = ''
    for name, ic in dest:
        sel = name == selected
        cnt = f'<span style="font-size: 12px; color: {W("text2")}">{review}</span>' if name == 'Review' and review else ''
        mark = f'<span aria-hidden="true" style="position: absolute; left: 0; top: 10px; width: 3px; height: 16px; border-radius: 2px; background: {W("accent")}"></span>' if sel else ''
        rows += (f'<a href="#"{" aria-current=\"page\"" if sel else ""} style="position: relative; height: 36px; margin: 0 8px; padding: 0 12px; border-radius: 4px; display: flex; '
                 f'align-items: center; gap: 12px; font-size: 14px; background: {W("hover") if sel else "transparent"}; color: {W("text")}">{mark}'
                 f'<span style="display: flex; color: {W("accentText") if sel else W("text2")}">{icon(ic, 18)}</span><span style="flex: 1">{name}</span>{cnt}</a>')
    glyphs = ''.join(f'<span style="width: 46px; height: 32px; display: flex; align-items: center; justify-content: center; color: {W("text")}">{icon(g, 12, stroke=1.6, label=l)}</span>'
                     for g, l in (('minus', 'Minimize'), ('square', 'Maximize'), ('x', 'Close')))
    return (f'<header style="position: absolute; left: 0; top: 0; right: 0; height: 32px; display: flex; align-items: center; justify-content: space-between; color: {W("text")}">'
            f'<span style="display: flex; align-items: center; gap: 8px; padding-left: 14px; font-size: 12px"><span style="color: {W("accentText")}; display: flex">{icon("ask", 15)}</span>Second Brain</span>'
            f'<span style="display: flex">{glyphs}</span></header>'
            f'<nav aria-label="Sections" style="position: absolute; left: 0; top: 32px; bottom: 0; width: {nav_w}px; padding: 8px 0 12px 0; box-sizing: border-box; display: flex; flex-direction: column; gap: 2px">'
            f'<label style="height: 32px; margin: 0 8px 8px 8px; padding: 0 10px; border-radius: 4px; background: {W("card")}; border: 1px solid {W("stroke")}; border-bottom-color: {W("text3")}; '
            f'display: flex; align-items: center; gap: 8px; font-size: 14px; color: {W("text2")}; box-sizing: border-box">{icon("ask", 15, W("accentText"))}<span style="flex: 1">Ask your brain</span>'
            f'<span style="font-size: 12px">Ctrl+K</span></label>{rows}<span style="flex: 1"></span>'
            f'<button style="height: 32px; margin: 0 8px; border-radius: 4px; border: none; background: {W("accent")}; color: {W("onAccent")}; font-family: inherit; font-size: 14px; font-weight: 600; '
            f'display: flex; align-items: center; justify-content: center; gap: 8px">{icon("plus", 14, stroke=2.4)}Capture</button></nav>'
            f'<main style="position: absolute; left: {nav_w}px; top: 32px; right: 0; bottom: 0; background: {W("pane")}; border-top-left-radius: 8px; border-left: 1px solid {W("stroke")}; '
            f'border-top: 1px solid {W("stroke")}; overflow: hidden; color: {W("text")}; font-size: 14px">{content}</main>')


def widget(body, w=158, h=158, pad=16):
    """A Home Screen widget tile (small 158×158, medium 338×158, large 338×354; radius 24). body is laid out in a flex column."""
    return (f'<div style="width: {w}px; height: {h}px; border-radius: 24px; background: {T("surface")}; color: {T("label")}; padding: {pad}px; box-sizing: border-box; '
            f'display: flex; flex-direction: column; box-shadow: 0 8px 24px rgba(0,0,0,0.18); font-family: {FONT}">{body}</div>')
