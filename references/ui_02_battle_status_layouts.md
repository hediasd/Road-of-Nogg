# UI Aspect 02: Battle Status Layouts in Strategy and Tactics RPGs

Where 72 strategy, tactics and battle RPGs put each unit's status during a
battle, how much of the screen it takes, and how much room their windows leave
around the text. Written because the arc prototype's card HUD looked cheap and
used its space badly, and the user wants a small margin inside every window.

Research notes, not implementation authority. `docs/UI_DESIGN.md` owns the
game's UI rules, and section 5 is a set of options for the user, not a chosen
direction. Companion to [UI 01](./ui_01_jrpg_battle_interfaces.md), which
covers frames, colour and hardware.

Researched 2026-12-16.

---

## 1. Method

- **Roster.** The user asked for every Brigandine, Shining Force and Ogre game
  plus other important references, at least 50. The roster is the series named
  (all entries that could be found), the tactics games of the same era
  (Langrisser, Fire Emblem, Dragon Force, Front Mission, Final Fantasy Tactics
  and smaller ones), turn-based RPGs whose battle windows are often cited
  (Final Fantasy VI/VII/IX, Chrono Trigger, Suikoden II and others), and modern
  games that copy the old look (Octopath Traveler, Triangle Strategy, Unicorn
  Overlord, Sea of Stars, Chained Echoes, Fae Tactics).
- **Source.** In-game screenshots tagged "Screenshot - Gameplay" on the
  LaunchBox Games Database, downloaded at full size. That gave 364 candidates.
  Brigandine Abyss (TheGamesDB) and Final Fantasy Tactics (Wikipedia) came from
  elsewhere. MobyGames was tried first, but it sits behind a bot check.
- **Pick.** For each game, the candidate that best shows the battle status was
  chosen by eye from contact sheets. One image per game.
- **Measurement.** Section 3 was read off pixel runs along single rows and
  columns of the native-size captures, not estimated. Numbers are native
  pixels.
- **Where the files are.** `references/ui_screens/`, named `NN_slug.png` as in
  section 6. The folder is git-ignored with a `.gdignore`. The images are other
  companies' copyrighted screenshots, and this repository is public, so they
  stay on disk and only the index is committed. Every row in section 6 links to
  its source page so the set can be fetched again.

Gaps and caveats:

- **No shot at all:** Shining Force Neo and Shining Force Feather. No in-game
  screenshot was found; Feather's only image was cover art.
- **Brigandine: The Legend of Forsena:** shows the castle map. No battle shot
  was found, but Grand Edition, its expanded release, shows the same battle
  screen.
- **Final Fantasy Tactics:** Wikipedia's reduced 288x192 battle grid, without
  the unit panel.
- **Rescaled uploads:** many LaunchBox uploads were rescaled by whoever made
  them (500x375, 640x480, 1440x1080 and so on). Section 3 uses only images at
  native size.
- **JPEG sources:** 20 sources were JPEGs, marked in section 6. Their colours
  are approximate.

## 2. Five layout families

| Family | What it is | Examples (section 6 numbers) |
|---|---|---|
| **A. One band** | All status lives in one strip along the bottom or top, often full width, with units as rows or as cards sharing dividers. | Tactics Ogre 17, 18, 22; Langrisser 27, 28, 30, 31; FF6 52, Chrono 53, FF7 54; Lufia II 59; Phantasy Star IV 62; Valkyrie Profile 63 (frameless) |
| **B. Mirrored pair** | One plate per side, left and right (or top-left and top-right), often colour-coded per side. | Dragon Force 24, 25; Fire Emblem 33, 34, 35; Tear Ring Saga 36; Front Mission 3 42; Langrisser I & II 32; Brigandine Grand 02; Unicorn Overlord 69 |
| **C. Corner windows** | Small windows that fit their content, one to three on screen, in opposite corners for attacker and target. | Every Shining Force 05-13, 15; Ogre Battle 16, 19, 21; Knight of Lodis 20; Hoshigami 48; Wild Arms 61 |
| **D. Stacked column** | One team as a column or stack of slim rows in one corner or down one side. | Octopath 67 (right edge, frameless); Suikoden II 56; FF9 55; Sea of Stars 70; Chained Echoes 71 |
| **E. One unit panel** | One panel for the selected unit, plus small bars over each unit on the field. | Brigandine Runersia 03 and Abyss 04; Triangle Strategy 68; Arc the Lad 44; Vanguard Bandits 47 |

