\ iBall Breakout: the bonus game of the enhanced version (E mode). A separate
\ program loaded into sideways RAM bank 5 like the bonus phase (bonus.asm),
\ with the same way in and out: flow_bonus (warp.asm) loads it, and it ends in
\ flow_bonus_done. Clearing the first screen earns the extra Gilby.
\
\ MODE 2 (160 x 256, 16 colours); everything is drawn straight onto the one
\ screen with horizontal lines, the ball and bat erased and redrawn just
\ after each vsync.

CLEAR &8000, &C000
ORG &8000
GUARD &C000

{
TRAMP  = &0900
zsave  = &0B00
SCRN   = &3000
LIFEFLAG = &0BFD
OSWRCH = &FFEE
OSBYTE = &FFF4

p      = &70                    \ 2: screen address

KEY_LEFT  = &61                 \ Z
KEY_RIGHT = &42                 \ X
KEY_RET   = &49
KEY_SPACE = &62
KEY_ESC   = &70

BATY   = 236
BATW   = 24
TOPY   = 18                     \ the first line the ball can be on
BRICK_Y = 40
NCOLS  = 12
NROWS  = 8

.bk_start
    LDX #&1F
.sv1 LDA &70,X : STA zsave,X
    DEX : BPL sv1
    JSR bk_main
    LDX #&1F
.rs LDA zsave,X : STA &70,X
    DEX : BPL rs
    JMP bk_exit

.bk_exit
{
    LDX #tr_end - tr
.cp LDA tr,X : STA TRAMP,X
    DEX : BPL cp
    JMP TRAMP
.tr
    LDA #4 : STA &F4 : STA &FE30
    JMP flow_bonus_done
.tr_end
}

\ ---------------------------------------------------------------
.key_down
{
    SEI
    PHA
    LDA #3 : STA &FE40
    LDA #&7F : STA &FE43
    PLA : STA &FE4F
    LDA &FE4F
    LDX #&0B : STX &FE40
    CLI
    AND #&80
    RTS
}

.sn_write
{
    PHP : SEI
    LDY #&FF : STY &FE43
    STA &FE4F
    LDA #0 : STA &FE40
    NOP : NOP : NOP : NOP : NOP : NOP : NOP : NOP
    LDA #8 : STA &FE40
    PLP
    RTS
}

\ A = pitch (a bigger number is lower): a short note on voice 1
.note
{
    PHA
    LDA #&80 : JSR sn_write
    PLA : JSR sn_write
    LDA #&90 : JSR sn_write
    LDA #4 : STA note_t
    RTS
}
.note_t EQUB 0
.note_tick
{
    LDA note_t : BEQ out
    DEC note_t : BNE out
    LDA #&9F : JMP sn_write
.out RTS
}

\ ---------------------------------------------------------------
\ Lines: hl_x0..hl_x1 (pixels), hl_y, colour hl_c
\ ---------------------------------------------------------------
.hl_x0 EQUB 0
.hl_x1 EQUB 0
.hl_y  EQUB 0
.hl_c  EQUB 0
.hl_f  EQUB 0
.hl_m  EQUB 0
.hl_b0 EQUB 0
.hl_b1 EQUB 0
.hl_t  EQUB 0, 0
.bcnt  EQUB 0
.rowlo FOR r, 0, 31 : EQUB LO(SCRN + r * 640) : NEXT
.rowhi FOR r, 0, 31 : EQUB HI(SCRN + r * 640) : NEXT

.hline
{
    LDA hl_y : LSR A : LSR A : LSR A : TAX
    LDA hl_y : AND #7 : CLC : ADC rowlo,X : STA p
    LDA rowhi,X : ADC #0 : STA p + 1
    LDX hl_c : LDA fullb,X : STA hl_f
    LDA hl_x0 : LSR A : STA hl_b0
    LDA hl_x1 : LSR A : STA hl_b1
    \ p += b0 * 8
    LDA hl_b0 : STA hl_t : LDA #0 : STA hl_t + 1
    ASL hl_t : ROL hl_t + 1 : ASL hl_t : ROL hl_t + 1 : ASL hl_t : ROL hl_t + 1
    LDA p : CLC : ADC hl_t : STA p
    LDA p + 1 : ADC hl_t + 1 : STA p + 1
    \ the left end
    LDA hl_x0 : LSR A
    LDA #&FF : BCC l1
    LDA #&55
.l1 STA hl_m
    LDA hl_b0 : CMP hl_b1 : BNE two
    \ one byte: also cut the right end
    LDA hl_x1 : AND #1 : BNE one
    LDA hl_m : AND #&AA : STA hl_m
.one
    JMP apply
.two
    JSR apply
    JSR next
    LDX hl_b0 : INX
.mid
    CPX hl_b1 : BEQ lastb
    LDY #0 : LDA hl_f : STA (p),Y
    JSR next
    INX : BNE mid
.lastb
    LDA #&FF : STA hl_m
    LDA hl_x1 : AND #1 : BNE apply
    LDA #&AA : STA hl_m
\ fall through
.apply
    LDY #0
    LDA hl_m : EOR #&FF : AND (p),Y : STA hl_t
    LDA hl_f : AND hl_m : ORA hl_t : STA (p),Y
    RTS
.next
    LDA p : CLC : ADC #8 : STA p : BCC nn : INC p + 1
.nn RTS
}

\ ---------------------------------------------------------------
\ The game
\ ---------------------------------------------------------------
.bx_l EQUB 0
.bx_h EQUB 0
.by_l EQUB 0
.by_h EQUB 0
.vx_l EQUB 0
.vx_h EQUB 0
.vy_l EQUB 0
.vy_h EQUB 0
.batx EQUB 68
.batox EQUB 68
.bobx EQUB 0
.boby EQUB 0
.held EQUB 0
.launched EQUB 0
.lives EQUB 3
.level EQUB 1
.bricks EQUB 0
.score EQUB 0, 0, 0, 0, 0, 0     \ digits
.won1 EQUB 0
.opx EQUB 0
.opy EQUB 0
.brk SKIP NCOLS * NROWS
.bcols EQUB 1, 5, 3, 2, 6, 4, 5, 1
.bx0 FOR c, 0, NCOLS - 1 : EQUB 2 + c * 13 : NEXT
.r12 FOR r, 0, NROWS - 1 : EQUB r * NCOLS : NEXT
.vdu_mode EQUB 22, 2, 23, 1, 0, 0, 0, 0, 0, 0, 0, 0
.vdu_mode_end

.bk_main
{
    LDX #0
.v  LDA vdu_mode,X : JSR OSWRCH
    INX : CPX #vdu_mode_end - vdu_mode : BNE v
    JSR title
    LDA #0 : STA won1
    LDX #5 : LDA #&30
.sc STA score,X : DEX : BPL sc
    LDA #3 : STA lives
    LDA #1 : STA level
    LDA #1 : JSR set_w
.newlevel
    JSR setup
    JSR serve
.frame
    LDA #19 : JSR OSBYTE
    JSR draw_all
    LDA #KEY_ESC : JSR key_down : BNE quit
    JSR input
    JSR update_all
    JSR note_tick
    LDA exitf : BNE cleared
    LDA bricks : BEQ cleared
    LDA lives : BNE frame
    JSR game_over
    RTS
.quit
    JSR quiet
    RTS
.cleared
    JSR quiet
    LDA exitf : BEQ noexit
    LDA #30 : JSR add_score
.noexit
    LDA won1 : BNE nolife
    LDA #1 : STA won1 : STA LIFEFLAG
.nolife
    JSR fanfare
    INC level
    JMP newlevel
}

.quiet
    LDA #&9F : JSR sn_write
    LDA #&BF : JSR sn_write
    LDA #&DF : JSR sn_write
    LDA #&FF : JMP sn_write

\ ---------------------------------------------------------------
\ Text
\ ---------------------------------------------------------------
.at   \ X = column, Y = row, A = colour
{
    PHA
    LDA #31 : JSR OSWRCH : TXA : JSR OSWRCH : TYA : JSR OSWRCH
    LDA #17 : JSR OSWRCH : PLA : JMP OSWRCH
}

\ zero-ended string at X (lo) / Y (hi)
.print
{
    STX p : STY p + 1
    LDY #0
.l  LDA (p),Y : BEQ d
    JSR OSWRCH : INY : BNE l
.d  RTS
}

.t_title  EQUS "IBALL BREAKOUT", 0
.t_keys1  EQUS "Z / X  move bat", 0
.t_keys2  EQUS "RETURN  launch", 0
.t_keys3  EQUS "ESCAPE  give up", 0
.t_clear  EQUS "Clear screen 1 to", 0
.t_clear2 EQUS "win an extra Gilby", 0
.t_press  EQUS "Press RETURN", 0
.t_over   EQUS "GAME OVER", 0
.t_well   EQUS "WELL DONE!", 0

.t_cap  EQUS "CATCH CAPSULES", 0
.t_c1 EQUS "Green   wide bat", 0
.t_c2 EQUS "Red     thin bat", 0
.t_c3 EQUS "Cyan    multi-ball", 0
.t_c4 EQUS "Yellow  laser (RET)", 0     \ 19 characters: MODE 2 has 20 columns
.t_c5 EQUS "Magenta gate: exit", 0
.t_c6 EQUS "Flash   extra life", 0
.title
{
    LDX #3 : LDY #1 : LDA #3 : JSR at
    LDX #LO(t_title) : LDY #HI(t_title) : JSR print
    LDX #2 : LDY #3 : LDA #7 : JSR at
    LDX #LO(t_keys1) : LDY #HI(t_keys1) : JSR print
    LDX #2 : LDY #4 : LDA #7 : JSR at
    LDX #LO(t_keys2) : LDY #HI(t_keys2) : JSR print
    LDX #2 : LDY #5 : LDA #7 : JSR at
    LDX #LO(t_keys3) : LDY #HI(t_keys3) : JSR print
    LDX #3 : LDY #8 : LDA #7 : JSR at
    LDX #LO(t_cap) : LDY #HI(t_cap) : JSR print
    LDX #0 : LDY #10 : LDA #2 : JSR at
    LDX #LO(t_c1) : LDY #HI(t_c1) : JSR print
    LDX #0 : LDY #11 : LDA #1 : JSR at
    LDX #LO(t_c2) : LDY #HI(t_c2) : JSR print
    LDX #0 : LDY #12 : LDA #6 : JSR at
    LDX #LO(t_c3) : LDY #HI(t_c3) : JSR print
    LDX #0 : LDY #13 : LDA #3 : JSR at
    LDX #LO(t_c4) : LDY #HI(t_c4) : JSR print
    LDX #0 : LDY #14 : LDA #5 : JSR at
    LDX #LO(t_c5) : LDY #HI(t_c5) : JSR print
    LDX #0 : LDY #15 : LDA #8 : JSR at
    LDX #LO(t_c6) : LDY #HI(t_c6) : JSR print
    LDX #0 : LDY #18 : LDA #2 : JSR at
    LDX #LO(t_clear) : LDY #HI(t_clear) : JSR print
    LDX #0 : LDY #19 : LDA #2 : JSR at
    LDX #LO(t_clear2) : LDY #HI(t_clear2) : JSR print
    LDX #3 : LDY #22 : LDA #1 : JSR at
    LDX #LO(t_press) : LDY #HI(t_press) : JSR print
.w  LDA #19 : JSR OSBYTE
    LDA #KEY_RET : JSR key_down : BNE go
    LDA #KEY_SPACE : JSR key_down : BEQ w
.go
    LDA #12 : JMP OSWRCH
}

.game_over
{
    JSR quiet
    LDX #5 : LDY #14 : LDA #1 : JSR at
    LDX #LO(t_over) : LDY #HI(t_over) : JSR print
    LDA #150 : JMP wait
}

.fanfare
{
    LDA #6 : STA fan
.l  LDA fan : CLC : ADC #3 : PHA
    LDA #&80 : JSR sn_write
    PLA : JSR sn_write
    LDA #&90 : JSR sn_write
    LDA #5 : JSR wait
    DEC fan : BNE l
    JMP quiet
}
.fan EQUB 0

\ A = frames to wait
.wait
{
    STA wcnt
.w  LDA #19 : JSR OSBYTE
    DEC wcnt : BNE w
    RTS
}
.wcnt EQUB 0

\ the HUD: SCORE 000000 L1 B3
.hud
{
    LDX #0 : LDY #0 : LDA #7 : JSR at
    LDA #'S' : JSR OSWRCH : LDA #'C' : JSR OSWRCH : LDA #' ' : JSR OSWRCH
    LDX #0
.d  LDA score,X : JSR OSWRCH
    INX : CPX #6 : BNE d
    LDX #13 : LDY #0 : LDA #3 : JSR at
    LDA #'L' : JSR OSWRCH : LDA level : CLC : ADC #&30 : JSR OSWRCH
    LDX #16 : LDY #0 : LDA #1 : JSR at
    LDA #'B' : JSR OSWRCH : LDA lives : CLC : ADC #&30 : JSR OSWRCH
    RTS
}

\ A = points in tens
.add_score
{
    STA addn
.lp LDA addn : BEQ out
    DEC addn
    LDX #4
.c  INC score,X
    LDA score,X : CMP #&3A : BNE lp
    LDA #&30 : STA score,X
    DEX : BPL c
    JMP lp
.out
    JMP hud
}
.addn EQUB 0

\ ---------------------------------------------------------------
\ Playfield
\ ---------------------------------------------------------------
.setup
{
    LDA #12 : JSR OSWRCH
    LDA #255 : STA batow
    LDA #0 : STA a_bdrw : STA a_bdrw + 1 : STA a_bdrw + 2
    STA c_drw : STA c_drw + 1 : STA l_drw : STA l_drw + 1
    \ the walls: blue
    LDA #4 : STA hl_c
    LDA #16 : STA hl_y
.top
    LDA #0 : STA hl_x0 : LDA #159 : STA hl_x1 : JSR hline
    INC hl_y : LDA hl_y : CMP #18 : BNE top
.side
    LDA #0 : STA hl_x0 : LDA #1 : STA hl_x1 : JSR hline
    LDA #158 : STA hl_x0 : LDA #159 : STA hl_x1 : JSR hline
    INC hl_y : BNE side
    \ the bricks for this level
    LDA #0 : STA bricks
    LDX #NCOLS * NROWS - 1 : LDA #0
.cl STA brk,X : DEX : BPL cl
    LDA #0 : STA opy
.row
    LDA #0 : STA opx
.col
    JSR present
    BCC skip
    LDX opy : LDA r12,X : CLC : ADC opx : TAX
    LDA #1 : STA brk,X
    LDA level : CMP #2 : BCC one
    LDA opy
    SEC : SBC #3 : BCS one                  \ rows 0-2: two hits
    LDA level : CMP #3 : BCC one
    LDA #2 : STA brk,X
.one
    INC bricks
    LDA opx : LDY opy : JSR draw_brick
.skip
    INC opx : LDA opx : CMP #NCOLS : BNE col
    INC opy : LDA opy : CMP #NROWS : BNE row
    JMP hud
}

\ C = 1 if a brick goes at (opx, opy) on this level
.present
{
    LDA level : SEC : SBC #1 : AND #7 : ASL A : ASL A : ASL A : ASL A : STA hl_t
    LDA opy : ASL A : CLC : ADC hl_t : STA hl_t
    LDA opx : LSR A : LSR A : LSR A : CLC : ADC hl_t : TAX
    LDA opx : AND #7 : TAY
    LDA pats,X : AND bitm,Y : BEQ no
    SEC : RTS
.no CLC : RTS
}
.bitm EQUB 1, 2, 4, 8, 16, 32, 64, 128

\ A = column, Y = row: draw (or erase, if brk is 0) its brick
.draw_brick
{
    STA opx : STY opy
    LDX r12,Y : TXA : CLC : ADC opx : TAX
    LDA brk,X : BEQ erase
    CMP #2 : BEQ hard
    LDX opy : LDA bcols,X : JMP go
.hard
    LDA #7 : JMP go
.erase
    LDA #0
.go
    STA hl_c
    LDX opx : LDA bx0,X : STA hl_x0 : CLC : ADC #11 : STA hl_x1
    LDA opy : ASL A : ASL A : ASL A : CLC : ADC #BRICK_Y : STA hl_y
    LDA #6 : STA bcnt
.ln JSR hline
    INC hl_y : DEC bcnt : BNE ln
    RTS
}

\ ---------------------------------------------------------------
\ Bat and ball
\ ---------------------------------------------------------------
.draw_bat
{
    LDA batx : STA batox
    LDA batw : STA batow
    LDA laser : STA batol
    LDA #1 : LDY laser : BEQ nl : LDA #3
.nl STA capc
    LDA #BATY : STA hl_y
.ln
    LDA batx : STA hl_x0 : CLC : ADC #3 : STA hl_x1 : LDA capc : STA hl_c : JSR hline
    LDA batx : CLC : ADC #4 : STA hl_x0
    LDA batx : CLC : ADC batw : SEC : SBC #5 : STA hl_x1 : LDA #7 : STA hl_c : JSR hline
    LDA batx : CLC : ADC batw : SEC : SBC #4 : STA hl_x0 : CLC : ADC #3 : STA hl_x1
    LDA capc : STA hl_c : JSR hline
    INC hl_y : LDA hl_y : CMP #BATY + 4 : BNE ln
    RTS
}
.capc EQUB 0
.batow EQUB 255
.batol EQUB 0

.erase_bat
{
    LDA batox : STA hl_x0 : CLC : ADC batow : SEC : SBC #1 : STA hl_x1
    LDA #0 : STA hl_c
    LDA #BATY : STA hl_y
.ln JSR hline
    INC hl_y : LDA hl_y : CMP #BATY + 4 : BNE ln
    RTS
}

.draw_ball
{
    LDA bx_h : STA bobx : LDA by_h : STA boby
    LDA bobx : STA hl_x0 : CLC : ADC #1 : STA hl_x1
    LDA #7 : STA hl_c
    LDA boby : STA hl_y
.ln JSR hline
    INC hl_y : LDA hl_y : LDA boby : CLC : ADC #4 : CMP hl_y : BNE ln
    RTS
}

\ black the ball's last place, then put back any brick it overlapped
.erase_ball
{
    LDA bobx : STA hl_x0 : CLC : ADC #1 : STA hl_x1
    LDA #0 : STA hl_c
    LDA boby : STA hl_y
.ln JSR hline
    INC hl_y : LDA boby : CLC : ADC #4 : CMP hl_y : BNE ln
    \ the cells under its four corners
    LDA bobx : LDY boby : JSR redraw
    LDA bobx : CLC : ADC #1 : LDY boby : JSR redraw
    LDA boby : CLC : ADC #3 : TAY : LDA bobx : JSR redraw
    LDA boby : CLC : ADC #3 : TAY : LDA bobx : CLC : ADC #1 : JMP redraw
}

\ A = x, Y = y: if that point is in a brick, draw the brick
.redraw
{
    JSR cell : BCC out
    LDA brk,X : BEQ out
    LDA opx : LDY opy : JMP draw_brick
.out RTS
}

\ A = x, Y = y: C = 1 and X = the cell's index if inside the brick area
.cell
{
    CPY #BRICK_Y : BCC no
    CPY #BRICK_Y + NROWS * 8 : BCS no
    CMP #2 : BCC no
    CMP #158 : BCS no
    TAX : LDA coltab,X : STA opx
    TYA : SEC : SBC #BRICK_Y : LSR A : LSR A : LSR A : STA opy
    TAX : LDA r12,X : CLC : ADC opx : TAX
    SEC : RTS
.no CLC : RTS
}

\ ---------------------------------------------------------------
\ Balls (3), capsules (2), laser bolts (2)
\ ---------------------------------------------------------------
MACRO LDF f, a
    LDA a,X
    STA f
ENDMACRO
MACRO STF f, a
    LDA f
    STA a,X
ENDMACRO

.bi EQUB 0
.si EQUB 0
.sp EQUB 0
.zn EQUB 0
.bon EQUB 0
.bdrw EQUB 0
.batw EQUB 24
.batw2 EQUB 26
.batmax EQUB 134
.zoff EQUB 48
.laser EQUB 0
.gate EQUB 0
.exitf EQUB 0
.fire_req EQUB 0
.seed EQUB &A5
.bw_tab EQUB 16, 24, 36
.zo_tab EQUB 0, 48, 96
.ctab EQUB 2, 6, 3, 1, 5, 8
.typetab EQUB 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 4, 5
.a_bxl EQUB 0, 0, 0
.a_bxh EQUB 0, 0, 0
.a_byl EQUB 0, 0, 0
.a_byh EQUB 0, 0, 0
.a_vxl EQUB 0, 0, 0
.a_vxh EQUB 0, 0, 0
.a_vyl EQUB 0, 0, 0
.a_vyh EQUB 0, 0, 0
.a_bobx EQUB 0, 0, 0
.a_boby EQUB 0, 0, 0
.a_bon EQUB 0, 0, 0
.a_bdrw EQUB 0, 0, 0
.c_on EQUB 0, 0
.c_x EQUB 0, 0
.c_y EQUB 0, 0
.c_t EQUB 0, 0
.c_drw EQUB 0, 0
.c_ox EQUB 0, 0
.c_oy EQUB 0, 0
.l_on EQUB 0, 0
.l_x EQUB 0, 0
.l_y EQUB 0, 0
.l_drw EQUB 0, 0
.l_ox EQUB 0, 0
.l_oy EQUB 0, 0

.ball_load
    LDF bx_l, a_bxl
    LDF bx_h, a_bxh
    LDF by_l, a_byl
    LDF by_h, a_byh
    LDF vx_l, a_vxl
    LDF vx_h, a_vxh
    LDF vy_l, a_vyl
    LDF vy_h, a_vyh
    LDF bobx, a_bobx
    LDF boby, a_boby
    LDF bon, a_bon
    LDF bdrw, a_bdrw
    RTS
.ball_store
    STF bx_l, a_bxl
    STF bx_h, a_bxh
    STF by_l, a_byl
    STF by_h, a_byh
    STF vx_l, a_vxl
    STF vx_h, a_vxh
    STF vy_l, a_vyl
    STF vy_h, a_vyh
    STF bobx, a_bobx
    STF boby, a_boby
    STF bon, a_bon
    STF bdrw, a_bdrw
    RTS

.rnd
{
    LDA seed : ASL A : BCC rn1 : EOR #&1D
.rn1 EOR &FE44 : STA seed
    RTS
}

\ A = 0 thin, 1 normal, 2 wide
.set_w
{
    TAX
    LDA bw_tab,X : STA batw : CLC : ADC #2 : STA batw2
    LDA #158 : SEC : SBC batw : STA batmax
    LDA zo_tab,X : STA zoff
    LDA batx : CMP batmax : BCC ok
    LDA batmax : STA batx
.ok RTS
}

\ A = colour: the gap in the right wall
.gate_set
{
    STA hl_c
    LDA #158 : STA hl_x0 : LDA #159 : STA hl_x1
    LDA #216 : STA hl_y
.ln JSR hline : INC hl_y : LDA hl_y : CMP #248 : BNE ln
    RTS
}

\ draw everything, each thing erased and redrawn straight away
.draw_all
{
    LDX #2
.bl STX bi
    JSR ball_load
    LDA bdrw : BEQ nodr
    JSR erase_ball
    LDA #0 : STA bdrw
.nodr
    LDA bon : BEQ ds
    JSR draw_ball
    LDA #1 : STA bdrw
.ds LDX bi : JSR ball_store
    LDX bi : DEX : BPL bl
    LDX #1
.cl STX si
    LDA c_drw,X : BEQ cnd
    JSR cap_erase
    LDX si : LDA #0 : STA c_drw,X
.cnd
    LDX si : LDA c_on,X : BEQ cds
    JSR cap_draw
    LDX si : LDA #1 : STA c_drw,X
.cds
    LDX si : DEX : BPL cl
    LDX #1
.ll STX si
    LDA l_drw,X : BEQ lnd
    JSR bolt_erase
    LDX si : LDA #0 : STA l_drw,X
.lnd
    LDX si : LDA l_on,X : BEQ lds
    JSR bolt_draw
    LDX si : LDA #1 : STA l_drw,X
.lds
    LDX si : DEX : BPL ll
    LDA batx : CMP batox : BNE rb
    LDA batw : CMP batow : BNE rb
    LDA laser : CMP batol : BEQ nb
.rb LDA batow : CMP #255 : BEQ nerase
    JSR erase_bat
.nerase
    JSR draw_bat
.nb RTS
}

.cap_erase
{
    LDA c_ox,X : STA hl_x0 : CLC : ADC #11 : STA hl_x1
    LDA #0 : STA hl_c
    LDA c_oy,X : STA hl_y
    LDA #6 : STA bcnt
.ln JSR hline : INC hl_y : DEC bcnt : BNE ln
    LDX si : LDA c_ox,X : LDY c_oy,X : JSR redraw
    LDX si : LDA c_ox,X : CLC : ADC #11 : LDY c_oy,X : JSR redraw
    LDX si : LDA c_oy,X : CLC : ADC #5 : TAY : LDA c_ox,X : JSR redraw
    LDX si : LDA c_oy,X : CLC : ADC #5 : TAY : LDA c_ox,X : CLC : ADC #11 : JMP redraw
}

.capcol EQUB 0
.cap_draw
{
    LDA c_x,X : STA c_ox,X : STA hl_x0 : CLC : ADC #11 : STA hl_x1
    LDA c_y,X : STA c_oy,X : STA hl_y
    LDA c_t,X : TAY : LDA ctab,Y : STA capcol
    INC hl_x0 : DEC hl_x1 : LDA #7 : STA hl_c : JSR hline
    DEC hl_x0 : INC hl_x1 : INC hl_y
    LDA capcol : STA hl_c
    LDA #4 : STA bcnt
.ln JSR hline : INC hl_y : DEC bcnt : BNE ln
    INC hl_x0 : DEC hl_x1 : LDA #7 : STA hl_c : JMP hline
}

.bolt_draw
{
    LDA l_x,X : STA l_ox,X : STA hl_x0 : STA hl_x1
    LDA l_y,X : STA l_oy,X : STA hl_y
    LDA #3 : STA hl_c : LDA #5 : STA bcnt
.ln JSR hline : INC hl_y : DEC bcnt : BNE ln
    RTS
}
.bolt_erase
{
    LDA l_ox,X : STA hl_x0 : STA hl_x1
    LDA l_oy,X : STA hl_y
    LDA #0 : STA hl_c : LDA #5 : STA bcnt
.ln JSR hline : INC hl_y : DEC bcnt : BNE ln
    RTS
}

.fire_bolts
{
    LDA l_on : ORA l_on + 1 : BNE out
    LDA batx : CLC : ADC #1 : STA l_x
    LDA batx : CLC : ADC batw : SEC : SBC #2 : STA l_x + 1
    LDA #BATY - 6 : STA l_y : STA l_y + 1
    LDA #1 : STA l_on : STA l_on + 1
    LDA #8 : JSR note
.out RTS
}

\ all the moving: launch, balls, capsules, bolts, lost ball
.update_all
{
    LDA fire_req : BEQ nofire
    LDA #0 : STA fire_req
    LDA launched : BNE nofire
    LDA #1 : STA launched
    LDX #0 : JSR ball_load
    LDA #3 : JSR set_vec
    LDA &FE44 : AND #1 : BEQ lf
    LDA #&30 : STA vx_l : LDA #0 : STA vx_h : BEQ lst
.lf LDA #&D0 : STA vx_l : LDA #&FF : STA vx_h
.lst LDX #0 : JSR ball_store
.nofire
    LDX #2
.bl STX bi
    LDA a_bon,X : BEQ nb
    JSR ball_load
    JSR move_ball
    LDX bi : JSR ball_store
.nb LDX bi : DEX : BPL bl
    JSR cap_update
    JSR bolt_update
    LDA a_bon : ORA a_bon + 1 : ORA a_bon + 2 : BNE ok
    JMP lose
.ok RTS
}

.fcnt EQUB 0
.cap_update
{
    INC fcnt
    LDX #1
.lp STX si
    LDA c_on,X : BEQ nx
    LDA fcnt : AND #1 : CLC : ADC #1 : CLC : ADC c_y,X : STA c_y,X
    CMP #248 : BCC onscr
    LDA #0 : STA c_on,X : BEQ nx
.onscr
    CLC : ADC #5 : CMP #BATY : BCC nx
    LDA c_y,X : CMP #BATY + 4 : BCS nx
    LDA c_x,X : CLC : ADC #11 : CMP batx : BCC nx
    LDA batx : CLC : ADC batw : CMP c_x,X : BEQ nx : BCC nx
    LDA #0 : STA c_on,X
    LDA c_t,X : JSR apply_power
.nx LDX si : DEX : BPL lp
    RTS
}

.bolt_update
{
    LDX #1
.lp STX si
    LDA l_on,X : BEQ nx
    LDA l_y,X : SEC : SBC #5 : STA l_y,X
    CMP #TOPY : BCS inb
    LDA #0 : STA l_on,X : BEQ nx
.inb
    TAY : LDA l_x,X : JSR cell : BCC nx
    LDA brk,X : BEQ nx
    JSR hit_brick
    LDX si : LDA #0 : STA l_on,X
.nx LDX si : DEX : BPL lp
    RTS
}

\ A = capsule type: 0 wide, 1 multi-ball, 2 laser, 3 thin, 4 gate, 5 extra life
.apply_power
{
    PHA
    LDA #10 : JSR add_score
    PLA
    CMP #1 : BEQ multi
    CMP #2 : BEQ lasr
    CMP #3 : BEQ thin
    CMP #4 : BEQ gatep
    CMP #5 : BEQ oneup
    LDA #0 : STA laser : LDA #2 : JSR set_w
    LDA #12 : JMP note
.thin
    LDA #0 : STA laser : LDA #0 : JSR set_w
    LDA #40 : JMP note
.lasr
    LDA #1 : STA laser : LDA #1 : JSR set_w
    LDA #10 : JMP note
.gatep
    LDA #1 : STA gate : LDA #0 : JSR gate_set
    LDA #6 : JMP note
.oneup
    LDA lives : CMP #9 : BCS nl
    INC lives : JSR hud
.nl LDA #4 : JMP note
.multi
    LDX #2
.fs LDA a_bon,X : BNE got
    DEX : BPL fs
    RTS
.got
    JSR ball_load
    LDA #1 : STA bon : LDA #0 : STA bdrw
    LDA #1 : JSR spawn
    LDA #5 : JSR spawn
    LDA #16 : JMP note
}

\ A = zone: a new ball from the loaded one's place going that way
.spawn
{
    STA zn
    LDX #2
.f  LDA a_bon,X : BEQ free
    DEX : BPL f
    RTS
.free
    STX sp
    LDA zn : JSR set_vec
    LDX sp : JMP ball_store
}

.maybe_drop
{
    JSR rnd
    CMP #56 : BCS out
    LDX #1
.fs LDA c_on,X : BEQ free
    DEX : BPL fs
.out RTS
.free
    JSR rnd : AND #15 : TAY : LDA typetab,Y : STA c_t,X
    LDY opx : LDA bx0,Y : STA c_x,X
    LDA opy : ASL A : ASL A : ASL A : CLC : ADC #BRICK_Y : STA c_y,X
    LDA #1 : STA c_on,X
    RTS
}

\ ---------------------------------------------------------------
\ Input and the ball
\ ---------------------------------------------------------------
.input
{
    LDA #KEY_LEFT : JSR key_down : BEQ chkr
    JSR speed
    LDA batx : SEC : SBC speedv : BCS ok1 : LDA #2
.ok1 CMP #2 : BCS ok2 : LDA #2
.ok2 STA batx
    JMP fire
.chkr
    LDA #KEY_RIGHT : JSR key_down : BEQ notr
    JSR speed
    LDA batx : CLC : ADC speedv : CMP batmax : BCC ok3
    LDA gate : BEQ nog : LDA #1 : STA exitf
.nog LDA batmax
.ok3 STA batx
    JMP fire
.notr
    LDA #0 : STA held
.fire
    LDA #KEY_RET : JSR key_down : STA rets
    LDA launched : BNE inplay
    LDA rets : BNE go1
    LDA #KEY_SPACE : JSR key_down : BEQ out
.go1
    LDA #1 : STA fire_req
    RTS
.inplay
    LDA laser : BEQ out
    LDA rets : BEQ out
    JMP fire_bolts
.out RTS
}
.rets EQUB 0
.speedv EQUB 2
.speed
{
    LDA held : CMP #24 : BCS full
    INC held
.full
    LDA held : LSR A : LSR A : LSR A : CLC : ADC #2 : STA speedv
    RTS
}

\ A = zone 0-6: the ball's speed and direction for this level
.set_vec
{
    STA hl_t
    LDA level : SEC : SBC #1 : CMP #10 : BCC l9 : LDA #9
.l9 STA hl_t + 1
    ASL A : ASL A : ASL A : SEC : SBC hl_t + 1
    CLC : ADC hl_t : TAX
    LDA vxl,X : STA vx_l
    LDA vxh,X : STA vx_h
    LDA vyl,X : STA vy_l
    LDA vyh,X : STA vy_h
    RTS
}

.serve
{
    LDA #0 : STA launched : STA held : STA fire_req : STA exitf : STA laser
    STA c_on : STA c_on + 1 : STA l_on : STA l_on + 1
    STA a_bon + 1 : STA a_bon + 2
    LDA gate : BEQ ng
    LDA #4 : JSR gate_set
.ng LDA #0 : STA gate
    LDA #1 : JSR set_w
    LDA #1 : STA a_bon
    LDA batx : CLC : ADC #11 : STA a_bxh
    LDA #0 : STA a_bxl : STA a_byl : STA a_vxl : STA a_vxh : STA a_vyl : STA a_vyh
    LDA #BATY - 4 : STA a_byh
    JMP hud
}

.neg_vx
    SEC : LDA #0 : SBC vx_l : STA vx_l : LDA #0 : SBC vx_h : STA vx_h
    RTS
.neg_vy
    SEC : LDA #0 : SBC vy_l : STA vy_l : LDA #0 : SBC vy_h : STA vy_h
    RTS
.ox_l EQUB 0
.ox_h EQUB 0
.oy_l EQUB 0
.oy_h EQUB 0
.hitx EQUB 0

\ X = brick index (opx, opy set by cell): one hit on it
.hit_brick
{
    DEC brk,X
    BNE soft
    DEC bricks
    LDA #NROWS : SEC : SBC opy : CLC : ADC level : JSR add_score
    JSR maybe_drop
.soft
    LDA opy : CLC : ADC #6 : JSR note
    LDA opx : LDY opy : JMP draw_brick
}

.move_ball
{
    LDA launched : BNE go
    LDA batw : LSR A : SEC : SBC #1 : CLC : ADC batx : STA bx_h
    LDA #0 : STA bx_l : STA by_l
    LDA #BATY - 4 : STA by_h
    RTS
.go
    \ ---- across
    LDA bx_l : STA ox_l : LDA bx_h : STA ox_h
    CLC : LDA bx_l : ADC vx_l : STA bx_l
    LDA bx_h : ADC vx_h : STA bx_h
    CMP #2 : BCS notleft
    LDA #2 : STA bx_h : LDA #0 : STA bx_l
    JSR neg_vx : LDA #30 : JSR note
    JMP down
.notleft
    CMP #157 : BCC inside
    LDA #156 : STA bx_h : LDA #0 : STA bx_l
    JSR neg_vx : LDA #30 : JSR note
    JMP down
.inside
    LDA bx_h : LDX vx_h : BMI lead
    CLC : ADC #1
.lead
    LDY by_h : INY : INY : JSR cell : BCC down
    LDA brk,X : BEQ down
    JSR hit_brick
    LDA ox_l : STA bx_l : LDA ox_h : STA bx_h
    JSR neg_vx
.down
    \ ---- up and down
    LDA by_l : STA oy_l : LDA by_h : STA oy_h
    CLC : LDA by_l : ADC vy_l : STA by_l
    LDA by_h : ADC vy_h : STA by_h
    LDA vy_h : BPL falling
    LDA by_h : CMP #TOPY : BCS chk
    LDA #TOPY : STA by_h : LDA #0 : STA by_l
    JSR neg_vy : LDA #30 : JSR note
    RTS
.chk
    LDA by_h : LDX vy_h
    JSR lead_y
    RTS
.falling
    LDA by_h : CMP #240 : BCC chk2
    LDA #0 : STA bon : RTS
.chk2
    JSR lead_y
    \ the bat
    LDA vy_h : BMI out
    LDA by_h : CLC : ADC #3 : CMP #BATY : BCC out
    LDA by_h : CMP #BATY + 2 : BCS out
    LDA bx_h : CLC : ADC #1 : SEC : SBC batx : BCC out
    CMP batw2 : BCS out
    CLC : ADC zoff : TAX : LDA zone,X : JSR set_vec
    LDA #BATY - 4 : STA by_h : LDA #0 : STA by_l
    LDA vx_l : ORA vx_h : BNE nonudge
    LDA &FE44 : AND #1 : BEQ nl
    LDA #&30 : STA vx_l : LDA #0 : STA vx_h : JMP snd
.nl LDA #&D0 : STA vx_l : LDA #&FF : STA vx_h : JMP snd
.nonudge
.snd
    LDA #20 : JMP note
.out RTS
}

\ the brick the ball's leading edge (up or down) is in: hit it
.lead_y
{
    LDA vy_h : BMI up
    LDY by_h : INY : INY : INY : JMP test
.up LDY by_h
.test
    STY hitx
    LDA bx_h : LDY hitx : JSR cell : BCS got
    LDA bx_h : CLC : ADC #1 : LDY hitx : JSR cell : BCC none
.got
    LDA brk,X : BEQ none
    JSR hit_brick
    LDA oy_l : STA by_l : LDA oy_h : STA by_h
    JMP neg_vy
.none RTS
}

.lose
{
    JSR quiet
    LDA #&80 : JSR sn_write : LDA #40 : JSR sn_write : LDA #&90 : JSR sn_write
    DEC lives
    LDA #40 : JSR wait
    JSR quiet
    JMP serve
}
}
INCLUDE "build/breakout_data.asm"
.bk_end
SAVE "BRKOUT", &8000, bk_end
