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
SHIFT+BREAK (or let BeebEm autoboot it).

## Status

1. Repo and build setup: test screen only.
2. Feasibility study: not started.
3. Vertical slice: not started.
4. Full port: not started.
