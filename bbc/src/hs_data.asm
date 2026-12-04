\ The high score table and its hooks (bank 4, included by warp.asm).
\ The table is the C64's (hiScoreTablePtr, C64 lines 9076-9115): 20 entries
\ of 7 score digits and a 4 letter name, best first. It stays in sideways
\ RAM for as long as the game is on. The screen itself (names, drawing the
\ table) is the HISCORE overlay (hiscore.asm), loaded to &0400 when needed.

HS_OVER = &0400                 \ the overlay's entry points
HS_SHOW = &0403
OSRDCH = &FFE0

\ 0 easy, 1 hard (the title's SPACE key toggles it; hazel.asm reads it)
.difficulty EQUB 0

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
.hs_table_end
SAVE "HSCORES", hs_table, hs_table_end      \ the defaults, on the disc; later saves replace it
HS_BUF = &0900                              \ spare main RAM while no ship is drawn

\ The game uses the NMI space (&0D00) for ship save areas, so the filing
\ system's code there is gone. Tell it first that someone else has the
\ space (service call 11), then that it is free again (12): it puts its
\ code back. Called by split_stop, so every stop of play does it before
\ any disc access.
.nmi_fix
    LDA #&8F : LDX #&0B : LDY #&FF : JSR OSBYTE
    LDA #&8F : LDX #&0C : LDY #&FF : JMP OSBYTE

\ The title's SPACE key (titlex.asm): easy <-> hard, and the word shown at
\ the end of the last line (C64 line 20, column 36)
.title_diff
    LDA difficulty : EOR #1 : STA difficulty
.title_draw_diff
{
    LDX #20 : LDY #4 : JSR txt_pos      \ (txt_pos drops the carry for columns of 32 up)
    INC pp + 1 : INC pp + 1             \ plus 32 columns
    LDA difficulty : BNE hard
    LDA #LO(t_easy) : LDX #HI(t_easy) : BNE go
.hard
    LDA #LO(t_hard) : LDX #HI(t_hard)
.go
    LDY #4 : JMP txt_white
.t_easy EQUS "EASY"
.t_hard EQUS "UGH!"
}

\ The title's keys, called each frame by titlex.asm
.title_keys                           \ M: music on/off, S: sound effects on/off
{
    LDX #&9D : LDA #2 : JSR tog     \ SPACE: easy / hard
    LDX #&9A : LDA #0 : JSR tog
    LDX #&AE : LDA #1
.tog                            \ X = INKEY code, A = which (index into mutes)
    PHA : LDA #&81 : LDY #&FF : JSR OSBYTE
    PLA : TAX
    LDA edge,X : EOR #&FF : STA edge,X : TYA : AND edge,X : PHA
    TYA : STA edge,X : PLA
    BEQ no
    CPX #2 : BNE mute
    JMP title_diff
.mute
    LDA mutes,X : EOR #15 : STA mutes,X
.no RTS
.edge EQUB 0, 0, 0
}

\ After GAME OVER: enter a name if the score is good enough, save the
\ table to the disc, then the title
.hs_game_over
    JSR hs_quiet
    JSR hs_load
    JSR HS_OVER
    JSR hs_save
    JMP flow_start

\ the sound chip off (the title tune's last note would hold)
.hs_quiet
    LDX #3
.q  LDA q_tab,X : JSR sn_write
    DEX : BPL q
    RTS
.q_tab EQUB &9F, &BF, &DF, &FF

\ Between the title and the attract mode: show the table
.hs_attract
    JSR hs_quiet
    JSR hs_load
    JSR HS_SHOW
    JMP flow_attract

\ The first time: the table the disc holds (HSCORES) replaces the defaults
.hs_load
    JSR text_mode
    LDA hs_loaded : BNE hl_over
    LDA #1 : STA hs_loaded
    LDX #LO(hs_cmd_t) : LDY #HI(hs_cmd_t) : JSR hs_oscli
    LDY #0
.cp LDA HS_BUF,Y : STA hs_table,Y
    INY : CPY #hs_table_end - hs_table : BNE cp
.hl_over
    LDX #LO(hs_cmd) : LDY #HI(hs_cmd)
    JMP OSCLI

\ OSCLI, but a disc error (no HSCORES file, a write protected disc) is
\ ignored: BRKV points here meanwhile
.hs_oscli
{
    STX hs_xt : TSX : STX hs_sp
    LDA &0202 : STA hs_brk : LDA &0203 : STA hs_brk + 1
    LDA #LO(fail) : STA &0202 : LDA #HI(fail) : STA &0203
    LDX hs_xt
    JSR OSCLI
.fail
    LDA hs_brk : STA &0202 : LDA hs_brk + 1 : STA &0203
    LDX hs_sp : TXS
    CLI
    RTS
}

.hs_save
{
    LDY #0
.cp LDA hs_table,Y : STA HS_BUF,Y
    INY : CPY #hs_table_end - hs_table : BNE cp
    LDX #LO(hs_cmd_s) : LDY #HI(hs_cmd_s)
    JMP hs_oscli
}
.hs_loaded EQUB 0
.hs_sp EQUB 0
.hs_xt EQUB 0
.hs_brk EQUW 0
.hs_cmd EQUS "LOAD HISCORE 400", 13
.hs_cmd_t EQUS "LOAD HSCORES 900", 13
.hs_cmd_s EQUS "SAVE HSCORES 900 9DC", 13
ASSERT HS_BUF + hs_table_end - hs_table = &9DC
