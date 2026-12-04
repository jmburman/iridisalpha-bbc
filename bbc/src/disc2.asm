\ Side 2 of the disc: the other planets, loaded from disc at warp time.
\ Each planet has its picture (PLANETn, bank 7 from &8000), its wave
\ records (WAVEn, into the HAZEL slot) and its sprite set (SPnT: the
\ table for bank 4 at &9800; SPnA, SPnB, SPnC: routines for banks 5, 6, 7).
INCLUDE "bbc/src/macros.asm"
INCLUDE "build/sprite_defs.asm"
INCLUDE "build/syms.asm"
PUTFILE "build/planet2.bin", "PLANET2", &8000
PUTFILE "build/planet3.bin", "PLANET3", &8000
PUTFILE "build/planet4.bin", "PLANET4", &8000
PUTFILE "build/planet5.bin", "PLANET5", &8000

\ HAZEL_GEN depends on GEN_BLOCK (sprite_defs.asm)
HAZEL_GEN = &D900 - 5 * GEN_BLOCK
INCLUDE "bbc/src/wavedata.asm"

INCLUDE "build/side2_2.asm"
INCLUDE "build/side2_3.asm"
INCLUDE "build/side2_4.asm"
INCLUDE "build/side2_5.asm"
