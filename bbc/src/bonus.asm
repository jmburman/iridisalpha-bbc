\ The bonus phase (the C64's bonusphase.asm), a separate program that is
\ loaded from the disc into sideways RAM bank 5 (over the planet's sprites)
\ when it is earned. It owns the machine while it runs: no game code is
\ needed. When it ends the planet is loaded again (flow_bonus_done in
\ warp.asm), which sets the game up as at the start of a life.
\
\ Called by flow_bonus (warp.asm, bank 4) with the MOS in charge (the split
\ is stopped) and the filing system ready.
\
\ The display is a ring of 32 MODE 2 character rows (the whole 20K screen)
\ of which 25 are shown: scrolling the map is a change of the CRTC start
\ address plus one new row and one blanked row. Sprites are drawn into the
\ screen with their background saved, and erased before the next scroll.

INCLUDE "build/bonus_const.asm"
CLEAR &8000, &C000
ORG &8000
GUARD &C000

{
TRAMP = &0900                   \ main RAM: a bank switch cannot be run from the bank

\ Zero page (saved and restored round the whole bonus phase)
dst    = &70            \ 2: screen address being written
src    = &72            \ 2: tile / source address
mp     = &74            \ 2: character mirror row
tmp    = &76
tmp2   = &77
cnt    = &78
gd     = &79            \ 2: sprite pixels
gm     = &7B            \ 2: sprite masks
sv     = &7D            \ 2: saved background
zsave  = &0B00          \ the zero page &70-&8F is kept here
mirror = &0400          \ 32 rows x 40 chars (&0400-&08FF): what the C64 keeps in screen RAM
mapdef = &0C00          \ the map definition, 256 bytes (bonusPhaseMapDefinition)
SCRN   = &3000
PHASECOUNT = &0BFE      \ bonusPhaseCounter: survives from one bonus phase to the next

KEY_UP    = &47         \ @      (the keyboard matrix numbers)
KEY_DOWN  = &68         \ /
KEY_LEFT  = &61         \ Z
KEY_RIGHT = &42         \ X
KEY_ESC   = &70


.bonus_start
    LDX #&1F
.sv1 LDA &70,X : STA zsave,X
    DEX : BPL sv1
    JSR bp_entry_screen
    JSR bp_play
    LDX #&1F
.rs LDA zsave,X : STA &70,X
    DEX : BPL rs
    JMP bp_exit

\ ---------------------------------------------------------------
\ Back to the game: bank 4, then the warp code reloads the planet
\ ---------------------------------------------------------------
.bp_exit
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
\ "STAND BY TO ENTER BONUS PHASE, HOTSHOT.." over rainbow colours
\ (the C64's DisplayEnterBonusRoundScreen)
\ ---------------------------------------------------------------
.bp_entry_screen
{
    LDX #0
.v  LDA vdu,X : JSR OSWRCH
    INX : CPX #vdu_end - vdu : BNE v
    LDA #0 : STA frame
.lp
    LDA #19 : JSR OSBYTE_VSYNC
    LDA frame : LSR A : AND #7 : TAX
    LDA #19 : JSR OSWRCH
    LDA #0 : JSR OSWRCH
    LDA rainbow,X : JSR OSWRCH
    LDA #0 : JSR OSWRCH : JSR OSWRCH : JSR OSWRCH
    INC frame
    LDA frame : CMP #160 : BNE lp
    RTS
.frame EQUB 0
.rainbow EQUB 1, 3, 2, 6, 4, 5, 7, 4        \ red, yellow, green, cyan, blue, magenta, white, blue
.vdu
    EQUB 22, 1                              \ MODE 1
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0      \ no cursor
    EQUB 19, 1, 7, 0, 0, 0                  \ text colour white
    EQUB 17, 1
    EQUB 31, 0, 12
    EQUS "STAND BY TO ENTER BONUS PHASE, HOTSHOT.."
.vdu_end
}

.OSBYTE_VSYNC
    LDX #0 : LDY #0 : JMP OSBYTE

\ A = the key's matrix number: Z clear if it is down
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

\ ---------------------------------------------------------------
\ The bonus phase proper
\ ---------------------------------------------------------------
.bp_play
{
    LDX #0
.v  LDA vdu_play,X : JSR OSWRCH
    INX : CPX #vdu_play_end - vdu_play : BNE v
    JSR bp_crtc
    JSR bp_init
    JSR bp_palette
    JSR bp_gen_map
    JSR bp_render_panel
    JSR bp_panel_put
    JSR bp_ev_on
.frame
.w  LDA VSYNCS : CMP lastv : BEQ w
    SEC : SBC lastv : CMP #4 : BCC ok : LDA #4
.ok STA elapsed
    LDA VSYNCS : STA lastv
    JSR bp_frame
    LDA #KEY_ESC : JSR key_down : BEQ frame
    JSR bp_ev_off
    RTS
}
.vdu_play
    EQUB 22, 2
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0
.vdu_play_end

\ 25 character rows displayed, centred
.bp_crtc
{
    LDA #6 : STA &FE00 : LDA #25 : STA &FE01
    LDA #7 : STA &FE00 : LDA #31 : STA &FE01
    RTS
}

\ C64 colour -> BBC colour
.bbc_col EQUB 0, 7, 1, 6, 5, 2, 4, 3, 3, 1, 1, 4, 4, 2, 6, 7

\ logical colours: 0 black, 1-2 the scheme's background colours, 3 the
\ characters, 4-6 sprites (red, Gilby, white)
.bp_palette
{
    LDX #4
.lp
    LDA pal_log,X : STA tmp
    LDA pal_c64,X : TAY : LDA bbc_col,Y : EOR #7
    ORA tmp : STA &FE21
    INX : CPX #8 : BNE lp
    LDX #0
.fc
    LDA bp_face_cols,X : TAY : LDA bbc_col,Y : EOR #7
    STA tmp
    TXA : CLC : ADC #8 : ASL A : ASL A : ASL A : ASL A : ORA tmp : STA &FE21
    INX : CPX #8 : BNE fc
    LDA cur_src : AND #7 : TAX
    JMP bp_set_scheme
.pal_log EQUB &00, &10, &20, &30, &40, &50, &60, &70
.pal_c64 EQUB 0, 7, 6, 2, 2, 8, 1, 0
}

\ X = colour scheme 0-7 (BonusPhaseChangeColorScheme)
.bp_set_scheme
{
    LDA bp_col1,X : AND #15 : TAY : LDA bbc_col,Y : EOR #7 : ORA #&10 : STA &FE21
    LDA bp_col2,X : AND #15 : TAY : LDA bbc_col,Y : EOR #7 : ORA #&20 : STA &FE21
    LDA bp_col3,X : AND #7 : TAY : LDA bbc_col,Y : EOR #7 : ORA #&30 : STA &FE21
    RTS
}

\ ---------------------------------------------------------------
\ Variables (this bank is RAM)
\ ---------------------------------------------------------------
.gx_lo       EQUB &A0          \ bpGilbyXPos
.gx_hi       EQUB 0            \ bpGilbyXPosMSB
.mvx         EQUB 0            \ bpMovementOnXAxis
.speed       EQUB 1            \ bpCharactersToScroll
.acc         EQUB 0            \ aB488: scroll fraction
.sl          EQUB 0            \ scrollLineOffset
.off_up      EQUB &0A          \ offsetForScrollUp
.off_down    EQUB 0            \ offsetForScrollDown
.grace       EQUB &B0          \ aBC90: no input or collisions at first
.in_timer    EQUB 4            \ aB570
.bul_timer   EQUB 4            \ aBB1A
.decay       EQUB 4            \ aBA06
.col_timer   EQUB 4            \ aBA89
.top         EQUB 0            \ S: the ring row at the top of the window
.g_frame     EQUB 0            \ Gilby's picture 0-7
.seed        EQUB &5A
.seclen      EQUB 0
.cur_src     EQUB 0            \ currentOffsetToSourceArray
.collisions  EQUB 7            \ bpAllowedCollisionsLeft
.joy         EQUB 0            \ bit 0 up, 1 down, 2 left, 3 right (active low, as the C64's)
.sp_xoff     EQUB 0, 0
.bot         EQUB 0
.li          EQUB 0

\ ---------------------------------------------------------------
\ Setup
\ ---------------------------------------------------------------
.bp_init
{
    LDA PHASECOUNT : BNE notfirst
    LDA #0 : STA cur_src
.notfirst
    INC PHASECOUNT
    LDA #&A0 : STA gx_lo
    LDA #0 : STA gx_hi : STA mvx : STA acc : STA sl : STA off_down : STA top
    LDA #1 : STA speed
    LDA #&0A : STA off_up
    LDA #&B0 : STA grace
    LDA #7 : STA collisions
    LDA #4 : STA in_timer : STA decay : STA col_timer
    \ the mirror starts as void ($20), the screen black
    LDA #&20 : LDX #0
.m1 STA mirror,X : STA mirror + &100,X : STA mirror + &200,X
    STA mirror + &300,X : STA mirror + &400,X : DEX : BNE m1
    LDA #LO(SCRN) : STA dst : LDA #HI(SCRN) : STA dst + 1
    LDX #&50 : LDY #0 : TYA
.c1 STA (dst),Y : INY : BNE c1
    INC dst + 1 : DEX : BNE c1
    RTS
}

\ Pseudo-random byte (the C64 reads ROM bytes; any good source will do)
.bp_rand
{
    LDA seed : ASL A : BCC nx : EOR #&1D
.nx STA seed
    EOR &FE44
    RTS
}

\ BonusRoundSetUpMapAndLoop: 25 segments of 10 rows each
.bp_gen_map
{
    LDX #0 : LDA #&10
.clr STA mapdef,X : DEX : BNE clr
    LDA #25 : STA seclen
    \ X = 0: the destination
.gl
    JSR bp_rand : AND #7 : PHA
    LDA cur_src : AND #&FC : BEQ keep
    PLA
    JSR bp_rand : AND #&1F : PHA
.keep
    PLA : TAY
    LDA #LO(bp_segments) : STA src : LDA #HI(bp_segments) : STA src + 1
    TXA : PHA
    CPY #0 : BEQ nosk
.seek
    LDA src : CLC : ADC #10 : STA src
    LDA src + 1 : ADC #0 : STA src + 1
    DEY : BNE seek
.nosk
    LDY #0
    LDA cur_src : AND #&FC : BNE dn
    LDA cur_src : AND #3 : BEQ dn
    TAX
.s2 LDA src : CLC : ADC #&50 : STA src
    LDA src + 1 : ADC #0 : STA src + 1
    DEX : BNE s2
.dn
    PLA : TAX
.cp LDA (src),Y : STA mapdef,X
    INY : INX : CPY #10 : BNE cp
    DEC seclen : BNE gl
    LDX #9 : LDA #0
.z  STA mapdef,X : DEX : BPL z
    RTS
}

\ ---------------------------------------------------------------
\ The ring of 32 character rows
\ ---------------------------------------------------------------
.rowlo FOR r, 0, 31 : EQUB LO(SCRN + r * 640) : NEXT
.rowhi FOR r, 0, 31 : EQUB HI(SCRN + r * 640) : NEXT
.mirlo FOR r, 0, 31 : EQUB LO(mirror + r * 40) : NEXT
.mirhi FOR r, 0, 31 : EQUB HI(mirror + r * 40) : NEXT
.crtc_lo FOR r, 0, 31 : EQUB LO((SCRN + r * 640) DIV 8) : NEXT
.crtc_hi FOR r, 0, 31 : EQUB HI((SCRN + r * 640) DIV 8) : NEXT

\ X = ring row: draw its 40 mirror characters
.bp_draw_row
{
    LDA rowlo,X : STA dst : LDA rowhi,X : STA dst + 1
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA #0 : STA tmp
.ch
    LDY tmp : LDA (mp),Y
    SEC : SBC #&40 : BCC blank
    STA src : LDA #0 : STA src + 1
    ASL src : ROL src + 1 : ASL src : ROL src + 1
    ASL src : ROL src + 1 : ASL src : ROL src + 1
    LDA src : CLC : ADC #LO(bp_tiles) : STA src
    LDA src + 1 : ADC #HI(bp_tiles) : STA src + 1
    LDY #15
.cp LDA (src),Y : STA (dst),Y : DEY : BPL cp
    BMI nx
.blank
    LDA #0 : LDY #15
.bk STA (dst),Y : DEY : BPL bk
.nx
    LDA dst : CLC : ADC #16 : STA dst : BCC nc : INC dst + 1
.nc INC tmp : LDA tmp : CMP #40 : BNE ch
    RTS
}

\ X = ring row: black
.bp_blank_row
{
    LDA rowlo,X : STA dst : LDA rowhi,X : STA dst + 1
    LDA #0 : LDY #0
.a  STA (dst),Y : INY : BNE a
    INC dst + 1
.b  STA (dst),Y : INY : BNE b
    INC dst + 1
.c  STA (dst),Y : INY : CPY #128 : BNE c
    RTS
}

\ A = map row definition, X = ring row, `sl` = which half of the tiles:
\ fill the mirror row
.bp_make_row
{
    STX tmp2
    STA src : LDA #0 : STA src + 1
    ASL src : ROL src + 1 : ASL src : ROL src + 1       \ x4
    LDA src : STA mp : LDA src + 1 : STA mp + 1
    ASL src : ROL src + 1 : ASL src : ROL src + 1       \ x16
    LDA src : CLC : ADC mp : STA src
    LDA src + 1 : ADC mp + 1 : STA src + 1              \ x20
    LDA src : CLC : ADC #LO(bp_rowdefs) : STA src
    LDA src + 1 : ADC #HI(bp_rowdefs) : STA src + 1
    LDX tmp2
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA #0 : STA cnt
.lp
    LDY cnt : LDA (src),Y
    ASL A : CLC : ADC sl : TAX
    LDA cnt : ASL A : TAY
    LDA bp_cell1,X : STA (mp),Y
    INY
    LDA bp_cell2,X : STA (mp),Y
    INC cnt : LDA cnt : CMP #20 : BNE lp
    RTS
}

\ BonusPhaseFillTopLineAfterScrollUp
.bp_fill_top
{
    LDX off_up : LDA mapdef,X
    LDX top : JSR bp_make_row
    LDX top : JSR bp_draw_row
    LDA sl : BNE no
    INC off_up : INC off_down
.no RTS
}

\ BonusPhaseFillBottomLineAfterScrollDown
.bp_fill_bottom
{
    LDX off_down : LDA mapdef,X
    PHA : LDA top : CLC : ADC #18 : AND #31 : STA bot : TAX : PLA
    JSR bp_make_row
    LDX bot : JSR bp_draw_row
    LDA sl : BEQ done
    DEC off_down : DEC off_up
    LDA off_down : CMP #&FF : BNE done
    LDA #0 : STA off_down
    LDA #&0A : STA off_up
.done RTS
}

\ The content moves down a row
.bp_scroll_up
{
    LDA top : SEC : SBC #1 : AND #31 : STA top
    JSR bp_fill_top
    LDA top : CLC : ADC #(PANEL_ROW + 3) : AND #31 : JSR bp_panel_clear
    JSR bp_panel_put
    LDA top : CLC : ADC #19 : AND #31 : TAX
    JMP bp_blank_row
}

\ The content moves up a row
.bp_scroll_down
{
    LDA top : CLC : ADC #1 : AND #31 : STA top
    JSR bp_fill_bottom
    LDA top : CLC : ADC #(PANEL_ROW - 1) : AND #31 : JSR bp_panel_clear
    JSR bp_panel_put
    LDA top : SEC : SBC #1 : AND #31 : TAX
    JMP bp_blank_row
}

\ BonusPhase_HandleScroll
.bp_scroll
{
    LDA speed : BMI neg
    CLC : ADC acc : STA acc : AND #8 : BEQ out
    JSR bp_scroll_up : JMP fin
.neg
    CLC : ADC acc : STA acc : AND #&F0 : BEQ out
    JSR bp_scroll_down
.fin
    LDA acc : AND #7 : STA acc
    LDA sl : EOR #1 : STA sl
.out RTS
}

\ ---------------------------------------------------------------
\ Gilby: input, movement, the tile under him
\ ---------------------------------------------------------------
.bp_read_keys
{
    LDA #&FF : STA joy
    LDA #KEY_UP : JSR key_down : BEQ a : LDA joy : AND #&FE : STA joy
.a  LDA #KEY_DOWN : JSR key_down : BEQ b : LDA joy : AND #&FD : STA joy
.b  LDA #KEY_LEFT : JSR key_down : BEQ c : LDA joy : AND #&FB : STA joy
.c  LDA #KEY_RIGHT : JSR key_down : BEQ d : LDA joy : AND #&F7 : STA joy
.d  RTS
}

\ BP_CheckInput
.bp_input
{
    LDA grace : BEQ go
    RTS
.go
    DEC in_timer : BEQ run
    RTS
.run
    LDA #2 : STA in_timer
    JSR bp_read_keys
    LDA joy : AND #15 : CMP #15 : BNE dirx
    RTS
.dirx
    \ (the C64 lets a push through every fourth time: BP_RecordJoystickInput)
    DEC bul_timer : BEQ proceed
    RTS
.proceed
    LDA #4 : STA bul_timer
    LDA #&10 : STA decay
    LDX #8 : LDA joy : AND #15
.f  CMP dirs,X : BEQ got
    DEX : BNE f
.got
    LDA frames,X : STA g_frame
    LDA joy : AND #1 : BNE chkdown
    LDA speed : PHA : SEC : SBC #2 : STA speed
    CMP #&F8 : BEQ rev1 : CMP #&F7 : BNE pop
.rev1
    PLA : STA speed : JMP horiz
.chkdown
    LDA joy : AND #2 : BNE horiz
    LDA speed : PHA : CLC : ADC #2 : STA speed
    CMP #8 : BEQ rev2 : CMP #9 : BNE pop
.rev2
    PLA : STA speed : JMP horiz
.pop
    PLA
.horiz
    LDA joy : AND #4 : BNE chkright
    LDA mvx : PHA : CLC : ADC #2 : STA mvx
    CMP #8 : BEQ rev3 : CMP #9 : BNE pop2
.rev3
    PLA : STA mvx : RTS
.chkright
    LDA joy : AND #8 : BNE out
    LDA mvx : PHA : SEC : SBC #2 : STA mvx
    CMP #&F8 : BEQ rev4 : CMP #&F7 : BNE pop2
.rev4
    PLA : STA mvx : RTS
.pop2
    PLA
.out
    RTS
.dirs   EQUB 0, &0E, &06, &07, &05, &0D, &09, &0B, &0A
.frames EQUB 0, 0, 1, 2, 3, 4, 5, 6, 7
}

\ BP_RecalculateGilbyPosition
.bp_move
{
    LDA gx_lo
    LDY #0 : STY tmp
    LDY mvx : BPL pos
    LDY #&FF : STY tmp
.pos
    CLC : ADC mvx : STA gx_lo
    LDA gx_hi : ADC tmp : STA gx_hi
    ROR A
    LDA gx_lo : ROR A
    AND #&F0
    BNE hi
    LDA #&20 : STA gx_lo
    LDA #0 : STA gx_hi
.stop
    LDA #0 : STA mvx
.out RTS
.hi
    CMP #&A0 : BNE out
    LDA #&40 : STA gx_lo
    LDA #1 : STA gx_hi
    BNE stop
}

\ BP_CalculateAutomaticMovement
.bp_auto
{
    LDA grace : BEQ go
    DEC grace
    RTS
.go
    DEC decay : BEQ now
    RTS
.now
    LDA #3 : STA decay
    LDA mvx : BEQ sp : BMI inc1
    DEC mvx : DEC mvx
.inc1
    INC mvx
.sp
    LDA speed : BEQ out : BMI inc2
    DEC speed : DEC speed
.inc2
    INC speed
.out RTS
}

\ BP_CheckCollision: the tile under Gilby decides his push
.bp_collide
{
    DEC col_timer : BEQ go
    RTS
.go
    LDA #3 : STA col_timer
    LDA grace : BEQ chk
    RTS
.chk
    LDA gx_hi : ROR A
    LDA gx_lo : ROR A
    SEC : SBC #6 : CLC : ROR A : CLC : ROR A : TAY
    LDA top : CLC : ADC #9 : AND #31 : TAX
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA (mp),Y
    CMP #&20 : BNE tile
    JMP wall
.tile
    AND #&3F : TAY
    LDA bp_effects,Y : PHA
    AND #&F0 : CMP #&20 : BNE ok
    PLA
    JMP wall
.ok
    PLA : AND #15 : BEQ b1
    AND #8 : BNE b0
    INC speed : INC speed
.b0
    DEC speed : LDA #&10 : STA decay
.b1
    LDA bp_effects,Y : AND #&F0 : BEQ b2
    AND #&80 : BNE b3
    INC mvx : INC mvx
.b3
    DEC mvx : LDA #&10 : STA decay
.b2
    LDA speed : CMP #8 : BNE c1
    DEC speed : JMP c2
.c1 CMP #&F8 : BNE c2
    INC speed
.c2
    LDA mvx : CMP #8 : BNE d1
    DEC mvx
    RTS
.d1 CMP #&F8 : BNE e
    INC mvx
.e  RTS
.wall
    RTS                         \ (stage 3: lose a Gilby)
}

\ ---------------------------------------------------------------
\ Sprites: 24 x 21 pictures, 6 bytes x 21 lines, drawn into the screen with
\ their background saved. Objects: 0 Gilby, 1-4 the iBall. (The faces along
\ the bottom are not sprites here: they are a panel copied into three
\ ring rows each time the window moves.)
\ ---------------------------------------------------------------
NOBJ = 5
SPR_LINES = 21
SPR_BYTES = 6
SPR_SIZE  = SPR_LINES * SPR_BYTES
SAVEBASE  = &0E00               \ NOBJ x 126 bytes of saved background
GILBY_Y   = 78                  \ top line of Gilby in the window (sprite y $80 on the C64)

.o_on    SKIP NOBJ              \ 1: shown
.o_x     SKIP NOBJ              \ byte column
.o_y     SKIP NOBJ              \ window line of the top
.o_img   SKIP NOBJ              \ picture
.s_on    SKIP NOBJ              \ drawn now
.s_x     SKIP NOBJ
.s_y     SKIP NOBJ
.s_img   SKIP NOBJ
.s_top   SKIP NOBJ              \ the window's top row when drawn
.ob      EQUB 0

.sv_lo FOR o, 0, NOBJ - 1 : EQUB LO(SAVEBASE + o * SPR_SIZE) : NEXT
.sv_hi FOR o, 0, NOBJ - 1 : EQUB HI(SAVEBASE + o * SPR_SIZE) : NEXT
.img_dlo FOR k, 0, BP_NIMG - 1 : EQUB LO(bp_imgdata + k * SPR_SIZE) : NEXT
.img_dhi FOR k, 0, BP_NIMG - 1 : EQUB HI(bp_imgdata + k * SPR_SIZE) : NEXT
.msk_lo FOR k, 0, BP_NMASK - 1 : EQUB LO(bp_masks + k * SPR_SIZE) : NEXT
.msk_hi FOR k, 0, BP_NMASK - 1 : EQUB HI(bp_masks + k * SPR_SIZE) : NEXT

\ A = window line: dst = the address of the sprite's first byte column on it
.bp_line_addr
{
    PHA : LSR A : LSR A : LSR A : CLC : ADC top : AND #31 : TAX
    PLA : AND #7 : CLC : ADC rowlo,X : STA dst
    LDA rowhi,X : ADC #0 : STA dst + 1
    LDA dst : CLC : ADC sp_xoff : STA dst
    LDA dst + 1 : ADC sp_xoff + 1 : STA dst + 1
    RTS
}

\ A = byte column: sp_xoff = A * 8
.bp_set_xoff
{
    STA sp_xoff : LDA #0 : STA sp_xoff + 1
    ASL sp_xoff : ROL sp_xoff + 1 : ASL sp_xoff : ROL sp_xoff + 1
    ASL sp_xoff : ROL sp_xoff + 1
    RTS
}

\ Gilby's byte column from his X position
.bp_gilby_col
{
    LDA gx_hi : LSR A : LDA gx_lo : ROR A : LSR A
    SEC : SBC #6
    RTS
}

\ X = object: draw it, keeping what is under it
.bp_draw_obj
{
    STX ob
    LDA o_x,X : STA s_x,X : JSR bp_set_xoff
    LDX ob
    LDA top : STA s_top,X
    LDA o_y,X : STA s_y,X
    LDA o_img,X : STA s_img,X : TAY
    LDA img_dlo,Y : STA gd : LDA img_dhi,Y : STA gd + 1
    LDA bp_img_mask,Y : TAY
    LDA msk_lo,Y : STA gm : LDA msk_hi,Y : STA gm + 1
    LDA sv_lo,X : STA sv : LDA sv_hi,X : STA sv + 1
    LDA #1 : STA s_on,X
    LDY #0 : LDA #0 : STA li
.line
    LDX ob
    LDA li : CLC : ADC o_y,X : JSR bp_line_addr
    LDA dst : STA rd + 1 : STA wr + 1
    LDA dst + 1 : STA rd + 2 : STA wr + 2
    LDX #0
.bl
.rd LDA &FFFF,X
    STA (sv),Y
    AND (gm),Y
    ORA (gd),Y
.wr STA &FFFF,X
    INY
    TXA : CLC : ADC #8 : TAX
    CPX #(SPR_BYTES * 8) : BNE bl
    INC li : LDA li : CMP #SPR_LINES : BNE line
    RTS
}

\ X = object: put back what it covered (the window has not moved since)
.bp_erase_obj
{
    STX ob
    LDA #0 : STA s_on,X
    LDA s_x,X : JSR bp_set_xoff
    LDX ob
    LDA sv_lo,X : STA sv : LDA sv_hi,X : STA sv + 1
    LDY #0 : LDA #0 : STA li
.line
    LDX ob
    LDA li : CLC : ADC s_y,X : JSR bp_line_addr
    LDA dst : STA wr + 1
    LDA dst + 1 : STA wr + 2
    LDX #0
.bl
    LDA (sv),Y
.wr STA &FFFF,X
    INY
    TXA : CLC : ADC #8 : TAX
    CPX #(SPR_BYTES * 8) : BNE bl
    INC li : LDA li : CMP #SPR_LINES : BNE line
    RTS
}

\ bp_line_addr works from `top`, and the erase must use the window the
\ sprite was drawn in
.bp_erase_all
{
    LDA top : PHA
    LDX #NOBJ - 1
.lp
    LDA s_on,X : BEQ nx
    LDA o_on,X : BEQ er
    LDA o_x,X : CMP s_x,X : BNE er
    LDA o_y,X : CMP s_y,X : BNE er
    LDA o_img,X : CMP s_img,X : BNE er
    LDA top : CMP s_top,X : BEQ nx
.er
    LDA s_top,X : STA top
    STX ob2 : JSR bp_erase_obj : LDX ob2
.nx
    DEX : BPL lp
    PLA : STA top
    RTS
.ob2 EQUB 0
}

.bp_draw_all
{
    LDX #0
.lp
    LDA o_on,X : BEQ nx
    LDA s_on,X : BNE nx
    STX ob2 : JSR bp_draw_obj : LDX ob2
.nx
    INX : CPX #NOBJ : BNE lp
    RTS
.ob2 EQUB 0
}

\ Gilby takes his place for this frame
.bp_place
{
    JSR bp_gilby_col : STA o_x
    LDA #GILBY_Y : STA o_y
    LDA g_frame : STA o_img
    LDA #1 : STA o_on
    RTS
}

\ ---------------------------------------------------------------
\ The faces (collisions left): rendered once into PANEL, 3 rows of 384
\ bytes, then copied under the playfield whenever the window moves
\ ---------------------------------------------------------------
PANEL = &1900
PANEL_COL = 14                  \ byte column of the first face
PANEL_ROW = 22                  \ window row of the first strip

.face_shape EQUB 0, 0, 0, 0, 0, 0, 0, 0

.bp_render_panel
{
    LDA #LO(PANEL) : STA dst : LDA #HI(PANEL) : STA dst + 1
    LDX #5 : LDY #0 : TYA
.z  STA (dst),Y : INY : BNE z
    INC dst + 1 : DEX : BNE z
    LDX #0
.face
    STX tmp2
    LDA face_shape,X : ASL A : ASL A : ASL A : CLC : ADC #8 : CLC : ADC tmp2 : TAY
    LDA img_dlo,Y : STA gd : LDA img_dhi,Y : STA gd + 1
    LDX tmp2
    LDA face_off_lo,X : STA src : LDA face_off_hi,X : STA src + 1
    LDA #0 : STA li
.line
    \ dst = PANEL + (li >> 3) * 384 + k * 48 + (li & 7)    (a face's byte columns are 8 apart)
    LDA li : LSR A : LSR A : LSR A : TAY
    LDA strip_lo,Y : CLC : ADC src : STA dst
    LDA strip_hi,Y : ADC src + 1 : STA dst + 1
    LDA li : AND #7 : CLC : ADC dst : STA dst : BCC nc1 : INC dst + 1
.nc1
    LDA li : ASL A : STA tmp : ASL A : CLC : ADC tmp : TAY      \ li * 6
    LDA #6 : STA tmp
.byte
    LDA (gd),Y : LDX #0 : STA (dst,X)
    INY
    LDA dst : CLC : ADC #8 : STA dst : BCC nc2 : INC dst + 1
.nc2
    DEC tmp : BNE byte
    INC li : LDA li : CMP #SPR_LINES : BNE line
    LDX tmp2 : INX : CPX #8 : BEQ facedone : JMP face
.facedone
    RTS
}
.face_off_lo FOR f, 0, 7 : EQUB LO(f * 48) : NEXT
.face_off_hi FOR f, 0, 7 : EQUB HI(f * 48) : NEXT
.strip_lo EQUB LO(PANEL), LO(PANEL + 384), LO(PANEL + 768)
.strip_hi EQUB HI(PANEL), HI(PANEL + 384), HI(PANEL + 768)

\ strip k -> the screen: ring row (top + PANEL_ROW + k)
.bp_panel_put
{
    LDA #0 : STA cnt
.k
    LDA top : CLC : ADC #PANEL_ROW : CLC : ADC cnt : AND #31 : TAX
    LDA rowlo,X : CLC : ADC #(PANEL_COL * 8) : STA dst
    LDA rowhi,X : ADC #0 : STA dst + 1
    LDX cnt
    LDA strip_lo,X : STA src : LDA strip_hi,X : STA src + 1
    LDY #0
.a  LDA (src),Y : STA (dst),Y : INY : BNE a
    INC src + 1 : INC dst + 1
.b  LDA (src),Y : STA (dst),Y : INY : CPY #128 : BNE b
    INC cnt : LDA cnt : CMP #3 : BNE k
    RTS
}

\ A = ring row: black the strip area of it
.bp_panel_clear
{
    TAX
    LDA rowlo,X : CLC : ADC #(PANEL_COL * 8) : STA dst
    LDA rowhi,X : ADC #0 : STA dst + 1
    LDA #0 : TAY
.a  STA (dst),Y : INY : BNE a
    INC dst + 1
.b  STA (dst),Y : INY : CPY #128 : BNE b
    RTS
}

\ ---------------------------------------------------------------
\ One frame (the C64's raster interrupt handler)
\ ---------------------------------------------------------------
.bp_frame
{
    INC &0BFC
    JSR bp_erase_all
    LDA elapsed : STA nlog
.lg
    JSR bp_scroll
    JSR bp_input
    JSR bp_move
    JSR bp_auto
    JSR bp_collide
    DEC nlog : BNE lg
    JSR bp_place
    JSR bp_draw_all
    LDX top
    LDA #12 : STA &FE00 : LDA crtc_hi,X : STA &FE01
    LDA #13 : STA &FE00 : LDA crtc_lo,X : STA &FE01
    RTS
.nlog EQUB 0
}
.elapsed EQUB 1
.lastv   EQUB 0

\ vsync events count frames in &0BFB (the game logic runs once per frame
\ that has gone by, however long drawing took)
VSYNCS = &0BFB
.ev_code
    CMP #4 : BNE evr : INC VSYNCS
.evr RTS
.ev_end
.old_evntv EQUW 0
.bp_ev_on
{
    LDX #ev_end - ev_code - 1
.cp LDA ev_code,X : STA &0BA0,X
    DEX : BPL cp
    SEI
    LDA &220 : STA old_evntv : LDA &221 : STA old_evntv + 1
    LDA #&A0 : STA &220 : LDA #&0B : STA &221
    CLI
    LDA #14 : LDX #4 : JSR OSBYTE_X
    LDA VSYNCS : STA lastv
    RTS
}
.bp_ev_off
{
    LDA #13 : LDX #4 : JSR OSBYTE_X
    SEI
    LDA old_evntv : STA &220 : LDA old_evntv + 1 : STA &221
    CLI
    RTS
}
.OSBYTE_X
    LDY #0 : JMP OSBYTE

}

INCLUDE "build/bonus_data.asm"
.bonus_end
SAVE "BONUS", &8000, bonus_end