What the families share:

- **A whole team's status sits in one frame.** It is a band, a list window or
  a frameless column. The units inside are rows or cards divided by shared
  rules.
- **Separate floating windows are rare.** When a game does use them (family C),
  only one to three are on screen.
- **No reference** draws eight separately framed windows at once.

## 3. Measurements (native pixels)

**Padding** is from the inner edge of the frame to the first text or icon.

| Game (native size) | Frame | Padding (top / left) | Screen margin | Gap between windows | Status share | Body |
|---|---|---|---|---|---|---|
| Shining Force III (352x240) | 3 (black, gold, black) | 7 / 6 | window top at y 15 | 2-3, black | 48 px tall windows, top strip | opaque navy gradient |
| Suikoden II (320x240) | 2 (orange rule) | 9 / 9 | 16 top, 10 right | one window | 4 rows at 10 px pitch | near-opaque black |
| Final Fantasy VI (256x224) | 3 | 10 / 5 (cursor column before text) | 8 sides, flush bottom | 0, frames abut | 73 px, 33% of height | opaque gradient |
| Chrono Trigger (256x224) | 4-6 | 9 / 2 (frame runs into overscan, text at x 8) | 0 sides, 8 top | 0, frames abut | about 25% of height | opaque gradient |
| Tactics Ogre (256x224) | 1 px rule on top only | content starts 12 in | 0 (full bleed) | one band | 44 px, 20% | opaque parchment |
| Phantasy Star IV (320x224) | 4-5 | 4 / 3 | 16 sides | 4 px shared divider | 48 px, 5 cards across 288 px | opaque navy |
| Lufia II (256x224) | 2 + 1 px outline | 6 / 3 | band 6 from edge, cards 16 | 4 | 48 px, 4 cards at 56 px pitch | opaque slate |
| Fire Emblem: Genealogy (256x224) | 6 (double rule) | stats 13 in | 9 sides, 18 bottom | 1-2 | 76 px, 34% | opaque parchment / blue per side |
| **Arc prototype HUD today** (427x240 at 720p) | 4 (MenuFull) | **1 / 1** | **4** | **3** | 2 columns x 92 px = **43% of width** | **61% black over the sky** |

What the numbers say:

- **Text never touches a frame.** Padding is 4-10 px vertically (median 7)
  and 3-13 px horizontally. Chrono Trigger's 2 px is the exception: that
  window runs off the screen edge into the TV overscan, so its text still
  starts 8 px from the visible edge. The prototype's name sits 1 px below the
  frame and its portrait touches the left frame. That is the missing margin.
- **Screen margins are 8-16 px**, or exactly 0 for a full-bleed band. The 8 px
  comes from the TV safe area. The prototype's 4 px is neither: it reads as
  windows that almost touch the edge.
- **Bodies are opaque.** Translucency shows up only as frameless, outlined
  text straight over the scene (Valkyrie Profile, FF9) or over a soft dark fade
  (Octopath). It is never a thin wash over a bright, busy background. The
  prototype's 61% black over white clouds is what turns the cards grey and
  muddy.
- **Status takes about a fifth to a third of one axis.** The bands are 20-34%
  of the height. Octopath's side column is about 21% of the width. The
  prototype's two columns take 43% of the width, plus a menu at the bottom
  and a prompt at the top, which leaves the arena a narrow middle strip.

## 4. Patterns worth taking

Each pattern names the games that show it.

1. **One frame per team, rows inside it.** Lufia II and Phantasy Star IV split
   one band into cards with a shared 4 px divider. FF6, Suikoden II and Chrono
   Trigger use one list window with a row per unit. Either way, a team of four
   to six costs one frame, not six.
2. **Mirrored plates make the two sides readable.** In Dragon Force, Tear Ring
   Saga, Fire Emblem and Front Mission 3, the left plate is one side and the
   right plate the other. Fire Emblem (red and blue) and Tear Ring Saga
   (yellow and green parchment) also colour each side's plate.
