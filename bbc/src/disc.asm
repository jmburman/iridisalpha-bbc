\ Top-level file: builds every program onto the one disc.
INCLUDE "bbc/src/macros.asm"
INCLUDE "bbc/src/main.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/bench.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/scroll.asm"
PUTTEXT "bbc/boot.txt", "!BOOT", 0
