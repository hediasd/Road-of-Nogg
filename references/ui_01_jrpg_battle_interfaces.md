# UI Aspect 01: JRPG Battle Interfaces on SNES, PS1 and Saturn

How 16- and 32-bit JRPGs built their battle and menu windows, measured off
real screenshots, plus what the hardware could and could not do. The point is
to separate what made those interfaces feel crafted from what was merely a
hardware limit, so Road of Nogg can use modern rendering without looking like
a modern game wearing a pixel font.

Research notes, not implementation authority. `docs/UI_DESIGN.md` owns the
game's UI rules; section 4 below is a proposal for it, not an adopted rule.

Researched 2026-12-16.

---

## 1. Method

Every number in section 3 was read off a screenshot's pixels, not from
memory. The screenshots are the gameplay images on each game's English
Wikipedia article (`upload.wikimedia.org/wikipedia/en/...`). They were loaded
into a browser canvas and sampled along scanlines: runs of near-equal colour
give frame widths, body colours and gradients; per-row counts of light pixels
give cap height and row pitch.

Caveats:

- Only FF7 (320x224) and Legend of Mana (320x240) are native size. The rest
  are rescaled (FF6 337x295 from 256x224, about x1.32; Chrono Trigger 347x287,
  about x1.36 by x1.28; FF9 400x250, x1.25), so their pixel counts are given
  in screenshot pixels with the native estimate beside them, +/-1 px.
- JPEG shots (Vagrant Story, Xenogears, Suikoden II, Legend of Mana, Shining
  Force III) are good for layout and tone, not for exact edge colours.
- A still says nothing about motion. Motion claims in this file come from the
  hardware facts in section 2, not from footage. Checking open/close timings
  against captured footage is still open.