3. **The active unit stands out by position or light, not by a new window.**
   Octopath shifts the acting member's row left onto a lit band. Sea of Stars
   staggers the active plate.
4. **Portraits are either big or absent.** In Brigandine Abyss, Triangle
   Strategy, Hoshigami and Dragon Force, the portrait is large and often
   breaks out of the frame's top edge. Chained Echoes and Sea of Stars use a
   head about one row tall. Tactics Ogre's tiny sprite sits in its own framed
   slot. Nobody crops a small sprite flush against the frame.
5. **One font size per window, numbers in a right-aligned column, thin bars.**
   Bars are 2-4 px of fill with a 1 px outline. Max HP comes after a slash
   (Shining Force; Octopath also sets it smaller) or on its own line under the
   current value (Tactics Ogre).
6. **Floating bars over units** (Brigandine Runersia and Abyss, Vanguard
   Bandits, Unicorn Overlord) carry HP on the field. The panel then only needs
   the selected unit.

## 5. What this means for the arc prototype's HUD

The prototype has eight separate card windows, a 4 px screen margin, 1 px of
padding and a translucent body over the sky. Measured against section 3,
that combination is the "cheap" look. The two columns at 43% of the width are
the poor use of space.

These are three directions, for the user to choose from. Each one keeps the
old black-and-white window art and the trembling and draining cards.

- **Option 1: one framed panel per team (families A and B).** Left panel for
  team A, right panel for team B. Each fighter is a row, and rows are split
  by a 1 px rule instead of a frame. Precedents: Lufia II, Phantasy Star IV,
  Suikoden II, Dragon Force. It is the closest to what exists now, with
  6-8 px padding, an 8 px screen margin and an opaque body.
- **Option 2: frameless side columns over a soft dark fade (family D).** No
  boxes. Each fighter is a name, an HP line and a thin bar over a dark fade
  from the screen edge. The acting fighter's row slides in and lights up.
  Precedent: Octopath. It takes the least space and feels the most modern,
  but it moves furthest from the window art.
- **Option 3: mirrored bottom band, team halves (families A and B).** One
  full-width bottom band split into team A's half and team B's half, with the
  menu above or inside it. The sides of the screen go back to the arena.
  Precedents: Brigandine Grand Edition, Tear Ring Saga, Fire Emblem, Front
  Mission 3. It has the most room per fighter, but six a side gets tight.

Spacing that follows from section 3 whichever is picked: an 8 px screen
margin, at least 6 px between the frame and the content, an opaque or
near-opaque body, and one frame per team. Making the body opaque needs an
owned copy of the frame art, because `assets/ui/MenuFull.png` is shared and
stays untouched.

## 6. Image index

Files are in `references/ui_screens/`, which is not committed. Size is the
saved file's size. Layout uses the families in section 2.

