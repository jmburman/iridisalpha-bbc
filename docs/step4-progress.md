# Step 4 progress: frame time and the first attack wave

Status 2026-12-02. Disc: `iridis-step4b.ssd`.

## Frame time

Measured in jsbeeb with `tools/profile.mjs` (a scripted run: flying fast both ways, diving over the planet, firing, landing, walking).

| | slice7 | step4a | step4b (with the wave) |
|---|---|---|---|
| Sprites | 8 | 8 | 14 slots (2 Gilbies, 4 bullets, 8 ships) |
| Worst frame | 21.8ms | 15.2ms | 19.1ms |
| Average frame | 16.7ms | 11.5ms | 11.9ms |
| Dropped frames | 21 in 1,500 | 0 | 0 in 3,000 |

What changed:

- Sprite routines save exactly the bytes they change, and each has a compiled restore routine. Sprites can now cross the planets and the stars.
- Band line tables are filled by unrolled routines, and only when a buffer's scroll offsets change.
- The keyboard is read through the System VIA, and the MOS 100Hz timer and keyboard interrupts are off. That alone saved about 2ms a frame. Side effect: MOS sound and TIME no longer run; sound will drive the chip directly.
- Scrolled columns skip their twin copy unless it can be on screen, and a buffer catches up at most 3 columns a frame.
- Gilby only has even-pixel sprite routines (he never moves sideways on screen), and `*SRLOAD ... Q` cut boot from 31s to about 12s.

## The attack wave

`bbc/src/waves.asm` is the C64 wave interpreter (ACONT) and the code that moves, animates and collides the ships and Gilby's bullets, converted line for line from `c64/src/iridisalpha.asm` with the same labels and data layout. The wave records come from the C64 game itself: `tools/extract_waves.py` reads the 64tass build of the C64 source (byte-identical to the original) and writes `bbc/src/wave_data.asm` with the records reachable from planet 1 level 1.

Ported: spawning ships into dead slots, movement patterns and frame rates, animation, the switch between the two saucer stages, Gilby's bullets (ground and air), bullet hits (the ship becomes spinning rings), ships hitting Gilby (Gilby bounces back and the ship explodes).

Stubbed for now: sound, score, energy and the control panel, warping between planets, level progression, Gilby dying.

Ships each get their C64 colour: logical colours 8-15 are set to the steady colours, and every (sprite, colour) pair the wave data can show has its own compiled image.

## Known limits

- Sprites that are partly off the top or the sides of the screen are not drawn, so they pop in and out at the edges.
- Frame headroom is about 0.9ms in the worst case, so the panel and sound will need more savings.

## Sprite memory: the next big design question

