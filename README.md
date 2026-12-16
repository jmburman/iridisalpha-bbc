# Iridis Alpha for the BBC Master 128

A port of Jeff Minter's Iridis Alpha (Commodore 64, 1986) to the BBC Master 128. Version 0.10.

This is a non-commercial hobby project. Iridis Alpha is Jeff Minter's copyright (see the licence notes below).

## Playing it

You need a BBC Master 128 (real, or BeebEm / b-em / jsbeeb set to Master 128), the double-sided disc image
`iridis-alpha-bbc-v0.10.dsd`, and a writable disc if you want the high scores saved. Boot the disc with SHIFT+BREAK.
Three teletext instruction pages come first (SPACE for the next), then the loading screen. Side 2 holds planets 2 to 5.

| Key | Action |
| --- | --- |
| Z / X | fly left / right |
| @ , : ; | up |
| / | down |
| RETURN | fire; hold it over land to land Gilby |
| SPACE (title) | easy / hard ("UGH!": hitting the landscape kills) |
| M / S | music / sound effects on / off |
| E | original / enhanced mode |
| F1 | pause |
| Q | quit the game |
| ESCAPE | back to the title |

Cheats, for trying things out (each separate, and a red L or P in the panel shows them on): L infinite Gilbies, P infinite
energy, N skip a level, W warp to the next planet, B play the bonus phase, K play Breakout, G finish the game (the
end-of-game bonus). N, W, B, K and G need L or P on.

Enhanced mode (E) keeps the faithful game and adds small extras: the control panel stays bright when Gilby flies high, and
an earned bonus phase is iBall Breakout (capsule power-ups: wide bat, thin bat, multi-ball, laser, gate, extra life) in
place of the scrolling bonus phase.

## What is in it

Everything in the C64 game except what is listed under "Not done": all five planets with their waves and levels,
warping through the gates, the lower planet that wakes after planet 1 level 3, the control panel, entropy, the sound
effects and music (on the SN76489), title screen and attract mode, easy and hard, high scores (saved to disc as
HSCORES), the bonus phase, the end-of-game bonus (eight Gilbies round "BONUS 10000" once every planet half reaches level
20, then all the planets start again), and the level-start sequence (about five seconds at each life, no enemies, the planet builds up in colour stages).

## Not done

- The six rainbow Gilbies of the level-start sequence (they need Gilby's images drawn as six more sprites, and there is no
  memory left for that). The planet draw-in is a colour-by-colour build-up rather than the C64's byte-by-byte fill.
- The C64's pause-mode mini-games (F1 just pauses).
- Different planets on the top and bottom halves at the same time. Both halves always show the same planet, because the
  memory cannot hold two planets' pictures, sprites and wave data. Hitting a warp gate warps both.
- A few bonus phase details: bullet colour cycling, the % decorations, iBall clipping at the screen edges.

## How it works, briefly

The screen is MODE 2 with the CRTC split into bands that scroll by hardware (vertical rupture, like the C64's $D016
splits), double-buffered with the Master's shadow RAM. The control panel is a MODE 1 and MODE 2 strip switched by timer
interrupts. Game code is the C64 code ported line for line, kept in sideways RAM bank 4 and in HAZEL (the Master's 8K of
filing system RAM, paged in during play). Sprites are compiled per image and shift. Planets 2 to 5 load from side 2 at the
warp. Files bound for sideways RAM are *LOADed into main RAM and copied across, which is much faster than *SRLOAD
(the boot went from about 45 seconds to 12 in jsbeeb). Details are in `docs/` (feasibility report, per-step write-ups, roadmap).

## Layout

- `c64/` the original C64 source (reference, and the source of the game's data)
- `bbc/src/` the BBC code, BeebAsm syntax
- `tools/` Python scripts that turn the C64 data into BBC data (sprites, planets, waves, sound, title, instruction pages)
- `assets/` loading screen art
- `docs/` notes and write-ups
- `build/` output, not committed

## Building

Needs [BeebAsm](https://github.com/stardot/beebasm) on your PATH (or `make BEEBASM=/path/to/beebasm`) and Python 3 with
Pillow.

    make

This writes `build/iridis.dsd`, the double-sided disc image. `make -B` rebuilds everything from the C64 source.

## Testing

Developed and tested in BeebEm (Master 128) and in jsbeeb. It has not yet been run on a real Master 128. The split-screen
timing is the thing most likely to differ on real hardware, so reports from real machines are very welcome.

## Credits and licence notes

- Iridis Alpha is by Jeff Minter (Llamasoft), 1986. The game's code, graphics and music are his work, and remain his
  copyright.
- The `c64/` directory is the reverse-engineered, commented source by mwenge (https://github.com/mwenge/iridisalpha). Its
  header says the code derives from a binary that Jeff Minter released into the public domain in 2019, that the original
  code remains Jeff Minter's copyright, and that the disassembler disclaims copyright in the act of disassembling.
- The BBC code in `bbc/` and the tools in `tools/` are the port. They read the C64 source for the game's data (sprites,
  charsets, planets, waves, sound, title). The port's own code is offered under the same terms as the original source:
  non-commercial, with credit to Jeff Minter.
- The loading screen art is made from the 1986 box art (Llamasoft/Hewson, signed "Steiner"), with the logo from the game's
  own title screen. It is kept for this small hobby release; remove or replace it if the port is distributed more widely.
- iBall Breakout and the Enhanced mode extras are new to the BBC port.
- Port by Claude (Anthropic), with guidance and testing by Jools the Obscure.
