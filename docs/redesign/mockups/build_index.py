"""Build project/canvas.json: the saved live index plus a new page 'Redesign v3' with every R3 board that exists on disk."""
import json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
OLD = sys.argv[1]
idx = json.load(open(OLD))
ROWS = [
    ('r3a', 'Start here: the three tabs, redesigned', ['R3TodayA', 'R3PeopleA', 'R3ListsA']),
    ('r3b', 'The same three screens as they are now', ['R3BeforeToday', 'R3BeforePeople', 'R3BeforeLists']),
    ('r3c', 'Bottom bar: content scrolls beneath it, no fade', ['R3BarOpen', 'R3BarCollapsed', 'R3BarEnd', 'R3BarDark']),
    ('r3d', 'Today: Dark Mode, the rest of the day, and what a tap opens', ['R3TodayDark', 'R3TodayEnd', 'R3TodayDuring', 'R3TodayNothing', 'R3TodoSheet', 'R3MoveSheet', 'R3EventSheet']),
    ('r3e', 'People: a fuller household, Option B, Sarah’s page', ['R3PeopleFull', 'R3PeopleB', 'R3PeopleDark', 'R3Person', 'R3PersonScrolled', 'R3Gifts']),
    ('r3f', 'Lists: inside a list, shopping, saved things', ['R3ListsDark', 'R3Upcoming', 'R3ListsSearch', 'R3Household', 'R3HouseholdDark', 'R3Groceries', 'R3GroceriesShop', 'R3Places', 'R3WatchRead', 'R3SavedSheet']),
    ('r3g', 'One to-do everywhere, and every empty or offline state', ['R3OneTodo', 'R3States']),
    ('r3h', 'iPad', ['R3iPadToday', 'R3iPadTodayInspector', 'R3iPadPeople', 'R3iPadLists']),
    ('r3i', 'Windows', ['R3WinToday', 'R3WinPeople', 'R3WinLists']),
    ('r3j', 'Widgets: nothing is ever cut off', ['R3WidgetsToday', 'R3WidgetsList']),
    ('r3k', 'The design language (reference; you can skip this)', ['R3Language']),
]
PAGE = 'r3'
ONLY = set(os.environ.get('ONLY', '').split(',')) - {''}
def info(name):
    p = f'{HERE}/project/{name}.dc.html'
    if not os.path.exists(p) or (ONLY and name not in ONLY):
        return None
    s = open(p).read()
    title = re.search(r'<title>(.*?)</title>', s).group(1)
    pv = json.loads(re.search(r"data-props='([^']*)'", s).group(1))['$preview']
    return title, pv['width'], pv['height']
# drop any earlier R3 entries, then rebuild
for k in [k for k in idx['boards'] if k.startswith('R3')]:
    del idx['boards'][k]
idx['order'] = [k for k in idx['order'] if not k.startswith('R3')]
idx['notes'] = {k: v for k, v in idx['notes'].items() if not k.startswith('r3')}
idx['pages'] = [{'id': 'earlier', 'name': 'Earlier rounds'}, {'id': PAGE, 'name': 'Redesign v3'}]
y = 0
used, missing = [], []
for key, heading, names in ROWS:
    present = [(n, info(n)) for n in names]
    missing += [n for n, i in present if not i]
    present = [(n, i) for n, i in present if i]
    if not present:
        continue
    x = 0; hmax = 0
    for n, (title, w, h) in present:
        idx['boards'][n + '.dc.html'] = {'x': x, 'y': y, 'w': w, 'h': h, 'title': title, 'page': PAGE}
        idx['order'].append(n + '.dc.html'); used.append(n)
        x += w + 80; hmax = max(hmax, h)
    idx['notes'][key] = {'x': 0, 'y': y - 300, 'text': heading, 'kind': 'title1', 'maxW': max(x - 80, 1286), 'page': PAGE}
    y += hmax + 120 + 300
idx['launch'] = {'view': 'canvas', 'page': PAGE}
json.dump(idx, open(f'{HERE}/project/canvas.json', 'w'), indent=2, ensure_ascii=False)
print('boards:', len(used), '| missing:', ' '.join(missing) or 'none')
print(json.dumps([{'as': f'project/{n}.dc.html', 'path': f'{HERE}/project/{n}.dc.html'} for n in used] + [{'as': 'project/canvas.json', 'path': f'{HERE}/project/canvas.json'}]))
