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
