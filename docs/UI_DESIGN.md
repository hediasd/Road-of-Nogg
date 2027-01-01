# UI / UX Design

Status: authoritative for battle UI presentation. Last restyled 2026-08-03.

This document owns the *visual and interaction language* of the battle HUD:
the window frame, the selection cursor, the input model, the theme tokens, and
the split between game UI and developer UI. It does not own gameplay
semantics — turn structure and command meaning live in
[`GAME_DESIGN.md`](./GAME_DESIGN.md), and node ownership lives in
[`ARCHITECTURE.md`](./ARCHITECTURE.md).

This document is the contract: the six traits below are settled and
implemented. Unscheduled work belongs in [`BACKLOG.md`](../BACKLOG.md);
active implementation cycles live under [`plans/`](./plans/). This document
does not cite a plan item by name.

> **Where the named implementations live now (HXB-14).** Rules below cite
> `BattlePresentationController` and `PlayerTurnController` functions by name.
> Those files were the square battle's, and the hex migration retired them; the
> code they name is preserved in the independently runnable reference under
> `references/square-battle/`. The citations are kept because they record where
> each rule was derived and measured, which is still true. The hex battle's own
> equivalents are `battle/HexBattleController.gd` (scene
> lifecycle, party pacing) and `battle/HexBattleMemberTurn.gd`
> (one member's phases, cursor, undo). Where a rule names a function the hex
> battle has no counterpart for yet -- the action row's safe rect, the command
> menu's forecast text -- that surface has not been rebuilt on hex, and
> rebuilding it is open work rather than a rule that changed. The hex battle's
> own HUD is described in "Hex battle HUD" at the end of this document.

---

## 1. Reference and intent

The target is the supplied PS1-era dialogue-window language: a narrow
cool-white rim with a restrained violet cast, a near-black transparent body,
and a soft black silhouette that leaks beyond the frame. The first supplied
reference contributes the faint cool glow and compactness; the second supplies
the quiet deep body and smooth exterior overdraw.

We are adopting it because it solves three problems the current HUD has:

- **Legibility over a 3D scene.** A thin outlined rim, dark translucent body,
  and hard text outline keep the board visible without losing the UI.
- **Selection without occlusion.** A gutter cursor never covers row text or
  fights the rim for contrast, unlike a filled highlight bar.
- **Depth without modality.** Stacked windows show the player where they are in
  a menu tree without dimming or replacing the board.

### The six traits

All six are in scope. They are acceptance criteria, not aspiration.

| # | Trait | Rule |
|---|---|---|
| 1 | **Thin shared halo frame** | Every game window uses the shared `NoggWindow` halo, body, and rim from `NoggTheme`. No local border, shadow, or colour literal appears in game UI. |
| 2 | **Gutter cursor sprite** | Selection is a cursor node's position, never a background fill and never a text prefix. The cursor bobs continuously and tweens between rows, and sits in a reserved gutter clear of both the rim and the text. |
| 3 | **Stacked sibling windows** | A submenu is its own window opening to the right of its parent. The parent stays on screen with **both its rim and its content** tinted to the inactive state. The action row is the one exception, and only because it is not docked beside its child: it hides rather than dimming when the spell list opens (see §8). |
| 4 | **List rows and status cells** | Lists keep a left label and right-aligned value against the frame's inner edge; never centre or wrap them - hard-truncate instead (`OVERRUN_TRIM_CHAR`). Docked status readouts are the exception: fixed cells start at x=0, 192, and 384, keeping each label/value unit together. |
| 5 | **Paging, not scrolling** | Windows are fixed-height. Overflow pages, with a `n / m` footer window straddling the parent's bottom border, its arrows drawn rather than typed. |
| 6 | **Docked context windows** | Secondary readouts (actor status, target info) dock to fixed screen corners and never move or resize with content. |

---

## 2. What a Theme is, and why we need one

A **`Theme`** is a Godot resource that maps `(control class, property name)`
to a value, and is inherited down the node tree from whatever Control or
Window it is assigned to. Assign one `Theme` at the battle `CanvasLayer`'s root
Control and every `Label`, `Button`, and `PanelContainer` beneath it picks up
its fonts, colours, styleboxes, and spacing constants automatically.

Three kinds of entries matter to us:

- **StyleBox** — the drawn background of a control (`Panel/panel`,
  `Button/normal`, `Button/hover`, …). This is where the window frame lives.
- **Font / font size / font colour** — including `font_outline_color` and
  `outline_size`, which is how we get the hard black outline that makes text
  survive over a bright 3D scene.
- **Constants** — separations, margins, and paddings.

The project uses a code-built `Theme` at the game UI root. `NoggTheme.gd` is
the single source of truth for game-window colours, fonts, spacings, and
styleboxes; the practical consequence is that a restyle stays a shared-system
change instead of a collection of drifting local edits.

### How we author it

**As GDScript, not as a hand-written `.tres`.** `NoggTheme.gd` exposes the
token constants and a `build_game_theme()` / `build_dev_theme()` pair that
return fully-populated `Theme` objects.

The tradeoff is deliberate: a `.tres` gives live preview in the Godot editor,
which we lose. In exchange we get a theme that is diffable in review, editable
without opening the editor, and — decisively for this repository — safely
editable by an agent, which a 400-line serialised `.tres` with `SubResource`
back-references is not. The project builds all of its UI procedurally already,
so a code-built theme is also the consistent choice.

**The tokens are the contract.** No colour literal may appear anywhere in
`battle/`, `ui/`, `effects/`, `worldmap/`, and `map_editor/` outside `NoggTheme.gd`. That single rule is what makes the
whole restyle a one-file edit next time.

---

## 3. Design tokens

### Game palette

| Token | Value | Use |
|---|---|---|
| `WINDOW_FILL` | `#131007` @ `0.86` | Warm dark translucent body; the board reads through it, and the font's drop shadow reads against it |
| `WINDOW_FILL_DEEP` | `#010102` @ `0.90` | Confirm/modal body that must not be read through |
| `HALO_FILL` | `#000000` @ `0.28` | Expanded soft backplate outside the rim |
| `HALO_SHADOW` | `#000000` @ `0.58` | Smooth exterior shadow, never neon glow |
| `FRAME_ACTIVE` | `#E6E0FF` | Pale-violet rim for the window holding focus |
| `FRAME_INACTIVE` | `#625B78` | Subdued rim for a parent window whose child has focus |
| `TEXT_PRIMARY` | `#F4F1FF` | Row labels |
| `TEXT_DIM` | `#827C96` | Disabled entries |
| `TEXT_ACCENT` | `#FFD766` | Right-column values and headings |
| `TEXT_FORECAST` | `#B8D9FF` | Damage/hit forecast line |
| `CURSOR` | `#FFC63A` | Selection cursor |
| `OUTLINE` | `#000000` | Opaque font outline |

Layout tokens that matter to more than one item:

| Token | Value | Meaning |
|---|---|---|
| `FRAME_RING_PX` | 2 | Thin rim thickness in screen pixels |
| `WINDOW_CORNER_RADIUS` | 6 | Shared rounded geometry for halo, body, and rim |
| `HALO_OUTSET` | 6 | Extra backplate extent beyond the layout bounds |
| `HALO_SPREAD` | 10 | Soft black shadow spread in screen pixels |
| `CONTENT_INSET` | 12 | Rim plus 10 px breathing room; where content starts |
| `ROW_HEIGHT` | 26 | Body-font line box plus 2 px air |
| `ROW_CAPACITY_DEFAULT` | 8 | Rows per window before paging |

`ROW_HEIGHT` cannot go below the font height - a `Label` enforces its own
minimum, so a smaller value is silently ignored rather than tightening further.

Animation timings live in `NoggTheme.gd` for the same reason as the colours:
the window, the cursor, and the pager all read them, and drift between them
would read as three different menus.

`FRAME_ACTIVE` -> `FRAME_INACTIVE` is a **tween over 0.12 s**, not a snap. It
is the only thing telling the player which window their arrow keys are driving.

### Dev palette

Deliberately drab, and deliberately not on-brand. Developer controls must never
be mistakable for game affordances.

| Token | Value |
|---|---|
| `DEV_FILL` | `#101418` @ `0.92` |
| `DEV_BORDER` | `#3A4450`, 1px, square corners |
| `DEV_TEXT` | `#C6CED8` |

### Typography

- **Game:** `assets/Fonts/NoggTerminal_NoggTerminal.res` — **Nogg Terminal**,
  the in-house bitmap face described in the next section. Drawn on an 8 x 12
  design cell with an 8-unit monospace advance, so at the shipping x2 scale it
  is a **24 px body with a 16 px advance**. Sizes are `FONT_SIZE_*_UNITS *
  ui_scale` and must stay whole multiples of 12; the face floors anything else.
  Default edge treatment is the drop shadow (`SHADOW_OFFSET`, `SHADOW_COLOR`),
  not the halo — see "Edge treatment" below.
- **Dev:** `assets/Fonts/Roboto-Regular.ttf` at `13`, no outline. A dynamic
  face, so it is exempt from the whole-multiple rule.

**The face is a third wider than the XenoText it replaced** — 16 px advance
against 12 px at the same size — so every window width in `NoggTheme` was
re-measured against it on adoption rather than inherited. `PROMPT_WIDTH`,
`FORECAST_WIDTH` and `TURN_ORDER_WIDTH` had to grow; `COMMAND_WIDTH`,
`SPELL_WIDTH` and `STATUS_WINDOW_WIDTH` already had the headroom. Re-measure
every width if the face, a font size unit, or `CONTENT_INSET` changes — §8
carries the method and what it has to produce.

`xenotext.otf` stays in the repo as `XENOTEXT_FONT_PATH` and remains selectable
in the VFX debug scene's text specimen (`--text-font=game`) for comparison. `Shining Force 2.ttf` and `PressStart2P` remain
non-shipping candidates for the reasons recorded before this migration.

### Nogg Terminal — the in-house pixel face

A bitmap face drawn for this project, in the register of the `.hack` system
font: monospaced, octagonal, flat-terminalled, generously spaced. It is **not
the shipping UI face** — see the adoption cost at the end of this section — but
it is fully built and testable.

**It is authored as text, not as an image.** `assets/Fonts/NoggTerminal_glyphs.txt`
holds every glyph as ASCII art and is the only file anyone edits. The atlas PNG
and the `FontFile` beside it are build outputs of
`tools/bake_bitmap_font.gd`. That inversion is the whole point: a glyph tweak
is a one-line diff a reviewer can read, rather than an opaque binary blob, and
the baker validates the source strictly enough that a malformed glyph fails the
build instead of shipping as a garbled letter.

The grid: an 8 x 12 cell, advance 8, ascent 9, descent 3. Rows 1-8 are the
cap/ascender band, rows 4-8 the x-height band, rows 9-10 descenders. Bodies
occupy columns 1-6; symmetric glyphs use columns 1-5 so their centre stem lands
on column 3.

Five style rules keep 95 hand-drawn glyphs reading as one face, and are
restated at the top of the source so they are in front of whoever edits it:
one-pixel stroke everywhere; round letters are octagons with corners clipped
exactly one pixel; terminals flat and grid-aligned; diagonals are single-pixel
staircases; counters at least two pixels wide so they survive the retro
viewport's downsample.

**Two things about it behave unlike a dynamic font, and both are load-bearing.**

*Sizes are whole multiples only.* The face declares `fixed_size = 12` with
`FIXED_SIZE_SCALE_INTEGER_ONLY`, so size 24 renders at exactly 2x and 36 at 3x.
A size that is not a multiple of 12 is floored rather than interpolated — which
is correct, but means `FONT_SIZE_FOOTER = 20` has no honest rendering.

*Outlines are baked, and `outline_size` is a cache key rather than a pixel
count.* Godot cannot synthesize an outline for a bitmap face, so widths 1 and 2
(in design pixels) are dilated into the atlas up front. Requesting a width with
no baked variant draws **no outline at all**, silently. Pass the design width
unscaled: the text server applies the fixed-size scale to whatever variant it
finds, so requesting 1 at size 24 yields a two-device-pixel halo. Pre-scaling
squares the zoom.

#### Edge treatment: shadow, not halo

**The face's own treatment is a one-pixel drop shadow down and right, and that
is what the specimen defaults to.** The reference does the same: the dark edge
sits below-right of each glyph and the top-left terminals meet the background
bare, which reads as lit type on a panel.

A symmetric halo was the first attempt and it was wrong. On a face whose
strokes are exactly one design pixel, a halo of the same width doubles the
apparent weight of every letter and starts closing the counters — the five
style rules above are calibrated for a bare stroke, and wrapping each one in
dark defeats them. It reads as a sticker rather than as type.

The shadow is drawn by the label rather than baked, so unlike `outline_size`
its offset is a plain device-pixel count and **does** scale with the zoom. Keep
`shadow_outline_size` at zero: anything larger draws the shadow from the
outline atlas and reintroduces the thickening the shadow exists to avoid.

The halo is kept, and kept baked, because the two are not interchangeable
everywhere. A shadow defends one side only. Text over a bright, arbitrary 3D
board — the case `NoggTheme.OUTLINE` was introduced for — can still need the
halo, and dropping it would trade a legibility guarantee for an aesthetic one.
Which wins where is settled by looking, in the specimen, against the actual
backdrop. Note that neither shows up against `WINDOW_FILL`: a dark treatment on
a near-black panel is invisible by construction, so judge edge treatments over
the board, never in a window.

**Adopting it would move layout.** Its 16 px advance at size 24 is a third
wider than XenoText's 12 px, so every width measured in §8 would need
re-measuring and the recovered breathing room described above would be spent.
That is a deliberate decision to take on its own, not a side effect of the face
existing.

#### Pixel fidelity: fixed by scaling tokens, not the canvas

**Historical bug, fixed by the native-canvas UI scaling change — kept here
because the reasoning still governs how geometry is authored.** `project.godot` used to set
`window/stretch/mode = "canvas_items"` with `aspect = "expand"` and author no
`viewport_width`/`viewport_height`, so Godot fell back to its 1152 x 648
default and scaled the whole canvas by `window_size / 1152`. At 1340 x 754 that
was x1.163. Combined with the project's nearest texture filter
(`textures/canvas_textures/default_texture_filter = 0`), a fractional factor
duplicated some pixel rows and dropped others: a one-design-pixel stroke landed
as two device pixels in places and three in others, within the same word. **No
font configuration could fix this** — it is a canvas problem, not a typography
one.

**It was not specific to Nogg Terminal, and it was not new.** Captured side by
side at 1340 x 754, XenoText's stems were uneven in exactly the same way: it is
also a pixel face, rendered with antialiasing and hinting disabled, so
rasterizing it at `24 x 1.163` produced stem widths the design never intended.
The shipping UI had been mildly wrong at most window sizes all along; the
bitmap face only made it obvious, because uniform strokes are its whole
premise.

The project's smooth chrome was **not** affected, and the distinction is what
made a fix affordable. `StyleBoxFlat` rims, rounded bodies and halos are
redrawn at whatever size they are given rather than resampled, so a fractional
factor cost them nothing — captured at the same two sizes, the window rim was
indistinguishable. The UI was therefore two families: resolution-independent
chrome that did not care, and resolution-dependent content — both fonts, and
the small-integer geometry in `MenuCursor`, `PagerArrow` and `ResonanceBar` —
that did. Only the second family needed defending.

**The fix: stop scaling the canvas, scale the tokens.** `project.godot` now sets
`window/stretch/mode = "disabled"` — nothing is ever resampled, and a device
pixel is a real pixel. `NoggTheme` carries `ui_scale` (default 2, matching what
the pre-fix constants already encoded) and every geometry token is authored in
*design units*, multiplied by `ui_scale` through `NoggTheme.configure()` /
`configure_for_window_height()`. `_static_init()` derives them all together on
class load, and `_scaled()`/`_scaled_int()` round every result to a whole
device pixel — that guarantee lives at the token layer once, rather than being
hoped for at each `_draw()`.

**`ui_scale` is fixed for the process lifetime.** `BattlePresentationController`
calls `configure_for_window_height()` as the first statement of `_ready()`,
before any Theme is built, and never calls it again. This was a deliberate
scope decision, not an oversight: changing `ui_scale` after Theme resources are
already built and assigned would desync two kinds of reader — a `Theme`'s font
size and styleboxes are copied in at build time and would keep the old scale,
while code that reads a token directly at draw time (`NoggWindow`'s cursor
gutter math, `MenuCursor`'s accessors) would see the new one immediately. That
disagreement is worse than not rescaling at all, and correcting it needs a
rebuild-and-relayout path for every open window, not attempted in this cycle.

Measured at 1152 x 648 (x1.000, the historical baseline) every stroke was
exactly two device pixels; at 1340 x 754 (x1.163) stroke widths varied within a
single word — this was the finding that motivated the fix. The VFX debug
scene's Canvas stretch control (or `--stretch=`) can still reproduce that
fractional behavior on demand under the `legacy_fractional` preset, for
comparison; `native` matches the shipping project default. The text specimen's
pixel-fidelity readout still reports the live canvas factor, which is now x1
everywhere.

**A related finding, measured while building the fix:** a bitmap face whose
glyphs are injected into the cache does not survive a content-scale change.
Oversampling changes with the scale, that clears cached glyph data, and this
face has no source bytes to re-rasterize from — so every string falls back to a
system font with ascent and descent reported as zero. Fixing the canvas scale
at `disabled` removes the failure mode entirely, because oversampling then
never changes at runtime — this is a second, independent reason the project chose
`disabled` over an integer-scaled `canvas_items` mode. The specimen still
watches the scale and rebuilds defensively (it exercises every stretch preset,
including the ones that do change scale), but shipping code no longer needs to.

#### Looking at it

The text specimen lives in the VFX debug scene (`scenes/VFXDebugScene.tscn`),
not in a flat preview page, because the only question that matters about a UI
face is whether it survives what it actually sits on — a lit board, at the
retro viewport's downsample, under the CRT pass. The specimen draws on its own
CanvasLayer at `GAME_LAYER`, so it composites exactly the way the shipping HUD
composites.

Press `X` to toggle it and `R` to re-parse `glyphs.txt` in place; editing a
glyph and pressing `R` is the authoring loop, and it is why the source is text.
Every control is also a flag (`--text`, `--text-font=`, `--text-sample=`,
`--text-scale=`, `--text-edge=`, `--text-edge-size=`, `--text-backdrop=`), so a specimen combines
with `--hide-hud`, `--capture-at=` and the scene's golden-frame comparison the
same way an effect does. The `charset` sample lays printable ASCII out sixteen
to a row, matching the baked atlas exactly: a glyph that looks wrong on screen
is findable in the atlas at the same coordinates.

### A skin's body size is a whole multiple of its face's nominal size

Both shipping faces are bitmaps with baked atlases, exact at one size:
`NoggBitmapFont` at 12 and `NoggHeraldFont.NOMINAL_SIZE` at 13. A body size that
is not that number, or a whole multiple of it, resamples a pixel font — which is
what the whole of "Pixel fidelity" above exists to prevent, and which a skin
switch makes newly easy to do by accident. **A skin may choose its face; it may
not choose an arbitrary size for it.**

This is a real constraint on what a skin can promise, not a formality. Nogg
Herald's nominal size is 13 against Nogg Terminal's 12, so a skin that adopts
Herald gets text one unit *taller*, never shorter. Herald reads smaller anyway,
because it is proportional with a 7-unit tabular digit advance, a 1-unit letter
gap and a negative kerning table, against Terminal's flat 8-unit monospace
advance — but that is a horizontal saving, and a skin wanting less vertical
weight has to find it in row pitch and window height instead.

### Glyph coverage is a hard constraint

Validate XenoText with `Font.has_char()` in the preview harness rather than by
eye. A missing glyph does not render as a visible tofu box: Godot silently
substitutes a system font, so the mismatch can look merely wrong rather than
broken.

**Rule: every UI symbol is drawn with `_draw()`, never typed.** The cursor and
pager arrows remain drawn even if XenoText provides a matching glyph. This
keeps UI weight and fallback behavior independent of the installed font.
### Casing: caps for chrome, mixed for names

Command labels and menu chrome render in **UPPERCASE** (`MOVE`, `UNDO`,
`< BACK`). Proper nouns — spell names, monster names — stay mixed-case
(`Lightningbolt`, `Blue Crowned Pidgeon`), as does prose like the prompt line.

Caps put the commands in the right register: they read as fixed menu chrome
rather than as content, which is the 16-bit console-menu convention the frame
is already imitating. Names are excluded because all-caps strips the
ascender/descender word shapes that make an *unfamiliar* name scannable, and
names are exactly the strings most likely to be long and truncated.

**This costs nothing in width.** The shipping font is monospace — measured
2026-07-31, every command label is byte-for-byte the same pixel width in either
case — so the §8 measurements are unaffected and the choice is purely
aesthetic.

Apply it at render time, never in the model. `PlayerTurnController` keeps
returning `"Undo Move"`; `PlayerCommandMenu.UPPERCASE_COMMANDS` is the single
switch, because those strings also feed logs and harness assertions.

For text truncation, use `TextServer.OVERRUN_TRIM_CHAR` (hard cut).
`OVERRUN_TRIM_ELLIPSIS` is not an option — `…` is one of the missing glyphs, so
every truncated row would pull in a fallback font for its final character.

---

## 4. The window system

### Smooth shared geometry

`assets/ui/MenuFull.png` remains in the repository but is no longer a runtime
window dependency. It was authored for a thick pixel-art bevel; scaling it down
cannot produce the smooth, restrained frame this contract now requires.

Every `NoggWindow` instead uses four procedural layers from `NoggTheme`, in
this draw order:

```text
NoggWindow (Control; clip_contents = false)  <- plain Control, never a Container
|- Halo (Panel): expanded translucent-black backplate and soft shadow
|- Body (Panel): near-black translucent rounded rectangle
|- Content (VBoxContainer): full rect, inset by CONTENT_INSET
`- Rim (Panel): transparent rounded rectangle with thin pale-violet border
```

The halo deliberately extends beyond the root Control, but has
`MOUSE_FILTER_IGNORE` and never contributes to layout. Halo, body, and rim take
the same `WINDOW_CORNER_RADIUS` from the theme. That single geometry source
prevents seams while allowing the halo to leak outside the box intentionally.

The root must not be a `Container`. A `PanelContainer` force-fits every child
into its stylebox content rect, which would inset the rim and cover the first
and last glyph of each row. Decorative panels are always input-transparent;
only interactive rows may stop pointer input.

### The cursor gets a reserved gutter

A window that hosts a `MenuCursor` indents its rows by `CURSOR_GUTTER_WIDTH`
on top of `CONTENT_INSET`, so the arrow occupies clear space rather than
overlapping the thin rim:

```text
0 .. 2 .... 6 ......... 16 ....... 24 ............
  |rim|      |<- cursor ->|        |<- text
                     (including bob)
```

Windows with no cursor - prompt, forecast, docked readouts - leave the indent
at zero; indenting them would only look misaligned. `CURSOR_WIDTH`,
`CURSOR_INSET`, and `CURSOR_GUTTER_WIDTH` all live in `NoggTheme` rather than
inside `MenuCursor`, because `NoggWindow` has to reserve space for a cursor it
never sees.

### Behaviour

- **Open:** scale `0.94 -> 1.0` and alpha `0 -> 1` over 0.10 s, `EASE_OUT`.
  Close is the reverse over 0.08 s. The halo follows the root's existing
  animation rather than receiving an independent lifecycle.
- **Focus:** `set_active(bool)` tweens the **rim tint and content tint**
  together over `TWEEN_FOCUS`. The black halo stays stable; it is depth, not a
  second focus indicator. A window never moves to show focus.
- **Sizing:** size on open, then hold. A window's height is fixed for the
  lifetime of one opening and pages never shrink it. Docked readouts keep their
  fixed capacity so changing values cannot jitter the layout.

### 4a-bis. HUD layouts and UI scale

`ui_scale` is selectable from the Graphics menu and defaults to **3**. It is not
a zoom: it shrinks the screen *measured in design units*. A 1152x648 window is
576x324 design units at scale 2 and **384x216** at scale 3, and every width in
the historical layout was measured for the first of those. The prompt alone is
560 units against a 384-unit screen.

So a bigger, still-pixel-sharp HUD is a layout change, not a font change.
`HudLayoutCatalog` carries two:

| | **roomy** | **compact** (default) |
|---|---|---|
| Content inset | 11 | **6** |
| Row pitch | 14 | **13** |
| Screen margin | 10 | **4** |
| Status cell offsets | 0 / 96 / 192 | **0 / 68 / 108** |
| Status window | 270 | **180** |
| Prompt | 560, 1 row | **290, 2 rows** |
| Spell / list capacity | 340, 8 rows | **330, 6 rows** |
| Forecast, Deep card | 340 / 320 | **330 / 310** |
| Fits | up to scale 2 | **up to scale 3** |

A layout is applied *after* the skin and wins on every token both name: a skin's
widths were measured for its face, but they were measured against a screen, and
which screen that is now depends on `ui_scale`. `PROMPT_ROWS` has no skin
counterpart at all — it is purely a fit decision, and the reason the compact
prompt wraps rather than clips.

**Compact's numbers are measured, not chosen.** The column offsets come from §8's
pairing rule applied to the real rows, and "the real rows" is the part that is
easy to get wrong: **every stat row carries an element cell pinned to column 2**
by `_append_resonance_cell()`, not only the HP row. So column 2 must clear the
ATK/SPD rows' *column 1*, not merely the HP row's column 0. Deriving it against
the HP row alone gave `[0, 68, 108]`, which shipped and overlapped DEF's value
by 20 units on screen.

The corrected grid is `[0, 60, 120]`, and it only fits because
`status_cell_text_gap_units` is layout-varying too. The gap sits inside every
fixed cell, so it multiplies along the row: at one body cell (12) it pushes
column 2 to 136 and the window to 200, and two 200-unit windows plus margins is
408 on a 384-unit screen. At 4 the window is 180 and two fit in 368.

The widths come from `debug/measure_compact_layout.gd`, and the width harness
asserts *both* layouts. Two harness bugs were worth more than the numbers they
produced: it measured the prompt on one line regardless of `PROMPT_ROWS`
(reporting compact 250 units short), and it approximated the resonance bar as
`3 × 8` when `RESONANCE_BAR_WIDTH` is `3 × 5 + 2 × 1.5 = 18`, overstating every
status requirement by six units. A harness that guesses at a constant the theme
already exports is measuring its own guess.

**The vertical fit is arithmetic.** At pitch 13 and inset 6 the prompt occupies
4..42, a six-row spell window 46..136, and the docked status windows 148..212.
A seven-row spell window ends at 149 and collides by a unit, which is why
`row_capacity_default` is 6 under compact.

**`HudLayoutCatalog.fits()` charges the two dock styles differently**, because
they are different: the prompt, forecast, spell and deep card are *centred*, so
they need only be no wider than the screen, while the two status windows are
*edge-docked* and pay `SCREEN_MARGIN` twice. Charging margins to the centred
windows reported `roomy` as not fitting at scale 2 — the configuration it was
measured for and has always shipped in.

### 4b. Bitmap text must be point-sampled

Both faces are baked bitmap atlases pinned to `fixed_size` with
`FIXED_SIZE_SCALE_INTEGER_ONLY`, so glyph quads scale by whole numbers. That is
necessary and was not sufficient: **the atlas is still sampled through the
canvas item's texture filter**, and the inherited default resolves to linear
regardless of `rendering/textures/canvas_textures/default_texture_filter` being
0.

Measured on a rendered capture at font size 36: ten luminance levels across the
glyph pixels with 10.5% of them intermediate. Forcing
`TEXTURE_FILTER_NEAREST` on the same string gives exactly two levels and zero
intermediate pixels. The same held at 24, **which is what every build has
shipped** — the HUD has been softly filtered all along, and raising `ui_scale`
only made it legible as blur rather than as softness.

**A bitmap face also has to be placed on whole pixels.** `NoggWindow` centres
each row's label with `_centre_y()`, which floors: a label at a fractional y
samples its atlas half a texel off and drops or doubles a row of pixels along
the glyph, which reads as the bottom of every character being shaved. It bites
only when `ROW_HEIGHT` and the line height differ by an odd number, so it never
appeared under roomy at scale 2 (28 against 24, offset 2) and appeared at once
under compact at scale 3 (39 against 36, offset 1.5).

`BattleUIBuilder._buildThemedRoot()` sets the filter on the HUD root rather than
per label: `CanvasItem.texture_filter` defaults to `TEXTURE_FILTER_PARENT_NODE`,
so one assignment reaches every window, row, cursor and card beneath it. Any
future harness that renders windows into its own `SubViewport` has to set
`canvas_item_default_texture_filter` to match, or it will show blur the game
does not have.

### 4a. Skins

The window language ships in two skins, chosen at runtime and persisted with the
other presentation options. A skin is a named set of *look* tokens, not a second
window system: both skins use the same `NoggWindow`, the same draw order, the
same focus behaviour, and the same paging and marquee rules.

**Brigandine Plate is the default.** A fresh install opens in it and it is
the fallback whenever a requested skin id is unknown; `nogg` stays in the
dropdown, one selection away. Note that changing the default moves nobody
who already has a `window_skin` persisted in `user://rendering.cfg` — a
saved choice outranks the default, which is the point of saving it — so a
profile that predates this change keeps rendering whatever it last chose.

| | **Nogg** | **Brigandine Plate** |
|---|---|---|
| Face, body size | Nogg Terminal, 12 units | **Nogg Terminal, 12 units — same face** |
| Frame | drawn: `StyleBoxFlat`, 3-unit radius | **art: `briganborders.png` as a nine-patch** |
| Halo | present, leaking `HALO_OUTSET` beyond the frame with a soft shadow | **absent; the node is not built** |
| Border | 1.0 unit, violet-cast `(0.902, 0.878, 1.0)` | **from the art** — `frame_ring_units` unread |
| Fill | warm `(0.075, 0.058, 0.042)` at 0.86 | **from the art**, black at 0.75 — `window_fill` unread |
| Content inset | 6 units, one value | **11 units, one value** |
| Row pitch | 13 units on a 12-unit cell | **14 units on a 12-unit cell** |
| Status cell offsets | 0 / 96 / 192 | 0 / 96 / 192 — same face, same offsets |
| Command, Spell, Prompt, Forecast | 110 / 340 / 470 / 340 | **90 / 340 / 560 / 340** |
| Status window, Pager, Deep card | 270 / 95 / 310 | **270 / 100 / 320** |
| Deep card capacity | 12 rows | **11 rows** |

Shared and never skin-varying: canvas layer numbers, the text colour roles,
every tween duration, the cursor's own geometry, and the marquee timings.

**The text colour roles are a known mismatch, not a case the reference is
silent on.** This section used to claim the reference "speaks to none of"
these. It does speak to colour: sampling the brightest three per cent of pixels
inside its dialogue panel gives `(0.9686, 0.9686, 0.9686)` — every glyph the
same neutral white, with no accent role at all. We paint every value column in
`TEXT_ACCENT (1.0, 0.843, 0.400)` gold, which is the most visible remaining
difference from the reference now that the face and fill are closer. It is left
alone deliberately: gold is load-bearing elsewhere — `BattlePresentationController`
uses it to mark HP below one third — so making the roles skin-varying is a
behaviour change to a gameplay signal, not a look change, and belongs to its own
cycle.

**Every width is a function of the face and the inset, so widths are per skin.**
They live in `WindowSkinCatalog` rather than as shared constants, and they are
not shared at the maximum of the two skins: a shared maximum would make the
tighter skin carry the looser one's slack, which is visible as exactly the empty
frame this skin exists to remove. Now that both skins share a face, the *only*
term that still differs is the inset — but the widths are still measured rather
than derived as `nogg + 10`, because `nogg`'s own numbers are authored rather
than measured and deriving from them would inherit slack that no measurement
supports. Brigandine Plate's are measured by one stated
rule — the worst real string the skin can render, plus at least five design
units of headroom, rounded up to a multiple of ten. The headroom is not
decoration: `PROMPT_WIDTH` once shipped 76 device pixels short of a real status
line, and a catalog gaining one longer monster name is all it takes to truncate
a window sized to its exact worst case.

`nogg`'s widths are its historical authored values rather than fresh output from
the same rule. The skin is frozen for this cycle and validation asserts it by
token, so re-deriving numbers that already ship would be a change nobody asked
for dressed as a measurement.

**The deep card's capacity is skin-varying, and that is arithmetic rather than
taste.** The card docks below the prompt and must stop short of the docked
status windows. `window_height_units()` is `inset * 2 + rows * pitch`, and
Brigandine Plate's larger inset and taller pitch leave room for
eleven rows where `nogg` fits twelve. Neither term follows the face, so the
switch to Terminal left the capacity exactly where it was. The deepest unit in the catalog builds 16
rows, so the card pages once under either skin — the capacity change costs a
page turn on nothing.

**`DEEP_CARD_TOP` is derived, not a literal**, for the same reason: it is the
prompt's bottom edge plus `WINDOW_STACK_GAP`, and both terms follow the skin.
Written as the literal 63 it was correct for `nogg` and put the card straight
through the prompt under Brigandine Plate.

### The frame is authored art

Brigandine Plate no longer draws its frame; it wears one.
`assets/ui/briganborders.png` is a 64x32 sheet carrying a single 24x23 box with
cut corners, a white border and its own translucent fill, applied as a
nine-patch. The skin carries three tokens for it — `frame_texture_path`, the
region, and the margins — and an empty path means "draw the frame instead",
which is what `nogg` sets. `nogg` is untouched by any of this.

**The region and margins are measured off the file, not chosen.** The region is
the art's exact bounding rect, `Rect2(0, 1, 24, 23)`. The margins are where the
art stops varying along each axis, which is the largest band that can stretch
without smearing the cut corners into the straight edges: left 8, and 7 on the
other three. Left differs by one because the box is 24 wide and 23 tall; that
asymmetry is the art's, reproduced rather than corrected.

**The art is point-scaled by `ui_scale`, not stretched by the nine-patch.**
`StyleBoxTexture.texture_margin_*` slices the *source*, so the style has no
scale of its own; letting it stretch a 24-pixel source across a 540-pixel window
would resample the one-pixel border into mush. `_rebuild_frame_texture()`
instead crops to the region and point-scales by the current `ui_scale` once per
`_recompute()`, and scales the margins to match. A missing or unreadable file
warns and falls back to the drawn frame: the look is what should fail, not the
HUD.

**Two tokens go unread under this skin**, and that is the cost of the art
carrying them. `window_fill` still holds the measured `(0, 0, 0)` at 0.55, but
the art bakes its own fill at 0.75, and painting both would darken the plate
twice. `frame_ring_units` is likewise the art's business now. Changing either
means editing the Aseprite source and re-exporting, not editing the catalog.

**The frame node moves with the frame.** `build_window_frame()` returns `null`
under an art skin — the same idiom `build_window_halo()` already uses — because
the body drew the border and a second panel over the rows would only cover
them. `NoggWindow` then retargets its focus tween at the body, so dimming an
unfocused window dims the whole plate, which is correct when the plate is one
surface.

**The repo's copy is an export.** The source is an Aseprite file kept outside
the repository; the PNG here does not update when it is edited. Re-export on
change.

**Frame filters are a debug affordance, in the Graphics menu only.**
`WindowFrameFilterCatalog` carries seven post-processing variants of the frame
art -- `none`, `deburr`, `coarse`, `hard`, `hard_coarse`, `dither`, `lossy` --
selectable live from the in-battle Graphics menu and persisted beside
`window_skin`. They exist to judge a possible change to the art in a real
battle before committing to redrawing it. **The intended end state is that the
art is redrawn and the game ships on `none`**: a filtered file and the source it
came from disagree forever, which is the trap `window_fill` fell into when it
was inherited rather than measured. The filter is deliberately absent from the
setup screen, which is player-facing.

Three of the seven record findings rather than offering a look:

- `hard` snaps every pixel to border, fill or nothing. It sounds right and is
  not: the reference *has* antialiasing along its diagonal, so removing all of
  it moves away from the reference rather than toward it.
- `dither` cannot work and is kept to show why. A nine-patch stretches a single
  middle column across the whole window, so any pattern in that column smears
  into stripes. A dithered fill would have to be a tiled overlay, not part of
  the nine-patch.
- `deburr` is the closest a filter gets: it drops the one-pixel dark ring the
  art carries outside its border -- the reference has no such ring, its map runs
  straight into the white line -- keeps the greys, coarsens by 1.5 so one art
  pixel covers what one reference pixel covers, and thins the fill to the
  measured 0.55.

The measured gap `deburr` is closing: the reference's border is one source pixel
at 1.50 design units, while the art's is one pixel at 1.00, so the shipping
border reads finer than Brigandine's by half again.

**The face is Terminal, and that is a compromise the reference does not
offer.** The reference's text face is *proportional with a one-pixel stroke*;
an ink run-length histogram across its dialogue panel returns 469 runs of one
pixel against 21 of two. This repo has proportional-at-two-pixels (Herald, whose
own header calls it the display face for "big outlined text over the board") and
monospaced-at-one-pixel (Terminal). The skin first chose Herald, matching the
proportional widths and taking a doubled stroke weight, and the result read
visibly chunky where the reference is fine. Weight is what the eye resolves
first at this size, so the trade is now made the other way: Terminal matches the
stroke and loses the proportional spacing, which shows as airier letterspacing
than the reference has. Closing the gap properly means authoring a
one-pixel proportional face, which is a font job rather than a skin token.

**Every number in the Brigandine Plate column is measured output**, read off
`assets/ui/brigandine2.png` — Brigandine: The Legend of Forsena, PS1
— rather than estimated from it. The image is 320x240, so **one source pixel is
1.50 design units**: a design-unit screen is ~360 tall at every `ui_scale`, and
it is the ratio that transfers, not the pixel count.

The sampling method, recorded because the harness is not in version control
(see §8): locate the dialogue panel by scanning the lower band for the longest
run of bright, near-neutral pixels — its top border — then walk that border down
for the panel's extent. Border thickness and colour read directly off it. The
text inset is the distance from the border's inner edge to the first near-white
glyph pixel on each side. The row pitch is the distance between the *starts* of
consecutive bands of rows carrying glyph ink, which is the pitch; the gap
between bands is the leading, and the two differ by the cell height. Re-sample
all of it if the reference image is replaced.

**The fill alpha is a measured band, not a measured point.** It is solved by
comparing how much brightness varies under the panel with how much it
varies just outside: the constant term cancels out of a range, so no pixel needs
to correspond to any other. That yields 0.363, 0.506 and 0.724 on red, green
and blue. The blue figure is the least trustworthy — the band surrounding the panel
includes open water the panel does not cover, which inflates blue's variance and
therefore its apparent alpha — and the method as a whole is biased *upward*
whenever the surroundings are more varied than what the panel hides, which here
they are. So 0.55 was the starting value: inside the measured band and on the
trustworthy side of it.

**It ships at 0.55, the measured value, over a neutral black fill.** It
previously shipped at 0.78, on the finding that 0.55 and 0.65 were both tried
against a real battle and were not legible. That finding was real but it was
made against the *wrong fill colour*: the RGB was `(0.075, 0.058, 0.042)`, byte
identical to `nogg`'s warm brown, inherited from the house skin and never
measured. Hue and alpha were never varied independently, so "0.55 is not
legible" was really "0.55 of a warm brown is not legible", and the fix applied
was to the term that had not been measured wrong.

The reference's panel has no colour of its own. Sampling straight down through
its top border, the map underneath goes `(0.067, 0.455, 0.165)` to
`(0.035, 0.196, 0.098)` — the same hue, roughly halved. It is a neutral tint
over the map, not a slab. Ours now behaves the same way, and the board reads
through it as varying ground rather than as a darkened rectangle.

**If text over the board is unstable again, alpha is the token to move, not the
hue.** The old 0.70–0.82 band was derived under the warm fill and does not
transfer; re-establish it against a real battle before trusting it. The
concern behind it stands: the reference is a flat painted overworld map with low
local contrast, so a fill that lets 45% through lets through *tone*, while our
board is a lit 3D scene of alternating bright green tiles and the same fill lets
through *texture*.

An earlier attempt regressed covered pixels against uncovered ones paired across
the border, which looked more rigorous and was not: pairs far enough apart to
span the border stop seeing the same terrain, and pairs close enough to see the
same terrain have no variance left to fit a slope against. It fitted at r = 0.41
and then, on being tightened, at r = 0.27. Recorded because the failure is not
obvious from the method's shape.

**Border and fill share an edge, and our construction already did.** The
sampler finds the row immediately inside the reference's border is fill, with no
second line between them. `StyleBoxFlat` draws its border inside the panel rect
and its background across the whole rect, so our fill already runs under our
border; with an opaque border the two readings are indistinguishable. Nothing
about the layering needs to change — only the radius and the colours.

**The skin reaches past the windows, but barely has to.** The turn rail, the
action row and the status badges all draw their own chrome, and a caller sweep
found only one style value among them that was not already skin-varying: the
rail's dark outer ring, a `Color(0, 0, 0, 0.88)` literal that also broke the
rule that no colour lives outside `NoggTheme`. It is the rail's halo — the same
job the window halo does, done by a different surface — so it is now a skin
token and Brigandine Plate sets it fully transparent, leaving the tile's
team-coloured frame as its edge. `TURN_RAIL_FRAME` follows the skin's window
ring, which is a no-op for `nogg`. Everything else those three read was already
either skin-varying or genuinely shared, and the action row and badges needed no
change at all.

**The rail's drawn digits stay drawn under every skin, and that is not drift.**
A bitmap face floors to whole multiples of its nominal size — 12 for Terminal,
13 for Herald — and a rail tile is 20 design units wide, so no theme face fits
its corner at any skin or scale. The skin with the *larger* nominal size would
fit worse. `StatusBadgeRow`'s overflow digits are drawn for the same reason.

**The reference's row pitch is deliberately not adopted, and this is the one
place the skin departs from it.** Measured, the reference gives each text row
21 pixels for a 10-pixel glyph cell — a pitch of 2.10 cells, against our 1.08.
Adopting that generosity is arithmetically impossible for anything but a
two-line box. With the reference's inset of 11 units, a design screen of 360,
the deep card docked at `DEEP_CARD_TOP` and the status windows at the bottom
margin, the card's 12-row capacity binds the pitch to **at most ~14 units** —
which on Herald's 13-unit cell is a pitch/cell of 1.08, the same ratio we
already have. The reference contains no list; its dialogue panel carries two
lines and can afford to let them breathe. Our spell list, deep card and status
cells have no analogue in it, and a skin that made the deepest card taller than
the screen would not be a skin.

So the skin takes the reference's **inset** — which nearly doubles, from 6 units
to 11 — and leaves the **pitch** where the geometry allows. That inset is where
the reference's air actually comes from at our row counts.

**The inset is one number, not four.** The reference measures 10.5 left, 12.0
right, 13.5 top and 10.5 bottom, and the asymmetry is not adopted:
`CONTENT_INSET` is read by `row_rect()` for cursor placement, by `add_row()` for
the label clip width, and twice by `window_height()`, and splitting it into four
would touch all three for a difference of at most two design units. 11 is the
band's lower cluster, which is also the value that costs the least content
width.

---

## 5. The cursor

The cursor is the load-bearing change, and the reason the current menu has to
be refactored rather than reskinned.

Selection is presently encoded *in the row's text string* — `("› " if selected
else "  ") + label` — so `moveSelection()` calls `_rebuild_root()`, which
`queue_free()`s and reconstructs every row on every keypress. Nothing can be
animated across a rebuild.

### The rule

> **Content changes rebuild rows. Selection changes move the cursor. These are
> two different code paths and neither may call the other.**

### Spec

- A single `MenuCursor` node per menu, parented to the window's reserved gutter, sibling to the row list rather than a child of any
  row.
- Idle bob: `±2 px` horizontal, 0.6 s period, sine, looping.
- Move: tween `position.y` to the target row's centre over **0.09 s**,
  `EASE_OUT`, `TRANS_CUBIC`. Interrupting tweens are killed, not queued — held
  arrow keys must feel like tracking, not like a queue draining.
- Crossing into a child window: the parent's cursor hides and the child's
  cursor appears already at its default row. The cursor does not fly between
  windows.
- Rows are plain `Control`s with a two-column `HBoxContainer`, **not
  `Button`s**. Buttons bring focus rings, default hover styleboxes, and a
  keyboard focus model we would spend the whole item fighting.

---

## 6. Input model

### Hex battle side-turn input

The hex battle is board-first. A side turn does not open a party panel or a
command rail: the player clicks any ready friendly unit, and the board shows
that unit's movement contour plus a four-icon action arc. Selecting another
ready friendly switches units without discarding a pending move. A spent
friendly or any enemy is inspection-only unless the selected unit can legally
attack that enemy.

A left click resolves once, in this order:

1. GUI controls consume their own click.
2. A ready friendly is selected or switched to.
3. With a unit selected, a reachable empty cell moves there immediately.
4. A legally attackable enemy is attacked immediately.
5. Every other unit click inspects; unreachable empty ground has no gameplay
   effect.

Right drag remains camera pan. A right tap cancels the current aim, or clears
the current unit selection when no aim is open. This distance distinction is
why a pan can never also cancel, move, or attack. The STATUS sheet remains
modal, and inspection never mutates battle state.

Keyboard parity follows the same state rather than recreating the removed
rail: `Tab` / `Shift+Tab` cycle ready units; an arrow key starts movement aim
when necessary and steps the board cursor; `1` Magic, `2` Item, `3` Status,
and `4` Wait activate the icon-arc actions; `Enter` or `Space` confirms an
aim; `Escape` cancels it. Magic opens the one retained list surface: a short
spell list in `HexCommandMenu`. Mouse hover and arrows still drive one cursor,
so confirmation cannot disagree with the visible cell.

The remainder of this section describes the list-driven battle surfaces that
still use `ActionRow` and `PlayerCommandMenu`; those are not the hex side-turn
root surface.

Keyboard and mouse are both first-class, and they resolve to the same state:
**the selection is the only selection truth.** Mouse hover does not "preview"
a different selection than the keyboard's — it *moves the selection*. This is
what keeps the two devices from disagreeing.

**Every surface is a list; they differ only in which axis steps.** The root
command surface is the `ActionRow` (§8), stepped horizontally. The spell and
confirm surfaces are windows with a gutter cursor, stepped vertically, with the
horizontal axis paging instead. `PlayerCommandMenu.moveSelectionDirection()` is
the single place the two are dispatched between; the controller sends all four
directions there rather than branching, so the row's geometry lives in one
file.

**All four directions are consumed by an open command surface whether or not it
used them.** The row has no vertical axis, but letting `ui_up` fall through
would hand it to the camera or the board while the player is looking at a menu.

Stepping **skips** a command the phase forbids rather than stopping on it: on a
row the player navigates by stepping, so landing on a dead slot would make the
same key press sometimes move and sometimes not.

| Input | Action |
|---|---|
| `ui_left` / `ui_right`, on the row | Step one command, wrapping, skipping unavailable ones |
| `ui_up` / `ui_down`, on the row | Consumed, no effect — the row has one axis |
| `ui_up` / `ui_down`, in a window | Move cursor one row, wrapping within the page |
| `ui_left` / `ui_right`, in a window | Previous / next page |
| `ui_accept` | Activate the focused command / the cursor's row |
| `ui_cancel` | Close the focused child window; if root, cancel the phase |
| `T` (held during a player turn) | Show the enemy danger zone; release to restore the current movement/target overlays |
| `C` (held) | Open the deep card for the unit under the pointer; release to close. Unlike `T`, not gated on a player turn — it answers during CPU playback and after the battle ends too |
| Mouse motion over a unit on the board | Fill the docked status readout with that unit, immediately, **in every phase** |
| Mouse motion over a row icon | Focus that slot (no activation) |
| Left click on a row icon | Focus that slot, then activate |
| Mouse motion over a row | Move the cursor to that row (no activation) |
| Left click on a row | Move the cursor there, then activate |
| Left click on `◀` / `▶` | Page |
| Right click | Same as `ui_cancel` |
| Mouse wheel over a window | Move cursor one row |
| Mouse wheel, while the deep card is open | Turn the card's page instead of zooming the camera |
| Left click on the pending target tile, during `CONFIRM_ACTION` | Confirm — same as clicking `CONFIRM` |
| Left click anywhere else on the board, during `CONFIRM_ACTION` | Cancel — same as clicking `CANCEL` |

**Arrow keys during tile aiming are screen-relative, not board-relative.**
`moveCursor()` takes board directions, so the controller rotates the key into
the board direction it points at under the current camera
(`_board_direction_for()`), quantised to quadrants. At the camera's original
yaw this is the identity, so a player who never sees a rotated camera is
unaffected.

During TARGET_SELECT, spell aiming gives the vertical pair a different meaning: up and down cycle ready spells, recompute the legal target set, and keep the current tile only when it remains legal. Left and right continue cycling legal targets. Attack aiming keeps all four directions on target cycling.

Disabled rows are skipped by keyboard movement and are inert to hover and
click. They render in `TEXT_DIM` and are never hidden — a spent `Move` must
stay visible so the player can see *why* it is unavailable. The row applies
the same rule with `ACTION_ROW_DISABLED_ALPHA`, and additionally narrows its
own hit area (`ActionRow._has_point`) to the *activatable* icons only: the
row's bounding box is a rectangle sitting over the board, and a Control that
claimed all of it would swallow clicks on several tiles, including whichever
ones lie behind the gaps between icons.

The two board-click rows are a second path to the same two outcomes the
confirm window already offers, not a competing one: during `CONFIRM_ACTION`
the cursor no longer moves (§5's cursor-position-is-truth rule does not apply
to the board — there is nothing left to aim, only to commit), so a board click
cannot disagree with the window. Clicking the target tile and clicking
`CONFIRM` reach `confirmSelection()`; anything else on the board and clicking
`CANCEL` both reach `cancel()`.

---

## 7. Overflow

Two kinds, handled differently: too many rows pages, too wide a row scrolls.

### 7a. Vertical — paging

Fixed capacity, currently **8 rows** per window. Overflow pages.

The footer is its own small `NoggWindow`, horizontally centred and overlapping
the parent's bottom border by half its height, reading `2 / 7` between two
arrows. It is present only when `page_count > 1`; a single-page window shows no
footer at all rather than a disabled `1 / 1`.

**The arrows are drawn, not typed.** `◀` and `▶` are absent from
the shipping font and fall back to a system font — see §3. Draw them with
`_draw()` as filled triangles in `TEXT_ACCENT`, mirroring `MenuCursor`, so the
pager and the cursor are visibly the same family of shape.

Cursor movement past the last row of a page advances to the next page and
lands on its first row. Paging is circular in both directions.

### 7b. Horizontal — truncate at rest, scroll on focus

A row that does not fit is hard-truncated (§3). That is the resting state and
it never changes. But a truncated row hides information the player may need —
`Closing of the Third San` and `Closing of the Third Sanc` are indistinguishable
— so **the row under the cursor scrolls its label after a delay**, revealing the
rest, then returns.

| Phase | Timing |
|---|---|
| Cursor lands, text held still | `MARQUEE_DELAY` 1.2 s |
| Scrolls left at a constant rate | `MARQUEE_SPEED` — 20 design units/s, 40 px/s at the shipping x2 scale |
| Holds at the end | `MARQUEE_END_HOLD` 1.0 s |
| Snaps back to the start, holds, repeats | `MARQUEE_DELAY` again |

`MARQUEE_SPEED` is the one marquee number that scales with `NoggTheme.ui_scale`:
it is a rate over a spatial unit, so it has to track the same scale
the letters it is moving do, or a long name would visibly crawl at x1 and
streak at x4 relative to its own width. `MARQUEE_DELAY` and `MARQUEE_END_HOLD`
are durations, not lengths, and correctly do not scale.

Five rules, each of which exists because the obvious alternative reads badly:

1. **Only the focused row ever scrolls.** Every overflowing row animating at
   once is noise, and it makes the window look broken rather than informative.
   This is what DQ and FF do.
2. **Constant speed, not constant duration.** A fixed duration makes a long
   name scroll fast and a barely-overflowing one crawl. Distance ÷ speed keeps
   every row legible at the same reading rate.
3. **The delay is not optional.** Without it, arrowing down a spell list fires
   a scroll on every row the cursor passes through, which is far worse than
   truncation. 1.2 s is longer than a deliberate keypress and shorter than a
   pause to read.
4. **Snap back, do not scroll back.** Reversing reads as indecision and doubles
   the time before the player sees the start again.
5. **Leaving the row resets immediately** — no easing out, no finishing the
   cycle. The row must be back at its start before the cursor's move tween
   lands, or the two animations fight.

Rows that fit never scroll and never delay; the behaviour is invisible until it
is needed.

**Marquee is reserved for content the player is choosing between — spell
names — not for passive status readouts.** The actor/target windows' `Elements`
row was briefly wired to marquee too, on the reasoning
that any overflowing row should get the same treatment "for free." Reversed on
design review: a status window is read, not navigated, and there is no cursor
to justify drawing the eye to one row over the others. An overflowing
`Elements` combo (`water, darkness`, `fire, darkness` — see §8) simply stays
truncated, like every other value in that window.

Implementation is a `clip_contents = true` wrapper around the label with its
`position.x` tweened. It applies to the **label column only** — the value column
(`Rng 3`, `CD 12`) is right-aligned against the frame and must stay anchored, or
the two columns slide across each other.

---

## 8. Window taxonomy

Every game window, its dock, and its size.

### Hex battle side-turn windows

The hex battle intentionally has no party panel, round-order panel, persistent
command rail, or prompt box. Parties remain simulation/data groupings; they
are not a player-facing turn boundary. The permanent player-facing chrome is
the inspected-unit readout and the bottom-right End turn control. A top-centre
`Your turn` / `Enemy turn` notice sweeps in at the side boundary, holds long
enough to read, then rises and fades away. It uses the standard Nogg Terminal
face rather than the Herald display face. The End turn label includes the
ready unit count and changes to a confirmation question when units remain, so a
separate "whose units are left" panel would repeat the same fact. The round
number is omitted from the game HUD because it does not change a side-turn
decision; it remains available in the developer session drawer.

The unit-anchored icon arc and target forecasts are projected cues rather than
docked windows. The spell list is conditional and is the reduced surviving
use of `HexCommandMenu`; it closes as soon as a spell enters aim. The STATUS
sheet and developer Graphics drawer keep their existing responsibilities.
Legacy party/order/prompt nodes remain hidden compatibility objects for their
narrow component probes and are not part of the visible side-turn layout.

**Widths are measured, not chosen, and live in `WindowSkinCatalog` as
per-skin design units**: `COMMAND_WIDTH`, `SPELL_WIDTH`, `PROMPT_WIDTH`,
`FORECAST_WIDTH`, `STATUS_WINDOW_WIDTH`, `PAGER_WIDTH`, `DEEP_CARD_WIDTH`.
`NoggTheme` exposes them scaled, as it always did; what changed is that they are
a function of the active skin's face and inset rather than of one face. The
table below reports `nogg`'s. See §4a for Brigandine Plate's and for the rule
they were measured by.

`TURN_ORDER_WIDTH` is gone rather than re-measured: it sized the docked
turn-order window that the portrait rail replaced, and nothing had read it since.
`TURN_ORDER_TOP` and `BattleUIBuilder.TURN_ORDER_CAPACITY` went with it.

Each width was previously a
`const` of a literal device-pixel number local to whichever file built that
window (`BattleUIBuilder`, `PlayerCommandMenu`, `NoggWindow`) — correct at the
scale it was measured at, but unable to track `NoggTheme.ui_scale`, so a window
sized to its worst-case content at x2 would clip that same content at x4, where
the glyphs inside it are twice as wide but the window holding them had not
moved. **Every one of these is measured against this project's actual
worst-case strings** — real spell names, real monster names, real
`PlayerTurnController` status/forecast text, not placeholders — at
`ui_scale = 1`, where a design unit and a device pixel are the same number.
Re-measure if the font, `FONT_SIZE_BODY_UNITS`, or `CONTENT_INSET_UNITS`
changes; all three move every one of these numbers.

**The method is written down here rather than a filename, because the harness
that runs it is not in version control.** Measuring diagnostics live under
`/debug/`, which is gitignored — so a script named in this document is a path
that may or may not exist on the machine reading it, and the ones that produced
the numbers below have since been cleared. That is a reason to record the
method, not the tool. Rebuild it when a change forces a re-measure:

- Configure the theme at `ui_scale = 1` and take the game font and body size
  from it, so the numbers come out in design units with no conversion step to
  introduce error.
- For a **list window**, the requirement is
  `CONTENT_INSET * 2 + label + value`, measured with `Font.get_string_size()`,
  plus `CURSOR_GUTTER_WIDTH` for the windows that host a cursor (spell,
  confirm) and a gap between the two columns when a value is present.
- For a **fixed-cell readout**, that formula describes a layout the window does
  not use. Measure each cell as
  `CONTENT_INSET + STATUS_CELL_OFFSETS[column] + label + gap + value` — the gap
  being `STATUS_CELL_TEXT_GAP` for a text value and `STATUS_CELL_CONTROL_GAP`
  for a drawn control — and take the rightmost column's end.
- `STATUS_CELL_OFFSETS` is an input to that, so deriving it needs its own pass:
  a column's offset must clear the previous column's content *on the rows that
  pair them*, which is not the same as clearing the widest cell in the window.
- §4a records the rounding rule the second skin's widths were derived by, and
  the values each one came out at.

There is no width *budget* to fit inside anymore. `project.godot` used to cap
every 2D panel to a shared 1152 × 648 logical base (now replaced by
`window/stretch/mode = "disabled"` — see §3), so this table used to report a
running total against that ceiling. Under the current model each window is
simply as wide as its own worst-case content needs, independent of the others;
there is nothing left for them to compete over.

| Window | Dock | Size (design units, device px at shipping x2) | Contents |
|---|---|---|---|
| **Action row** | Above the acting unit, projected per frame | `ACTION_ROW_ICON` 16 / 32 per icon, `ACTION_ROW_GAP` 5 / 10 between, lifted `ACTION_ROW_LIFT` above the model top | Four command icons left to right — Move, Attack, Spell, Pass — plus the focused command's name beneath. Replaced the docked command window — see the note below |
| **Spell** | Right of Command, `WINDOW_STACK_GAP` | `SPELL_WIDTH` 340 / 680 × up to 8 rows | Sized to the monster's spell count + `< BACK`, capped at 8; pages beyond that. Two-column: spell name left, `Rng N` / `CD n` right in `TEXT_ACCENT` |
| **Turn rail** | Top-centre, `TURN_RAIL_TOP` | `TURN_RAIL_TILE_WIDTH` 20 / 40 x `TURN_RAIL_TILE_HEIGHT` 28 / 56 per tile, up to `TURN_RAIL_CAPACITY` | Portrait tiles: a rendered model miniature, team-coloured frame, round-relative queue number, and a health strip. Crosses the round boundary with a dashed divider; entries past it are a projection and draw at `TURN_RAIL_PROJECTED_ALPHA`. While aiming or confirming a speed-changing spell, that projection previews the resulting next-round order without mutating battle state |
| **Actor status** | Bottom-left, fixed | `STATUS_WINDOW_WIDTH` 270 / 540 × 4 rows | Name heading in `TEXT_ACCENT`; fixed-cell `HP`, `ATK`/`DEF`, and `SPD`/`MOV` rows, with authored element codes and three-cell Resonance bars in column 3. `open()`s when a monster is showing, `close()`s otherwise — see the note below |
| **Target** | Bottom-right, fixed | `STATUS_WINDOW_WIDTH` 270 / 540 × 4 rows | Same fixed-cell shape and open/close behaviour as actor status |
| **Confirm** | Same origin as Command, replacing it | `COMMAND_WIDTH` 110 / 220 × 2 rows | `CONFIRM / CANCEL`. Docked on top of the command window rather than beside it so the cursor does not travel when the phase changes; the command window hides rather than dimming, because confirm replaces the command list instead of descending from it |
| **Forecast** | Above Command, **left-aligned** with it | `FORECAST_WIDTH` 340 / 680 × 2 rows | Hit chance and damage range in `TEXT_FORECAST`; visible while aiming *and* while confirming |
| **Prompt** | Top-centre, below the rail, own `NoggTheme.PROMPT_LAYER` | `PROMPT_WIDTH` 470 / 940, 1 row | `Select a destination.`, `Choose an action, or Pass to end the turn.` — transient, closed rather than shown empty; see the note below |
| **Deep card** | Horizontally centred, fixed top at `DEEP_CARD_TOP` 63 | `DEEP_CARD_WIDTH` 310 / 620 x up to `DEEP_CARD_CAPACITY` 12 rows | Held-`C` reference readout for the unit under the pointer: race, JUMP and LUCK with its derived critical chance, hits-to-kill from the acting unit, the race elemental matchup, the full spell list with live cooldowns, and passives. Sizes to its content and pages past 12 rows |
| **Battle log** | Right edge, full height | scrolling | The one deliberate exception to trait 5; a log is a scrollback, not a menu |

**The two status windows no longer show an empty frame when there is nothing
to read.** That was the original design here, on the reasoning that an empty
frame reads as "nothing selected" without a second visual language for it —
correct as far as it goes, but it also means the single largest element in the
HUD (both windows together are over a quarter of a 1152×648 frame) is
permanently drawn in a state that says nothing. `_renderStatusWindow()` now
calls the window's own `open()`/`close()` (already built for the spell list
and confirm window, complete with a scale/fade tween and a generation guard
against a close racing a reopen) whenever the monster it would show flips
between real and none. This costs nothing in layout: both windows dock at a
fixed position computed from viewport size alone, so nothing reflows off their
visibility. Both start `visible = false` at construction rather than
open()-then-immediately-close()-ing at battle start, which the Control default
of `visible = true` would otherwise do.

**The HUD's permanent footprint is the thing all of the above is measured
against.** Before this cycle it was ~39% of a 1152x648 frame — actor and
target windows 26%, prompt 6%, command window 5%, rail 2% — and it was static:
identical whether the player was mid-decision or watching an enemy turn.
Measured at 13.1% after, in the MENU phase with a unit selected, by a harness
that asserted the ceiling rather than trusting it.
The saving is almost entirely *conditional* rather than smaller chrome: the
target window and prompt are absent unless they have something to say, and the
command window's replacement is anchored to the unit instead of reserving a
corner.

**The status windows are four rows, not six.** Heading, HP, ATK/DEF, SPD/MOV
is the entire content — `_renderStatusWindow()` adds exactly those and nothing
conditionally adds a fifth, since Resonance goes into a *cell* of an existing
row rather than a row of its own. Because a `NoggWindow`'s height is a
function of declared capacity and not of rows actually added (trait 6), the
two spare rows were 52 device pixels of empty frame at the shipping scale, on
the element the audit found occluding the board's near edge where team 1
deploys. Width is unchanged: the HP row's `999 / 999` worst case and the
third-column Resonance cell both still need it.

**The action row is clamped against the docked windows, not just the display
rect.** The raw display rect reaches the bottom of the screen, which is where
those readouts live, so a unit on the board's near edge put the row's label
through the actor window's heading — pale text over pale text on the same dark
body. `BattlePresentationController._action_row_safe_rect()` subtracts only the
windows that are *currently visible*, which is what makes it worth doing
rather than reserving the band unconditionally: since those windows started
closing when they have nothing to show, the band is usually free, and a row
dodging an absent window would be the same clutter in a different place.

**The command window is gone; its list is now the board-anchored action row.**
It docked to a fixed screen corner and named commands in words, which made
every turn a menu lookup at a location that had nothing to do with the unit
taking the turn. The row puts the four commands directly above the acting unit
and fixes each one's position for the whole battle, so "the second icon is
Attack" is learnable in a way "the second row of a list whose length changes"
never was.

- **Fixed positions, no `MenuCursor`.** Focus is the row's own state, drawn as
  a modest grow on the focused icon; §6 covers stepping and why an unavailable
  command is skipped rather than landed on.
- **`Undo` is no longer a fifth entry.** It shares the first slot with `Move`,
  which is sound because `menuEntries()` only marks it visible once a move has
  happened — exactly when `Move` itself is spent. That keeps the row at four
  icons without giving up the safety net that movement's missing confirm step
  depends on. It draws in `ActionIcons.FOREGROUND_UNDO` rather than the shared
  gold: it is the only slot whose meaning changes mid-turn, in place, without
  moving, and colour is the channel that survives not being looked at.
- **It hides rather than dimming when the spell list opens.** Trait 3's dimmed
  parent tells the player where they came from, which reads only when the child
  opens *beside* the parent. The spell window docks to a screen edge while the
  row sits wherever the unit happens to be, so a dimmed row would read as a
  second live surface instead of as this one's origin.
- **It hangs above the unit, not centred on it.** This was a four-slot diamond
  first, which could sit centred because the unit showed through its middle. A
  horizontal strip centred on a unit covers that unit — the thing being decided
  about. The lift clears a full status-badge row as well, since badges anchor
  to the same point.

**What the diamond bought and the row gives up, recorded because it was a real
trade.** Four slots around a unit mapped one command to each arrow key, so a
command *was* a direction and needed no traversal at all. A row is stepped
along, which makes the root surface a list again — laid out sideways, with
fixed positions, but a list. Position memory survives; direction memory does
not. The row was chosen for how it reads on the board.

The spell, confirm, and forecast windows keep the command window's former
origin as their dock. They were positioned and measured against that point and
nothing about them changed; re-deriving it would move three windows to fix
zero problems.

**The prompt no longer shows "Choose a command." while the command window is
already open, and it now sits on its own layer above the dev bar.**
`PlayerTurnController._menuStatusText()` returns `""` for that baseline case —
the command window being open already says as much, and the prompt saying it
too was the third-largest permanently-drawn element in the HUD. The other two
status strings stay, since each names something the command window's
enabled/disabled rows do not: which specific phase (move or act) is now closed
off, and that Pass still ends the turn. `PlayerCommandMenu._refresh_prompt()`
drives this the same way the status windows work above: `open()`/`close()` off
whether there is text, not a bare `visible` flip.

Separately, the original battle UI recorded the prompt rendering behind the dev
bar at the shipping `ui_scale`, since both dock to the same top band and
`DEV_LAYER` draws over `GAME_LAYER`. Docking the prompt below the dev bar's
band was the other candidate considered, and was rejected here
because it would make a developer-only action (F1) move a player-facing
element. `PlayerCommandMenu` now takes an externally-supplied parent for the
prompt window alone (`set_prompt_layer_root()`, called by `BattleUIBuilder`
before the node enters the tree) rather than parenting it under `self` like
every other window here, so it can live on `NoggTheme.PROMPT_LAYER` — one above
`DEV_LAYER` — while the rest of the command surface stays on the game layer.
Reparenting it out from under `action_panel` also removed the visibility
coupling that Control hierarchy gave it for free (an invisible ancestor hides
every descendant regardless of the descendant's own `visible`), so
`BattleUIBuilder` now states that coupling explicitly: the new layer's root
mirrors `action_panel.visible` via its `visibility_changed` signal, keeping the
prompt's effective visibility identical to before the split.

**`PROMPT_WIDTH` and `FORECAST_WIDTH` changed value, not just unit — this
was a real, pre-existing bug found while re-measuring the window budgets.**
Measured against the shipping font at the *current* x2 scale, with
nothing to do with `ui_scale`: the old `PROMPT_WIDTH` (620px) was 76px short of
`"Preview tile (12, 12). Empty-center casting is disabled."` (needs 696px), and
the old `FORECAST_WIDTH` (460px) was 44px short of
`"Cast spends action, cooldown & Resonance"` (needs 504px). Both strings are
verbatim from `PlayerTurnController._forecastText()`/its status lines, not
hypothetical worst cases. This predates the width-budget correction entirely —
the theme preview harness's own width cases never covered prompt or forecast
content, only command/spell/actor — so nothing before this measured it. Fixed
by widening both to their true requirement rather than reproducing the old,
too-narrow number in a new unit. Command, Spell, Turn order, and the status
windows all reproduce their prior x2 value exactly; only these two moved.

Status-cell columns keep their existing design-unit positions
(`STATUS_CELL_OFFSETS`); the extra room XenoText's narrower advance leaves at
size 24 goes to scanability rather than a layout migration.

**Docking offsets are design units too** — `SCREEN_MARGIN`, `PROMPT_TOP`,
`TURN_ORDER_TOP`, `FORECAST_GAP`. These were missed when the widths were
migrated and were caught only by rendering the real scene at `ui_scale` 3: the
windows had grown while the margins placing them had not, so the whole HUD
crept toward the screen edges and the prompt sat too high. A margin is a length
like any other. If you add a new window, its position belongs here in units,
not as a literal at the call site.

**The turn rail owns the top band, and the prompt moved down for it.** The band
was already contested — the prompt docked at `PROMPT_TOP` 12 and the developer
bar sits above everything on `DEV_LAYER`, an overlap already observed in the
original battle UI. Adding a third occupant without settling ownership would have
made it a three-way collision. The rail wins the stable position because it is
**persistent and the prompt is transient**: a readout the player consults every
turn should not move because a transient line appeared. `PROMPT_TOP` is now 34.

**Tiles are taller than they are wide, and the miniature is pinned low-right.**
A square tile made the model and the queue number compete for the same area. The
extra height gives the number its own band across the top and leaves the model a
clean square below it. Pinning is done by offsetting the *portrait camera's
frustum*, not by anchoring the rendered square inside the tile — the square has
the model centred in it, so moving the square moves nothing.

The rail replaced a three-row `NoggWindow`. That window could not show the thing
that most punishes a player who did not see it coming: a round re-sorts every
living unit by speed, so a fast unit acting last in one round and first in the
next takes **two turns back to back**, and at three entries stopping inside one
round that is structurally invisible. The rail is also **centred and resizes
with the queue**, which is why `BattleUIRefs` exposes its relayout callable —
a docked window can lay out once on `resized`, but a centred element whose width
changes has to lay out whenever its contents do.

The projected side also responds to an uncommitted speed buff or debuff. The
player-turn controller publishes the spell's declared effects and affected unit
IDs; the rail re-runs the canonical speed sort with those effects merged by the
same rule live state uses. Cancelling clears the projection, while committing
rebuilds it from the now-authoritative state.

**The deep card is a separate window, and it repeats nothing.** Trait 6 fixes
the docked readouts at a declared capacity precisely so their values cannot
jitter the layout, and that rule is worth more than the rows a deeper readout
would cost it. So the card carries only what has no surface anywhere else: the
full spell list with live cooldowns and ranges, passives, JUMP, LUCK with the
critical percentage that is the stat's only gameplay meaning, the race elemental
matchup, and how many basic attacks the acting unit needs to remove the hovered
one. HP, ATK/DEF, SPD/MOV, elements and Resonance are deliberately absent —
they are already on screen in the docked windows while the card is up.

**The race matchup is why the card is worth a window rather than a convenience.**
It swings damage by +/-20%, is fully live in `RaceReferences.getDamageMultiplier()`,
and appeared nowhere in the UI at all before this: a player watching a spell land
for noticeably more or less than expected had no surface anywhere that explained
why. It renders as two grouped rows, `WEAK` and `RESIST`, rather than one row per
element — a race's table holds at most four entries carrying only two distinct
multipliers, so grouping costs no information and saves three rows.

**Hits-to-kill is a derived number and states what it assumes.** The count comes
from the same `CombatResolver.calculateBasicDamage()` the aiming forecast uses,
with the same `is_simulation` flag, so an inspection cannot fire a passive. The
value carries the elevation modifier it was computed under in the forecast's own
`%d%% elevation` vocabulary, and the dim row beneath it names the attacker; when
the question has no answer — nothing is acting, the hovered unit *is* the actor,
or it is that actor's ally — the row says which rather than showing a bare `-`.

**It sizes to its content, from a fixed top edge.** Nothing reflows off a
transient centred window, which is what lets it follow the spell list's rule —
capacity from content, capped, paging beyond — instead of the docked windows'.
The top edge is fixed rather than the card being centred vertically: sweeping
from a one-spell unit to a seven-spell one would otherwise make the window jump
under a stationary pointer. `DEEP_CARD_TOP` is derived from the prompt band it
clears, and because a design-unit screen is ~360 tall at every `ui_scale`, one
number clears the prompt above and the docked status windows below at all four
scales with the card at its deepest. Both that fit and the card's width are
measured, not chosen: build the card's real rows for every monster in the
shipping catalog, take the widest, and check the resulting height against the
prompt above and the docked status windows below at the card's own capacity.

**The wheel pages it.** The card has no cursor, so it cannot inherit §7a's "walk
past the last row" rule, and its footer arrows are a click the player would have
to take their hand off the board to make. The wheel is the one control already
under the hand that is not holding the key. It is claimed only while the card is
actually open, so camera zoom is untouched at every other moment.

**The forecast is left-aligned, not right-aligned.** An earlier draft of this
table said right-aligned to the command window; that cannot hold once the
forecast needs several hundred pixels and the command window's right edge sits
close by — right-aligning would place the forecast's left edge off-screen.

The bottom HUD uses fixed status cells rather than list rows: `HP` occupies the
first cell, `ATK`/`DEF` and `SPD`/`MOV` hold vertical columns at design-unit
offsets 0 and 96 (0 and 192px at shipping x2), and the third column — 192
design units / 384px — displays authored element codes beside drawn
three-cell Resonance bars (`STATUS_CELL_OFFSETS`, scaled by `ui_scale` like
every other geometry token). Text values remain separate
Labels, so HP can still turn `TEXT_ACCENT` under its threshold without treating
the readout as an interactive menu.

Every numeric value in these cells is zero-padded to three digits (`004`, not
`4`) — the range `Monster.STAT_MIN`/`STAT_MAX` clamp every stat to, so a value
never grows or shrinks a fixed cell's content width as it changes turn to
turn. Measured against the shipping font: `ATK`/`DEF`/`SPD`/`MOV` each need
168px of their 192px column, and `HP`'s combined `999 / 999` needs 288px of
the 384px it has before the Resonance cell begins — both comfortably inside
budget with real font metrics, not estimated.

---

## 9. Game UI vs developer UI

The game-window language stays distinct from the debug HUD so player controls never read as developer affordances. The developer layer holds pause, a speed slider, new battle, graphics, screenshot, save replay, and the battle log. Skinning a frame-pacing slider in ornate JRPG chrome would
teach the player it is a game mechanic.

### The split

Three `CanvasLayer`s, two themes, one rule: **theme follows audience, not
layer number.** The prompt sits numerically above the dev layer so developer
chrome can never occlude a player-facing message (§8's note on
`NoggTheme.PROMPT_LAYER`), but it is built with `build_game_theme()` like every
other window here — a higher layer number does not make it developer UI.

| | Game layer | Dev layer | Prompt layer |
|---|---|---|---|
| Layer | `10` | `20` (above game) | `21` (above dev) |
| Theme | `build_game_theme()` | `build_dev_theme()` | `build_game_theme()` |
| Holds | Command, Spell, Actor, Target, Forecast, Log | Top bar, graphics menu, screenshot, save replay | Prompt only |
| `F1` | **unaffected** | toggles visibility | **unaffected** — mirrors `action_panel.visible` instead, so it tracks whether a player turn is active, not whether the dev bar is shown |

### The camera has two modes, and they follow different rules

The battle camera runs under one of two rules, and which applies depends on who
is driving:

| | Free | Director |
|---|---|---|
| Owns the view | The player | `BattleCameraDirector` |
| May rotate / zoom on its own | **Never** | Yes, deliberately |
| Framing call | `panFocusTo()` — position only | `frameTo()` / `orbitBy()` / `settleToQuadrant()` |
| Guarantee | The player's framing is never overwritten | The player's framing is restored intact on exit |

Free mode is the original rule `BattleCameraController` was built around: *the
camera may guarantee visibility but never take authorship of the view.* It
still holds there absolutely — free mode moves `focus_point` and nothing else.

Director mode is *defined* by taking authorship, so the rule could not stay
global. What replaces it is reversibility: entering director mode snapshots the
player's exact yaw, pitch, zoom, and focus, and leaving restores them rather
than resetting to defaults. What is not acceptable in either mode is one camera
that sometimes respects the player's framing and sometimes does not, which is
why the split is by mode and not by call site.

Director mode rotates only during a CPU turn and always settles to an exact
90-degree quadrant before a player turn opens. That is what lets §6's tile
aiming snap arrow keys to the camera exactly rather than approximately — the
player only ever aims from one of four clean orientations.

`F1` toggles the dev layer only, so a clean screenshot still shows the game UI
as a player sees it — which is the actual reason the key exists. It was
`SPACEBAR` until Space turned out to be one of Godot's default `ui_accept`
binds: a dev-only toggle bound to it was swallowing the player's own accept
action during a battle.

Dev UI is off by default in a release build.

---

## 10. CRT layering

The world (backdrop + 3D scene texture) renders on a `CanvasLayer` at
`NoggTheme.CRT_LAYER` (-20). The CRT shader itself — `crt_display.gdshader`,
which reads `hint_screen_texture` and therefore distorts whatever was already
drawn to screen at the moment its own canvas item draws — lives on a
**separate** `CanvasLayer`, `crt_overlay_layer`, precisely so its layer number
can move independently of both the world and the game UI.

By default `crt_overlay_layer` sits at `CRT_OVERLAY_LAYER_DEFAULT` (-10):
above the world, below the game UI (`GAME_LAYER`, 10). The UI therefore
renders after the CRT pass has already finished and receives no scanlines,
mask, or vignette. **This is a decision, not an accident of layer numbers:**
crisp menus over a filtered scene is the standard retro-styled-modern
convention, it keeps the pixel font readable at every scanline strength, and
it prevents the thin rim from shimmering as the mask size changes.

A `ui_through_crt` toggle in the graphics menu's CRT tab moves
`crt_overlay_layer` to `CRT_OVERLAY_LAYER_THROUGH_UI` (`GAME_LAYER + 1`)
instead — now the game UI draws *before* the CRT pass, so its
`hint_screen_texture` sampling captures and distorts the UI too. Both layer
values stay below `DEV_LAYER` (20), so the dev bar is never affected by this
toggle either way. Default off; persisted alongside the other rendering
settings, independent of which visual preset is active. Watch the
`_load_settings()`/`_apply_settings()` ordering trap this ran into: the setting
loads before the node that would apply it exists, so applying it at load time
silently does nothing.

---

## 10a. Board-space model treatments

The side-turn flow puts availability on the pieces rather than in a party or
initiative panel:

- A selected ready unit keeps the pale breathing ground ring.
- A used piece is **darkened, at two depths**, through a `material_overlay`
  that never edits the model's authored materials. A unit that has moved but
  still holds its action is partly done and takes the shallower darkening; one
  that has acted or waited is **spent** and takes the deeper one. Spent
  outranks partly spent, and both clear at the next side turn. Hover
  temporarily owns the same overlay slot for the white inverted hull, then
  restores whichever darkening applies when the pointer leaves.
- **The piece keeps its own colours.** Darkening multiplies what was drawn
  rather than replacing it, so a used unit still reads as whose it is and what
  it is — a spent cyan unit is dark cyan, not grey and not black. An earlier
  version drained every used piece to its luminance under a slate tint, which
  made them all the same colour and threw away the first thing a player reads.
- **It covers the whole piece, plinth included.** Darkening the body while the
  team disc kept full colour left a used unit looking half-lit rather than
  done, and the bright disc is what the eye finds first. The selection ring is
  not part of the piece and is never overlaid.
- A valid attack target carries a small floating sword. It is parented to the
  rendered model, so it follows queued playback rather than lagging at the
  simulation's newer position. Its scale-in resolves in 0.16 s; a separate
  1.7 s vertical breath remains quiet but alive.

Selection, spent state and target are independent truths. Clearing one must
not clear either of the others.

---

Move select draws the reachable set as one white outside contour around a very
faint cool wash. Shared hex edges are paired from the layout's actual polygons
and omitted, so staggered columns do not leave seams. Attackable cells and the
hovered path remain red and gold layers above it. These are presentation-only
previews and use the same movement and combat resolver queries as command
validation.

---

## 10b. Projected side-turn controls

The selected unit's controls are native-resolution UI: Magic, Item, Status and
Wait form a shallow arc around its projected screen position. The arc flips
below a unit in the top 150 pixels, preventing it from covering the cells most
likely to be aimed at, and fades to 34% while an aim is active or the pointer
previews an enemy. Moving crosses out Magic and adds Undo, a left-facing U-turn
icon in the same tile style, as the arc's leftmost slot; the radius widens so
five icons never overlap. Disabled actions remain present and dim so their
stable keyboard positions do not change.

The target sword is the arc's own attack icon, drawn over an anchor parented
to the target model. Used units take `HexUnitSpent.gdshader` through
`material_overlay`, which multiplies the drawn pixel by a factor below one: the
piece keeps its colours and stands in shadow. Two factors, one for a unit that
has moved and one for a unit that is finished, are constants on the adapter so
the gap between them is chosen once rather than guessed per call. The multiply
happens in linear space, so the darkening a player sees is roughly the factor
raised to 1/2.2, and the constants are set against measured on-screen ratios.

The overlay is nudged toward the camera in clip space rather than expanded
along surface normals. Pushing each vertex along its own normal splits the hull
wherever the model has a hard crease: the faces meeting at a pawn's collar and
base rim carry different normals, so inflating pulled them apart and left rings
of undarkened colour exactly there. A depth bias moves nothing on screen and so
cannot open a seam. Writing `ALPHA` puts the overlay in the transparent pass,
after every component has written depth, so one treatment covers one piece
instead of one per component.

Forecast boxes are one `NoggWindow`-family frame per affected unit. They only
format the resolver-provided forecast dictionary; several may coexist for a
spell area, and none calculates damage. The turn banner and End turn control
share the same frame family above the native 3D viewport. End turn shows the
number of ready units and changes to an explicit confirm state whenever that
number is non-zero.

All projected controls update from the live camera projection every frame, so
pan and orbit cannot detach them from their units. Their entrances resolve
independently of the icon arc's subtle two-rate idle; fading the arc during aim
keeps the target cell and forecast readable without making command locations
jump.

---

## 10c. Spacing and font guardrails

Every player-facing HUD element follows three rules, and
`checks/battle/probe_ui_guardrails.gd` enforces them in each
side-turn HUD state at 1280x720 (x2) and 1920x1080 (x3):

1. **Screen margin.** A screen-docked window keeps at least
   `NoggTheme.HEX_SCREEN_MARGIN` from every viewport edge. World-anchored cues
   (the icon arc, forecast boxes) follow their unit and are exempt.
2. **Content inset.** Text keeps at least `NoggTheme.CONTENT_INSET` from its
   window's edges, and a row's text is never clipped.
3. **Game fonts.** Labels and buttons resolve to Nogg Terminal or Nogg Herald.
   The formation battle sets names, spell names and descriptions in basis33
   instead of Herald (`battle/formation/FormationFonts.gd`), and centres element
   cubes on the capitals of the text beside them.
   A text there that is too long for its room, a name above all, is always cut
   with "..." and scrolls after a moment, and only `FormationMarquee.gd` does
   that. What the game says of a spell is laid out once, in
   `FormationSpellDetails.gd`, for the battle's spell window and the team
   selection screen; `checks/battle/capture_formation_spell_sheet.gd` pictures
   every spell in both.
   Their icons and area tiles come only from `assets/ui/arc_spell_icons.png`,
   which the user paints: never draw or generate over it. `ui/SpellIconSheet.gd`
   says where each icon is on it, and is the one place to change when one moves.
   An element's charge is a trio of cubes, which turn while all three are lit,
   through the frames painted at the right of the sheet. `ui/ElementCharges.gd`
   shows it, alone and in a tab with the element's code, and nothing else does.
   The formation battle keeps such a tab for each element of the player's team in
   the bottom corners (`FormationTeamBars.gd`): the acting unit's elements are
   bright, a charge changes as the action lands, and the tabs make way for the
   spell window, which has its own.
   `checks/battle/probe_ui_standards.gd` fails when a script draws its own cubes
   or charge, or tells what a spell does by itself.
   A formation battle run
   from the project shows a saved change at once (`FormationSheetReload.gd`).
   A CanvasLayer that is not under the HUD root needs
   `NoggTheme.build_game_theme()` on its own root, or everything in it falls
   back to Godot's default sans. Only the Debug drawer uses the dev face.
   The area picture on that sheet is shown 1.5 times as large as painted, a status
   icon twice beside it and about 1.3 times in a row of the battle's list: scaled at
   the output with nearest-pixel filtering, never repainted for it. A status is an
   icon alone; its name shows in a small window while the mouse is over it.
   A creature's name and HP in the formation battle are a tag without a box; its
   rules are in section 10d.

Both lengths are layout tokens that scale with the UI. Size a window from its
text measured in its own font plus the inset, never from a fixed pixel width,
and measure a Label only after it has entered the tree: outside it the label
has no theme and measures in the fallback font.

## 10d. Creature tags

How the formation battle shows a creature's name and HP. Chosen on 2027-01-01 over the
box it replaces: without boxes the scene is less crowded, and it is easier to see what is
what. Crimson Shroud's name tags are the reference. Other places that name something in
the world should follow these rules.

`FormationTag.gd` draws one tag, `FormationTags.gd` decides whose is up and moves it, and
`FormationTagColumns.gd` decides where it stands. All sizes are in art pixels: 3 screen
pixels at 720 lines, 4 at 1080, the same grid as the menus.

**What each part is for, most important first**

| Part | Look | Job |
| --- | --- | --- |
| Name | Nogg Terminal at 12, white (247, 247, 247) | Who it is |
| HP now | the same, on the bar | How much exactly |
| Bar | 74 x 8, the same for everyone so bars can be compared | How hurt, at a glance |
| Line | 1 thick, no outline; player's side (70, 142, 255), enemy (255, 88, 74) | The team, and whose name it is |
| Maximum HP | like the HP, greyer (206, 212, 224) | There to be read, not seen first |

- **No box, frame or portrait.**
- **The text looks like the line at the top of the screen**: its font, its white and its
  black one-pixel shadow down and to the right.
- **A faint edge holds it on clouds and snow**, since it has no dark plate behind it: black
  at 25%, on the four straight sides of each letter pixel and never on its corners, which
  would box the letters in. The edge is one even tone: it is drawn solid into a group, and
  the group is made see-through. Strokes that are see-through one by one add up where they
  cross, and look like a bad JPEG.
- **Names are never cut.** One wider than 112 takes two lines, 11 apart, as even as its
  words allow. This is the one exception to the "..." of section 10c.
- **Gaps.** 4 from the name's baseline to the line, 8 from the line to the bar's top. The
  name and the HP are then one block, with the line as its middle.
- **HP on its bar.** The digits cover the bar's upper part and leave three rows of it
  clear. They end at the bar's right, so the maximum stays still while the HP counts.
- **The bar's colour is the only warning.** Green (96, 208, 122) from half up, yellow
  (242, 200, 60) from a quarter up, red (240, 74, 62) below. Empty is (44, 46, 54).
- **The line only guides.** It underlines the name, bends once and climbs to the creature
  at 45 degrees, ending on the edge of what is drawn.
- **Words only when they matter.** "Defend" stands under the bar while it lasts. A fallen
  creature's tag turns grey. The unit's code ("A4") follows the name only while the spell
  window is open, which speaks of units by code.
- **Nothing twice.** A creature whose tag is up has no feet bar; all others keep theirs.
  The line at the top names the action and not whom it lands on.

**When a tag is up.** Only when it helps a decision or tells what just happened:

| Moment | Tag |
| --- | --- |
| An action is aimed at it, alone or in an area | Up, and always on the screen |
| The action lands | Stays up while the bars drain, and 0.6 s more |
| Its turn begins | Up for 1.5 s, or until an action is being aimed |
| The mouse is over it | Up |
| Any other time | Only the bar at its feet |

It comes up in 0.18 s, the line first and then the text, and goes in 0.10 s. After the
camera swings to a new view, it waits up to 0.9 s for it to settle.

**Where a tag stands.** Outside the crowd, on the side away from it:

- One column at either side of the creatures concerned, 10 away from them, farther out when
  it would stand on others. Never over a window or off the screen.
- At least 10 between two tags, about one line of text.
- A column follows its creatures' order from top to bottom, so its lines do not cross.
- Who goes left and who goes right is chosen for all together: short, level lines that run
  over nobody else. In a tight group a line cannot always keep off a neighbour.
- Three tags fit at a side, so six at once. They need no smaller form.

**While the camera moves.** The battle's camera never rests, so:

- The text stays still on the screen and the line follows the creature. The text glides
  only when its place is more than 7 away.
- A tag changes sides only when that has been clearly better for a while. To change sides,
  or to pass a neighbour, it goes and comes up in the new place; it never slides across.

`checks/battle/capture_formation_tags.gd` pictures all this and the full circle;
`probe_formation_battle.gd` checks the names, the line, that exactly those aimed at are
named, and that no tag jumps, leaves the screen or stays on another.

## 11. Open knobs

Deliberately unresolved; revisit after the first playable pass.

- **Frame scale at high resolution.** The 9-patch border is 16 physical px. At
  1440p+ it reads thin. Options are a pre-scaled 96×96 asset or an integer
  `Control` scale on the frame. Not worth deciding before the layout is on
  screen.
- **Row capacity.** 8 is a guess. If spell lists routinely run 9–12, a 10-row
  window may beat paging for the spell window specifically.
- **Window open sound.** DQ's window language is half audio. No audio system
  exists yet; noted so the hooks are not designed out.

---

## Previewing a pending command

HBP-3. Before a command is confirmed, the board shows what it would do and the
HUD can show what it would cost. Two rules govern it.

### Overlays are layers, and a preview never clears one

`HexBattleVisualAdapter` keeps five independent overlay layers — `reach`,
`hover`, `threat`, `target` and `preview` — each with its own marker set.
Painting one never touches another, because the player aims *from* the reach: a
preview that cleared it would delete the context the aim depends on. This is the
same reason the square battle kept threat and hover separate rather than
repainting one surface.

`clear_tactical_overlays()` still means all of them, which is what a turn ending
needs. A caller dropping one layer uses `clearLayer()`. Layers are stacked a
hair apart in height so overlapping markers do not z-fight, in reading order:
threat below, then reach, hover, target, and preview on top.

### The previewed cells are the resolver's cells

The affected set comes from `CombatResolver.getSpellAffectedPositionsFrom(...)`
with `includeUncastableEmpty` true — the resolver's own comment already reserves
that flag for presentation. **Never re-derive a shape from a radius.** That is
the drift HXB-11 spent an item removing, and a preview that disagrees with the
resolution is worse than no preview.

### The forecast says what it actually knows

**There is no roll on a basic attack.** This was checked rather than assumed:
`calculateBasicDamage` is arithmetic over attack, defence, elevation, effect
multipliers and damage-reduction passives, and `executeBasicAttack` applies the
result directly. Presenting `8–14` for a number that is always `11` would be its
own dishonesty, so an attack forecast reports one exact value.

The single genuine roll in combat resolution is
`SpellEffectResolver._rollCritical` — one `randf()` against the caster's
critical chance. A spell's damage is therefore a **two-point distribution with a
known probability**, not a uniform band. The forecast reports `minimum`,
`maximum` and `critical_chance`, which collapse to one number when the chance is
zero, and an `exact` flag that says which case this is.

Two other things a bare number would hide:

- **`lethal` / `possibly_lethal`.** Knowable exactly, because `take_damage`
  clamps to remaining hitpoints. This is what the player actually wants.
- **`reactive_risk`.** An `ON_TARGETED` passive fires *before* the attack lands
  and can change or end the exchange, so the number is conditional on its
  premise surviving. Flagged rather than folded into the value.

Forecasting passes `is_simulation` true throughout. The damage-reduction path
emits `passive_triggered` when it is false, and a forecast that fired battle
events every time the cursor moved would change the battle it describes.
`probe_preview.gd` asserts the whole serialized state is byte-identical across a
sweep of forecasts.

## Action playback pacing

The visual queue owns the breath between consequential actions. At normal speed,
movement plays at 75% of its former rate and holds on the destination for 0.18
seconds before another visual action begins. A strike holds for 0.16 seconds after
its existing feedback, and defeat holds for 0.20 seconds after its animation.

These intervals are part of their action tweens. Pause freezes them, presentation
speed scales them, skip removes the remaining interval, and watchdog timing includes
them. There is no automatic interval on `MESSAGE`, `FOCUS`, or `CAST_AREA`: a spell
may produce several instant display updates and per-target consequences, and adding
the same delay to each would make area actions accumulate dead time. Broader cast
grouping belongs to a later battle-director contract.

**A restored side turn is drawn, not unwound.** There is no player-facing rewind
control and none is being designed here, but the technical restore already has a
lifecycle and it is teardown-and-redraw: the decision in flight is dropped, the
member turn and whatever cell it had aimed at are cancelled, the visual queue is
abandoned with its serial bumped so a tween still finishing cannot report back,
and the restored board is announced once from scratch. Nothing plays backwards.
Ordinary playback -- pacing, pause, speed, skip, the watchdog -- is untouched by
any of this; a restore is the only thing that discards a queue mid-flight, and
it discards the whole thing rather than editing it.
---

## Hex battle HUD

The hex battle's chrome follows the Brigandine direction: a stable command rail
of separate plates, restrained unit inspection, and framed text only where there
is a sentence to say. Every box is a `NoggWindow` under the active skin -- by
default the Brigandine plate frame from `assets/ui/briganborders.png` -- and the
game theme is applied once at the HUD root. Nothing draws a frame of its own.

### Where things live

| Place | Surface | Shown when |
|---|---|---|
| Top left | Party panel, with the round's party order under it | A party is active |
| Top right | Command rail, with its hint box to the left | A player member is choosing a command |
| Top right | Prompt, carrying the aim forecast | Otherwise, when there is something to say |
| Bottom left | Unit readout, with effect explanations above it | A unit is selected or hovered |
| Over units | Status icon rows (`StatusBadgeRow`, unchanged) | The unit has effects |
| Centre | STATUS sheet, over a dimming shade | Opened from the rail |
| Top-right corner | `Debug` toggle, and the drawer it opens | Always |

The rail and the prompt share a corner because they never coexist, so the right
edge always answers "what do I do now". Nothing moves to follow the acting unit
or the pointer; only content changes.

**The session controls are not on the board.** Pause, speed, skip, restart and
setup live in the debug drawer behind the `Debug` toggle, with the renderer's
own options. Driving playback is not part of playing a battle, and docked over
the board those rows took a corner of the screen permanently. Their keys (P, F,
Enter, R) work whether or not the drawer is open.

**Spacing follows the reference.** The gap between a box's frame and its text is
about one glyph height (`content_inset_units`), and every box keeps
`hex_screen_margin_units` clear of the screen edges. Both were tightened once to
make a 384x216 design-unit screen fit and read as boxes falling off the corners;
the fit is bought back with narrower widths and fewer sheet rows instead.

### The rail

- One `NoggWindow` per plate, stacked down the right edge: Move, Attack, Magic,
  Item, Status, Undo move, End turn. Each plate carries its `ActionIcons` icon
  and label. The reference's plates are slanted; the frame art is square, so the
  column leans instead, each plate `HEX_PLATE_LEAN` left of the one above.
- A `MenuCursor` outside the plates marks focus, and a focused enabled plate's
  label turns `TEXT_ACCENT`. Hover focuses, click is focus-then-activate, arrows
  step, Enter activates, Escape and right click close the spell window.
- **Disabled plates are focusable.** This departs from §6's skip rule on
  purpose: a focused disabled plate's hint box gives its reason ("Already acted
  this turn.", "Items are not in battle yet."), and a plate the cursor can never
  reach could not explain itself. Activation still refuses.
- Magic opens a spell window inward from the rail, paged at six rows, opening on
  the first castable spell. The focused spell's description sits under it.
- The words "Details", "MOVE ready" and "ACTION ready" were rejected and are
  never used; `probe_command_menu.gd` and `probe_inspection.gd` check for them.

### Inspection

- **Hover** is a thick white rim a constant 4 px wide around the unit's combined
  projected silhouette (`HexUnitOutline.gdshader`, drawn through
  `material_overlay`, so the unit's own materials are untouched). Its clip-space
  expansion is cut to eight pixel-like directions, and its transparent-pass
  depth test lets the model's opaque components occlude one another's hulls;
  separate head, body, weapon, and ornament halos therefore collapse into one
  chiseled outer aura. There is no name label over units.
- **Hover** also fills the readout, drawn over the committed selection and
  returning to it when the pointer leaves.
- **Click** selects a unit and opens the unit card, docked bottom-left. The selected unit gets a
  breathing ring on its cell, distinct from the hover rim. Clicking empty ground returns selection
  to the acting member. Hover and click work in every phase, except that a left click while aiming
  stays the aim's confirm.
- **The unit card** is four rows, 184 design units wide: wide enough for the longest monster name
  (20 characters at Nogg Terminal's 8-unit advance) and no wider. At any UI scale it takes about
  29% of the screen's width and 22% of its height.
  1. The name, in its side's colour as seen from the player's party (`TEXT_ALLY` / `TEXT_ENEMY`;
     plain with no point of view).
  2. A drawn crown for a captain, `LvN` in the accent colour, an HP bar with a tick every 10 HP,
     and `current/max` with the maximum dimmed.
  3. `ATK DEF MOV` with dim labels and bright values; a value is green when buffs or Resonance
     raise it above the unit's level stat and red when lowered.
  4. Element squares (placeholder colour plus the two-letter `CODE` from `data/elements.json`),
     each followed by three charge cells once it holds a charge; the Resonance bonus; then the
     effects as a swatch and the turns left, folding into `+N`.

  Race, family, the side word and turn state are not on the card: the side is the name's colour,
  spent units are dark on the board, and the taxonomy is the STATUS sheet's. Pointing at an effect
  or at `+N` explains it in a text box above the card. The card plays its open animation when it
  appears, not each time the pointer moves to another unit. HP, effects and removals are read from
  DISPLAYED state -- what playback has shown -- never from `BattleState`, or a card drops HP before
  the hit lands.
- **The card is never a preview.** It is the unit's general status, and it stays that while the
  player aims. What an aimed attack or spell would do is drawn over the units it touches.
- **Damage preview windows** (`SideTurnPreviewBox`, placed by `SideTurnScreenCues`, built by
  `HexTargetPreviews`) sit above each unit an aim touches: the attack's target, or every unit on a
  spell's resolved cells, allies included. Text never stands loose over the board: each preview is
  a `NoggWindow` of its own, two rows. The first gives the change (`-3`, `-12 KO`, `+7`) and, for
  a single target, what a crit would do when one can happen and changes the result
  (`crit -5 7%`). The second gives the unit's HP bar, with the segment the action takes (red) or a
  heal restores (pale green) pulsing, and for a single target the HP it would be left with. When
  several units are touched each window is narrower and drops the crit and HP numbers. Windows
  over neighbouring units may overlap: each stays centred over its own unit, the unit nearer the
  camera draws its window on top, and a covered window takes the shared inactive tint so it does
  not ghost through the one in front. Only the target marker's sword moves a window, up. An aim
  the rules refuse still shows its windows, dimmed. A spell that neither damages nor heals draws
  none; the prompt line says what it does. The preview states what the action does, never what
  the player should do: no threat, weakness or retaliation, which belong to the STATUS sheet.
- Effect and spell descriptions are built from the fields the simulator reads
  (`damagePerTurn`, `damage_multiplier`, stat bonuses), so a description never
  claims a rule the battle does not apply.

### STATUS sheet

Modal. Tabs for profile, effects, skills and gear beside a portrait
placeholder; left and right change tab, up and down move the cursor, Escape,
right click or a click outside closes it. The rail and prompt step aside while
it is open, because every window fill is translucent and a box left under the
sheet reads through its text. The three gear slots read `Empty` and say that
equipment is not in battle yet.

### Text boxes are for sentences

Framed text is reserved for hints, refusals, explanations and prompts. Routine
hover, selection, damage and status ticks stay compact and never open a box.
