# Screen Draw

Draw on top of anything on your Mac. Built for recording Looms: instant, out of the way, no tweaking.

Native macOS app (Swift, AppKit and SwiftUI). macOS 13 or later. Apple Silicon.

## Run it

```bash
./run.sh
```

This builds a release copy into `build/ScreenDraw.app` and opens it. Needs only the Xcode Command Line Tools (`xcode-select --install`).

Run the checks with:

```bash
swift run ScreenDrawSelfTest
```

## Permissions

Annotation, the cursor highlight, the whiteboard and spotlight need no permission.
Zoom and screenshots need Screen Recording. Screen Draw asks the first time you use one of them.

If holding Fn opens the emoji picker, open System Settings > Keyboard and set "Press 🌐 key to" to "Do Nothing".

## Global shortcuts

These work in any app. Change them in Settings > Shortcuts.

| Action | Default |
|---|---|
| Annotate screen (start or stop) | ⌥⇧D |
| Cursor highlight | ⌥⇧H |
| Cursor highlight bigger | ⌥⇧= |
| Cursor highlight smaller | ⌥⇧- |
| Toggle toolbar | ⌥⇧T |
| Whiteboard | ⌥⇧W |
| Spotlight | ⌥⇧S |
| Zoom | ⌥⇧Z |

Every other action can get a global shortcut too: start, stop, interactive mode, wider, thinner, set width, undo, redo, clear, toggle fade, every tool and color, spotlight bigger and smaller, zoom in, zoom out, zoom mode, save screenshot and copy screenshot. They ship unassigned.

Pressing ⌥⇧D with the pointer on another display moves drawing to that display instead of stopping.

## While drawing

| Key | Action |
|---|---|
| P or X | Pen (smooth, hand-drawn look) |
| H | Highlighter |
| L | Line |
| A | Arrow |
| R | Rectangle |
| C or O | Ellipse |
| T | Text |
| E | Eraser (removes whole marks) |
| 1 to 5 | Favorite colors |
| G | Random gradient |
| [ and ] | Thinner and wider |
| W | Preset width |
| F | Fade on or off |
| I | Interactive mode on or off |
| D | Diamond |
| S | Save a screenshot to your chosen folder |
| Esc | Stop drawing (commits text first) |
| ⌘Z, ⇧⌘Z | Undo, redo |
| ⌘Delete | Clear all |
| ⌘C, ⌘V, ⌘X, ⌘A | Copy, paste, cut, select all marks |
| Delete | Delete selected marks |

Single keys are customizable in Settings > Shortcuts. The ⌘ keys, Delete and Esc are fixed. The box, diamond, arrow, line, pen, text and eraser keys are single letters; X also picks the pen and O the circle, unless you assign them to something else.

Modifiers while drawing:

- **Shift**: straight line at 45 degree steps, perfect square, perfect circle, straight highlighter.
- **Option**: semi-transparent fill for rectangle and ellipse.
- **Control**: keep this mark. It never fades.
- **⌘ click or drag**: select marks. Drag a selection to move it. ⇧⌘ click adds to the selection.
- **Hold Fn**: click through to the app below (advance slides, pause video). Release to draw again.
- **Scroll while typing**: resize the text.

Tablet pressure works with Wacom, XP-Pen and Apple Pencil over Sidecar.

## Whiteboard

⌥⇧W covers the display under the pointer with a plain board. A second toolbar row holds the flowchart tools. Press ⌥⇧W again to go back to your screen. The board stays for the session, and across launches when "Keep drawings" is on.

- **Arrows stick to shapes.** Start or end an arrow near a rectangle, ellipse or diamond and it snaps to the edge. Move the shape and the arrow follows. Drag an arrow on its own to detach it.
- **Text in shapes.** Double-click a shape and type. Text centers and wraps, and shrinks to fit. Double-click an arrow to label it.
- **⌘ arrow key** with one shape selected adds a linked copy of the shape in that direction and starts its label.
- **Elbow arrows**: switch in the board toolbar or Settings. Selected arrows switch too.
- **⌥ drag** a selection to duplicate it.
- **⌘G** groups, **⇧⌘G** ungroups. Clicking one grouped mark selects the group.
- **Align and distribute** from the board toolbar.
- **⌘'** turns snap to grid on or off.
- **Hand-drawn or clean look**, and shape fill: none, hatch, cross-hatch or solid.
- **Export** the board as PNG or SVG from the board toolbar. Export draws from your shapes, so it needs no permission.

On the board, Esc first clears the selection. Press it again to leave.

## Spotlight, zoom and screenshots

- **Spotlight (⌥⇧S)** dims everything except a circle, rounded rectangle or squircle around the pointer. Set the size and dim in Settings > More tools.
- **Zoom (⌥⇧Z)** shows a magnifier that follows the pointer, or zooms the whole screen. You can keep drawing while the whole screen is zoomed: marks grow with it and land under the pen. Set the level, view size, shape, border and dim in Settings > More tools.
- **Screenshots**: S while drawing saves the display, drawings included, to a folder you pick once. The copy shortcut puts it on the clipboard instead. The toolbar and cursor highlight are left out.

