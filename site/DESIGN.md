# Screen Draw tutorial site: design system

Marketing / expressive mode. One scrolling page that demos the app on a pinned Mac screen.

## Mood
- Dark stage by default. The page turns to warm paper for the whiteboard chapter, then back.
- Narration: calm, short, with an occasional wink.

## Color tokens
| Token | Value | Use |
|---|---|---|
| --night | #0C0C0F | Dark page background |
| --night-2 | #16161B | Raised dark surfaces (screen bezel, keys) |
| --ink | #F3F1EC | Text on dark |
| --ink-2 | #9A9AA3 | Secondary text on dark |
| --paper | #F3EFE6 | Paper page background |
| --paper-ink | #1C1B1F | Text on paper |
| --paper-ink-2 | #6B675F | Secondary text on paper |
| --red #FF453A, --yellow #FFD60A, --green #32D74B, --blue #0A84FF, --white #F5F5F7 | App's five default favorite colors. Used only as drawing ink and key glow. |

No other accents. Drawings carry the color; the page stays neutral.

## Type
- Sans: the Apple system font (SF Pro on Mac and iPhone), chosen on purpose because this is a Mac app. Display at weight 700 with -0.03em tracking; body 400 at 1.5 line height.
- Accent serif: Instrument Serif italic, only for one or two words per headline.
- Keys: SF Pro at weight 500, never mono.

## Spacing and radius
- Spacing rhythm: 4, 8, 12, 16, 24, 32, 48, 72, 120.
- Radius: screen 18, keys 6, toolbar 12, buttons 999 (pills only in the playground toolbar).

## Motion
- All demo motion is driven by scroll, so scrolling back rewinds it. No timers in the demo.
- Ambient: hero pen circle draws once on load (900ms, ease-out expo).
- Easing: cubic-bezier(0.22, 1, 0.36, 1) for UI; theme change 700ms.
- Reduced motion: demo still follows scroll (the user drives it); ambient loops are off.

## Components
- Stage: Mac display (SVG scene, viewBox 1440x900) plus keyboard (desktop) or key pills (phone).
- Step: one narration block per demo step. Active step full opacity, others 0.28.
- Playground: canvas with a small tool bar; real drawing keys work.
