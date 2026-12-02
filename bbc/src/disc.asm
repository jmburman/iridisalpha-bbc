\ Top-level file: builds every program onto the one disc.
INCLUDE "bbc/src/main.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/bench.asm"
PUTTEXT "bbc/boot.txt", "!BOOT", 0
