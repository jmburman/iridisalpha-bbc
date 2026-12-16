\ Top-level file: builds every program onto the one disc.
INCLUDE "bbc/src/macros.asm"
INCLUDE "build/instr.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/main.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/bench.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/scroll.asm"
CLEAR &1900, &3000
INCLUDE "bbc/src/slice.asm"
INCLUDE "build/sprites.asm"
CLEAR WAVES_ORG, SPRITE4_ORG
INCLUDE "bbc/src/waves.asm"
CLEAR &8000, &9800
INCLUDE "bbc/src/panel.asm"
INCLUDE "bbc/src/hazel.asm"
INCLUDE "bbc/src/titlex.asm"
INCLUDE "bbc/src/hiscore.asm"
INCLUDE "bbc/src/bonus.asm"
INCLUDE "bbc/src/breakout.asm"
PUTFILE "build/planet1.bin", "PLANET1", &8000
PUTFILE "build/loading.bin", "LOADING", &3000
PUTFILE "build/title2.bin", "TITLE2", &3000
CLEAR &0900, &0C00
INCLUDE "bbc/src/bload.asm"
PUTTEXT "build/boot_disc.txt", "!BOOT", 0
