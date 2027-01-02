# Overhaul v4: hierarchy, grid, type, hero, glass, light

Approved from the "Overhaul v4" page of the design canvas (light strength: Balanced; Today's cards: a stack
on iPhone). Where this file and `design-language.md` differ, this one wins.

## 1. Visual hierarchy

Every screen leads with one thing: a small label in capitals, the screen's name at 48 pt, and at most one
bright panel (`FocusPanel`, `cardSurface(focus: true)`).

| Screen | Label | Bright panel |
|---|---|---|
| Today | Sunday, December 27 | what is next (`TodayNextPanel`): Next · in 1 h 14 min / Now · until 5:00 PM / First · 3:30 PM / Nothing else today |
| People | 2 need you | the first thing you owe somebody, with the one filled button |
| Lists | 6 due today | the Today tile, its count at 48 pt |
| A list | 5 to get · 2 in cart | none; the add field is clear glass |
| A person | Wife · Talked 21 min ago | none; one filled button (Message, else Call, else Ask) and round glass ones |
| Settings | none | To Review, when something waits |

One filled accent button per screen or sheet. Red is only now and overdue; teal only "You promised"; orange
only waiting and to review.

## 2. The 8 pt grid

`Space`: 2 (title to meta), 4, 8, 16, 16, 24, 32. `Radius`: card 24, inner 16, chip 8, sheet 32.
`Size`: lead 40, tile 32, round control 48, row 48 / 56 / 64, label row 40, button 32 / 48, field 48,
badge 24, focus panel 96. Today's rail: 72 pt time column, 32 pt slot, titles at 112.

The system's own bar buttons keep Apple's 44 pt.

## 3. The seven text sizes (`Typo`)

| Step | iOS | Windows |
|---|---|---|
| Display | 48 bold (`displayType()`) | 40 |
| Title | 32 bold (`titleType()`) | 28 |
| Headline | 22 semibold (`.title2`) | 20 |
| Body | 17 | 14 |
| Callout | 15 (`.subheadline`) | 14 |
| Caption | 13 (`.footnote`) | 12 |
| Micro | 11 semibold capitals (`microType()`) | 11 |

`.caption` (12), `.callout` (16), `.title3` (20), `.title` (28) and `.largeTitle` (34) are not used.

## 4. The hero

The hero is the first thing in the page's own scroll content, so it scrolls away; the light behind it does
not. The navigation bar is inline and empty until the hero has gone (`heroGone`), then it carries the name
(`HeroBarTitle`; on Today with "Next: Piano lesson, 4:00 PM" under it).

A person's hero has their photo behind it edge to edge, blurred (`HeroBackdrop`): contact photos are 256 px.

## 5. Layered glass

| Layer | What | iOS | Windows |
|---|---|---|---|
| 0 | Ambient light | `AmbientLight` | `Ambient` |
| 1 | Content | `Tone.surface`: white 62 % (light), 9 % (dark) | `Theme.card` |
| 1+ | Focus | `Tone.focus`: white 90 % / 16 %, lifted | `Card { bright: true }` |
| 2 | Controls | the system's Liquid Glass (`glassEffect`) | Fluent controls |
| 3 | Sheets | `sheetGround()`: thick material under a wash of the page colour | `Theme.solid` |

With Reduce Transparency or Increase Contrast every layer is solid and the light is off.

## 6. Ambient light (`AmbientKind`, shared with the widgets)

Two soft glows and one bright spot over the top 560 pt, falling into the page colour. Today: morning from 5,
day from 8, golden hour from 4 PM, night from 7 PM; rain while the sun is up on a wet day (rain likely, or
rain, snow or a storm now). People: warm. Lists: the day's blue. Settings: neutral. A list: its colour. A
person: the colour of their photo, else slate. No purple: night is navy.

The light does not animate by itself; it changes when the hour or the weather does.
