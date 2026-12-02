\ Top-level file: builds every program onto the one disc.
INCLUDE "bbc/src/macros.asm"
INCLUDE "bbc/src/main.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/bench.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/scroll.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/slice.asm"
INCLUDE "build/sprites.asm"
PUTFILE "build/planet1.bin", "PLANET1", &8000
PUTTEXT "build/boot.txt", "!BOOT", 0
