# Platform and pattern research for the Today / People / Lists redesign

Written 2026-12-27. Web access worked in this session. Each claim carries a provenance tag:

- **[V]** read in this session from the cited primary page (Apple HIG and developer docs were fetched as raw Markdown/JSON, WWDC transcripts were pulled from the session pages, Microsoft Learn pages were fetched directly).
- **[S]** from a web-search summary of the cited page; I did not open the page itself.
- **[M]** from memory of the product, not re-checked today. Treat as a lead to confirm against the live app before it drives a mockup.

Where the owner's taste conflicts with a vendor guideline I say so instead of smoothing it over (see 1.12).

---

## 0. What the current app looks like (from the CI screenshots, not from code)

Looked at `shots84/02-today.png`, `08-people.png`, `11-lists.png`, `53-bar-back-after-scrolling-up.png` (1206x2622 px, 3x, so 402x874 pt).

- **Bottom bar.** A glass capsule holding 4 icons with no text labels (timeline, two people, 2x2 grid, gear with a red "2" badge) and a separate round glass "+" button at the right. Measured: the capsule is about 56 pt tall, its top edge about 90 pt above the bottom of the screen, its bottom edge about 34 pt above the bottom (it sits on the home-indicator safe area).
- **There is a fade today.** On all three tabs the last visible row is washed out toward white for roughly 40 pt above the bar ("Call back Dr. Lee's office / Earlier today · Dr. Lee's office" on Today, the "Nick" row on People, the "Saved" header on Lists). This is the fade the owner wants gone.
- **Truncated strings that are visible right now:** `Add "Call the plumber about…`, `Sarah: "maybe get the plumber to l…` (review card, Today); `brother-in-law (Sarah's brother) · men…` (People, Also Mentioned).
- **Today.** Large title "Today" on the same line as two separate round glass buttons; a grey subtitle "Saturday, December 26 · 16 added"; a 7-day strip (SUN 20 … SAT 26) where the selected day is a solid black rounded rectangle about 51x59 pt, much heavier than anything else on screen; an orange-outlined review card with a "2" badge; a weather card ("Rain 70% Monday / Move **Mow the lawn** to tomorrow? / Dry, 61°") with a blue filled "Move It" and grey "Keep"; an "All day · Emma's picture day" chip; then the rail: a past event ("Coffee with Jen", 11:32 AM–12:17 PM · Blue Door Cafe) rendered very pale, a red now line with a red "2:46" capsule, then four to-do rows with open rings. The "11:32" time label is light grey on the light grey page and is hard to read. Three of four meta lines are entirely red ("Overdue · Yesterday · Household", "Earlier today · Sarah", "Earlier today · Dr. Lee's office"), one is teal ("You promised · Sarah").
- **People.** The toolbar button sits on its own row and the large title starts about 55 pt lower than on Today. Section headers mix capitalisation: "Needs Attention", "Family", "Group chats", "Also Mentioned". The Family section holds one 94 pt avatar and is otherwise empty space.
- **Lists.** About 100 pt of blank space above the "Lists" title (no toolbar items). A 2x2 grid of smart tiles (Today 6, Upcoming 4, Waiting On 1, Someday 6) in the Apple Reminders arrangement, then "Your Lists" (Groceries 3, Household 12 "8 from messages", Work 1, "⌛ Waiting on" 1). "Waiting On" appears twice: once as a tile and once as a list whose title carries an hourglass emoji.
- **Widget empty state** (code, `ios/SecondBrainWidgets/TodayWidget.swift:498-499`): `Text("NOTHING ELSE")` over `Text("The rest of today is yours").font(.headline).lineLimit(2)`. It is the one string in that view with no shorter form to fall back to, which is why it ends in "…" when the box is narrow.

---

## 1. Apple design direction, iOS 26 and iOS 27

### 1.1 Liquid Glass: what gets it and what must not

Source: HIG Materials, https://developer.apple.com/design/human-interface-guidelines/materials (change log: "September 9, 2025 Updated guidance for Liquid Glass") **[V]**

- "Liquid Glass forms a distinct functional layer for controls and navigation elements — like tab bars and sidebars — that floats above the content layer."
- "**Don't use Liquid Glass in the content layer.** … including it in the content layer can result in unnecessary complexity and a confusing visual hierarchy. Instead, use standard materials for elements in the content layer, such as app backgrounds." The stated exception is a control "with a transient interactive element like sliders and toggles".
- "**Use Liquid Glass effects sparingly.** … If you apply Liquid Glass effects to a custom control, do so sparingly. … Limit these effects to the most important functional elements in your app."
- "**Only use clear Liquid Glass for components that appear over visually rich backgrounds.**" The regular variant "blurs and adjusts the luminosity of background content to maintain legibility of text and other foreground elements"; clear is for "components that float above media backgrounds" and may need "a dark dimming layer of 35% opacity".
- For the content layer, iOS still has four standard materials (ultra-thin, thin, regular, thick) and vibrant label colours; "avoid using quaternary on top of the thin and ultraThin materials, because the contrast is too low."

Source: WWDC25 session 219 "Meet Liquid Glass", https://developer.apple.com/videos/play/wwdc2025/219/ **[V, transcript]**

- "Consider this tableview: making it Liquid Glass would make it compete with other elements and muddy the hierarchy. So keep it in the content layer instead".
- "always avoid glass on glass … When placing elements on top of Liquid Glass, avoid applying the material to both layers. Instead, use fills, transparency, and vibrancy for the top elements".
- Regular and Clear "should never be mixed".
- "Avoid tinting all your elements. When every element is tinted, nothing stands out … If you want to imbue color into your app, do it in the content layer instead."

Source: Adopting Liquid Glass, https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass **[V]**

- "Reduce your use of custom backgrounds in controls and navigation elements."
- "Check for crowding or overlapping of controls. Prefer to use standard spacing metrics instead of overriding them, and avoid overcrowding or layering Liquid Glass elements on top of each other."
- "Combine custom Liquid Glass effects to improve rendering performance … using a `GlassEffectContainer`".
- "Leverage new button styles. Instead of creating buttons with custom Liquid Glass effects" use `.glass` / `.glassProminent`.

### 1.2 Colour and tint on glass

Source: HIG Color, "Liquid Glass color", https://developer.apple.com/design/human-interface-guidelines/color#Liquid-Glass-color (change log: December 16, 2025) **[V]**

- "By default, Liquid Glass has no inherent color, and instead takes on colors from the content directly behind it."
- "**Apply color sparingly to the Liquid Glass material, and to symbols or text on the material.** If you apply color, reserve it for elements that truly benefit from emphasis, such as status indicators or primary actions. To emphasize primary actions, apply color to the background rather than to symbols or text. … Refrain from adding color to the background of multiple controls."
- "prefer a monochromatic appearance for toolbars and tab bars, or choose an accent color with sufficient visual differentiation."
- "Although colorful content might intermittently scroll underneath controls, make sure its default or resting state — like the top of a screen of scrollable content — maintains clear legibility."
- General: "Avoid using the same color to mean different things." and "Avoid relying solely on color to differentiate between objects, indicate interactivity, or communicate essential information."
- "Even if your app ships in a single appearance mode, provide both light and dark colors to support Liquid Glass adaptivity".
- iOS backgrounds: use the grouped set (`systemGroupedBackground`, `secondarySystemGroupedBackground`, `tertiarySystemGroupedBackground`) "when you have a grouped table view"; primary for the view, secondary for groups inside it, tertiary for groups inside those.

Source: HIG Buttons, https://developer.apple.com/design/human-interface-guidelines/buttons **[V]**

- "Keep the number of prominent buttons to one or two per view."
- "Use style — not size — to visually distinguish the preferred choice among multiple options."

### 1.3 Tab bars

Source: HIG Tab bars, https://developer.apple.com/design/human-interface-guidelines/tab-bars (change log: "June 8, 2026 Updated terminology and art"; December 16, 2025 Liquid Glass update) **[V]**

- "**Use a tab bar to support navigation, not to provide actions.** … If you need to provide controls that act on elements in the current view, use a toolbar instead."
- "Make sure the tab bar is visible when people navigate to different sections of your app."
- "**Include tab labels to help with navigation.** … Use single words whenever possible." "Prefer filled symbols or icons for consistency with the platform."
- "**Use a badge to indicate that critical information is available.** … Reserve badges for critical information so you don't dilute their impact and meaning."
- iOS: "A tab bar floats above content at the bottom of the screen. Its items rest on a Liquid Glass background that allows content beneath to peek through."
- Minimise: "For tab bars with an attached accessory, like the MiniPlayer in Music, you can choose to minimize the tab bar and move the accessory inline with it when a person scrolls down. A person can exit the minimized state by tapping a tab or scrolling to the top of the view."
- "A tab bar can include a dedicated search tab at the trailing end."
- iPadOS: "The system displays a tab bar near the top of the screen. You can choose to have the tab bar appear as a fixed element, or with a button that converts it to a sidebar." "Prefer a tab bar for navigation."

