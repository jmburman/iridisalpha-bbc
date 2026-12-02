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