## Modes

- **Draw mode** (default): the screen under the pointer catches the mouse. Other displays stay usable. Hold Fn to click through.
- **Interactive mode**: clicks, scrolling and typing reach your apps while drawings stay visible. Hold Fn to draw. The menu bar stays usable.
- **Caps Lock option**: Caps Lock works like a held Fn, as a press-once switch.

## URL actions

Every action runs from a `screendraw://` link, so Stream Deck, Raycast and Shortcuts can trigger it. Test one in Terminal with `open -g screendraw://toggle`.

| URL | Action |
|---|---|
| `screendraw://toggle` | Annotate screen on or off |
| `screendraw://start` | Start annotating |
| `screendraw://stop` | Stop annotating |
| `screendraw://interactive` | Interactive mode on or off |
| `screendraw://halo` | Cursor highlight on or off |
| `screendraw://halo-bigger` | Cursor highlight bigger |
| `screendraw://halo-smaller` | Cursor highlight smaller |
| `screendraw://toolbar` | Show or hide the toolbar |
| `screendraw://whiteboard` | Whiteboard on or off |
| `screendraw://spotlight` | Spotlight on or off |
| `screendraw://zoom` | Zoom on or off |
| `screendraw://pen` | Pen |
| `screendraw://line` | Line |
| `screendraw://arrow` | Arrow |
| `screendraw://rectangle` | Rectangle |
| `screendraw://ellipse` | Ellipse |
| `screendraw://text` | Text |
| `screendraw://highlighter` | Highlighter |
| `screendraw://eraser` | Eraser |
| `screendraw://color1` to `screendraw://color5` | Favorite color 1 to 5 |
| `screendraw://color?index=3` | Favorite color by number |
| `screendraw://gradient` | Random gradient |
| `screendraw://wider` | Wider line |
| `screendraw://thinner` | Thinner line |
| `screendraw://width?value=8` | Set line width (without a value, uses the preset width) |
| `screendraw://undo` | Undo |
| `screendraw://redo` | Redo |
| `screendraw://clear` | Clear all |
| `screendraw://fade` | Fade on or off |
| `screendraw://spotlight-bigger` | Spotlight bigger |
| `screendraw://spotlight-smaller` | Spotlight smaller |
| `screendraw://zoom-in` | Zoom in |
| `screendraw://zoom-out` | Zoom out |
| `screendraw://zoom-mode` | Switch between magnifier and whole screen |
| `screendraw://screenshot` | Save a screenshot with drawings |
| `screendraw://screenshot-copy` | Copy a screenshot with drawings |
| `screendraw://settings` | Open Settings |

Aliases: `annotate` and `draw` mean `toggle`, `on` and `off` mean `start` and `stop`, `cursor` means `halo`, `board` means `whiteboard`.

Use `open -g` so the link does not bring Screen Draw to the front.

## Settings

**General**
- Show Screen Draw in: menu bar, Dock, or both (default both). Right-click the Dock icon for the main actions.
- Interactive mode (default off).
- Hold Fn to switch between drawing and clicking (default on).
- Caps Lock switches too (default off). Caps Lock also turns on capitals while it is on.
- Keep drawings when annotation turns off and across launches (default off).
- Show the tool and color next to the cursor (default on).
- Show short tips on screen (default on).

**Drawing**
- Five favorite colors (red, yellow, green, blue, white by default).
- Line width and preset width.
- Text font, default size, and hiding the "Type here" placeholder.
- Fade: on or off, after 0 to 10 seconds (default 3). Marks fade together, the set time after your last mark. Hold Control while drawing to keep a mark.

**Cursor highlight**
- On or off. Show always, only while moving, or only on click.
- Shape: circle, squircle, rhombus. Color, size, ring thickness, opacity (default 75%).
- Dashed ring, glow, gentle pulse.
- Click animations: left and right click each on or off, each with its own color. Right clicks show a dashed double ring.

**More tools**
- Whiteboard: board color, hand-drawn look (default on), fill for new shapes, elbow arrows, snap to grid.
- Spotlight: shape, size, dim.
- Zoom: magnifier or whole screen, level, magnifier size and shape, border, dim outside.
- Screenshot folder.

**Shortcuts**
- Global shortcuts and drawing keys, each with "Restore defaults" and "Clear all".
- Warnings for duplicates, for shortcuts that take over ⌘Z, ⇧⌘Z and other system keys, and for shortcuts macOS refuses.

## Menu

Menu bar icon and Dock menu: Annotate screen, Whiteboard, Cursor highlight, Spotlight, Zoom (each flips to "Turn off …" when on), Clear, Show or hide toolbar, Settings, Quit.