Compiled sprites are fast, but they are big: about 800 bytes per image per pixel shift, counting the restore routine. Planet 1 level 1 already fills sideways RAM banks 5, 6 and 7 and the top of bank 4 (Gilby's 19 frames take about 26KB of that).

Counting what the C64 wave data can show, by following every record from each planet's 20 levels:

| Planet | Wave records | Distinct ship sprites | (sprite, colour) pairs |
|---|---|---|---|
| 1 | 60 | 76 | 152 |
| 2 | 48 | 71 | 140 |
| 3 | 70 | 87 | 176 |
| 4 | 51 | 56 | 117 |
| 5 | 53 | 60 | 98 |

At today's sizes planet 1 alone would need about 250KB of compiled sprites, so the full game can't keep every ship in memory the way the C64 does. Options, roughly in the order I'd try them:

1. Apply the ship's colour at draw time (a zero-page colour byte ORed in) instead of compiling one image per colour. Halves the count, costs about 0.2ms a frame.
2. Load each level's ship sprites from disc into one sideways RAM bank when the level starts, behind the C64's level entry sequence. A level uses a handful of sprites, so this fits.
3. If that's still too slow or too big, fall back to pre-shifted bitmaps with a generic plotter for the ships, which is smaller but roughly twice as slow per byte.

## Step 4c: levels 1 to 3 and the dormant lower planet

Jools chose to start the lower planet dormant, as the C64 does. Build: `iridis-step4c.ssd`.

What it does now:

- The game starts with only the upper planet live. The lower half shows the C64's inactive picture (a strip of surface, the warp gate and "WARP GATE  GILBY  CORE  NOT-CORE"), doesn't scroll, and has no ships or lower Gilby. Gilby's top speed is $0C, half the normal $18, as on the C64.
- Level progression is the C64's code (UpdateTopPlanetProgressData, UpdateLevelData, CheckProgressInPlanet, ported line for line). Each level ends when its quota of ships (byte 38 of the level record) is shot. When planet 1 reaches level 3 complete, the lower planet wakes: both buffers redraw their lower band, its ships and Gilby appear, and Gilby gets full speed.
- `wave_data.asm` now holds planet 1 levels 1, 2 and 3 (9 records). Levels 4 to 20 repeat level 3 until more sprites fit.
- Level 2's bouncing rings are sprite values $3B-$3D, which the C64 swaps in from `enemy_sprites.asm` at $0840. `tools/make_sprites.py` now reads them from there.

Sprite memory changes:

- Option 1 from the list below is done: each ship sprite has one image, and its own colour is ORed in at draw time from three zero-page bytes. Cost is about 20 cycles per sprite.
- Gilby's landing and take-off frames call a small `sp_line` helper for each line instead of inlining it. That saves about 6KB and costs about 0.25ms per Gilby, only while he's near the ground.
- Odd-pixel copies are added per animation, level by level, while there is room. Ones without room draw at the even pixel to their left. Today that means level 1's explosions, level 2's rings and level 3's lickers move in 2-pixel steps. Everything else in level 1 keeps both copies.
- Save areas for the ships now spill into &0C00-&0DFF, &0F00-&0FFF and &1000-&11FF (all unused once the game is loaded), so a ship can save up to 94 bytes.

Frame time (jsbeeb, 3,000 frames, firing run):

| Phase of the game | Worst frame | Average | Frames over 20ms |
|---|---|---|---|
| Lower planet dormant (levels 1-3) | 11.6ms | 7.3ms | 0 |
| After it wakes, level 3 lickers above, saucers below | 22.7ms | 13.1ms | 44 of 2,953 (1.5%) |

Plus two frames of about 57ms at the moment the lower planet wakes, one per buffer, while each redraws its whole lower band. The C64 flashes the screen there anyway.

The 1.5% is new: level 3's lickers are the biggest ships so far (about 55 bytes each), and with both halves full the draw and erase phases reach 9.6ms and 6.1ms. Those frames show one vsync late, so the game slows a little while they last. It needs fixing before more levels go in.

Testing hooks: `tools/profile.mjs` takes `POKE="frame:label=value;..."` and `PEEK="label,..."` so a test can jump ahead (for example, set `currentLevelInTopPlanets` to 2 to reach the wake-up quickly), and it now prints the slowest frames and the 99th percentile.

## Step 4d: sharp text with a MODE 1 bottom

Jools found the squeezed MODE 2 text hard to read and chose MODE 1 for the bottom rows. Build: `iridis-step4d.ssd`.

- The User VIA's second timer (T2) is started as the bottom section begins. When it fires, the interrupt writes a four-colour palette (black, red, yellow, white) and switches the video ULA to MODE 1. A second T2 interrupt after the display ends puts MODE 2 and its palette back. CRTC settings are the same for both modes, so only the ULA changes.
- While the lower planet is dormant, MODE 1 starts at the text row (row 18). Once it wakes, its ships fly in rows 16-21, so MODE 1 starts at the panel (row 22).
- The palette is written before the mode switch. On a blank line MODE 2 only shows palette entry 0 (black in both modes), but MODE 1 would show stale entries as coloured dots.
- The text uses the C64's own 8-pixel characters, and the placeholder panel bars are MODE 1 bytes. The panel will use the same section when it's ported.
- The interrupts land a few lines after the timer is due, so the switch is timed to start about six lines early. Line 0 of each placeholder bar is left black in case it still lands late.
- Main RAM was full, so the star plotter moved to bank 4 as a loop (it only runs when a buffer is built).

Frame time is unchanged within noise: worst 10.4ms while dormant, and 99th percentile 20.6ms after the wake (it was 20.4ms).
