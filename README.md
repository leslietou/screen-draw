<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="Screen Draw app icon">
</p>

<h1 align="center">Screen Draw</h1>

<p align="center">
  Draw on top of anything on your Mac. Built for recording Looms: instant, out of the way, no tweaking.
</p>

<p align="center">
  <a href="https://screendraw.crispyapps.studio"><b>Website and interactive tour</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/leslietou/screen-draw/releases/latest/download/ScreenDraw.zip"><b>Download for Mac</b></a>
</p>

![Screen Draw marking up a slide: a box around the title, a circle on +42%, an arrow to the tallest bar, a highlight and handwritten "Ship it!"](docs/hero.jpg)

Native macOS app (Swift, AppKit and SwiftUI). macOS 13 or later, on Apple silicon and Intel. Free and open source under the MIT license.

## Install

1. Download [ScreenDraw.zip](https://github.com/leslietou/screen-draw/releases/latest/download/ScreenDraw.zip) and unzip it.
2. Drag ScreenDraw into Applications and open it.
3. macOS says it can't check the app, because Screen Draw isn't notarized by Apple yet. Click Done.
4. Open System Settings > Privacy & Security, scroll down and click Open Anyway.
5. Press ⌥⇧D to start drawing.

Or install from Terminal in one line. This downloads the latest version into Applications, clears macOS's download block and opens it ([see the script](site/install.sh)):

```bash
curl -fsSL https://screendraw.crispyapps.studio/install.sh | bash
```

## Build from source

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
The magnifier, zoom and screenshots need Screen Recording. The first time you use one, Screen Draw opens the Screen Recording page in System Settings and shows a card with its icon: drag the icon into the list, turn it on, then click Reopen Screen Draw on the card.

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
| Magnifier | ⌥⇧M |
| Zoom | ⌥⇧Z |
| Click-through mode | ⌥⇧I |
| Copy screenshot | ⌥⇧C |

Every other action can get a global shortcut too: start, stop, wider, thinner, set width, undo, redo, clear, toggle fade, every tool and color, spotlight bigger and smaller, magnify more, magnify less, switch magnifier and zoom, and save screenshot. They ship unassigned.

Pressing ⌥⇧D with the pointer on another display moves drawing to that display instead of stopping.

## While drawing

| Key | Action |
|---|---|
| P or X | Pen (smooth, hand-drawn look) |
| H | Highlighter |
| L | Line |
| A | Arrow |
| V | Select (click to select, drag to move) | | R | Rectangle |
| C or O | Ellipse |
| T | Text |
| E | Eraser (removes whole marks) |
| 1 to 5 | Favorite colors |
| G | Random gradient |
| [ and ] | Thinner and wider |
| W | Preset width |
| F | Fade on or off |
| I | Click-through mode on or off |
| D | Diamond |
| S | Save a screenshot to your chosen folder |
| Esc | Stop drawing (commits text first) |
| ⌘Z, ⇧⌘Z | Undo, redo |
| ⌘Delete | Clear all |
| ⌘C, ⌘V, ⌘X, ⌘A | Copy, paste, cut, select all marks |
| Delete | Delete selected marks |

Single keys are customizable in Settings > Shortcuts. The ⌘ keys, Delete and Esc are fixed. X also picks the pen and O the circle, unless you assign them to something else.

Modifiers while drawing:

- **Shift**: straight line at 45 degree steps, perfect square, perfect circle, straight highlighter.
- **Option**: semi-transparent fill for rectangle and ellipse.
- **Control**: keep this mark. It never fades.
- **Select tool (V)**, the arrow at the start of the toolbar: click a mark to select it, drag empty space to select several, drag a selection to move it.
- **⌘ click or drag**: select marks. Drag a selection to move it. ⇧⌘ click adds to the selection. Works with any tool.
- **Hold Fn**: click through to the app below (advance slides, pause video). Release to draw again.
- **Scroll while typing**: resize the text.

Tablet pressure works with Wacom, XP-Pen and Apple Pencil over Sidecar.

## Whiteboard

⌥⇧W covers the display under the pointer with a plain board. A second toolbar row holds the flowchart tools. Press ⌥⇧W again to go back to your screen. The board stays for the session, and across launches when "Remember drawings" is on.

- **The board has no edges.** Pinch or ⌘ + scroll to zoom out (down to 25%) and in (up to 400%). Scroll to move around; with a mouse, Shift + scroll moves sideways. ⌘− and ⌘+ step the zoom, and ⌘0 or the percentage on the board toolbar goes back to 100%. Each board keeps its view until you quit.
- **Arrows stick to shapes.** Start or end an arrow near a rectangle, ellipse or diamond and it snaps to the edge. Move the shape and the arrow follows. Drag an arrow on its own to detach it.
- **Text in shapes.** Double-click a shape and type. Text centers and wraps, and shrinks to fit. Double-click an arrow to label it.
- **⌘ arrow key** with one shape selected adds a linked copy of the shape in that direction and starts its label.
- **Elbow arrows**: switch in the board toolbar. Selected arrows switch too.
- **⌥ drag** a selection to duplicate it.
- **⌘G** groups, **⇧⌘G** ungroups. Clicking one grouped mark selects the group.
- **Align and distribute** from the board toolbar.
- **⌘'** turns snap to grid on or off.
- **Hand-drawn or clean look**, and shape fill: none, hatch, cross-hatch or solid.
- **Export** the board as PNG or SVG from the board toolbar. It saves every shape, including ones off screen. Export draws from your shapes, so it needs no permission.

On the board, Esc first clears the selection. Press it again to leave.

## Spotlight, magnifier, zoom and screenshots

- **Spotlight (⌥⇧S)** dims everything except a circle, rounded rectangle or squircle around the pointer. Set the size and dim in Settings > More tools.
- **Magnifier (⌥⇧M)** is a glass that follows the pointer.
  - While it's on, ⌃[ and ⌃] make it smaller and bigger, and ⌃− and ⌃= magnify less and more. Screen Draw only takes those keys while the magnifier is on.
  - While you're drawing, ⌘ + scroll changes how much it magnifies.
- **Zoom (⌥⇧Z)** zooms the whole screen. Pressing ⌥⇧Z while the magnifier is on switches straight to zoom, and ⌥⇧M switches back.
  - It starts at the pointer and stays put. Pinch or ⌘ + scroll to zoom toward the pointer. Scroll, or drag with the mouse, to move around.
  - Esc exits, and so does ⌥⇧Z. Zooming all the way out stops at 100%. A label at the top shows the level and "Esc to exit" for a moment.
  - You can keep drawing while zoomed: marks grow with it and land under the pen. While a drawing tool is on, dragging draws; scroll still moves around.
  - Set the level, view size, shape, border and dim in Settings > More tools.
- **Copy screenshot (⌥⇧C)**, also on the toolbar, puts the whole display on the clipboard, drawings included. The toolbar and cursor highlight are left out.
  - A preview shows in the corner for a few seconds. Click it to crop: drag over the part you want, then press Return. The crop replaces the full screenshot on the clipboard. Esc keeps the full one.
- **Save screenshot**: S while drawing saves the display to a folder you pick once.

## Modes

- **Draw mode** (default): the screen under the pointer catches the mouse. Other displays stay usable. Hold Fn to click through.
- **Click-through mode**: clicks, scrolling and typing reach your apps while drawings stay visible. Hold Fn to draw. The menu bar stays usable. Since your typing goes to your apps, I can't turn it off: press ⌥⇧I, or the toolbar button.
- **Caps Lock option**: set the switch key to Caps Lock and it works like a held Fn, as a press-once switch.

## URL actions

Every action runs from a `screendraw://` link, so Stream Deck, Raycast and Shortcuts can trigger it. Test one in Terminal with `open -g screendraw://toggle`.

| URL | Action |
|---|---|
| `screendraw://toggle` | Annotate screen on or off |
| `screendraw://start` | Start annotating |
| `screendraw://stop` | Stop annotating |
| `screendraw://click-through` | Click-through mode on or off |
| `screendraw://halo` | Cursor highlight on or off |
| `screendraw://halo-bigger` | Cursor highlight bigger |
| `screendraw://halo-smaller` | Cursor highlight smaller |
| `screendraw://toolbar` | Show or hide the toolbar |
| `screendraw://whiteboard` | Whiteboard on or off |
| `screendraw://spotlight` | Spotlight on or off |
| `screendraw://magnifier` | Magnifier on or off |
| `screendraw://zoom` | Zoom on or off |
| `screendraw://select` | Select tool | | `screendraw://pen` | Pen |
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
| `screendraw://zoom-in` | Magnify more (zoom in while zoomed) |
| `screendraw://zoom-out` | Magnify less (zoom out while zoomed) |
| `screendraw://zoom-mode` | Switch between the magnifier and zoom |
| `screendraw://screenshot` | Save a screenshot with drawings |
| `screendraw://screenshot-copy` | Copy a screenshot with drawings |
| `screendraw://settings` | Open Settings |

Aliases: `annotate` and `draw` mean `toggle`, `on` and `off` mean `start` and `stop`, `cursor` means `halo`, `board` means `whiteboard`.

Use `open -g` so the link does not bring Screen Draw to the front.

## Settings

**General**
- Show Screen Draw in: menu bar, Dock, or both (default both). Right-click the Dock icon for the main actions.
- Switch key: hold Fn, Caps Lock, or either one (default Fn). It swaps drawing and clicking, and in click-through mode it's how you draw. It can't be turned off, so click-through mode always has a way back to drawing. Caps Lock also types capitals while it's on.
- Remember drawings (default off): marks stay when you press Esc and come back the next time you open Screen Draw.
- Show the tool and color next to the cursor (default on).
- Show short messages on screen (default on).

**Drawing**
- Five favorite colors (red, yellow, green, blue, white by default).
- The width the W key jumps to. The current width lives on the toolbar.
- Text font, default size, and hiding the "Type here" placeholder.
- Fade timing: 0 to 10 seconds (default 3). Turn fade on and off on the toolbar or with F. Marks fade together, the set time after your last mark. Hold Control while drawing to keep a mark.

**Cursor highlight**
- Show always, only while moving, or only on click. Turn it on and off from the toolbar or the menu.
- Shape: circle, squircle, rhombus. Color, size, ring thickness, opacity (default 75%).
- Dashed ring, glow, gentle pulse.
- Click animations: left and right click each on or off, each with its own color. Right clicks show a dashed double ring.

**More tools**
- Whiteboard: board color. The look, fill, arrow style and grid are on the board's toolbar row.
- Spotlight: shape, size, dim.
- Magnifier: magnification, size, shape, dim outside.
- Zoom: level.
- Screenshot folder.

**Shortcuts**
- Global shortcuts and drawing keys, each with "Restore defaults" and "Clear all".
- Warnings for duplicates, for shortcuts that take over ⌘Z, ⇧⌘Z and other system keys, and for shortcuts macOS refuses.

## Toolbar and menu

The toolbar's right end has buttons for Whiteboard, Cursor highlight, Spotlight, Magnifier, Zoom and Click-through mode (each lights up while on), then Copy screenshot and a gear for Settings. Hover any button for its name and shortcut.

Menu bar icon and Dock menu: Annotate screen, Whiteboard, Cursor highlight, Spotlight, Magnifier, Zoom (each flips to "Turn off …" when on), Clear, Show or hide toolbar, Settings, Quit.

## Website

The tutorial site lives in `site/` and is published to https://screendraw.crispyapps.studio by the GitHub Action in `.github/workflows/deploy-site.yml`. It deploys only when a push to main changes `site/`. Vercel's own Git connection is off for this project, so pushes never start a Vercel build by themselves. The Action needs a `VERCEL_TOKEN` repository secret.
