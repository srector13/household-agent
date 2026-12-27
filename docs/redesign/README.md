# Redesign v3: Today, People, Lists

Design work for the redesign of the three main sections. **Nothing here is built yet**: it waits for sign-off on the mockups.

- Write-up and the decisions to sign off: the Claude doc "Second Brain redesign: Today, People, Lists".
- Mockups: the "Redesign v3" page of the "Second Brain redesign mockups" design canvas.

## specs/

| File | What it is |
|---|---|
| `final-today.md`, `final-people.md`, `final-lists.md` | The final spec for each section: iPhone, iPad, Windows, widgets, states, strings, build notes, critique log |
| `design-language.md` | The one design language the three specs share. Where it disagrees with a section spec (section 6, "Amendments"), it wins |
| `audit-*.md` | The audit of the current screens and the shared design system that the redesign answers |
| `research.md` | Platform and pattern research (iOS 26/27 guidance, comparable apps) |

Every size in the specs is a design figure, not a measurement, and the iOS 26/27 API names in them have not been compiled.

## mockups/

The kit that draws the mockup boards, so a board can be changed and redrawn.

- `kit.py`: the shared components (bottom bar, rows, cards, timeline, sheets, iPad and Windows frames) in light and dark.
- `boards/*.py`: one script per group of boards. Each writes `mockups/project/<Name>.dc.html`.
- `render_dc.js`: a plain local preview of one board (needs Node with Playwright): `node render_dc.js project/R3TodayA.dc.html preview/R3TodayA.png 2`.
- `build_index.py`: rebuilds the canvas index (`project/canvas.json`) from the saved live index before the boards are sent to the canvas.

```
cd docs/redesign/mockups
python3 boards/today_a.py
node render_dc.js project/R3TodayA.dc.html preview/R3TodayA.png 2
```

`project/` and `preview/` are generated and not kept in the repo.
