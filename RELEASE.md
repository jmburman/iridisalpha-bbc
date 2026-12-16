# Iridis Alpha for the BBC Master 128: release notes

## Version 0.10 (2026-12-16)

### New

- The end-of-game bonus: once every planet half reaches level 20, eight Gilbies dance round "BONUS 10000" until SPACE,
  the bonus bounty goes up and all the planets start again from level 1 (C64 DisplayNewBonus). G (with L or P on) jumps
  straight to it.
- The scoring table now covers levels 21 to 30 as well.
- The first instruction page says how to switch between the upper and lower Gilby.

### Faster

Times measured in jsbeeb on a Master 128:

- Boot: about 45 seconds to 12. The loader *LOADs each sideways RAM file into main RAM and copies it across instead of
  using *SRLOAD.
- Warping to another planet: 34 to 43 seconds to 9 or 10, the same way.
- Loading the bonus phase: 16.6 seconds to 3.7.

### Fixed

- The bonus phase's screech and screen glitches (its screen mirror sat on the MOS sound workspace at &0800).
- The lower planet now wakes only from progress on planet 1, as on the C64 (CheckProgressInPlanet).
- The W cheat wakes the lower planet, and warping ahead with it no longer garbles the control panel's levels and planet
  icons.
- The Breakout intro screen no longer clips the laser line.

### Known gaps

Unchanged from 0.9 (below).

## Version 0.9 (2026-12-04)

First public release.

### Requirements

BBC Master 128 (or an emulator set to Master 128: BeebEm, b-em, jsbeeb). Double-sided disc image
(`iridis-alpha-bbc-v0.9.dsd`, 80 tracks, both sides). The disc must be writable for the high score table to be saved.
Boot with SHIFT+BREAK.

### Playable

- All five planets, with each planet's own waves, levels, sprites and colours. Warp by flying through a gate.
- Top and bottom planets, with the lower planet waking after planet 1 level 3 as on the C64.
- Easy and hard (SPACE on the title screen; hard makes the landscape fatal).
- Control panel, entropy, energy and scoring, sound effects and music, title screen with the caterpillar, attract mode.
- High scores, kept on disc.
- Bonus phase, including the extra Gilby, and the level-start sequence.
- Pause (F1), quit (Q), music and sound toggles (M, S), cheat keys (L, P, N, W, B, K).
- Enhanced mode (E): brighter panel, and iBall Breakout as the bonus phase.

### Known gaps

- Level start: the six rainbow Gilbies are missing and the planet builds up in colour stages rather than filling byte by byte.
- The C64's pause-mode mini-games are not included.
- Both halves of the screen always show the same planet.
- Small bonus phase details (bullet colour cycling, the % decorations, iBall clipping at the edges).
- Tested in BeebEm and jsbeeb only. Real-hardware reports please, especially on the split-screen scrolling and the control
  panel's MODE 1 / MODE 2 switching.
- Planet 2 to 5 colours were matched against a C64 emulator for some planets only. Corrections welcome.

### Licence

Iridis Alpha is Jeff Minter's copyright. The C64 source is mwenge's reverse-engineered disassembly of the binary Jeff
released into the public domain in 2019. The loading screen uses the 1986 box art, kept for this small release. This is a
non-commercial hobby port; please do not sell it.