| # | File | Game | Platform | Size | Layout | Source |
|---|---|---|---|---|---|---|
| 01 | 01_brigandine_forsena.png | Brigandine: The Legend of Forsena | PS1 1998 | 320x240 | C: castle-map corner plates (no battle shot available) | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/486-brigandine-the-legend-of-forsena) |
| 02 | 02_brigandine_grand.png | Brigandine: Grand Edition | PS1 2000 | 640x480 | A+B: bottom band split per side | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/91690-brigandine-grand-edition) |
| 03 | 03_brigandine_runersia.png | Brigandine: The Legend of Runersia | Switch/PC 2020 | 1280x720 (JPEG source) | E: bottom-left unit panel, bars over units | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/135729-brigandine-the-legend-of-runersia) |
| 04 | 04_brigandine_abyss.png | Brigandine Abyss | PC 2026 | 1920x1080 (JPEG source) | E: bottom-left panel, portrait breaks the frame | [TheGamesDB](https://thegamesdb.net/game.php?id=143179) |
| 05 | 05_sf1.png | Shining Force | Genesis 1992 | 500x375 (JPEG source) | C: land effect TL, unit TR, foe BL | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/174-shining-force) |
| 06 | 06_sf2.png | Shining Force II | Genesis 1993 | 640x480 (JPEG source) | C: unit window TR, message band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/175-shining-force-ii) |
| 07 | 07_sfcd.png | Shining Force CD | Sega CD 1994 | 496x448 | C: diagonal TR / BL windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/4836-shining-force-cd) |
| 08 | 08_sf_gaiden.png | Shining Force Gaiden | Game Gear 1992 | 640x576 | C: unit window TR, message band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/27648-shining-force-gaiden-ensei-jashin-no-kuni-e) |
| 09 | 09_sf_gaiden2.png | Shining Force Gaiden II: Sword of Hajya | Game Gear 1993 | 160x144 | C: unit window TR | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/18460-shining-force-the-sword-of-hajya) |
| 10 | 10_sf_final.png | Shining Force Gaiden: Final Conflict | Game Gear 1995 | 320x288 | C: unit window TR | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/18461-shining-force-gaiden-final-conflict) |
| 11 | 11_sf3.png | Shining Force III | Saturn 1997 | 352x240 | C: grouped windows top, 3 px frame | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/176-shining-force-iii) |
| 12 | 12_sf3_s2.png | Shining Force III Scenario 2 | Saturn 1998 | 330x240 | C: grouped windows top | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/10756-shining-force-iii-2nd-scenario) |
| 13 | 13_sf3_s3.png | Shining Force III Scenario 3 | Saturn 1998 | 330x240 | C: diagonal TR / BL | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/10757-shining-force-iii-3rd-scenario) |
| 14 | 14_sf_exa.png | Shining Force EXA | PS2 2007 | 1920x1080 (JPEG source) | other: action-game bar | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/12664-shining-force-exa) |
| 15 | 15_sf_rotdd.png | Shining Force: Resurrection of the Dark Dragon | GBA 2004 | 240x160 | C: unit window BL | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3507-shining-force-resurrection-of-the-dark-dragon) |
| 16 | 16_ob_mbq.png | Ogre Battle: The March of the Black Queen | SNES 1993 | 256x224 | B+C: formation windows TR / BL | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3072-ogre-battle-the-march-of-the-black-queen) |
| 17 | 17_to_snes.png | Tactics Ogre: Let Us Cling Together | SNES 1995 | 256x224 | A: full-bleed bottom band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/14309-tactics-ogre-let-us-cling-together) |
| 18 | 18_to_ps1.png | Tactics Ogre | PS1 1998 | 640x480 | A: full-bleed bottom band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/594-tactics-ogre) |
| 19 | 19_ob64.png | Ogre Battle 64: Person of Lordly Caliber | N64 1999 | 1440x1080 | C: corner windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/1144-ogre-battle-64-person-of-lordly-caliber) |
| 20 | 20_to_lodis.png | Tactics Ogre: The Knight of Lodis | GBA 2001 | 240x160 | C: bottom-right plate | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3821-tactics-ogre-the-knight-of-lodis) |
| 21 | 21_ob_gaiden.png | Ogre Battle Gaiden: Prince of Zenobia | Neo Geo Pocket Color 2000 | 469x456 | B+C: formation windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/22820-densetsu-no-ogre-battle-gaiden-zenobia-no-ouji) |
| 22 | 22_to_psp.png | Tactics Ogre: Let Us Cling Together (2010) | PSP 2010 | 1288x737 (JPEG source) | A: bottom band + portrait | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/8172-tactics-ogre-let-us-cling-together) |
| 23 | 23_to_reborn.png | Tactics Ogre: Reborn | Switch/PC 2022 | 1920x1080 (JPEG source) | A+B: bottom band, two units mirrored | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/163996-tactics-ogre-reborn) |
| 24 | 24_dragon_force.png | Dragon Force | Saturn 1996 | 1805x1352 | B: one plate per army, top corners | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/10750-dragon-force) |
| 25 | 25_dragon_force2.png | Dragon Force II | Saturn 1998 | 640x448 | B: one plate per army, top | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/23106-dragon-force-ii-kamisarishi-daichi-ni) |
| 26 | 26_warsong.png | Warsong (Langrisser) | Genesis 1991 | 320x224 | A+B: bottom band split per side | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/4468-warsong) |
| 27 | 27_langrisser2.png | Langrisser II | Genesis 1994 | 960x672 | A: bottom strip | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/27750-langrisser-ii) |
| 28 | 28_der_langrisser.png | Der Langrisser | SNES 1995 | 256x224 | A: bottom strip + command windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3380-der-langrisser) |
| 29 | 29_langrisser3.png | Langrisser III | Saturn 1996 | 326x225 (JPEG source) | none visible in this shot | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/96550-langrisser-iii) |
| 30 | 30_langrisser4.png | Langrisser IV | Saturn 1997 | 326x226 (JPEG source) | A: bottom strip + stat window | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/96547-langrisser-iv) |
| 31 | 31_langrisser5.png | Langrisser V | Saturn 1998 | 326x224 (JPEG source) | A: bottom strip | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/96548-langrisser-v-the-end-of-legend) |
| 32 | 32_langrisser12.png | Langrisser I & II | Switch/PC 2019 | 1920x1080 (JPEG source) | B: mirrored forecast top and bottom | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/122998-langrisser-i-ii) |
| 33 | 33_fe_genealogy.png | Fire Emblem: Genealogy of the Holy War | SNES 1996 | 256x224 | B: mirrored cards, bottom | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3443-fire-emblem-seisen-no-keifu) |
| 34 | 34_fe_thracia.png | Fire Emblem: Thracia 776 | SNES 1999 | 256x224 | B: mirrored cards, bottom | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3444-fire-emblem-thracia-776) |
| 35 | 35_fe_gba.png | Fire Emblem (The Blazing Blade) | GBA 2003 | 240x160 | B: mirrored, red / blue per side | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3259-fire-emblem) |
| 36 | 36_tear_ring.png | Tear Ring Saga | PS1 2001 | 640x480 | B: mirrored bars top, cards bottom | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/32424-tear-ring-saga) |
| 37 | 37_fft.png | Final Fantasy Tactics | PS1 1997 | 288x192 (JPEG source) | frameless corner readout | [Wikipedia](https://en.wikipedia.org/wiki/Final_Fantasy_Tactics) |
| 38 | 38_ffta.png | Final Fantasy Tactics Advance | GBA 2003 | 480x320 | B: mirrored floating cards | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/2369-final-fantasy-tactics-advance) |
| 39 | 39_vandal1.png | Vandal Hearts | PS1 1997 | 640x480 | C: corner plate | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/598-vandal-hearts) |
| 40 | 40_vandal2.png | Vandal Hearts II | PS1 1999 | 320x240 | C: bottom-left panel | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/8234-vandalhearts-ii) |
| 41 | 41_front_mission.png | Front Mission | SNES 1995 | 256x224 (JPEG source) | B+C: unit TR, foe BL | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3451-front-mission) |
| 42 | 42_front_mission3.png | Front Mission 3 | PS1 2000 | 800x600 (JPEG source) | B: mirrored bottom band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/508-front-mission-3) |
| 43 | 43_bahamut.png | Bahamut Lagoon | SNES 1996 | 512x448 | A: party band top + command | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/8719-bahamut-lagoon) |
| 44 | 44_arc1.png | Arc the Lad | PS1 1995 | 320x240 | E: plate over the unit | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/1495-arc-the-lad) |
| 45 | 45_arc2.png | Arc the Lad II | PS1 1996 | 640x480 | A: bottom band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/1496-arc-the-lad-ii) |
| 46 | 46_kartia.png | Kartia: The Word of Fate | PS1 1998 | 320x240 | C: corner plates | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/532-kartia-the-word-of-fate) |
| 47 | 47_vanguard.png | Vanguard Bandits | PS1 2000 | 320x240 | E: bar over the unit + top bar | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/12098-vanguard-bandits) |
| 48 | 48_hoshigami.png | Hoshigami: Ruining Blue Earth | PS1 2001 | 320x240 | C: top cards with portrait | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/530-hoshigami-ruining-blue-earth) |
| 49 | 49_yggdra.png | Yggdra Union | GBA 2006 | 240x160 | B: mirrored VS band | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3817-yggdra-union-well-never-fight-alone) |
| 50 | 50_disgaea.png | Disgaea: Hour of Darkness | PS2 2003 | 480x272 (JPEG source) | frameless corner readouts | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/6920-disgaea-hour-of-darkness) |
| 51 | 51_growlanser.png | Growlanser Generations | PS2 2004 | 3802x2138 | C: top-left window cluster | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/9333-growlanser-generations) |
| 52 | 52_ff6.png | Final Fantasy VI | SNES 1994 | 256x224 | A: bottom band, list | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/58333-final-fantasy-vi) |
| 53 | 53_chrono.png | Chrono Trigger | SNES 1995 | 256x224 | A: top band, list | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/1220-chrono-trigger) |
| 54 | 54_ff7.png | Final Fantasy VII | PS1 1997 | 640x480 | A: bottom band, list | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/503-final-fantasy-vii) |
| 55 | 55_ff9.png | Final Fantasy IX | PS1 2000 | 640x480 | D: frameless list, bottom-right | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/505-final-fantasy-ix) |
| 56 | 56_suikoden2.png | Suikoden II | PS1 1999 | 320x240 | D: list window, top-right | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/592-suikoden-ii) |
| 57 | 57_xenogears.png | Xenogears | PS1 1998 | 640x480 | E: frameless readout by portrait | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/604-xenogears) |
| 58 | 58_bof3.png | Breath of Fire III | PS1 1998 | 640x480 | A: frameless bottom strip | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/484-breath-of-fire-iii) |
| 59 | 59_lufia2.png | Lufia II: Rise of the Sinistrals | SNES 1996 | 256x224 | A: band of cards | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3058-lufia-ii-rise-of-the-sinistrals) |
| 60 | 60_grandia.png | Grandia | PS1 1999 | 1406x1080 (JPEG source) | A+E: bottom readout, heads on top | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/8187-grandia) |
| 61 | 61_wild_arms.png | Wild Arms | PS1 1997 | 320x240 | C: corner windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/9079-wild-arms) |
| 62 | 62_ps4.png | Phantasy Star IV | Genesis 1994 | 320x240 | A: band of cards, shared dividers | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/123-phantasy-star-iv) |
| 63 | 63_valkyrie.png | Valkyrie Profile | PS1 2000 | 320x240 | A: frameless card row | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/11964-valkyrie-profile) |
| 64 | 64_romancing3.png | Romancing SaGa 3 | SNES 1995 | 256x224 | C: command windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/5545-romancing-saga-3) |
| 65 | 65_dq5.png | Dragon Quest V | SNES 1992 | 256x239 | C: windows | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/3390-dragon-quest-v-tenkuu-no-hanayome) |
| 66 | 66_live_a_live.png | Live A Live | SNES 1994 | 256x224 | C: name plate | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/9576-live-a-live) |
| 67 | 67_octopath.png | Octopath Traveler | Switch/PC 2018 | 1920x1080 (JPEG source) | D: frameless side column, right | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/116409-octopath-traveler) |
| 68 | 68_triangle.png | Triangle Strategy | Switch/PC 2022 | 1920x1080 (JPEG source) | A+E: unit card bottom-left + turn strip | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/165403-triangle-strategy) |
| 69 | 69_unicorn.png | Unicorn Overlord | Switch/PS5 2024 | 2100x1181 | B: mirrored bottom | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/392309-unicorn-overlord) |
| 70 | 70_sea_of_stars.png | Sea of Stars | Switch/PC 2023 | 3840x2160 | D: stacked plates, bottom-left | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/371232-sea-of-stars) |
| 71 | 71_chained.png | Chained Echoes | Switch/PC 2022 | 3840x2160 (JPEG source) | D: stacked rows, bottom-right | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/167696-chained-echoes) |
| 72 | 72_fae.png | Fae Tactics | Switch/PC 2020 | 1920x1080 (JPEG source) | C: top-right card | [LaunchBox](https://gamesdb.launchbox-app.com/games/details/124301-fae-tactics) |

## Sources

- LaunchBox Games Database, game pages linked per row above:
  `gamesdb.launchbox-app.com/games/details/...`. The full-size image name is
  in each page's data (`fullGameImageFileName`) and is served from
  `images.launchbox-app.com`.
- TheGamesDB, Brigandine Abyss: `thegamesdb.net/game.php?id=143179`.
- Wikipedia, Final Fantasy Tactics article image `BattleGrid.jpg`.
