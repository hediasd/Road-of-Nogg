## Constants for the cross-filter sparkle aura.
##
## Every star is a tile picked from a baked sheet; nothing about a star's shape
## or colour is computed at draw time. The sheet holds the anime star's shape
## and palette as crisp pixel art: columns are brightness steps, rows are
## arm variants for lopsided stars. The sheet, its layout, the pick rule and the
## choreography below all come from the sparkle tile sheet specification
## (2026-12-12), which ported a 2D mock-up the user chose over three other
## styles.
##
## One sheet only: the retro one, drawn at every resolution. Its texels sit on
## a virtual grid of RETRO_DESIGN_HEIGHT rows laid over the viewport, so at
## native resolution a star looks exactly like the 320x240 preview scaled up,
## chunky pixels and all. The user ruled this on 2026-12-12, after approving
## the previews, in place of a separate thin-line native sheet.
##
## The sheet is composited as the preview was: its bytes are added to the
## finished picture's sRGB bytes and clipped at 255. That is why the stars are
## drawn on the viewport's 2D canvas rather than in the 3D pass, which adds in
## linear light and leaves dim rays darker than the preview.
##
## The first version computed a soft core, rays and a colour ramp per fragment
## from a 1994 TV cel studied on 2026-11-19; it survives in git history.
##
## Provenance labels follow docs/VFX_DESIGN.md §4.

extends RefCounted

const PROFILE_ID := "cross_filter_sparkles"
## Technical name for the picker; not a spell name.
const DISPLAY_NAME := "Cross-Filter Sparkles"

# --- Timeline ---------------------------------------------------------------

## AUTHORED. Close to the mock-up's 32 frames at 12 fps (2.67 s).
const BATTLE_DURATION_SECONDS := 2.6
## AUTHORED. Reference mode runs longer so the idle can be judged on its own.
const REFERENCE_DURATION_SECONDS := 6.0
## AUTHORED.
const ACTION_HOLD_FRACTION := 0.5
## AUTHORED, sparkle tile sheet specification. The whole field fades out
## linearly over the last SETTLE_SECONDS.
const SETTLE_SECONDS := 0.5
const MAX_LIVE_PLAYBACKS := 4

## AUTHORED, chosen by the user from the first sketch and kept by the tile
## sheet specification. The clock the shader sees is floored to this rate, so
## every sparkle holds between ticks like cels shot on twos. Zero means smooth.
const FRAME_RATE := 12.0

# --- Tile sheet -------------------------------------------------------------
# AUTHORED, copied from the sparkle tile sheet specification (retro sheet).

const SHEET_PATH := "res://assets/vfx/cross_filter_sparkle_tiles_retro.png"
## Square tile edge in texels; the star's centre texel is TILE_CENTRE on both
## axes.
const TILE_SIZE := 20
const TILE_CENTRE := 10
## Columns are brightness steps, rows are arm variants.
const SHEET_COLUMNS := 7
const SHEET_ROWS := 6
## DERIVED. 140 x 120.
const SHEET_SIZE := Vector2i(TILE_SIZE * SHEET_COLUMNS, TILE_SIZE * SHEET_ROWS)
## AUTHORED, the user's ruling of 2026-12-12. One sheet texel covers one pixel
## of a virtual grid this many rows tall laid over the viewport: one screen
## pixel at the 320x240 preset, 2.7 at a 648-line native window.
const RETRO_DESIGN_HEIGHT := 240.0

## AUTHORED. Brightness drawn by each column, left to right. A sparkle takes
## the largest column whose level is at most its brightness, or column 0 below
## the first level.
const LEVELS: Array[float] = [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]
## AUTHORED. A sparkle at or below this brightness draws nothing.
const MIN_BRIGHTNESS := 0.03
## AUTHORED. Pick weight of each arm-variant row, top to bottom. Row 0 has all
## four arms; the rest drop or shorten some. Drawn once per sparkle.
const ROW_WEIGHTS: Array[float] = [0.40, 0.12, 0.12, 0.12, 0.12, 0.12]

# --- Choreography -----------------------------------------------------------
# AUTHORED, sparkle tile sheet specification. Distances are in multiples of
# the target body's half extents in the camera plane.

## Sparkle slots per body.
const SPARKLE_COUNT := 115
## The first ENTRANCE_COUNT slots are born inside the entrance window with a
## brighter peak; the rest are spread over the idle.
const ENTRANCE_COUNT := 34
const ENTRANCE_WINDOW_SECONDS := 0.35
## Entrance peak is U^PEAK_EXPONENT + ENTRANCE_PEAK_BOOST, capped at 1.
const ENTRANCE_PEAK_BOOST := 0.25
## Idle peak is U^PEAK_EXPONENT.
const PEAK_EXPONENT := 1.4
## Idle births fall in [REST_START_SECONDS, duration - REST_END_MARGIN_SECONDS].
const REST_START_SECONDS := 0.2
const REST_END_MARGIN_SECONDS := 0.6
## DERIVED. Length of the mock-up's idle birth window: its 32 frames at 12 fps
## less the start and end margins. Longer playbacks reuse every idle slot once
## per window of about this length, so the reference mode's idle keeps the
## battle mode's density instead of thinning out across 6 s.
const MOCK_REST_WINDOW_SECONDS := 32.0 / 12.0 - REST_START_SECONDS - REST_END_MARGIN_SECONDS
const LIFE_MIN_SECONDS := 0.45
const LIFE_MAX_SECONDS := 1.2
## Brightness rises linearly to its peak over RISE_SECONDS, then falls as
## (1 - age / life)^FALL_EXPONENT.
const RISE_SECONDS := 0.08
const FALL_EXPONENT := 1.3
## Flicker factor FLICKER_BASE + FLICKER_DEPTH * cos(phase + FLICKER_RATE * t),
## t being the held playback clock.
const FLICKER_BASE := 0.85
const FLICKER_DEPTH := 0.15
const FLICKER_RATE := 40.0
## Radius RING_RADIUS + |N(0, RING_SPREAD)|, or INNER_CHANCE of the time
## uniform in [INNER_MIN, INNER_MAX].
const RING_RADIUS := 1.3
const RING_SPREAD := 0.55
const INNER_CHANCE := 0.10
const INNER_MIN := 0.3
const INNER_MAX := 1.0
## The whole ring is raised by RAISE half-heights.
const RAISE := 0.15
## Half-heights per second of a sparkle's age.
const DRIFT_UP := 0.18

# --- Budgets ----------------------------------------------------------------

const MAX_EFFECT_NODES := 2
const MAX_DRAW_CALLS := 1
## Targets the shader can surround at once. Targets past this many get no
## sparkles; the uniform arrays in the shader are this long.
const MAX_BODIES := 8
## AUTHORED. Upper bound of the per-body sparkle tunable.
const MAX_SPARKLES_PER_BODY := 128
## DERIVED. Every body at the tunable's ceiling still fits one MultiMesh.
const MAX_INSTANCES := MAX_SPARKLES_PER_BODY * MAX_BODIES
