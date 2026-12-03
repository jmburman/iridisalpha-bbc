# Roadmap (set by Jools, 2026-12-03)

In order:

1. Planets 2 to 5 with warping (needs a load-at-warp design from disc, or smaller sprites).
2. High score table.
3. Hard mode (includes landscape deaths, which are hard-mode only on the C64).

Also wanted:

- DONE (step15a): M turns music on/off, S turns sound effects on/off (title and game).
- DONE (step15c): cheat keys, each separate: L infinite Gilbies, P infinite energy (no depletion/overload deaths), N skips a level while either is on. A red L or P in the panel shows it is on.
- Title caterpillar: use the ground Gilby (with legs), not the spacecraft, with a different colour per segment. Needs per-segment colour sprites or plane swaps, and the title palette allows only logical colours 1-3 in the lower half.
- Still missing from the earlier list: bonus phase, pause modes, easy/hard select, Q quit.

Enhancements go behind the E key (original/enhanced) so the default stays faithful.

## Plan for planets 2-5 and warping

Planet pictures already work: tools/make_planet.py N makes planetN.bin (6 KB, bank 7). The rest:

A. Per-planet build. make_sprites.py and extract_waves.py take a planet number; each planet gets its own SPRITES/WAVES-data files from that planet's level roots (planetNLevelMData), so only the enemies that planet uses are in memory. *SRLOAD at warp swaps them.
B. A debug start (cheat mode key or build option) that begins on planet N, so each planet can be tested alone in jsbeeb.
C. The warp itself: warp gate hit sets the planet for warp (C64 lines 1937-1970), PerformPlanetWarp (2821-3020) with its sound and WriteInitialWarpStateToScreen, DrawLevelEntryAndWarpGilbyAnimation (4171). Disc loads happen behind a warp screen.
D. Memory: bank 4 GAME is full, so any new C64 code goes in HAZEL or a per-planet overlay.

DONE (step15d): three teletext instruction pages (game, controls, cheats and progress) before the loading screen, SPACE to continue. tools/make_instructions.py writes build/instr.asm (the INSTR program, run first from !BOOT). Edit the PAGES list there when keys or features change.
