# Feasibility notes: C64 hardware used by Iridis Alpha, and Master 128 equivalents

Working notes for step 2. Line numbers refer to `c64/src/iridisalpha.asm`.

## How the C64 game screen works

- Text/character mode, multicolour characters (4 fat pixels x 8 lines each), 40x25 characters.
- Upper planet surface: character rows 7-10. Lower planet: rows 12-15, a mirror image drawn from the
  same texture pointers with the column order reversed (`DrawPlanetSurfaces`, line 6934).
- Each planet is redrawn from 4 texture layers whenever it moves by a whole character; fine movement in
  between uses the VIC fine-scroll register `$D016`. The two planets scroll in opposite directions, so the
  raster interrupt changes `$D016` part-way down the screen (`AnimateStarFieldAndScrollPlanets`, line 6179).
- Control panel / status area: rows 19-24.
- Raster interrupt chain at lines $5C, $66 ... $B4 (`nextRasterPositionArray`, line 6325): 15 interrupts
  per frame. Each repositions sprite 7 to draw the parallax starfield (one star per band) and the
  mid-screen interrupt switches scroll and sprite positions from the upper planet to the lower one.
- Main game logic runs once per frame inside the raster interrupt (`PerformMainGameUpdate`, line 6144),
  so the C64 game runs at 50 updates per second (PAL).

## Hardware dependencies

| C64 feature | How the game uses it | References | Master 128 option |
|---|---|---|---|
| 8 hardware sprites, multicolour, 12x21 | Gilby + 6 attack ships per planet, multiplexed between upper and lower planet = ~14 ships + 2 gilbies + bullets | `$D000-$D02E`, `DrawUpperPlanetAttackShips` (5913), `DrawLowerPlanetAttackShips` (5950) | Software sprites, masked plot + erase. Cost measured by BENCH. |
| Sprite 7 multiplexed 15x | Parallax starfield, one moving dot per band | 6179-6230 | Plot/erase single pixels. Cheap. |
| Raster interrupts (`$D012`) | 15 per frame for stars and the mid-screen split | 6085-6330 | User VIA timer 1 interrupts timed from vsync. Same idea, different clock. |
| Fine scroll `$D016` per screen region | Upper and lower planet scroll opposite ways | 6216, 6247 | (a) software redraw of the planet bands, or (b) CRTC start-address scrolling with a split screen ("vertical rupture") so each band has its own start address. (b) is much faster but harder. |
| Multicolour characters | Planet surfaces, panel, text | `charset.asm`, `planet_textures.asm` | MODE 2 is 160 pixels wide with 2:1 pixels, exactly the C64 multicolour resolution. Each C64 character becomes 2 bytes x 8 lines. |
| Colour: 16 colours, per-planet background colours `$D022/$D023` changed every frame | Planet colour schemes, flashing | 6145-6150, 6276-6281 | MODE 2 gives 8 steady colours (16 logical, 8 are flashing). Map C64 colours to nearest; palette can be reprogrammed mid-screen with timer interrupts if needed. Orange, brown, pink and the greys have no direct match. |
| Sprite-background collision `$D01F` | Gilby hits landscape (hard mode) and warp gates | 6152, 6405 | Software check against the planet texture at Gilby's position. |
| SID (3 voices, ADSR, pulse/saw/noise, filter) | Sound effects + title music | `$D400-$D418`, ~150 references | SN76489: 3 square + 1 noise, no hardware envelopes. Effects need re-authoring by ear with software envelopes. Least faithful part of a port. |
| CIA1 `$DC00` joystick | Movement and fire | 10 references | Keyboard (and the Master's analogue port for a joystick). |
| KERNAL IRQ, keyboard scan | Pause, F1 for Made in France, etc. | `$0314`, `ReEnterInterrupt` | MOS IRQ and keyboard; F-keys map to f0-f9. |

## Memory

- C64 main program uncompressed is about 51 KB (`c64/bin/ia-bench.prg` is 50,934 bytes), plus bonus phase
  graphics at `$E000` and enemy sprites at `$E830`. Of this, large parts are data: charset 182 KB of source,
  level data 800 KB of source (both mostly comments).
- Master 128: 32 KB main RAM, 20 KB shadow RAM, 4 KB ANDY (`&8000-&8FFF`), 8 KB HAZEL (`&C000-&DFFF`, used
  by the filing system), 64 KB sideways RAM in banks 4-7.
- Plan: MODE 2 screen double-buffered in main + shadow RAM (`&3000-&7FFF` each), code in `&0E00-&2FFF`,
  ANDY and HAZEL, and data (charset, sprites, level data, sound) in sideways RAM banks. Tight for code but
  workable; a 200-line screen (16,000 bytes) frees another 4 KB in each buffer.

## Rough cost estimates (2 MHz 65C02, 40,000 cycles per 50 Hz frame)

- Masked sprite 12x21, generic routine: about 3,300 cycles to draw and 1,500 to erase, so ~2.4 ms per
  sprite. 16 sprites ~39 ms.
- Software redraw of both planet bands (320 characters x 16 bytes): about 80,000 cycles, ~40 ms.
- Hardware scrolling a band only needs one new character column per step: 4 characters x 16 bytes per band,
  well under 1 ms.

These are to be checked against the BENCH results.

## BENCH results (BeebEm, Master 128, 2026-12-02)

| Test | Measured | Estimate |
|---|---|---|
| 8 sprites draw + erase | 22.0 ms | ~19.6 ms |
| 16 sprites draw + erase | 44.0 ms | ~39 ms |
| Software redraw of both planet bands | 43.2 ms | ~40 ms |

Software sprites + software planet redraw = ~87 ms per frame, about 11 fps. Not good enough.
Next: test CRTC split-screen ("vertical rupture") hardware scrolling for the planet bands, and faster
(unrolled/compiled) sprite routines.

## Split-screen hardware scrolling test (SCROLL)

`bbc/src/scroll.asm` splits the picture into five CRTC frames (TOP sky, UPPER planet, MID gap, LOWER planet,
BOTTOM panel + blanking), reprogramming R4/R6/R7/R12/R13 from User VIA timer 1 interrupts started at each
vsync. Both planet bands scroll by hardware in opposite directions, one byte column (2 MODE 2 pixels) per
frame, at 50 fps. Per frame the CPU only draws one 32-byte column per band. Each band has 2,240 bytes of
slack memory; after 280 steps it jumps back and redraws the band once (~2,560 bytes).

Result in jsbeeb (Master 128, MOS 3.20): stable picture, bands move in opposite directions, static areas
untouched, clean across band resets (checked at frames 200, 220, 330, 345, 1200).
See `docs/images/scroll-test-jsbeeb.png`.

### Fix for the flashing panel (scroll2)

BeebEm showed the panel flashing off. jsbeeb reproduced it on about 1 frame in 80: the BOTTOM section
lost its settings. Cause: the timer chain restarted from the vsync interrupt every frame, and when the MOS
was busy the vsync IRQ was late, so the 1-row MID section's R4 write missed its window.

Changes in `scroll.asm`:

- Timer 1 is started once, by polling vsync with interrupts off, then runs free in continuous mode with
  intervals that add up to exactly one 19,968us frame. It stays locked to the CRTC (checked over 3,000
  frames in jsbeeb: every interrupt lands on scanline 3 of row 0 of its section).
- Interlace is turned off (R8=0) so every frame is exactly 312 lines.
- MID is now 2 rows (TOP 6 rows), so every section gives its interrupt at least 1,024us to land in.
- Rule learned: each section's R4/R6/R7 must be written during that section, before the last scanline
  of its last row; the next section's start address must be written before that section begins.
