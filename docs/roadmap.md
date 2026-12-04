# Roadmap (set by Jools, 2026-12-03)

In order:

1. Planets 2 to 5 with warping (needs a load-at-warp design from disc, or smaller sprites).
2. High score table.
3. Hard mode (includes landscape deaths, which are hard-mode only on the C64).

Also wanted:

- DONE (step15a): M turns music on/off, S turns sound effects on/off (title and game).
- DONE (step15c): cheat keys, each separate: L infinite Gilbies, P infinite energy (no depletion/overload deaths), N skips a level while either is on. A red L or P in the panel shows it is on.
- Title caterpillar (step19d): alternate segments use logical colours 1 and 2, which cycle the rainbow half a turn apart (the stars share logical 2). Logical 3 is the white text, so only two colours fit. Original idea: use the ground Gilby (with legs), not the spacecraft, with a different colour per segment. Needs per-segment colour sprites or plane swaps, and the title palette allows only logical colours 1-3 in the lower half.
- Still missing from the earlier list: bonus phase, C64 pause mini games. Done since: F1 pause (18a), high scores saved to disc as HSCORES (18b).

Enhancements go behind the E key (original/enhanced) so the default stays faithful.

## Plan for planets 2-5 and warping

Planet pictures already work: tools/make_planet.py N makes planetN.bin (6 KB, bank 7). The rest:

A. Per-planet build. make_sprites.py and extract_waves.py take a planet number; each planet gets its own SPRITES/WAVES-data files from that planet's level roots (planetNLevelMData), so only the enemies that planet uses are in memory. *SRLOAD at warp swaps them.
B. A debug start (cheat mode key or build option) that begins on planet N, so each planet can be tested alone in jsbeeb.
C. The warp itself: warp gate hit sets the planet for warp (C64 lines 1937-1970), PerformPlanetWarp (2821-3020) with its sound and WriteInitialWarpStateToScreen, DrawLevelEntryAndWarpGilbyAnimation (4171). Disc loads happen behind a warp screen.
D. Memory: bank 4 GAME is full, so any new C64 code goes in HAZEL or a per-planet overlay.

DONE (step15d): three teletext instruction pages (game, controls, cheats and progress) before the loading screen, SPACE to continue. tools/make_instructions.py writes build/instr.asm (the INSTR program, run first from !BOOT). Edit the PAGES list there when keys or features change.

### Findings for planets 2-5 (measured 2026-12-03)

- tools/extract_waves.py works for every planet (roots planetNLevel1Data..20, planet 5 has fewer levels). Records: planet 1 60, planet 2 48, planet 3 70, planet 4 51, planet 5 50 (40 bytes each). The current WAVES file is 8.5 KB, so a per-planet WAVES swap needs a slot sized for planet 3.
- tools/make_sprites.py with each planet's wave file fits easily: planet 1 fills banks 5, 6 and 7 (about 43 KB); planets 2-5 need about 26 KB each (banks 5 and part of 6).
- The disc is the problem: 122 KB of 200 KB used now. Each extra planet adds about 35 KB (sprites 26, planet picture 6, waves 3). Four planets = about 140 KB. Removing BENCH and SCROLL saves 7 KB, not enough.
- Plan: a double-sided disc image (.dsd, 400 KB). Side 1 as now; side 2 holds planets 2-5 (`*SRLOAD :2.NAME`). Two BeebAsm runs (disc.asm, disc2.asm) and a small script that interleaves the tracks into one .dsd. Needs a check that BeebEm and jsbeeb load it as a Master DSD.

### Where the per-planet wave data lives (design, 2026-12-03)

- Side 2 and `*SRLOAD :2.` work (step16a.dsd, tools/make_dsd.py, bbc/src/disc2.asm).
- WAVES (bank 4) holds both the wave interpreter code and planet 1's 60 records (2.4 KB), and has no room for a bigger planet (planet 3 has 70 records). Bank 4 is full, so the records move out: a WAVEDATA file per planet, assembled at one fixed address in HAZEL (4.6 KB there, about 3.6 KB free), laid out as `levelDataPerPlanet` (40 bytes), then `attackWaveData`, then the records. The interpreter only names levelDataPerPlanet, attackWaveData and the planet1Level1Data/2ndStage tables (waves.asm 44, 814-828), so those become equates into the fixed layout.
- A warp loads the planet's WAVEDATA to a scratch buffer (&3000, free while the warp screen is up), pages HAZEL in and copies it. The planet picture goes straight to bank 7 and the sprites to the banks as now. random_page (256 bytes, shared by all planets) stays in bank 4.
- Check first: planet1Level1Data2ndStage/planet1Level1Data tables (C64 lines 1397-1411) are probably planet-specific in the original; read what they are for before moving them.

### Open design question (2026-12-03)

In the C64 the top and bottom planets can be on different planets at once (separate topPlanetPointerIndex / bottomPlanetPointerIndex, separate warp gates). Our memory holds one planet's pictures, waves and sprites. Decided by Jools (2026-12-03): both planets warp together now (they always show the same planet); independent planets later if memory allows.

### Progress on per-planet data (2026-12-03)

