# Mockup rules (short form; kit.py is the source of truth for sizes and colours)

- iPhone boards are 402 x 874. Title row at y 62–106 (header()), first content at y 118, page margin 16, cards span x 16–386.
- iPad boards are 1210 x 834 landscape (ipad_shell()), no bottom bar. Windows boards are 1280 x 800 (win_shell(), W() colours, WIN_FONT).
- Widgets: small 158 x 158, medium 338 x 158, large 338 x 354 (widget()), drawn on a quiet wallpaper-coloured board.
- Type: 34 bold title · 28 bold tile count / person name · 20 semibold section header · 17 row title (17 semibold event title) ·
  15 meta, labels, counts · 13 small · 12 gutter times · 11 badges.
- Colour roles: red = now and overdue only; teal = "You promised" only; orange = needs you (review outline, waiting ring);
  accent blue = the one prominent button, the selected tab, the sparkle; link-ink blue = text buttons; everything else neutral.
  No line of text is coloured whole: at most one status word.
- Glass only on what floats: bottom bar, +, title-row circles, toast, sheets. Cards, tiles, rows, chips are opaque.
- Nothing is ever drawn behind the bottom bar. Content runs to the bottom edge and shows through and around the glass.
- No fake status bar, no home indicator, no emoji, no "…", no clipped text, no explanatory captions inside app UI.
- Comparison boards (several crops on one artboard) may carry a short 13px grey caption above each crop; that is the only
  place captions are allowed.
- Demo data only: Sarah (wife), Emma, Nick (Sarah's brother), Jen, Dr. Lee's office, Ms. Lee's, Family group. Apostrophes are typographic (’).
