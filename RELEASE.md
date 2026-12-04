# Iridis Alpha for the BBC Master 128: release notes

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