- tools/make_wavedata.py N writes planet N's records in the fixed layout (levels table, attackWaveData, 2ndStage, first level, the rest). Sizes: planet 1 2440 bytes, planet 2 1960, planet 3 2840, planet 4 2080, planet 5 2160. Slot in HAZEL: 2880 bytes (2935 spare), so planet 3 just fits.
- Next: bbc/src/wavedata.asm wrapper, waves.asm equates for the fixed addresses and a WAVE1 load at boot, then the warp overlay. Bank 4 has no spare bytes, so the warp code is an overlay (like TITLEX) with a tiny hook.

### Planets 2-5 loading (2026-12-03, step 16c)

- Wave records for planet N: bbc/src/wavedata_N.asm (tools/make_wavedata.py), planet 1's built into HAZEL at WAVEDATA_ORG (also saved as WAVE1); WAVE2-5 on side 2.
- Sprites per planet: tools/make_sprites.py --planet N --entries 176 (all tables the same size so game code is unchanged). Side 2 files SPnT (table, bank 4 &9800), SPnA/B/C (banks 5, 6, 7). Planet 3 is nearly full and drops odd-x copies for 19 images.
- Side 2 is assembled alone: tools/make_syms.py takes the addresses of gdraw/grest etc. from the main listing.
- bbc/src/warp.asm (bank 4): flow_warp_to stops the split, shows the text screen, runs the planet's OSCLI loads (tools/make_warp.py), *LOAD SLICE again (SRLOAD trashes main RAM from &1900), loads WAVEn to &0E00 (not &0D00, the NMI space), copies it into the HAZEL slot, sets the palette entries for the planet, then flow_life (or flow_new_game / flow_attract when a game starts while another planet is loaded: waves_init checks warp_n).
- Cheat W (hazel.asm) calls it for the next planet. Real warp gates (Gilby flying into a gate) are still to do, and so is independent top/bottom planets.
- Lesson: SRLOAD clobbers main RAM from PAGE; staging buffers must avoid &0D00-&0DFF while the filing system owns the NMI space.

### Independent top/bottom planets: verdict (2026-12-03)

Not feasible in the current memory layout. Two different planets at once would need both planets' sprite sets resident (planet 1 alone fills banks 5-7, about 43 KB; planets 2-5 about 26 KB each, with only the player, bullets and Gilby shared), two planet pictures (6 KB each, bank 7), and two wave record slots (HAZEL has 9 bytes free and one slot is 2840). Warping the halves independently would also mean reloading sprites mid-level. Left as "both halves always show the same planet".

### Bonus phase (c64/src/bonusphase.asm, 3097 lines)

A separate vertically scrolling game, so it can be an overlay loaded from disc over the main game's memory (like warp), which is how it can fit. Next: read how the C64 enters and leaves it and what it needs from the main game.


## Bonus phase (step 19b)
Done: scrolling map, Gilby recoil steering, faces panel, wall/tile reactions, finish tile, timer,
iBall enemy (head plus three followers on a 64-step trail), iBall collisions costing a face,
Gilby's bullets stunning the iBall, sorry and bounty screens with counting, extra Gilby (cap 3),
real trigger when bonusPhaseEarned is set (hazel pause_check), sound blips on the SN76489.
Known rough edges: sprites flicker a little when the frame takes longer than 20 ms (no double
buffer); bullet colours do not cycle; iBall wraps/clips (hidden) at the screen edges; C64 border
effects and the '%' decoration on the end screens are left out.
Return path note: the bonus program trashes main RAM, so flow_bonus saves the MOS IRQ1V in
bonus_irq and flow_bonus_done puts it back in split_old_irq1v before split_stop.

## Bonus phase renderer (step19c, 2026-12-04)

Double-buffered (main/shadow RAM, flip at vsync), 25 fps cadence (at least two vsyncs per render), sprites drawn by patched unrolled code in character-row pieces with blank lines cropped (bp_l0/bp_l1), faces panel copied only when the window moves. Worst case (full-speed scroll) is about 18 fps: each scrolled row is drawn into both buffers (about 11K cycles each). Possible next steps: cell-level row copies, faster panel copy.

## Not ported: level-entry sequence (found 2026-12-04)

levelEntrySequenceActive is never set on the BBC, so the C64's roughly five-second level start (the planet drawn in gradually while six rainbow-coloured Gilbies fan out, DrawLevelEntryAndWarpGilbyAnimation) is missing. The same animation runs on warps.

## Level-start sequence (step 20, 2026-12-04)

bbc/src/entry.asm (bank 4 waves region). life_reset ends in entry_begin: sets levelEntrySequenceActive (the ported C64 code already skips waves, bullets and collisions while it is set), plays levelEntrySoundEffect (tools/make_sound.py writes it to build/sound_data2.asm) and the start flash. waves_frame calls entry_frame, 256 game frames: the planet's three palette colours (logical 1-3) return at random with rising probability, then the true colours come from warp.asm's planet_pal tables by warp_n. Not ported: the six rainbow Gilbies (need Gilby's images in six more sprite slots).
Also found: `make -B` broke because the titlex/titleg rule ran the generator twice (fixed with a dependency); a clean build now reproduces the shipped disc.
