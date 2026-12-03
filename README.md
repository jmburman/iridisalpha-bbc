# Iridis Alpha for the BBC Master 128

A work-in-progress port of Jeff Minter's Iridis Alpha (Commodore 64, 1986) to the BBC Master 128.

This is a private, non-commercial hobby project. Iridis Alpha is Jeff Minter's copyright. The C64 source in `c64/` is
the reverse-engineered, commented disassembly by mwenge from https://github.com/mwenge/iridisalpha, included
unchanged as the reference for the port.

## Layout

- `c64/` the original C64 source and docs (reference only, not built here)
- `bbc/src/` BBC Master source, BeebAsm syntax
- `build/` output (`iridis.ssd`), not committed

## Building

Needs [BeebAsm](https://github.com/stardot/beebasm) on your PATH (or `make BEEBASM=/path/to/beebasm`).

    make

This writes `build/iridis.ssd`. In BeebEm, choose the Master 128 model, load the disc into drive 0 and press
SHIFT+BREAK (or let BeebEm autoboot it). The title picture shows while the game loads; press RETURN on the title
screen to play.

Keys: Z and X move left and right, `:` or `,` (or `@`) up, `/` down, RETURN fires (hold it over land to land).

## Status

1. Repo and build setup: done.
2. Feasibility study: done, verdict go. See `docs/feasibility-report.md`.
3. Vertical slice: done. See `docs/step3-slice.md`.
4. Full port, in steps: planet 1 is playable from title screen to game over, with the panel, sound, lives and attract
   mode. Warping to the other planets is not done yet. See `docs/step4-progress.md` and `docs/steps5-9.md`.

## Credits and licence notes

- Iridis Alpha is by Jeff Minter (Llamasoft), 1986. The game's code, graphics and music are his work.
- The `c64/` directory is the reverse-engineered source by mwenge (https://github.com/mwenge/iridisalpha), unchanged. Its header says the code derives from a binary that Jeff Minter released into the public domain in 2019, that the original code remains Jeff Minter's copyright, and that the disassembler disclaims copyright in the act of disassembling.
- The BBC code in `bbc/` and the tools in `tools/` are the port. It reads the C64 source for its data (sprites, charsets, planets, waves, sound, title).
- The loading screen art is made from the 1986 box art, with the logo from the game's own title screen. The box art's copyright is not covered by the notes above (it is Llamasoft/Hewson's, signed "Steiner"). Replace it if this port is distributed more widely.
- Port by Claude (Anthropic), with minor guidance from Jools.