Source: Adopting Liquid Glass (same URL as above) **[V]**: "Tab bars can help elevate the underlying content by receding when a person scrolls up or down. You can opt into this behavior … The tab bar expands when a person scrolls in the opposite direction." Code shown: `.tabBarMinimizeBehavior(.onScrollDown)`.

Source: WWDC25 session 356 "Get to know the new design system", https://developer.apple.com/videos/play/wwdc2025/356/ **[V, transcript]**: accessory views are for persistent features, "like media playback controls that stay visible across your app. Avoid placing screen-specific actions here—a checkout button, for example, belongs with the content it supports."

**Search tab role.** HIG Search fields, https://developer.apple.com/design/human-interface-guidelines/search-fields (change log: "June 8, 2026 Updated terminology and refined guidance for search as a tab in iOS") **[V]**: two styles. "Standard tab" opens a landing page; "**Button appearance.** This style displays the search tab as a separate button and allows people to start searching immediately." Also: "Place search at the bottom if there's room", and "Place search as an inline field when its position alongside the content it searches strengthens that relationship", with "consider pinning it to the top toolbar when scrolling."

**New in iOS 27: a separate trailing tab.** `TabRole.prominent`, https://developer.apple.com/documentation/swiftui/tabrole/prominent, iOS 27.0+ **[V]**: "A tab role that provides prominent visual treatment to one of the tabs in supported tab bars. Only one tab can receive the prominent treatment. When there are no tabs with an explicit `.prominent` role, then a `.search` role tab may receive the prominent visual treatment by default." SwiftUI updates, June 2026 **[V]**: "Set the prominent role on a tab to place the tab in a separate, trailing position of the tab bar." WWDC26 session 269 **[V, transcript]**: "The shopping cart tab is displayed on the bottom trailing edge of the screen, distinguishing it from the other tabs".

