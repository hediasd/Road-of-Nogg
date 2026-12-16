# World map palette

The world map's colours, by exact RGB, and the colour each one takes in shadow. The data lives
in [`data/worldmap/palette.json`](../data/worldmap/palette.json); this page explains it. Every
colour comes from the source map (`assets/worldmap/source/tilesource.png`) unless it is marked
**derived**.

Roles are working descriptions so the table can be read, not names.

## How shadows use it

A cloud or cast shadow does not darken a pixel. It swaps the pixel for that colour's **shadow
partner**, the way the artist painted shadowed sand as `e69900` and shadowed sea as `0b696a`.
The ground shader reads the partner from a per-pixel texture that `WorldMapShadowPartners` bakes
when a region loads, and uses it from shade 0.25 up. A colour with no partner falls back to the
old method: darken, then snap to the region's nearest colour.

Darken-and-snap is what turned white buildings teal: no darker white or grey exists in the
palette, so darkened white landed nearest a teal. Partners remove that guess. See
[WORLDMAP_DESIGN.md](./WORLDMAP_DESIGN.md) section 12 for how the shadow depth was set.

## The rules a shadow colour follows

Measured in OKLCH (perceptual lightness, chroma, hue) from the artist's own pairs. A new colour,
and a new colour's shadow, must follow them.

- **Lightness.** Pale colours keep 0.80-0.85 of their lightness in shadow (snow, cream, river,
  sand). Mid-tones keep 0.65-0.69 (sea, grass, bush, olive).
- **Hue.** Yellows and pale warm colours turn toward orange (sand -14 degrees, cream and amber
  -27). Greens and teals keep their hue.
- **Chroma.** Pale colours gain saturation in shadow; saturated mid-tones lose it.
- **Shadows may be shared.** Two colours can collapse onto one shadow colour, and that is
  intended: river shades to the sea colour, and sand and its twin share `e69900`.
- **The darkest colours keep themselves.** The outline and black do not change in shadow.
- **The road and its levels never take shadow.** The level discs and the road dots are overworld
  items, not terrain, so their colours name themselves as their shadow and a cloud passes over
  them without changing them. Their colours are used by nothing else in the biome sheets, apart
  from 2 px of rust on the canal lock.

## Colours and their shadows

### Ground

| Colour | Role | Shadow | Notes |
|---|---|---|---|
| `ffd363` | sand | `e69900` | artist pair |
| `37aeae` | sea | `0b696a` | artist pair |
| `54d8d8` | river | `37aeae` | artist pair; shares the sea colour |
| `bdd106` | grass | `5f7b12` | artist pair |
| `ccffca` | snow ground | `89d689` | artist pair |
| `00a808` | bush | `0a5932` | source colour |
| `0b696a` | bank line | `053d3d` | shadow is **derived** |
| `e69900` | sand ink | `d36614` | shadow is the road-dot rust |

### Ink and structures

| Colour | Role | Shadow | Notes |
|---|---|---|---|
| `f5fff5` | white | `d5c79b` | khaki, **derived**: 0.84 lightness, turned warm like cream |
| `5f7b12` | olive | `2b4429` | source colour |
| `021500` | outline | `021500` | keeps itself |
| `000000` | black | `000000` | keeps itself |

### The road and its levels

These keep their colour in shadow.

| Colour | Role |
|---|---|
| `f8f6d8` | level disc on sand |
| `eba514` | level disc ring on sand |
| `d36614` | road dots, and the level disc's rim |
| `eaf5c6` | level disc on grass |
| `dda502` | level disc ring on grass |
| `c56502` | level disc rim on grass |

### Twins

The source holds near-duplicates of a few colours. They stay in the art unmerged and share their
main colour's shadow.

| Colour | Twin of | Shadow |
|---|---|---|
| `f6fff6` | white `f5fff5` | `d5c79b` |
| `08696a` | bank line `0b696a` | `053d3d` |
| `ffd262` | sand `ffd363` | `e69900` |

### Shadow-only colours

These appear only as another colour's shadow, so they have no partner of their own.

| Colour | Role | Origin |
|---|---|---|
| `89d689` | snow shadow | source |
| `0a5932` | bush shadow | source |
| `2b4429` | olive shadow | source |
| `c84a00` | deep rust (no colour shades to it now) | source |
| `053d3d` | bank line shadow | **derived** |
| `d5c79b` | white shadow (khaki) | **derived** |

## Adding a colour

1. Add it to `data/worldmap/palette.json` with its `SHADOW`. Derive the shadow from the rules
   above, or reuse an existing colour that fits them.
2. If the shadow is a new colour, add it too, with an empty `SHADOW` and `"ORIGIN": "derived"`.
3. Add it to the tables here.

Snow and forest sheet colours that are not listed here have no partner yet. They still darken and
snap.
