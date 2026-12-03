\ The high score table and its hooks (bank 4, included by warp.asm).
\ The table is the C64's (hiScoreTablePtr, C64 lines 9076-9115): 20 entries
\ of 7 score digits and a 4 letter name, best first. It stays in sideways
\ RAM for as long as the game is on. The screen itself (names, drawing the
\ table) is the HISCORE overlay (hiscore.asm), loaded to &0400 when needed.

HS_OVER = &0400                 \ the overlay's entry points
HS_SHOW = &0403
OSRDCH = &FFE0

.hs_table
    EQUS "0068000YAK "
    EQUS "0065535RATT"
    EQUS "0049152WULF"
    EQUS "0032768INCA"
    EQUS "0030000MAT "
    EQUS "0025000PSY "
    EQUS "0020000TAK "
    EQUS "0016384GOAT"
    EQUS "0010000PINK"
    EQUS "0009000FLYD"
    EQUS "0008192LED "
    EQUS "0007000ZEP "
    EQUS "0006000MACH"
    EQUS "0005000SCUM"
    EQUS "0004096TREV"
    EQUS "0003000MARK"
    EQUS "0002000MAH "
    EQUS "0001000INTI"
    EQUS "0000900GIJO"
    EQUS "0000800LAMA"

\ After GAME OVER: enter a name if the score is good enough, then the title
.hs_game_over
    JSR hs_load
    JSR HS_OVER
    JMP flow_start

\ Between the title and the attract mode: show the table
.hs_attract
    JSR hs_load
    JSR HS_SHOW
    JMP flow_attract

.hs_load
    JSR text_mode
    LDX #LO(hs_cmd) : LDY #HI(hs_cmd)
    JMP OSCLI
.hs_cmd EQUS "LOAD HISCORE 400", 13