What this means for the custom bar. The shape Second Brain built by hand (a capsule of tabs plus a detached round button) is now a system shape on iOS 27. But the system version is a *tab* (Apple's example is a cart you navigate to), and the HIG still says tab bars are not for actions. So "+" stays a button that is outside the tab group, which is what the app does. Two things the custom bar gives up against the HIG and should be compensated for: no text labels (give every icon an accessibility label and Large Content Viewer text), and the "2" on the gear (keep it only if it means something broken, per "reserve badges for critical information").

### 1.4 Scroll edge effects, and content running under bars

Source: HIG Scroll views, "Scroll edge effects", https://developer.apple.com/design/human-interface-guidelines/scroll-views (change log: "June 8, 2026 Updated guidance for scroll edge effects") **[V]**

- "a *scroll edge effect* provides a visual separation between certain interface elements, such as toolbars, and the scrolling content area behind them."
- "**Prefer the automatic scroll edge effect style.** … This style provides a more opaque visual separation for top toolbars that contain a large number of controls, text that appears outside of Liquid Glass controls, and pinned table headers."
- "**Only use a scroll edge effect when a scroll view is behind floating interface elements.** Scroll edge effects aren't decorative. They don't block or darken like overlays; they exist to ensure controls stay visually distinct."
- "**Apply one scroll edge effect per view.** In split view layouts on iPad and Mac, each pane can have its own scroll edge effect; in this case, keep them consistent in height to maintain alignment."

Source: HIG Layout, https://developer.apple.com/design/human-interface-guidelines/layout (change log: "September 9, 2026 Updated guidance to reflect current best practices") **[V]**

- "**Differentiate controls from content.** … Instead of applying a solid or semi-opaque background color beneath controls, use a scroll edge effect to visually elevate controls above content. … For full-screen background content, be sure to extend it underneath sidebars, toolbars, and tab bars to fit the entire screen or window."

Source: HIG Toolbars, https://developer.apple.com/design/human-interface-guidelines/toolbars **[V]**: "Reduce the use of toolbar backgrounds and tinted controls. … use the content layer to inform the color and appearance of the toolbar, and use a `ScrollEdgeEffectStyle` when necessary to distinguish the toolbar area from the content area."

APIs **[V]**:

| API | Availability | What it does |
|---|---|---|
| `scrollEdgeEffectStyle(_:for:)` with `.automatic`, `.soft`, `.hard` | iOS 26.0 | "The hard style provides a more opaque, clearly defined linear boundary, and the soft style provides a subtle blurred transition" |
| `scrollEdgeEffectHidden(_:for:)` | iOS 26.0 | "Hides any scroll edge effects for scroll views within this hierarchy", per edge |
| `safeAreaBar(edge:alignment:spacing:content:)` | iOS 26.0 | Like `safeAreaInset`, and "Additionally, it extends the edge effect of any scroll views affected by the inset safe area." |
| `safeAreaInset(edge:…)` | iOS 15 | Insets content, adds **no** edge effect |
| `contentMargins(_:_:for:)` with `.scrollContent` / `.scrollIndicators` | iOS 17.0 | Insets scroll content and indicators separately |
| `backgroundExtensionEffect()` | iOS 26.0 | Mirrors and blurs a view under a sidebar or inspector; "Apply this modifier with discretion." |

Reading this against the owner's request ("scroll beneath the bar, no fade or solid block, just enough padding"):

1. Apple's own position is that content *should* run under the bar and that solid blocks behind controls are wrong. The owner and the HIG agree there.
2. The fade is the scroll edge effect (or a hand-made mask doing the same job). Apple says it is "not decorative" and is needed most for "text that appears outside of Liquid Glass controls". The bottom bar has no such text: every glyph sits inside regular-variant glass, which already "blurs and adjusts the luminosity of background content to maintain legibility". So turning the bottom effect off with `scrollEdgeEffectHidden(true, for: .bottom)` is a supported choice with a small legibility cost, not a hack. It does mean the bar must stay regular glass (never clear), and the top edge should keep its automatic effect because the top has a large title and toolbar buttons.
3. The padding is a content margin, not a view: reserve the bar's height plus a gap so the last row can rest above the bar, and reserve the same amount whether the bar is expanded or collapsed so content does not jump when it morphs.

### 1.5 Toolbars and grouped glass buttons

Source: HIG Toolbars (URL above; change log June 9, 2025 "Added guidance for grouping bar items", December 16, 2025 Liquid Glass) **[V]**

- "Choose items deliberately to avoid overcrowding."
- "**Prefer system-provided symbols without borders.** … Borders (like outlined circle symbols) aren't necessary because the section provides a visible container".
- "**Use the `.prominent` style for key actions such as Done or Submit.** This separates and tints the action so there's a clear focal point. Only specify one primary action, and put it on the trailing side of the toolbar."
- "**Minimize the number of groups.** … In general, aim for a maximum of three."
- "**Keep actions with text labels separate.**"
- "**Write a concise title.** … keep the title under 15 characters long".
- iOS: "**Use a large title to help people stay oriented as they navigate and scroll.** By default, a large title transitions to a standard title as people begin scrolling the content, and transitions back to large when people scroll to the top".
- "Prefer using standard components in a toolbar. By default, standard buttons, text fields, headers, and footers have corner radii that are concentric with bar corners."

Source: Adopting Liquid Glass **[V]**: "Group items that perform similar actions or affect the same part of the interface"; "don't mix text and icons across items that share a background"; "Provide an accessibility label for every icon."; use `ToolbarSpacer(.fixed)` to split a shared background.

APIs **[V]**: `ToolbarSpacer` (iOS 26.0); `ToolbarItemPlacement.largeSubtitle` (iOS 26.0, "A placement for items in the navigation bar's large title subtitle area"); `navigationSubtitle(_:)` (iOS 26.0); `GlassEffectContainer`, `glassEffect(_:in:)`, `glassEffectID`, `glassEffectUnion`, `Glass.regular/.clear/.identity`, `.tint(_:)`, `.interactive(_:)` (all iOS 26.0); `.buttonStyle(.glass)` / `.glassProminent` (iOS 26.0).

### 1.6 Sheets

Source: HIG Sheets, https://developer.apple.com/design/human-interface-guidelines/sheets (change log: "March 24, 2026 Updated guidance for button placement") **[V]**

- "Display only one sheet at a time from the main interface."
- "In an iPhone app, consider supporting the medium detent to allow progressive disclosure of the sheet's content."
- "Include a grabber in a resizable sheet." "Support swiping to dismiss a sheet."
- "Provide an alternative to the Done button. If you provide a Done button, always pair it with a Cancel button". For a single-view sheet "the Cancel button belongs on the leading edge of the top toolbar. When present, the Done button belongs on the trailing edge."
- iPad: "Prefer using the page or form sheet presentation styles".

Source: Adopting Liquid Glass **[V]**: "Sheets feature an increased corner radius, and half sheets are inset from the edge of the display to allow content to peek through from beneath them. When a half sheet expands to full height, it transitions to a more opaque appearance". "Audit the backgrounds of sheets and popovers … remove those custom background views". Action sheets now originate "from the element that initiates the action"; set the source.

### 1.7 Lists, section headers, swipe actions

Source: Adopting Liquid Glass, "Organization and layout" **[V]**

- "organizational components like lists, tables, and forms have a larger row height and padding. Sections have an increased corner radius to match the curvature of controls across the system."
- "**Check capitalization in section headers.** Lists, tables, and forms optimize for legibility by adopting title-style capitalization for section headers. This means section headers no longer render entirely in capital letters".
- "**Match top menu actions to swipe actions.** … make sure the actions you surface at the top of your contextual menu match the swipe actions you provide for the same item."

Source: HIG Lists and tables, https://developer.apple.com/design/human-interface-guidelines/lists-and-tables **[V]**

- "Keep item text succinct so row content is comfortable to read. Short, succinct text can help minimize truncation and wrapping".
- "Use an info button only to reveal more information about a row's content"; use a disclosure indicator to drill in.
- "Let people edit a table when it makes sense. People appreciate being able to reorder a list".

Source: HIG Context menus, https://developer.apple.com/design/human-interface-guidelines/context-menus **[V]**: "Aim for a small number of menu items."; "Always make context menu items available in the main interface, too."; destructive items go last.

### 1.8 Typography

Source: HIG Typography, https://developer.apple.com/design/human-interface-guidelines/typography (change log: "December 16, 2025 Added emphasized weights to the Dynamic Type style specifications") **[V]**

iOS sizes at the default "Large" setting (points / leading / emphasised weight):

| Style | Size | Leading | Emphasised |
|---|---|---|---|
| Large Title | 34 | 41 | Bold |
| Title 1 | 28 | 34 | Bold |
| Title 2 | 22 | 28 | Bold |
| Title 3 | 20 | 25 | Semibold |
| Headline | 17 (semibold) | 22 | Semibold |
| Body | 17 | 22 | Semibold |
| Callout | 16 | 21 | Semibold |
| Subhead | 15 | 20 | Semibold |
| Footnote | 13 | 18 | Semibold |
| Caption 1 | 12 | 16 | Semibold |
| Caption 2 | 11 | 13 | Semibold |

- "In general, avoid light font weights. … prefer Regular, Medium, Semibold, or Bold".
- "Minimize the number of typefaces you use".
- "**Keep text truncation to a minimum as font size increases.** … Avoid truncating text in scrollable regions unless people can open a separate view to read the rest of the content. You can prevent text truncation in a label by configuring it to use as many lines as needed".
- "**Consider adjusting your layout at large font sizes.** When font size increases in a horizontally constrained context, inline items (like glyphs and timestamps) and container boundaries can crowd text and cause truncation or overlapping. To improve readability, consider using a stacked layout where text appears above secondary items."
- "Prioritize important content when responding to text-size changes. … they don't expect the tab titles to increase in size."

WWDC25-356 **[V, transcript]**: "Typography has been refined to strengthen clarity and structure, now bolder and left-aligned to improve readability in key moments like alerts and onboarding."

### 1.9 Corner concentricity and shape

WWDC25-356 **[V, transcript]**: "We use three shape types to build concentric layouts: fixed shapes have a constant corner radius. Capsules use a radius that's half the height of the container. And concentric shapes calculate their radius by subtracting padding from the parent's." "watch out for corners that feel too pinched— or flared … One place this often shows up in is nested containers—like artwork in a card." "For phone layouts, use a capsule with extra margin to create space near the screen edge. For iPad and Mac, use a concentric shape that aligns with the window edge". "use a concentric shape with a fallback radius."

APIs **[V]**: `ConcentricRectangle` (iOS 26.0), "a shape whose corners you configure … to be squared, rounded, or concentric relative to a container shape's corners"; use `concentric(minimum:)` so a corner far from the container still rounds; `containerShape(_:)` (iOS 26.0) sets the parent shape; `.rect(corners:isUniform:)`. In widgets, HIG says "Coordinate the corner radius of your content with the corner radius of the widget" via `ContainerRelativeShape`.

### 1.10 Control sizes and spacing

HIG Accessibility, https://developer.apple.com/design/human-interface-guidelines/accessibility **[V]**: iOS/iPadOS default control size 44x44 pt, minimum 28x28 pt. "it works well to add about 12 points of padding around elements that include a bezel. For elements without a bezel, about 24 points of padding works well around the element's visible edges." HIG Buttons **[V]**: "a button needs a hit region of at least 44x44 pt". Adopting Liquid Glass **[V]**: "Controls also feature an option for an extra-large size".

### 1.11 What is new in iOS 27 / Xcode 27 specifically

All **[V]** from the SwiftUI updates page (https://developer.apple.com/documentation/updates/swiftui, sections "June 2026" and "September 2026"), the per-symbol docs, and the WWDC26 session 269 transcript (https://developer.apple.com/videos/play/wwdc2026/269/).

- **Liquid Glass refresh, no code needed.** "When I build and run our app, the Liquid Glass design automatically takes on its updated appearance. … Liquid Glass has a refined look and automatically responds to the new Liquid Glass slider to adjust its tint." The HIG wording matches: "people can choose a preferred look for Liquid Glass in their device's settings". Consequence: never assume a fixed glass opacity; a mockup has to work with glass anywhere between nearly clear and nearly opaque.
- **Tab bars:** `TabRole.prominent` (iOS 27.0), see 1.3.
- **Navigation bar minimise on scroll:** `toolbarMinimizationBehavior(_:for:)` with `.onScrollDown` / `.onScrollUp` (iOS 27.0), "The supported placement is navigationBar. When the navigation bar minimizes, an integrated top tab bar will also minimize." Companion `toolbarMinimizationSafeAreaAdjustment(_:for:)` (iOS 27.0): "By default, the safe area adjusts as bars minimize, allowing content to reflow into the space vacated by the bar." (The session speaker says "toolbarMinimizeBehavior"; the documented name is `toolbarMinimizationBehavior`.)
- **Toolbar overflow control:** `visibilityPriority(_:)` (iOS 27.0), `ToolbarOverflowMenu` (iOS 27.0), `ToolbarItemPlacement.topBarPinnedTrailing` (iOS 27.0, "Pinned items only move to the overflow menu when search is active and there isn't enough room").
- **Swipe actions outside `List`:** `swipeActionsContainer()` (iOS 27.0) "Coordinates swipe action dismissal and mutual exclusion across rows in a container. … Only one row's swipe actions are revealed at a time. Scrolling the container dismisses any open actions." Plus `swipeActions(edge:allowsFullSwipe:content:onPresentationChanged:)` (iOS 27.0). This matters for Today: a custom rail built from `LazyVStack` can now have system swipe actions without being a `List`.
- **Reordering in any container:** `reorderable()` / `reorderContainer(for:isEnabled:move:)` (iOS 27.0), "works with any container, not just List".
- **Sheets:** a `crossFade` transition "to have a sheet appear by fading in over content".
- **Resizable iPhone apps.** "on iOS 27, our iPhone app becomes resizable too. In Xcode 27, Live Previews now have resize handles". The HIG Layout page now tells you to test in Xcode's Device Hub. iPhone widths are no longer a fixed set.
- **iPhone Duo (folding) and bars on the vertical axis**, September 2026 / iOS 27.1: `ArrangementView` (iOS 27.1, "dynamically lays out a primary and secondary view based on size class, orientation, and reserved regions"), `ReservedRegion`, `onHingeChange`, `toolbarVerticalEdge` (iOS 27.1) and `toolbarVerticalBehavior(_:)`. System bars can move to a side edge on that device; a custom bottom bar will not follow unless it reads those values.
- **Widgets:** `WidgetFamily.systemExtraLargePortrait` is iOS 27.0 / iPadOS 27.0: "can appear on the Home Screen on iOS, on the Today View on iOS and iPadOS". This is the "iOS 27 tall" widget the repo already supports. Note the HIG Widgets table still lists "System extra large portrait" as "Not supported" on iPhone; the API reference is the newer statement.
- **Language-level:** `@ContentBuilder` replaces the type-specific builders, and `@State` becomes a macro when built with Xcode 27.

The app's deployment target is iOS 26, so everything marked iOS 27.0 or 27.1 needs an `if #available` branch with an iOS 26 fallback.

One unverified claim worth knowing about **[S]**: a Medium post says a tab bar not built on `TabView`/`UITabBarController` gets no automatic Liquid Glass treatment under the iOS 27 SDK and that `UIDesignRequiresCompatibility` is ignored there. I could not confirm either in Apple's pages. It does not affect a bar that applies `glassEffect` itself.

### 1.12 Where the owner's taste and the guidelines pull apart

| Owner | Guideline | Resolution to propose |
|---|---|---|
| No fade under the bottom bar | Scroll edge effect is the default under floating bars | Hide it at the bottom only (1.4). Keep regular glass. Keep the automatic effect at the top. |
| Icon-only compact bar | "Include tab labels to help with navigation" | Keep icons; add accessibility labels, Large Content Viewer, and pointer hover labels on iPad. |
| No "…" anywhere | HIG Lists: "an ellipsis in the middle of text can make an item easier to distinguish"; Windows: "Use ellipses in most cases" | Owner wins: wrap, or step down through shorter forms. Truncation becomes a test failure. |
| No "explainy" text | HIG Tab bars: "If a section is empty, explain why its content is unavailable" | One short line per empty state, no paragraph. |

---

## 2. Day timelines: what the good ones do

**Apple Calendar (iOS 18 onward).**
- Scheduled reminders sit in the calendar next to events: "In iOS 18 and later, your scheduled reminders now appear in the Calendar app alongside your events." (https://support.apple.com/102484) **[S]**
- Month view has Compact, Stacked and Details zoom levels reached by pinching (https://www.macrumors.com/2024/06/18/ios-18-whats-new-in-the-calendar-app/) **[S]**.
- Day view is an hour grid with duration-scaled blocks, each tinted with its calendar colour and carrying a darker leading stripe; a red line with a red time label in the left gutter marks now; all-day events are pinned in a strip under the week row and do not scroll with the grid; the week row shows one-letter weekdays over date numerals, with the selected date in a filled circle (red when it is today) **[M]**.

**Fantastical (Flexibits).**
- The DayTicker is a horizontal strip of days tied to the list below it: scrolling either moves the other, tapping a day jumps to it, tapping the title returns to today; each day in the strip shows small coloured bars for its events (https://www.macstories.net/reviews/fantastical-for-iphone-review/) **[S]**.
- Events and dated tasks share one list; an undone task past its date "moves along to the next day" (App Store listing) **[S]**.
- The list is compact (not duration-scaled), grouped under sticky day headers, with a colour dot per calendar **[M]**.

**Structured.**
- "The visual timeline forms the core of Structured, where your business appointments, private events, and to-do lists all come together." Unscheduled tasks wait in an Inbox; a missed task can be moved with a swipe (https://apps.apple.com/app/structured-daily-planner/id1499198946) **[S]**.
- One vertical line runs down the screen; each item is a coloured rounded pill on that line with an icon inside, taller for longer items but with a floor and a ceiling so a 5-minute and a 3-hour item both stay readable; start time sits left of the line, title and duration right of it, a check circle at the far right; gaps between items get a short muted line of text instead of empty hours **[M]**.

**Things 3 (Cultured Code).** https://culturedcode.com/things/features/ **[V via fetch summary]**
- "Calendar events now display together with your to-dos, giving an outline of your schedule." Events are "neatly grouped at the top of your Today list."
- This Evening "allows you to keep these to-dos separate from the rest, in their own discrete list."
- Upcoming shows "scheduled to-dos, repeating to-dos, deadlines, and calendar events"; "re-scheduling your to-dos is as easy as drag and drop."
- Nothing in Today is painted red for being late; a to-do whose day has passed simply stays in Today. Only a hard deadline gets a small flag and a "days left" count that turns red **[M]**. This is the main reason Things reads as calm.

**Tiimo** (Apple's iPhone App of the Year 2025, https://developer.apple.com/app-store/app-store-awards-2025) **[S]**: a colour-based timeline; people pinch between a daily overview split into morning, day and evening and a detailed timeline with "tasks mapped by hour and duration"; emoji and colour make each activity recognisable.

**Amie** (https://amie.so/documentation/features/tasks) **[S]**: a to-do is a time block you drag to reschedule or resize; to-dos can sit in a side list or on the calendar.

**Sunsama** (https://help.sunsama.com/docs/usage-guides/daily-planning, https://www.sunsama.com/features/daily-planning-and-shutdown) **[S]**: a guided morning plan and an evening shutdown; "At midnight, any uncompleted task will roll over to the next day."; a warning if a task will not fit before the workday ends.

**Todoist** (https://todoist.com/help/articles/360000030999) **[S]**: Today has a separate Overdue section with a single "Reschedule" control; Upcoming lets you "drag and drop it between days".

### Patterns that recur

| Question | What the best apps do | Fit for Second Brain |
|---|---|---|
| Time rail | A narrow left gutter with right-aligned start times; one continuous line or none | Keep the rail. Give the gutter a fixed width and readable time labels. |
| Now indicator | One red line plus a time label (Apple Calendar); nothing else on screen uses that exact treatment | Keep the red line and capsule. Scroll to it on open. |
| Duration | Hour grid (Apple Calendar, Amie) for people who schedule by the clock; compact rows (Fantastical, Things) for people who scan; a hybrid with a floor and ceiling on height (Structured, Tiimo) | Hybrid: only calendar events scale, within limits; to-dos are fixed-height rows. |
| Tasks next to events | Events as tinted blocks, tasks as rows with a check control; visibly different shapes | Already the case; make the two shapes more distinct and consistent. |
| Overdue | Roll forward quietly (Things, Sunsama, Fantastical), or one Overdue group with one Reschedule (Todoist) | One group with one action; stop colouring whole lines red. |
| All-day | Pinned strip above the timed items (Apple Calendar), or grouped at the top (Things) | Keep the chip strip; let it wrap instead of truncating. |
| Week strip | 7 equal columns, weekday over numeral, selected day in a small filled circle, dots or bars for busy days, linked to the list (Fantastical, Apple Calendar) | Keep; replace the heavy black slab with a circle. |

### What makes them feel calm

1. One accent per meaning, and very few of them. Red is "now" (Calendar) or "deadline passed" (Things), not both and not everywhere.
2. Late items are grouped or rolled forward, so the screen does not scold line by line.
3. One alignment grid: a single left edge for times, a single left edge for titles.
4. Two type sizes per row at most (title and one meta line).
5. Empty time is collapsed or labelled, never drawn as empty hours.
6. Completed items leave the main view.
7. Nothing above the day's content except what must be decided now. Things puts events first and has no cards at all.

---

## 3. People / personal-CRM screens

**Apple Contacts and Messages.**
- The App Store listing describes Contacts as storing "contact information, birthdays, Contact Posters and more" with connection through "Mail, Messages, Phone, or FaceTime" (https://apps.apple.com/app/contacts/id1069512615) **[S]**. I found no source describing a Contacts redesign in iOS 26 or 27, so treat the card as unchanged in structure.
- Contact card anatomy: a large photo, poster or monogram at the top with the name centred below it; directly under the name a single row of round quick-action buttons (message, call, video, mail), each an icon over a one-word label; then grouped rows of details. A person with no photo gets a monogram of initials on a soft gradient. Birthdays stored on a contact feed the Calendar app's Birthdays calendar **[M]**.

**Clay, now Mesh.** The App Store listing reads "Formerly known as Clay — same app, new name!" (https://apps.apple.com/us/app/mesh-contacts-crm/id1463073824) **[S]**. It prompts you to reach out to contacts who have gone quiet, supports soft reminders such as "check in quarterly", and merges mail, calendar, iMessage and social sources into one view (https://getdex.com/blog/mesh-review/) **[S]**. Its home screen is a short feed of dated prompts (birthdays, people to reconnect with, recent meetings) rather than an alphabetical list **[M]**.

**Dex.** https://getdex.com/ **[V via fetch summary]**: "Set keep-in-touch reminders so relationships never go cold."; it "keeps a timeline of every interaction so you always know where you left off."; "Keep notes, custom fields, tags, and groups on every contact."

**Monica** (open-source personal CRM). Per person: relationships to other people, how you met, activities, notes, gift ideas and gifts given, debts, reminders for birthdays and other dates, and a "stay in touch every N days" setting **[M]**; the features page I tried returned 404.

**Covve.** Interval reminders to stay in touch per person, and a prompt to jot a note right after a call or meeting **[M]**.

### Patterns that recur

| Element | Pattern | Fit |
|---|---|---|
| Landing view | "Who needs me now" first (birthdays, overdue check-ins, open promises), the directory second | People already leads with Needs Attention. Cap it and give each card one action. |
| Avatar | Photo, else monogram on a tinted gradient; one consistent set of sizes | Already present; fix sizes and let names wrap. |
| Birthday | A countdown ("in 9 days") plus the date; one action (gift ideas, message) | Present ("Sarah's birthday in 9 days / Jan 4 / Gifts"). Keep. |
| Keep in touch | Interval per person; nudge when late; snooze or dismiss in one tap | The app has call nudges with snooze and dismiss. Show the interval, not a paragraph. |
| Person page | Header, a row of quick actions, open items, facts, then a reverse-chronological timeline grouped by day | Matches the v2 direction; the gain is in ordering and tightening. |
| Timeline entry | Source icon, one line of what happened, relative time; tap for the original | Same. |
| Search | Inline at the top of the directory on phone; toolbar on iPad | HIG supports both (1.3). |

A redesign beats v2 only if it shortens the path from opening the tab to doing the one useful thing (message, call, mark a promise done). Rearranging sections alone would be churn.

---

## 4. Lists and to-dos

**Apple Reminders.**
- Grocery lists sort items into aisle-named sections automatically ("dairy, eggs, and cheese; produce; and personal care"), remember it when you move an item, and can show sections as columns, where dragging an item to another column recategorises it (https://support.apple.com/guide/reminders/remnbb50db03/mac) **[S]**.
- iOS 26 adds Auto-Categorize for ordinary lists, built on Sections, on Apple Intelligence hardware (https://9to5mac.com/2025/08/15/reminders-in-ios-26-has-a-powerful-new-tool-for-organizing-tasks/) **[S]**; the smart-list tiles at the top were restyled in iOS 26 (https://9to5mac.com/2025/07/31/heres-everything-new-in-reminders-with-ios-26/) **[S]**.
- Smart tiles: a 2-column grid; each tile has a coloured circle with a white symbol at top-left, a large bold count at top-right, and the name at bottom-left. Below the grid, "My Lists" is one grouped section of rows (tinted icon, name, count, chevron). The Today smart list groups into Morning, Afternoon and Tonight and shows overdue items first; Scheduled groups by date. Completed items are hidden by default behind "Show Completed", with a count and a "Clear" control. Quick add is a text row at the end of the list with a small toolbar above the keyboard for date, location, tag, flag and photo **[M]**.
- Second Brain's Lists screen already copies the tile anatomy closely (see section 0), so the comparison is direct.

**Things 3.** (features page, URL above) "Use headings to create categories, milestones, or whatever you need."; checklists inside a to-do; Quick Find from anywhere by typing. The Magic Plus button can be dragged to the exact position, heading or day where the new item should land. A to-do row is one line: check box, title, and small trailing glyphs for notes, checklist and deadline; opening it expands the row in place into a white card. Completed items stay struck through until the day ends, then move to the Logbook **[M]**.

**Todoist.** Overdue section with Reschedule; Upcoming with drag between days and week arrows (help pages, URL in section 2) **[S]**. Quick Add parses dates and projects from typed text ("tomorrow 4pm #Household"); a row is a round check coloured by priority, a title, and one meta line with date and project **[M]**.

**TickTick.** Today groups Overdue, then Today; a collapsible Completed section sits at the bottom with its count **[M]**. My search returned nothing on TickTick, so this is memory only.

**AnyList / Bring!.** Bring! is described as "a clean, icon-based shopping experience" with automatic sorting (https://www.nerdwallet.com/finance/learn/best-grocery-list-apps) **[S]**. AnyList autocompletes as you type and files each item under a store category; crossing an item off moves it to a crossed-off block at the bottom from which it can be re-added; lists sync live between two phones. Bring! shows items as a grid of icon tiles, tap to add or to tick off, with a "recently used" block **[M]**.

### Patterns that recur

| Element | Pattern | Fit |
|---|---|---|
| Row | Leading check control; title; at most one meta line (date · person · list); trailing state glyphs only | Same anatomy on Today rows and list rows, so a to-do looks the same everywhere. |
| Quick add | Always reachable; adds to the list you are looking at; parses dates | "+" already exists; make it context-aware (in Groceries it adds a grocery). |
| Date grouping | Overdue, Today, Tomorrow, named weekdays for a week, then months | For Upcoming. |
| Completed | Tick, brief strike-through, then into a collapsed Completed group with count and Clear | Keeps active lists short. |
| Shopping | Aisle sections, auto-filed; ticked items sink; columns on wide screens | Groceries; columns on iPad and Windows. |
| Smart tiles | 2x2, count large, tap through | Present; fix duplication and text contrast. |

---

## 5. Widgets

Source: HIG Widgets, https://developer.apple.com/design/human-interface-guidelines/widgets (change log: "October 13, 2026 Added guidance for Apple HomeView"; "December 16, 2025 Updated guidance for all platforms") **[V]**

**Text.**
- "**Avoid very small font sizes.** In general, display text using fonts at 11 points or larger."
- "Prefer using the system font, text styles, and SF Symbols." "Avoid rasterizing text."
- "widgets support Dynamic Type sizes from Large to AX5".
- The HIG has no sentence that says "never truncate" in so many words. The rule comes from three places: the Typography page ("Keep text truncation to a minimum"; "configuring it to use as many lines as needed"), the density guidance below, and the fact that a widget has no detail view where the rest of a cut-off string could be read.
- Tools **[V]**: `ViewThatFits` (iOS 16.0), "provides the first child view that fits"; `minimumScaleFactor(_:)` (iOS 13.0), which shrinks text and so can take it below 11 pt if used as the main fix.

**Density and family-specific content.**
- "**Offer widgets in multiple sizes when doing so adds value.** Small widgets use their limited space to typically show a single piece of information while larger sizes support additional layers of information and actions. Avoid expanding a smaller widget's content to simply fill a larger area."
- "**Balance information density.** Sparse layouts can make the widget seem unnecessary, while overly dense layouts are less glanceable. … If your layout is too dense, consider improving its clarity by using a larger widget size or replacing text with graphics."
- "Display only the information that's directly related to the widget's main purpose."
- "Avoid mirroring your widget's appearance within your app."
- Margins: "Use the standard margin width for widgets — 16 points for most widgets … setting margins of 11 points can work well" for tight groupings.
- "Use system functionality to refresh dates and times in your widget."

**Sizes (portrait, pt)** **[V]**:

| Screen | Small | Medium | Large | Circular | Rectangular | Inline |
|---|---|---|---|---|---|---|
| 430x932 | 170x170 | 364x170 | 364x382 | 76x76 | 172x76 | 257x26 |
| 393x852 | 158x158 | 338x158 | 338x354 | 72x72 | 160x72 | 234x26 |
| 375x812 | 155x155 | 329x155 | 329x345 | 72x72 | 157x72 | 225x26 |
| 375x667 | 148x148 | 321x148 | 321x324 | 68x68 | 153x68 | 225x26 |

With 16 pt margins a small widget has 116 to 138 pt of text width. At Headline (17 pt semibold) that is roughly 13 to 16 characters per line (my estimate; confirm with snapshot tests).

**Appearance modes (iOS 26 and later).**
- "On the Home Screen of iPad, iPhone, and Apple HomeView, people choose from different appearances for widgets: light, dark, clear, and tinted. … In a clear appearance, the system desaturates the widget and adds translucency, highlights, and the Liquid Glass material. In a tinted appearance, the system desaturates the widget and its content, then applies a person's selected tint color."
- "In the accented rendering mode, the system removes the background and replaces it with a tinted color effect for a tinted appearance and a Liquid Glass background for a clear appearance. Additionally, it divides the widget's views into an accent group and a primary group". "On iPhone, iPad, and Mac, the system tints primary and accented content white."
- "**Convey meaning without relying on specific colors to represent information.** Widgets can appear monochromatic".
- "Use full-color images judiciously."
- Developer article, https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass **[V]**: read `widgetRenderingMode`; "Display full-color images, page, or partially transparent content only for the fullColor rendering mode"; mark the accent group with `widgetAccentable(_:)`; set `WidgetAccentedRenderingMode` (`.accented`, `.desaturated`, `.accentedDesaturated`, `.fullColor`) on images. WWDC25 session 278 **[V, transcript]**: "the widgets background is removed and replaced with a themed glass or tinted color effect."

**Lock Screen accessory families.**
- "three different styles: as inline text that appears above the clock, and as circular and rectangular shapes that appear below the clock."
- Vibrant mode: "Render content like images, numbers, and text at full opacity. Use white or light gray for the most prominent content and darker grayscale values for secondary elements".
- "Support the Always-On display on iPhone. … Use levels of gray that provide enough contrast".
- "inline accessory widgets offer only one tap target."
- StandBy and CarPlay use the small family "with the background removed and scaled up"; "Limit usage of rich images or color to convey meaning in StandBy." Apple HomeView (new in the October 2026 revision) also shows small-family widgets.

**iOS 27.** `systemExtraLargePortrait` on the iPhone Home Screen (1.11). WWDC26 session 277 "WidgetKit foundations" **[V, transcript]** restates the basics: "People should be able to understand your widgets with a quick glance"; a placeholder "has to be synchronous".

---

## 6. Windows 11 (Fluent 2) for the tray / desktop app

**Materials.** https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/materials and https://learn.microsoft.com/en-us/windows/apps/design/style/mica , https://learn.microsoft.com/en-us/windows/apps/design/style/acrylic **[V]**

- "Mica is an opaque, dynamic material that incorporates theme and desktop wallpaper to paint the background of long-lived windows such as apps and settings."
- "We recommend that you apply Mica or Mica Alt as the base layer of your app, and prioritize visibility in the title bar area." Then "add an additional content layer that sits on top of the base layer" using `LayerFillColorDefaultBrush` (standard pattern or card pattern).
- "Acrylic is used only for transient, light-dismiss surfaces such as flyouts and context menus." "Avoid layering multiple acrylic surfaces".
- "Smoke is used to signal blocking interaction below a modal UI such as a dialog."
- Fallback: Mica and Acrylic become a solid colour when "The user turns off transparency in Settings > Personalization > Color" or "Battery Saver mode is activated"; High Contrast uses the user's chosen background.

The mapping to iOS is direct: Mica is the page background, the content layer is cards and lists, Acrylic is the nearest thing to glass and belongs only on the tray flyout and menus.

**Type ramp.** https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/typography (updated 2026-07-14) **[V]**

| Style | Size / line height (epx) | Weight |
|---|---|---|
| Caption | 12 / 16 | Regular |
| Body | 14 / 20 | Regular |
| Body Strong | 14 / 20 | Semibold |
| Body Large | 18 / 24 | Regular |
| Subtitle | 20 / 28 | Semibold |
| Title | 28 / 36 | Semibold |
| Title Large | 40 / 52 | Semibold |

- Minimum "14px Semibold, 12px Regular". "Use sentence casing for all UI text, including titles". "Use Semibold instead of Bold for emphasis."
- Truncation: the summary table says "Use ellipses in most cases", while the detailed section says "Clip text, and wrap if multiple lines are enabled." For this owner: wrap (`TextWrapping="WrapWholeWords"` in XAML terms; in Slint, `wrap: word-wrap` with no `overflow: elide`), and step down to the brain's short title where a line count is fixed.

**Spacing, density, geometry.** https://learn.microsoft.com/en-us/windows/apps/design/basics/content-basics (updated 2026-10-14) and https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/geometry **[V]**

- "8epx between buttons", "12epx between content areas", "16epx between surface and edge text".
- "For multi-line lists, use Body and Caption from the type ramp, and 32epx icons. Use Body Strong for section headers."
- "When differentiating a title in a confined UI space, use Body Strong for the title".
- Corners: "8px Top-level containers such as app windows, flyouts and dialogs"; "4px In-page elements such as buttons and list backplates"; 0 px where straight edges meet.

Windows therefore keeps its own shape and casing (4 and 8 px corners, sentence case) and shares structure, order, colour roles and wording with iOS. Parity means the same sections in the same order, not the same pixels.

---

## 7. Accessibility

**Dynamic Type.** HIG Accessibility and Typography (URLs above) **[V]**: "Ideally, give people the option to enlarge text by at least 200 percent". Default 17 pt, minimum 11 pt on iOS. "Make sure your app's layout adapts to all font sizes." "Increase the size of meaningful interface icons as font size increases." At large sizes use "a stacked layout where text appears above secondary items" and "Reduce the number of columns". "Maintain a consistent information hierarchy regardless of the current font size." HIG Layout: "table rows … might need to grow vertically to accommodate multiple lines of text."

**Contrast.** HIG Accessibility **[V]**: minimum contrast 4.5:1 for text up to 17 pt, 3:1 for 18 pt and up or for bold text; "If your app doesn't provide this minimum contrast by default, ensure it at least provides a higher contrast color scheme when the system setting Increase Contrast is turned on." "Prefer system-defined colors." "Convey information with more than color alone."

**Contrast on glass.** HIG Materials **[V]**: "Help ensure legibility by using vibrant colors on top of materials." Regular glass adapts luminosity; clear glass needs a dimming layer. HIG Color: the resting state at the top of a scroll must be legible.

**Reduce Transparency, Increase Contrast, Reduce Motion.** WWDC25-219 **[V, transcript]**: "Reduced Transparency, makes Liquid Glass frostier and obscures more of the content behind it. Increased contrast, makes elements predominantly black or white and highlights them with a contrasting border and Reduced Motion decreases the intensity of some effects and disables any elastic properties for the material. These are available automatically" for system glass. Adopting Liquid Glass **[V]**: "Ensure you test your app's custom elements, colors, and animations with different configurations of these settings." HIG Motion **[V]**: "Make motion optional."; "generally avoid adding motion to UI interactions that occur frequently."

**Targets.** 44x44 pt default, 28x28 pt floor; 12 pt of padding around bezelled controls, 24 pt around bare ones (1.10). Windows: no single number on the pages I read; the 32 epx list icon and 8 epx button gap are the stated metrics.

**Gestures.** HIG Accessibility **[V]**: "Offer alternatives to gestures. … if you use a swipe gesture to dismiss a view, also make a button available". Every swipe action on a row therefore also needs to be in its context menu, which the Liquid Glass guidance asks for anyway.

**Timed UI.** "Minimize use of time-boxed interface elements." An undo toast after completing a to-do must not be the only way back.

---

## What this means for Second Brain

Thirty rules. Each ends with the section it comes from. Point values are for iPhone at the default text size unless stated.

### Shell (applies to all three tabs)

1. **Glass is for the bar, the "+" button, top toolbar buttons and sheets. Nothing else.** Review card, weather card, smart tiles, list groups and timeline blocks are opaque content surfaces: `secondarySystemGroupedBackground` on a `systemGroupedBackground` page. No `glassEffect` on any of them, and no glass control placed on a glass surface. (1.1)

2. **One tinted control per screen.** Today currently shows a blue filled "Move It" and a blue "+" glyph together. Keep the bar and "+" monochrome; let the single prominent button be the content-layer action ("Move It", `.borderedProminent`) with "Keep" as `.bordered` at the same size. (1.2)

3. **Content scrolls under the bottom bar with no fade.** Apply `scrollEdgeEffectHidden(true, for: .bottom)` to each tab's scroll view and remove any gradient or mask above the bar. The bar stays `.regular` glass, never `.clear`, and carries no text outside the glass. Leave the top edge on the automatic effect. (1.4, 1.12)

4. **Bottom padding is one number: bar height + 12 pt.** With the measured 56 pt bar that is 68 pt above the bottom safe area (about 102 pt from the screen bottom on a 34 pt home-indicator device). Apply it as a scroll content margin and to scroll indicators. Use the same value when the bar is collapsed so nothing jumps. (0, 1.4)

5. **Keep "+" outside the tab group; it is an action, not a tab.** Collapsed state is the selected tab's icon, restored by scrolling up, reaching the top, or tapping it, which matches the system's minimised bar. On iOS 27 note `TabRole.prominent` as the native form of this layout, but do not model "+" as a tab. Give each icon an accessibility label and Large Content Viewer text since there are no visible labels. Use the gear badge only for something broken. (1.3, 1.12)

6. **One header layout on all three tabs.** Large Title (34 pt bold) at the same height on Today, People and Lists; today People and Lists start about 55 pt lower than Today and Lists has about 100 pt of blank space above its title. Toolbar buttons that belong together share one glass group; at most three groups; plain symbols, no circled glyphs; titles under 15 characters. Put "Saturday, December 26" in the large-title subtitle slot (`navigationSubtitle` or `.largeSubtitle`) instead of a hand-placed line. (1.5)

7. **Section headers use title-style capitalisation everywhere on iOS:** "Needs Attention", "Family", "Group Chats", "Also Mentioned", "Your Lists", "Saved". Windows uses sentence case for the same headers ("Needs attention"). (1.7, 6)

8. **No string may end in "…".** Every text that can overflow has a ladder: full title, the brain's short form (21 characters or fewer), the tiny form (12 or fewer), chosen with `ViewThatFits`; if there is no shorter form, it wraps (2 lines for titles, 3 at accessibility sizes). Meta lines drop their least important segment rather than cut one in half: "Overdue · Yesterday · Household", then "Overdue · Yesterday", then "Overdue". A bare `.lineLimit(1)` without a ladder is a review failure. This fixes the three truncations visible today. (0, 1.8, `TitleForms.swift`)

9. **Five text styles, system only.** Large Title 34 for the screen title; Title 3 (20 semibold) for section headers; Body 17 for row titles (Headline 17 semibold for card titles); Subheadline 15 for meta lines; Footnote 13 for time labels and counts. Caption 2 (11) is the floor and is used only in widgets. No light weights. (1.8)

10. **Colour by role, each with a second cue.** Red: the now line, and the word "Overdue" with its ring. Orange: needs review. Teal: "You promised". Blue: the one prominent action and links. Calendar colours: event blocks only. Each coloured state also has a word or symbol, so tinted widgets and colour-blind users lose nothing. Do not colour an entire meta line red; three of four rows on Today are solid red at the moment. (0, 1.2, 2 "calm", 7)

11. **Three shapes only.** Capsule for buttons, chips, the bar and the now label. Concentric rectangle for cards and tiles (`ConcentricRectangle` with a minimum radius, parent set by `containerShape`). A fixed 8 to 12 pt radius for small list icons and thumbnails. The selected day in the week strip becomes a circle. (1.9)

12. **Every tappable thing has a 44x44 pt hit area,** including the 24 pt check rings on the rail, each day in the week strip, and trailing chips such as "Gifts". Keep 12 pt between neighbouring bezelled controls. (1.10)

### Today

13. **Keep the concept; make it one grid.** A fixed 56 pt time gutter with right-aligned times in Footnote 13, monospaced digits, secondary label colour (the current pale "11:32" does not reach 4.5:1). One rail line. Titles start on one shared left edge for events and to-dos alike. (0, 2, 7)

14. **Hybrid duration.** Calendar events are tinted blocks whose height follows duration between a floor of 56 pt and a ceiling of about 96 pt. To-dos are fixed-height rows with a ring on the rail. Empty time is not drawn. This is the Structured and Tiimo compromise and keeps the compact feel the owner likes. (2)

15. **Past items recede by colour, not by fading the whole card.** A finished event keeps its title in secondary label colour on a quieter tint, still at 4.5:1; "Coffee with Jen" is currently close to unreadable. (0, 7)

16. **One now marker, and the screen opens on it.** Red line across the content column, red dot on the rail, red capsule with the time in the gutter. On open and on tapping the title, scroll so the now line sits about one third down. No pulsing, and no movement under Reduce Motion. (1.4 HIG Scroll views "scroll automatically to help people find their place", 2, 7)

17. **Overdue is one quiet group with one action.** Directly under the now line: a header "Overdue" with a count and a single "Reschedule" control, rows in normal text with a red ring. Untouched items roll to the next day by themselves. (2: Todoist, Things, Sunsama, Fantastical)

18. **All-day items stay in a strip between the week row and the rail, and wrap.** Chips flow onto a second line; with more than three, show "3 all day" and expand on tap. Never "All day · Emma's pict…". (2 Apple Calendar, rule 8)

19. **Week strip: lighter, linked, still seven columns.** Weekday in Caption 2 semibold over the date in Body; selected day is a 36 pt filled circle in label colour (not a 51x59 pt black slab); today's numeral is red when not selected; one dot under days that have items. Swiping changes week, and the strip and the rail stay in step as in Fantastical's DayTicker. Pin it under the title with `safeAreaBar(edge: .top)` so the top scroll edge effect covers it. (0, 1.4, 2)

20. **At most two cards above the timeline.** Review card first, one suggestion card second; anything further folds into the review count. Card anatomy: 16 pt padding; title Headline, wraps to 2 lines; one Subheadline line; trailing count. The review card shows the short title form rather than cutting `Add "Call the plumber about…`. (0, 2 "calm" point 7, rule 8)

21. **Swipe and context menu match, on the custom rail too.** Leading swipe: Done. Trailing: Snooze, Reschedule, Delete. The same four lead the context menu. On iOS 27 use `swipeActionsContainer()` so the rail does not have to be a `List`; keep the current mechanism as the iOS 26 fallback. (1.7, 1.11, 7)

### People

22. **Lead with who needs you; give each card exactly one verb.** Needs Attention shows up to three cards (birthday, open promise, overdue check-in), then "Show All". Each has one capsule action with a one-word label ("Gifts", "Call", "Reply") and can be snoozed or dismissed by swipe and by menu. (3)

23. **Avatars on a fixed scale, names that wrap.** 96 pt on the person page header, 64 pt in the Family grid, 40 pt in rows, 28 pt on timeline entries, 20 pt inline in meta lines. Photo first, else a monogram on a tinted gradient. The Family grid is four columns at phone width so it fills the row (one 94 pt avatar currently sits in an empty band). Names under avatars are Footnote medium and wrap to two lines. A count badge appears only for items waiting on the owner. (0, 3)

24. **Person page order: header, quick actions, open items, facts, timeline.** Quick actions are one row of up to four round buttons with one-word labels (Message, Call, Mail, Ask), as on an Apple contact card. Open items are promises and waiting-on, using the same row as Lists. The timeline is newest first, grouped under sticky day headers, one line per entry with a source symbol. Birthday shows a countdown and the date. (3)

25. **Row captions state the relationship first and never truncate.** "brother-in-law (Sarah's brother)" on line one of the caption; "mentioned 3 days ago" drops to a second line or is omitted. Inline search stays at the top of the list on iPhone; on iPad it moves to the toolbar. (0, 1.3, rule 8)

### Lists

26. **Keep the 2x2 smart tiles, fix three things.** Tile names in primary label colour at Subheadline semibold (the current grey is near 3:1); names wrap to two lines; each concept appears once. "Waiting On" is currently both a tile and a list titled with an hourglass emoji; keep the tile, and drop emoji from list titles in favour of the tinted icon. (0, 4, 7)

27. **One to-do row everywhere.** Leading 24 pt ring in a 44 pt target; title in Body, up to two lines; one Subheadline meta line in the order due, person, source; trailing glyphs for state only. The same row is used on the Today rail, in lists and on a person page. (4)

28. **Upcoming groups by date; completed items leave.** Groups: Overdue (with "Reschedule"), Today, Tomorrow, weekday names for the next seven days, then months. Ticking a row strikes it through, then moves it into a collapsed "Completed" group at the bottom with a count and "Clear". Undo is available from that group, not only from a timed toast. (4, 7)

29. **Groceries behaves like a shopping list.** Items file themselves under aisle sections, moving an item is remembered, ticked items sink to the bottom of their section, and "+" pressed inside a list adds to that list. iPad and Windows show sections as columns when the width allows. (4)

### Widgets, iPad, Windows, accessibility

30. **Widgets, iPad and Windows follow the same rules in their own idiom.**
    - *Widgets.* No string without a ladder, including fixed copy: "The rest of today is yours", then "Nothing else today", then "All clear", picked by `ViewThatFits`; do not rely on `minimumScaleFactor`, and never go below 11 pt. 16 pt margins. Small shows one thing (the next item); medium shows next plus two; large and the iOS 27 tall family show the rail; iPad extra large shows columns. Mark the accent group with `widgetAccentable` and test light, dark, tinted and clear; Lock Screen families use full-opacity greys and no meaning carried by colour. Inline accessory is one line of about 22 characters and one tap target. (5)
    - *iPad.* Sidebar or top tab bar from the system; each pane has its own scroll edge effect at a consistent height; persistent selection highlight in split views; search in the toolbar; every swipe action also in a menu and the menu bar. Design by size class, since iPhone windows are resizable on iOS 27 and bars can move to a side edge on iPhone Duo (iOS 27.1). (1.3, 1.4, 1.11)
    - *Windows.* Mica as the window base, a content layer for cards and lists, Acrylic only on the tray flyout and menus, solid fallback when transparency is off. Type ramp: Subtitle 20/28 for the screen title in the compact window, Body Strong 14/20 for section headers, Body 14/20 for rows, Caption 12/16 for meta; nothing under 12. Sentence case. 4 px corners on rows and buttons, 8 px on the window and flyouts; 8, 12 and 16 epx spacing; 32 epx avatars and list icons. Text wraps instead of eliding. Same sections in the same order as iOS, same colour roles, same wording. (6)
    - *Accessibility, all clients.* Through AX5 every row restacks (time above title, meta below), the Family grid drops to two columns, and the week strip keeps seven targets by showing one-letter weekdays. Check each mockup with Reduce Transparency, Increase Contrast, Reduce Motion (the bar collapse becomes a cross-fade) and the iOS 27 Liquid Glass slider at both ends. Body-size text meets 4.5:1 in light and dark. (7, 1.11)

---

## Sources

Apple, Human Interface Guidelines (all read as Markdown by appending `.md`):
- Materials: https://developer.apple.com/design/human-interface-guidelines/materials
- Color: https://developer.apple.com/design/human-interface-guidelines/color
- Tab bars: https://developer.apple.com/design/human-interface-guidelines/tab-bars
- Toolbars: https://developer.apple.com/design/human-interface-guidelines/toolbars
- Scroll views: https://developer.apple.com/design/human-interface-guidelines/scroll-views
- Layout: https://developer.apple.com/design/human-interface-guidelines/layout
- Sheets: https://developer.apple.com/design/human-interface-guidelines/sheets
- Lists and tables: https://developer.apple.com/design/human-interface-guidelines/lists-and-tables
- Typography: https://developer.apple.com/design/human-interface-guidelines/typography
- Buttons: https://developer.apple.com/design/human-interface-guidelines/buttons
- Search fields: https://developer.apple.com/design/human-interface-guidelines/search-fields
- Sidebars: https://developer.apple.com/design/human-interface-guidelines/sidebars
- Split views: https://developer.apple.com/design/human-interface-guidelines/split-views
- Context menus: https://developer.apple.com/design/human-interface-guidelines/context-menus
- Motion: https://developer.apple.com/design/human-interface-guidelines/motion
- Accessibility: https://developer.apple.com/design/human-interface-guidelines/accessibility
- Widgets: https://developer.apple.com/design/human-interface-guidelines/widgets

Apple, developer documentation:
- Adopting Liquid Glass: https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass
- Applying Liquid Glass to custom views: https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views
- SwiftUI updates (June 2025, June 2026, September 2026): https://developer.apple.com/documentation/updates/swiftui
- WidgetKit updates: https://developer.apple.com/documentation/updates/widgetkit
- `tabBarMinimizeBehavior(_:)`: https://developer.apple.com/documentation/swiftui/view/tabbarminimizebehavior(_:)
- `tabViewBottomAccessory(content:)`: https://developer.apple.com/documentation/swiftui/view/tabviewbottomaccessory(content:)
- `TabRole.prominent`: https://developer.apple.com/documentation/swiftui/tabrole/prominent
- `scrollEdgeEffectStyle(_:for:)`: https://developer.apple.com/documentation/swiftui/view/scrolledgeeffectstyle(_:for:)
- `scrollEdgeEffectHidden(_:for:)`: https://developer.apple.com/documentation/swiftui/view/scrolledgeeffecthidden(_:for:)
- `safeAreaBar(edge:alignment:spacing:content:)`: https://developer.apple.com/documentation/swiftui/view/safeareabar(edge:alignment:spacing:content:)
- `backgroundExtensionEffect()`: https://developer.apple.com/documentation/swiftui/view/backgroundextensioneffect()
- `glassEffect(_:in:)`: https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)
- `GlassEffectContainer`: https://developer.apple.com/documentation/swiftui/glasseffectcontainer
- `ConcentricRectangle`: https://developer.apple.com/documentation/swiftui/concentricrectangle
- `ToolbarSpacer`: https://developer.apple.com/documentation/swiftui/toolbarspacer
- `toolbarMinimizationBehavior(_:for:)`: https://developer.apple.com/documentation/swiftui/view/toolbarminimizationbehavior(_:for:)
- `ToolbarOverflowMenu`: https://developer.apple.com/documentation/swiftui/toolbaroverflowmenu
- `topBarPinnedTrailing`: https://developer.apple.com/documentation/swiftui/toolbaritemplacement/topbarpinnedtrailing
- `swipeActionsContainer()`: https://developer.apple.com/documentation/swiftui/view/swipeactionscontainer()
- `ArrangementView`: https://developer.apple.com/documentation/swiftui/arrangementview
- `ViewThatFits`: https://developer.apple.com/documentation/swiftui/viewthatfits
- `WidgetFamily.systemExtraLargePortrait`: https://developer.apple.com/documentation/widgetkit/widgetfamily/systemextralargeportrait
- Optimizing your widget for accented rendering mode and Liquid Glass: https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass

Apple, WWDC sessions (transcripts read from the pages):
- WWDC25 219 Meet Liquid Glass: https://developer.apple.com/videos/play/wwdc2025/219/
- WWDC25 356 Get to know the new design system: https://developer.apple.com/videos/play/wwdc2025/356/
- WWDC25 278 What's new in widgets: https://developer.apple.com/videos/play/wwdc2025/278/
- WWDC26 269 What's new in SwiftUI: https://developer.apple.com/videos/play/wwdc2026/269/
- WWDC26 277 WidgetKit foundations: https://developer.apple.com/videos/play/wwdc2026/277/

Microsoft:
- Typography: https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/typography
- Materials: https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/materials
- Mica: https://learn.microsoft.com/en-us/windows/apps/design/style/mica
- Acrylic: https://learn.microsoft.com/en-us/windows/apps/design/style/acrylic
- Content layout and spacing: https://learn.microsoft.com/en-us/windows/apps/design/basics/content-basics
- Geometry: https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/geometry

Other products:
- Things features: https://culturedcode.com/things/features/
- Fantastical review (DayTicker): https://www.macstories.net/reviews/fantastical-for-iphone-review/
- Structured: https://apps.apple.com/app/structured-daily-planner/id1499198946
- App Store Awards 2025 (Tiimo): https://developer.apple.com/app-store/app-store-awards-2025
- Amie tasks: https://amie.so/documentation/features/tasks
- Sunsama daily planning: https://help.sunsama.com/docs/usage-guides/daily-planning and https://www.sunsama.com/features/daily-planning-and-shutdown
- Todoist Today view: https://todoist.com/help/articles/360000030999
- Apple, reminders in Calendar: https://support.apple.com/102484
- MacRumors, iOS 18 Calendar: https://www.macrumors.com/2024/06/18/ios-18-whats-new-in-the-calendar-app/
- Apple, grocery categories in Reminders: https://support.apple.com/guide/reminders/remnbb50db03/mac
- 9to5Mac, Reminders in iOS 26: https://9to5mac.com/2025/08/15/reminders-in-ios-26-has-a-powerful-new-tool-for-organizing-tasks/ and https://9to5mac.com/2025/07/31/heres-everything-new-in-reminders-with-ios-26/
- Dex: https://getdex.com/ and its Mesh (formerly Clay) review https://getdex.com/blog/mesh-review/
- Mesh (formerly Clay): https://apps.apple.com/us/app/mesh-contacts-crm/id1463073824
- Apple Contacts: https://apps.apple.com/app/contacts/id1069512615
- NerdWallet grocery list apps (Bring!, AnyList): https://www.nerdwallet.com/finance/learn/best-grocery-list-apps

## Gaps

- Not opened first-hand: Apple Calendar, Reminders and Contacts support articles (the pages returned only navigation), TickTick, AnyList, Bring!, Covve, Monica. Their visual details above are tagged [M] or [S].
- Not found: any Apple description of a Contacts redesign in iOS 26 or 27.
- Not resolved: the HIG Widgets table says extra large portrait is unsupported on iPhone while the WidgetKit reference says iOS 27 Home Screen. I followed the API reference.
- Estimates, not measurements: characters per line in widgets; the bar metrics come from one 402x874 pt screenshot and should be re-read from the layout code before they go into a spec.