- No usable battle screenshot was found for Tactics Ogre, Phantasy Star IV or
  Grandia (Grandia's article has only a cast image), and Lunar's shows no UI.
  EarthBound's and Breath of Fire II's show field scenes without windows.
  Brigandine's command and dialogue references are already in the repository
  (`docs/plans/references/battle-ui/`) and measured in `docs/UI_DESIGN.md`
  section 4a, so they are not repeated here.

## 2. What the hardware could do

These set the honest limits of "transparency and motion that still feel of the
era".

### SNES

- **Colour math is four operations: add, subtract, add-then-halve, and
  subtract-then-halve**, applied per channel and clamped to 0-31. Add-then-halve
  is the only fixed-ratio blend, and it is always exactly 50%; the page notes
  the percentage cannot be adjusted. Plain add and subtract have no fixed
  ratio: their strength comes from the source colour, so fading a palette
  fades the blend. ([SNESdev wiki: Color math](https://snes.nesdev.org/wiki/Color_math))
- **The source can be the sub screen or one fixed colour** (COLDATA, $2132),
  and the colour window can confine colour math to a region. Colour math
  settings can change every scanline, usually with HDMA; the fixed colour is
  called out as useful for vertical gradients that way.
  ([SNESdev wiki: Color math](https://snes.nesdev.org/wiki/Color_math))
- **Menu gradients are per-scanline colour writes.** Grog's DMA guide gives
  Chrono Trigger's menu gradient fills as its example of HDMA setting a colour
  every line.
  ([Grog's guide to DMA and HDMA](https://wiki.superfamicom.org/grog's-guide-to-dma-and-hdma-on-the-snes))
- **Colour channels are 5 bits** (COLDATA's value is 5 bits; results clamp to
  0-31), so a gradient has at most 32 levels per channel.
  ([SNESdev wiki: Color math](https://snes.nesdev.org/wiki/Color_math))
- **Scrolling is in whole pixels.** BGnHOFS/BGnVOFS are 10-bit integer scroll
  values with no fractional part.
  ([SNESdev wiki: PPU registers](https://snes.nesdev.org/wiki/PPU_registers))
- **Screen brightness has 16 linear steps** (INIDISP, $2100, 0 to $F), so a
  hardware fade is at most 16 visible steps.
  ([SNESdev wiki: PPU registers](https://snes.nesdev.org/wiki/PPU_registers))

### PS1

- **Four semi-transparency modes**, in nocash's notation with B the
  framebuffer pixel and F the new pixel: B/2+F/2, B+F, B-F, and B+F/4. One mode
  is set per draw state, not a free alpha.
  ([nocash PSX-SPX](https://problemkaputt.de/psx-spx.htm), GP0(E1h) draw mode)
- **The framebuffer is 15-bit colour**, 5 bits per channel, so the same
  32-level steps apply.
  ([nocash PSX-SPX](https://problemkaputt.de/psx-spx.htm))
- **Dithering is optional and applies only to shaded or texture-blended
  polygons and to lines, never to rectangles.** It is enabled by a texpage bit
  ("dither 24bit to 15bit"). The exact matrix was not verified for this note.
  ([nocash PSX-SPX](https://problemkaputt.de/psx-spx.htm))
- **Vertex coordinates are signed 11-bit integers**, -1024 to +1023, with no
  sub-pixel bits, so everything the GPU draws lands on whole pixels.
  ([nocash PSX-SPX](https://problemkaputt.de/psx-spx.htm), "Vertex")

**What follows from it:** blends come in a handful of fixed recipes (50%,
additive, subtractive, quarter-additive), never an arbitrary alpha; gradients
step in visible 1/32 bands; positions are whole pixels; fades are at most 16
steps on SNES.

## 3. Measured references

### 3.1 The opaque slab family

**Final Fantasy VII (PS1, 320x224 native shot).** The battle windows are the
clearest specimen.

- Frame: a 3 px bevel, outer to inner (123,121,123), (198,195,198),
  (49,48,49). Fully opaque; nothing behind shows through.
- Body: blue only (R = G = 0), shaded across both axes like a Gouraud quad:
  (0,0,115) at the top-left falling to (0,0,49) at the bottom-right. Along one
  scanline the blue goes 99, 90, 82, 74, 66, 57, 49: steps of 8 levels, which
  is the 5-bit quantisation showing as bands. No dither on that line.
- Text: near-white (231,227,231) with a 1 px dark shadow, (24,24,24) to
  (33,32,33), to the right of each stroke.
- Type: 7 px cap height on a 16 px row pitch; 3.1% and 7.1% of the 224-line
  screen.
- Layout: three windows (names, commands, status) abut along the bottom; the
  band starts at line 170, so the UI is the bottom 24% of the screen. The rest
  is the scene.
- Gauges: 1 px dark outline (24,24,24) around a flat fill, magenta
  (156,56,107) and green (33,146,82); one gauge per number.
- Cursor: a pointing-hand sprite with its own dark outline. It overlaps the
  boundary between the command and name windows, so crossing a frame is not
  in itself a fault.

**Final Fantasy VI (SNES, shot x1.32).**

- Frame: a grey bevel of about 3 native px, light to dark from the outside in:
  (134,132,134), (103,102,104), (64,64,62), then black.
- Body: blue only. The left window samples (2,2,63) and the right (1,1,86)
  above (0,0,56): a vertical gradient in a few visible bands rather than a
  smooth ramp.
- Text: white with a dark shadow, cap about 7 native px.
- Layout: two windows in the bottom ~21% of the screen; the right one lists
  name, HP and an ATB gauge per row.

**Chrono Trigger (SNES, shot about x1.36 by x1.28).**

- Frame: a thick white core (pure 255) flanked by grey ramps on both sides,
  which reads as polished metal.
- Body: grey falling to near-black in visible bands, sampled down one column
  as (78,85,94), (67,74,84), (54,63,71), (43,49,59), (34,41,49), (19,27,36),
  (15,23,32), (2,5,12). Seven or eight steps across the window: the HDMA
  per-scanline gradient from section 2, quantised.
- Text: white, cap about 8 native px.
- Layout: two windows across the top (target name; character name with HP and
  MP), and a one-line window at the bottom; the battle plays out in the open
  middle, on the field map itself.

**Final Fantasy IX (PS1, shot x1.25).**

- Only the command list is a window: a grey bevel frame around an opaque
  mid-grey body, about (84-90, 87-93, 87-94).
- The party status (name, HP, MP, ATB) has no window body at all. Sampled
  pixels between its rows are scene colours, (19-45, 42-83, 36-74): text,
  a small-caps column header and gauges sit directly on the 3D scene.
- Cap about 6.4 native px, pitch about 13.6.

### 3.2 The overlay family

None of these frame their battle HUD; text and gauges sit over the scene.

- **Secret of Mana, Seiken Densetsu 3, Terranigma (SNES):** numerals over the
  scene with a 1 px dark outline. Terranigma's yellow digits are (255,203,0)
  outlined in (24,16,24), on a narrow bevelled band along the top edge.
  Seiken 3 pairs each number with a small portrait icon and puts the three
  readouts in three corners.
- **Legend of Mana (PS1, native 320x240):** two portrait-plus-gauge readouts
  across the top and one long gauge along the bottom; no window bodies.
- **Vagrant Story (PS1):** thin coloured HP and MP lines with small numerals
  in the top-left corner, and a mode label top-right; under 10% of the screen.
- **Xenogears (PS1):** one portrait with HP at top centre; the command labels
  float in a ring around the acting character in a serif face.
- **Wild Arms (PS1):** a single row of names, HP and MP across the bottom over
  the scene, with the "HP" and "MP" labels in colour.

### 3.3 Translucent text panels

- **Suikoden II (PS1):** the dialogue window is translucent. The floor above
  it samples (137,138,122); inside it, (51-58, 50-58, 45-49), about 0.4 of the
  floor, and the floor's texture variation carries on through the body. The
  hue under the window is kept, only darkened. A thin dark-then-light rim,
  with the portrait and a name tab outside the body.
- **Shining Force III (Saturn):** small name plates in opposite corners, a
  flat blue body (33,70,132) with a 1-2 px light rim (229,237,247) and a dark
  outer line, an italic serif name, and a tiny HP gauge with numbers. Each
  plate is roughly a tenth of the screen.

## 4. Patterns, and a proposed principle

What the measured shots share:

1. **Scale.** Body text has a cap height of about 7 px on a 224-240 line
   screen (about 3%) and a row pitch of 13-16 px (6-7%). Text is large
   relative to the screen; windows are just big enough for it.
2. **Windows are either slabs or nothing.** The slab family is opaque, with a
   2-3 px bevel and a gradient body in an authored hue (blue for Final Fantasy,
   grey for Chrono Trigger and FF9). The overlay family has no body, and puts
   outlined text straight on the scene. Translucent bodies appear for text
   panels (Suikoden II, Brigandine), and they keep the scene's hue rather than
   tinting it.
3. **Gradients are banded,** in 5-bit steps, mostly vertical.
4. **Every number has a gauge,** with a 1 px dark outline.
5. **One pixel grid.** Frames, glyphs, gauges and cursor share the screen's
   single pixel size; nothing is drawn at a finer grain than the text.
6. **Text separation is a 1 px shadow inside windows and a 1 px outline over
   the scene.**

Proposed principle (for the user to adopt, amend or reject):

1. **One art-pixel grid for the whole interface.** The UI is drawn at a
   virtual 240-line resolution and scaled up by a whole number. All positions,
   including those mid-animation, land on that grid. *Why:* SNES scroll
   registers and PS1 vertices are whole pixels (section 2).
2. **Smooth motion is allowed only as whole-pixel steps.** A list may scroll
   one art pixel per frame, and a window may slide in along a step table such
   as 16, 8, 4, 2, 1. Sub-pixel easing, scaling and rotation of UI are ruled
   out. *Why:* the hardware moved things by integers; a step table is how a
   1990s programmer did deceleration.
3. **Transparency comes in fixed recipes, never as an arbitrary alpha.** A
   body is either opaque, or a 50% blend of an authored colour with the scene
   (B/2+F/2), or a 50% darken that keeps the scene's hue so it still reads as
   scene. A darken deep enough that the scene stops reading as scene and
   becomes the panel's apparent colour is ruled out: the prototype's 75%
   black over blue sky reads as a navy panel nobody chose. *Why:* section 2's
   blend modes; Suikoden II's body darkens the floor to about 0.4 and the
   floor's texture still shows.
4. **Fades are stepped,** at most 16 steps for brightness and at most 8 for a
   blend. A window opens by a wipe or unroll in whole rows, or instantly; it
   never scales up while fading in. *Why:* INIDISP has 16 levels; HDMA can
   change the window per scanline, which is a wipe, not a fade.
5. **Gradients are banded at 5-bit steps.** No smooth 8-bit ramps, no radial
   gradients, no blur, no glow, no soft drop shadows.
6. **What stays modern:** native-resolution 3D behind the interface; per-frame
   (60 Hz) whole-pixel motion; more simultaneous blends than the hardware
   could manage; text sharpness at any window size. These are what a
   remembered SNES or PS1 game looks like on a modern display.
