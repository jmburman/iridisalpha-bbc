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
mirror = &1E00          \ 32 rows x 40 chars (&1E00-&22FF): what the C64 keeps in screen RAM.
                        \ Not &0400: &0800-&08FF is the MOS sound workspace, and the MOS still runs
                        \ (it played the mirror as notes and wrote into its bottom rows). SLICE is
                        \ reloaded after the bonus phase, so this is free.
mapdef = &0C00          \ the map definition, 256 bytes (bonusPhaseMapDefinition)
SCRN   = &3000
BOUNTY = &0BF0                 \ 7 digits of the bonus bounty, kept from one bonus phase to the next
LIFEFLAG = &0BFD               \ 1: the bounty earned an extra Gilby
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
    JSR bp_ev_on
    LDA #1 : STA elapsed
.frame
    JSR bp_frame
    JSR bp_flip                         \ done at a vsync, never mid-frame
    LDA VSYNCS : SEC : SBC LASTV
    CMP #4 : BCC ok : LDA #4
.ok STA elapsed
    LDA VSYNCS : STA LASTV
    LDA collisions : BMI lost
    LDA bp_fin : BNE won
    LDA #KEY_ESC : JSR key_down : BEQ frame
    JSR bp_ev_off : JSR bp_acc_reset
    JMP bp_quiet
.lost
    JSR bp_ev_off : JSR bp_acc_reset : JSR bp_quiet
    JMP bp_sorry
.won
    JSR bp_ev_off : JSR bp_acc_reset : JSR bp_quiet
    JMP bp_bounty
}
\ the CPU and the display bbuf on the main screen memory
.bp_acc_reset
{
    SEI : LDA &FE34 : AND #&FA : STA &FE34 : CLI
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
.pal_c64 EQUB 0, 7, 6, 2, 2, 1, 7, 3        \ sprites: red, Gilby white, bullet yellow, iBall cyan
}

\ the big areas of the tiles in calm colours, so the sprites stand out
.dim EQUB 0, 1, 4, 0, 4, 5, 4, 0

\ X = colour scheme 0-7 (BonusPhaseChangeColorScheme)
.bp_set_scheme
{
    LDA bp_col1,X : AND #15 : TAY : LDA bbc_col,Y : TAY : LDA dim,Y : EOR #7 : ORA #&10 : STA &FE21
    LDA bp_col2,X : AND #15 : TAY : LDA bbc_col,Y : TAY : LDA dim,Y : EOR #7 : ORA #&20 : STA &FE21
    LDA bp_col3,X : AND #7 : TAY : LDA bbc_col,Y : EOR #7 : ORA #&30 : STA &FE21
    LDA ENH : BEQ keep
    LDA #&13 : STA &FE21                \ enhanced: blue walls, yellow finish, magenta bumpers
    LDA #&24 : STA &FE21
    LDA #&32 : STA &FE21
.keep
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
.grace       EQUB &1E          \ aBC90: no input or collisions at first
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
    LDX #6 : LDA #&30
.bz STA BOUNTY,X : DEX : BPL bz
.notfirst
    INC PHASECOUNT
    JSR bp_init2
    LDA #&A0 : STA gx_lo
    LDA #0 : STA gx_hi : STA mvx : STA acc : STA sl : STA off_down : STA top
    LDA #1 : STA speed
    LDA #&0A : STA off_up
    LDA #&1E : STA grace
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
    LDA #1 : STA bbuf : STA bp_x
    JSR bp_select                       \ the shadow screen too
    LDA #LO(SCRN) : STA dst : LDA #HI(SCRN) : STA dst + 1
    LDX #&50 : LDY #0 : TYA
.c2 STA (dst),Y : INY : BNE c2
    INC dst + 1 : DEX : BNE c2
    LDA #0 : STA hb_top : STA hb_top + 1
    LDA #1 : STA pdirty : STA pdirty + 1
    RTS
.bp_x EQUB 0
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
ENH = &0BFA                      \ 1: the enhanced version (set by flow_bonus)

.bp_draw_row
{
    LDA ENH : BEQ orig
    JMP bp_draw_row_e
.orig
    LDA rowlo,X : STA dst : LDA rowhi,X : STA dst + 1
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA #0 : STA tmp
.ch
    LDY tmp : LDA (mp),Y
    SEC : SBC #&40 : BCC blank
    PHA : AND #15 : ASL A : ASL A : ASL A : ASL A : STA src
    PLA : LSR A : LSR A : LSR A : LSR A : CLC : ADC #HI(bp_tiles) : STA src + 1
    LDY #0
FOR u, 0, 14
    LDA (src),Y : STA (dst),Y : INY
NEXT
    LDA (src),Y : STA (dst),Y
    JMP nx
.blank
    LDA #0 : LDY #15
.bk STA (dst),Y : DEY : BPL bk
.nx
    LDA dst : CLC : ADC #16 : STA dst : BCC nc : INC dst + 1
.nc INC tmp : LDA tmp : CMP #40 : BEQ done : JMP ch
.done
    RTS
}

\ The enhanced rows: floor is black, walls (and the void) solid blue, bumpers
\ magenta, the finish yellow. Far less to copy than the C64's decorated tiles.
.bp_draw_row_e
{
    LDA rowlo,X : STA dst : LDA rowhi,X : STA dst + 1
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA #0 : STA tmp
.ch
    LDY tmp : LDA (mp),Y
    LDX #1                              \ the void is wall
    CMP #&40 : BCC cls
    AND #&3F : TAY
    LDX #0
    LDA bp_effects,Y
    CMP #&20 : BCC cls
    CMP #&23 : BCS cls
    SEC : SBC #&1F : TAX                \ $20 wall 1, $21 bumper 2, $22 finish 3
.cls
    LDA e_body,X : LDY #15
FOR u, 0, 14
    STA (dst),Y : DEY
NEXT
    STA (dst),Y
    CPX #0 : BNE nd
    LDA #&01 : LDY #14 : STA (dst),Y     \ the floor: a dot on each tile's last line
.nd
    LDA dst : CLC : ADC #16 : STA dst : BCC nc : INC dst + 1
.nc INC tmp : LDA tmp : CMP #40 : BEQ done : JMP ch
.done
    RTS
.e_body EQUB 0, &03, &0F, &0C
}

\ X = ring row: black
.bp_blank_row
{
    LDA rowlo,X : STA dst : LDA rowhi,X : STA dst + 1
    LDA #0 : LDX #3
.pg LDY #0
.bk
FOR u, 0, 7
    STA (dst),Y : INY
NEXT
    CPX #1 : BNE full
    CPY #128 : BNE bk
    BEQ pdone
.full
    CPY #0 : BNE bk
.pdone
    INC dst + 1 : DEX : BNE pg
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
    JMP bp_fill_top
}

\ The content moves up a row
.bp_scroll_down
{
    LDA top : CLC : ADC #1 : AND #31 : STA top
    JMP bp_fill_bottom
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
    LDA #KEY_UP : JSR key_down : BNE up
    LDA #&57 : JSR key_down : BNE up
    LDA #&48 : JSR key_down : BNE up
    LDA #&66 : JSR key_down : BEQ a
.up LDA joy : AND #&FE : STA joy
.a  LDA #KEY_DOWN : JSR key_down : BEQ b : LDA joy : AND #&FD : STA joy
.b  LDA #KEY_LEFT : JSR key_down : BEQ c : LDA joy : AND #&FB : STA joy
.c  LDA #KEY_RIGHT : JSR key_down : BEQ d : LDA joy : AND #&F7 : STA joy
.d  RTS
}

\ Simplified controls (not the C64's momentum pushes): Z / X left / right,
\ @ up, / down move Gilby straight away and he coasts to a stop; RETURN fires
\ the way he last moved.
KEY_RET = &49
.lastjoy EQUB &FE
.bp_input
{
    LDA grace : BEQ go
    RTS
.go
    JSR bp_read_keys
    LDA joy : AND #15 : CMP #15 : BEQ fire
    LDA joy : STA lastjoy
    LDA #4 : STA decay
    LDX #8 : LDA joy : AND #15
.f  CMP dirs,X : BEQ got
    DEX : BNE f
.got
    LDA frames,X : STA g_frame
    LDA joy : AND #1 : BNE cd
    LDA #4 : STA speed : BNE hz
.cd LDA joy : AND #2 : BNE hz
    LDA #&FC : STA speed
.hz LDA joy : AND #4 : BNE cr
    LDA #&FD : STA mvx : BNE fire
.cr LDA joy : AND #8 : BNE fire
    LDA #3 : STA mvx
.fire
    LDA bul_timer : BEQ chk
    DEC bul_timer : RTS
.chk
    LDA #KEY_RET : JSR key_down : BEQ out
    LDA #6 : STA bul_timer
    JSR bp_spawn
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
    PLA : JMP b2                \ (the tiles' pushes are off: they fought the keys)
    AND #15 : BEQ b1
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
    JMP bp_react
}



\ state a new bonus phase starts with
.bp_init2
{
    JSR bp_quiet
    LDX #2 : LDA #0
.bz2 STA bl_y,X : DEX : BPL bz2
    LDA #0 : STA bp_fin : STA timer : STA ib_fr : STA LIFEFLAG : STA snd_t
    LDA #1 : STA ib_bonus
    LDA #0
    LDA #&20 : STA clock
    LDX #7 : LDA #0
.f1 STA face_shape,X : DEX : BPL f1
    LDX #NOBJ - 1
.o1 LDA #0 : STA o_on,X : STA s_on,X : DEX : BPL o1
    JMP bp_ib_init
}
.ib_bonus EQUB 1

\ ---------------------------------------------------------------
\ The end screens (MODE 1 text; the rainbow is the palette moving)
\ ---------------------------------------------------------------
.bp_quiet
{
    LDA #&9F : JSR sn_write
    LDA #&BF : JSR sn_write
    LDA #&DF : JSR sn_write
    LDA #&FF : JMP sn_write
}

\ A = pitch (a bigger number is lower)
.bp_tone
{
    PHA : AND #&0F : ORA #&C0 : JSR sn_write
    PLA : LSR A : LSR A : LSR A : LSR A : JSR sn_write
    LDA #&D2 : JMP sn_write
}

.bp_wait
{
    STX wcount
.w  LDA #19 : JSR OSBYTE_VSYNC
    DEC wcount : BNE w
    RTS
}
.wcount EQUB 0

\ X = column, Y = row
.bp_tab
{
    LDA #31 : JSR OSWRCH
    TXA : JSR OSWRCH
    TYA : JMP OSWRCH
}

\ src = a zero-ended string
.bp_print
{
    LDY #0
.l  LDA (src),Y : BEQ d
    JSR OSWRCH : INY : BNE l
.d  RTS
}

.bp_screen
{
    LDX #0
.v  LDA vdu_scr,X : JSR OSWRCH
    INX : CPX #vdu_scr_end - vdu_scr : BNE v
    RTS
.vdu_scr
    EQUB 22, 1
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0
.vdu_scr_end
}

\ X/Y = the string, A = its column: seven rows of it, three colours
.bp_block
{
    STX src : STY src + 1 : STA tcol
    LDA #0 : STA rr
.r  LDX tcol : LDA rr : CLC : ADC #4 : TAY : JSR bp_tab
    LDA #17 : JSR OSWRCH
    LDX rr : LDA colours,X : JSR OSWRCH
    JSR bp_print
    INC rr : LDA rr : CMP #7 : BNE r
    RTS
.colours EQUB 1, 2, 3, 1, 2, 3, 1
}
.tcol EQUB 0
.rr   EQUB 0
.rphase EQUB 0

\ the colours of the rainbow
.bp_rainbow
{
    LDX #1
.l  STX tmp
    LDA #19 : JSR OSWRCH : LDA tmp : JSR OSWRCH
    LDA tmp : ASL A : CLC : ADC rphase : AND #7 : TAY
    LDA rb,Y : JSR OSWRCH
    LDA #0 : JSR OSWRCH : JSR OSWRCH : JSR OSWRCH
    LDX tmp : INX : CPX #4 : BNE l
    RTS
.rb EQUB 1, 3, 2, 6, 4, 5, 7, 4
}

\ one frame of waiting with the rainbow moving
.bp_rwait
{
    LDA #19 : JSR OSBYTE_VSYNC
    LDA rframe : AND #3 : BNE s
    INC rphase : JSR bp_rainbow
.s  INC rframe
    RTS
}
.rframe EQUB 0

.txt_sorry EQUS " SORRY!!   NO BONUS!! ", 0
.txt_cong  EQUS "CONGOATULATIONS... STAND BY TO COP BONUS", 0
.txt_bounty EQUS "CURRENT BONUS BOUNTY: ", 0
.txt_timer EQUS "TIMER BONUS", 0
.txt_iball EQUS "IBALL BONUS", 0

\ CollisionsUsedUp: SORRY!! NO BONUS!!
.bp_sorry
{
    JSR bp_screen
    LDX #LO(txt_sorry) : LDY #HI(txt_sorry) : LDA #9 : JSR bp_block
    LDA #0 : STA rframe
    LDX #0 : STX tmp2
.lp JSR bp_rwait
    LDA tmp2 : LSR A : CLC : ADC #20 : JSR bp_tone
    INC tmp2 : LDA tmp2 : CMP #160 : BNE lp
    JMP bp_quiet
}

\ add one to the bounty
.bp_badd
{
    LDX #6
.l  INC BOUNTY,X : LDA BOUNTY,X : CMP #&3A : BNE d
    LDA #&30 : STA BOUNTY,X
    DEX : BPL l
.d  RTS
}

.bp_bshow
{
    LDX #22 : LDY #18 : JSR bp_tab
    LDA #17 : JSR OSWRCH : LDA #3 : JSR OSWRCH
    LDX #0
.l  LDA BOUNTY,X : JSR OSWRCH
    INX : CPX #7 : BNE l
    RTS
}

\ A = the times to count up (0 is 256, as on the C64), X = frames each
.bp_count
{
    STX cwait : STA cnt
.lp
    JSR bp_badd : JSR bp_bshow
    JSR bp_rand : AND #&3F : CLC : ADC #&10 : JSR bp_tone
    LDX cwait : JSR bp_wait
    DEC cnt : BNE lp
    JMP bp_quiet
}
.cwait EQUB 0

\ DisplayBonusBountyScreen
.bp_bounty
{
    LDA #1 : STA LIFEFLAG : INC cur_src
    JSR bp_screen
    LDX #LO(txt_cong) : LDY #HI(txt_cong) : LDA #0 : JSR bp_block
    LDX #0 : LDY #18 : JSR bp_tab
    LDA #17 : JSR OSWRCH : LDA #3 : JSR OSWRCH
    LDA #LO(txt_bounty) : STA src : LDA #HI(txt_bounty) : STA src + 1 : JSR bp_print
    JSR bp_bshow
    LDX #14 : LDY #14 : JSR bp_tab
    LDA #17 : JSR OSWRCH : LDA #2 : JSR OSWRCH
    LDA #LO(txt_timer) : STA src : LDA #HI(txt_timer) : STA src + 1 : JSR bp_print
    LDA timer : LDX #1 : JSR bp_count
    LDX #14 : LDY #14 : JSR bp_tab
    LDA #17 : JSR OSWRCH : LDA #1 : JSR OSWRCH
    LDA #LO(txt_iball) : STA src : LDA #HI(txt_iball) : STA src + 1 : JSR bp_print
    LDA ib_bonus : LDX #4 : JSR bp_count
    LDA #0 : STA rframe
    LDX #0 : STX tmp2
.lp JSR bp_rwait
    INC tmp2 : LDA tmp2 : CMP #120 : BNE lp
    RTS
}

\ ---------------------------------------------------------------
\ BP_ReactToGilbyCollidingWithWall: A = the tile's effect
\ ---------------------------------------------------------------
.bp_react
{
    CMP #&20 : BNE n21
    LDA mvx : BEQ s1 : BMI m1 : LDA #&FD : BNE s1
.m1 LDA #3
.s1 STA mvx
    LDA speed : BEQ s2 : BMI m2 : LDA #&FD : BNE s2
.m2 LDA #3
.s2 STA speed
    LDA #0 : JMP bp_sound
.n21
    CMP #&21 : BNE n22
    LDA mvx : EOR #&FF : CLC : ADC #1 : STA mvx
    LDA speed : EOR #&FF : CLC : ADC #1 : STA speed
    LDA #3 : STA col_timer
    LDA #1 : JMP bp_sound
.n22
    CMP #&22 : BNE n23
    LDA #1 : STA bp_fin : RTS
.n23
    RTS                         \ (the conveyor tiles $23-$26 are off: they overrode the keys)
.n23b
    CMP #&23 : BNE n24
    LDA #7 : STA speed : LDA #0 : JMP bp_sound
.n24
    CMP #&24 : BNE n25
    LDA #&F9 : STA speed : LDA #0 : JMP bp_sound
.n25
    CMP #&25 : BNE n26
    LDA #7 : STA mvx : LDA #0 : JMP bp_sound
.n26
    CMP #&26 : BNE out
    LDA #&F9 : STA mvx : LDA #0 : JMP bp_sound
.out RTS
}

\ BP_UpdateBonusRoundTimer: a tick every 32 frames
.bp_timer
{
    DEC clock : BNE out
    LDA #&20 : STA clock
    DEC timer : LDA timer : CMP #1 : BNE out
    INC timer
.out RTS
}

\ RegisterCollisionOnLickerShips: lose a face
.bp_hit
{
    LDA #2 : JSR bp_sound
    LDX collisions : LDA #2 : STA face_shape,X
    DEC collisions
    LDA #1 : STA pdirty : STA pdirty + 1
    JMP bp_render_panel
}

\ A = 0 thud, 1 bounce, 2 hit: a short noise burst on the sound chip
.bp_sound
{
    TAX
    LDA snd_len,X : STA snd_t
    LDA snd_fr,X : STA snd_f
    LDA #0 : STA snd_act
    RTS
.snd_len EQUB 3, 4, 9
.snd_fr  EQUB &E6, &E5, &E4
}
.snd_t EQUB 0
.snd_f EQUB 0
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
\ once a frame: channel 3 noise while snd_t runs
.bp_sound_tick
{
.fx
    LDA snd_t : BEQ quiet
    DEC snd_t
    LDA snd_act : BNE out               \ (writing the noise register again every frame made it screech)
    LDA snd_f : JSR sn_write
    LDA #&F4 : JSR sn_write             \ the noise channel's volume
    LDA #1 : STA snd_act
.out RTS
.quiet
    LDA snd_act : BEQ out
    LDA #0 : STA snd_act
    LDA #&FF : JMP sn_write
}
.tune_t EQUB 0
.tune_i EQUB 0
\ the enhanced version's little tune: two arpeggios (SN periods)
.tune_lo EQUB 143, 139, 143, 143, 143, 139, 143, 139, 139, 134, 140, 133, 140, 134, 139, 134
.tune_hi EQUB 29, 23, 19, 14, 19, 23, 29, 23, 26, 22, 17, 13, 17, 22, 26, 22
.snd_act EQUB 0

\ ---------------------------------------------------------------
\ The iBall: one head with three followers, a trail of 64 positions
\ ---------------------------------------------------------------
.ibx_lo   EQUB 0
.ibx_hi   EQUB 0
.iby      EQUB &40
.ib_state EQUB 0                \ aC356
.ib_t     EQUB 0                \ aC41C
.ib_dx    EQUB 0                \ aC423
.ib_dy    EQUB 0                \ aC424
.ib_xt    EQUB 0                \ aC41F
.ib_xc    EQUB 0                \ aC420
.ib_yt    EQUB 0                \ aC421
.ib_yc    EQUB 0                \ aC422
.ib_idx   EQUB 0                \ aC425
.ib_maxx  EQUB 0                \ aC3BD
.ib_maxy  EQUB 0                \ aC3BE
.ib_delay EQUB 1                \ aC3BF
.ib_blink EQUB 0                \ aC5FE
.ib_stun  EQUB 0                \ aC676
.ib_fr    EQUB 0
.ib_fc    EQUB 5                \ aC5DB
.bp_fin   EQUB 0                \ aAEC0
.timer    EQUB 0                \ bpBonusRoundTimer
.clock    EQUB &20
.stunlen  EQUB 0                \ aB4A9
.xh SKIP 64
.yh SKIP 64
.mh SKIP 64
.ib_off EQUB 0, 3, 6, 9
.stun_tab EQUB &A0, &80, &60, &50, &48, &40, &30, &28, &20, &18, &10, &0C, &08, &04, &02, &01

\ sC358: the iBall's first appearance
.bp_ib_init
{
    JSR bp_rand : STA ibx_lo
    LDA #0 : STA ibx_hi
    LDA #&40 : STA iby
    JSR bp_maxspeeds
    LDX #63
.lp LDA ibx_lo : STA xh,X
    LDA iby : STA yh,X
    LDA #0 : STA mh,X
    DEX : BPL lp
    LDA #1 : STA ib_delay : STA ib_state
    LDA #6 : STA ib_blink
    LDA #0 : STA ib_stun : STA ib_idx : STA ib_fr
    LDA cur_src : AND #15 : TAX : LDA stun_tab,X : STA stunlen
    RTS
}

.bp_maxspeeds
{
    JSR bp_rand : AND #7 : CLC : ADC #3 : STA ib_maxx
    JSR bp_rand : AND #7 : CLC : ADC #3 : STA ib_maxy
    RTS
}

.bp_crme
{
    JSR bp_rand : AND #&7F : CLC : ADC #&10 : STA ib_t
    RTS
}

\ x/2 of the iBall into tmp
.bp_ibhalf
{
    LDA ibx_hi : LSR A : LDA ibx_lo : ROR A : STA tmp
    RTS
}

\ sC677
.bp_negv
{
    LDA ib_dx : EOR #&FF : CLC : ADC #1 : STA ib_dx
    LDA ib_dy : EOR #&FF : CLC : ADC #1 : STA ib_dy
    RTS
}

\ sC5A5: accelerate sideways towards Gilby
.bp_accx
{
    JSR bp_ibhalf
    LDA gx_hi : LSR A : LDA gx_lo : ROR A
    CMP tmp : BMI left
    LDA ib_maxx : CMP ib_dx : BEQ out
    INC ib_dx
.out RTS
.left
    LDA ib_maxx : EOR #&FF : CLC : ADC #1 : STA tmp2 : CMP ib_dx : BEQ out
    DEC ib_dx
    RTS
}

\ sC57D: accelerate up or down towards Gilby's height
.bp_accy
{
    LDA #&70 : CMP iby : BMI below
    LDA ib_dy : CMP ib_maxy : BEQ out
    INC ib_dy
.out RTS
.below
    LDA ib_maxy : EOR #&FF : CLC : ADC #1 : STA tmp2 : CMP ib_dy : BEQ out
    DEC ib_dy
    RTS
}

\ BP_FollowGilbyMovement: the iBall catches Gilby
.bp_follow
{
    LDA ib_stun : BNE out
    JSR bp_ibhalf
    LDA gx_hi : LSR A : LDA gx_lo : ROR A
    SEC : SBC tmp : BPL p1
    EOR #&FF : CLC : ADC #1
.p1 CMP #&0C : BPL out
    LDA iby : SEC : SBC #&70 : BPL p2
    EOR #&FF : CLC : ADC #1
.p2 CMP #&0C : BPL out
    LDA mvx : PHA : LDA ib_dx : STA mvx : PLA : STA ib_dx
    LDA speed : PHA : LDA ib_dy : STA speed : PLA : STA ib_dy
    LDA #&10 : STA ib_delay
    JMP bp_hit
.out RTS
}

\ BP_CalculateMovementOfEnemySprites
.bp_enemy
{
    LDA grace : BNE s3
    LDA ib_delay : BEQ fol
    DEC ib_delay : BNE s3
.fol
    JSR bp_follow
.s3
    LDA ib_state : BNE go
    RTS
.go
    CMP #1 : BNE run
    JSR bp_ib_record
    INC ib_state
    LDA #0 : STA ib_dx : STA ib_dy
    LDA #&0A : STA ib_idx
    JSR bp_rand : AND #3 : CLC : ADC #3 : STA ib_xt : STA ib_xc
    JSR bp_rand : AND #3 : CLC : ADC #3 : STA ib_yt : STA ib_yc
    JMP bp_crme
.run
    DEC ib_t : BNE mv
    JSR bp_maxspeeds
    JSR bp_crme
    JSR bp_rand : AND #7 : SEC : SBC #4 : STA ib_dy
    JSR bp_rand : AND #8 : SEC : SBC #4 : STA ib_dx
    LDA #1 : STA ib_blink
.mv
    LDA ib_stun : BEQ a1
    DEC ib_stun
.a1 DEC ib_xc : BNE a2
    LDA ib_xt : STA ib_xc : JSR bp_accx
.a2 DEC ib_yc : BNE a3
    LDA ib_yt : STA ib_yc : JSR bp_accy
.a3 LDA ib_stun : BEQ a4
    JSR bp_negv
.a4 LDA ib_dx : BMI xneg
    CLC : ADC ibx_lo : STA ibx_lo
    LDA #0 : ADC ibx_hi : AND #1 : STA ibx_hi
    JMP ymove
.xneg
    EOR #&FF : STA tmp : INC tmp
    LDA ibx_lo : SEC : SBC tmp : STA ibx_lo
    LDA ibx_hi : SBC #0 : CMP #&FF : BNE xs
    LDA #0 : STA ib_dx : STA ibx_lo
.xs STA ibx_hi
.ymove
    LDA iby : CLC : ADC ib_dy : STA iby
    AND #&F0 : CMP #&20 : BNE yb
    LDA ib_dy : EOR #&FF : CLC : ADC #1 : STA ib_dy
    LDA #&30 : STA iby : BNE ydone
.yb CMP #&B0 : BNE ydone
    LDA ib_dy : EOR #&FF : CLC : ADC #1 : STA ib_dy
    LDA #&AF : STA iby
.ydone
    LDA ib_stun : BEQ bp_ib_record
    JSR bp_negv
    \ falls into bp_ib_record
}

\ RecalculateIBallXYPositions: add to the trail, then place the four pictures
.bp_ib_record
{
    LDX ib_idx
    LDA ibx_lo : STA xh,X
    LDA iby : STA yh,X
    LDA ibx_hi : STA mh,X
    INX : TXA : PHA
    JSR bp_ib_objs
    PLA : AND #&3F : STA ib_idx
    RTS
}

\ BP_UpdateEnemyIBallPosition: objects 1-4
.bp_ib_objs
{
    LDY #0
.lp
    LDA ib_idx : SEC : SBC ib_off,Y : AND #&3F : TAX
    LDA mh,X : LSR A : LDA xh,X : ROR A : LSR A
    SEC : SBC #6 : BCC hide
    CMP #75 : BCS hide
    STA o_x + 1,Y
    LDA yh,X : SEC : SBC #34 : STA o_y + 1,Y
    LDA ib_fr : LDX ib_stun : BEQ nb : CLC : ADC #4
.nb CLC : ADC #32 : STA o_img + 1,Y
    LDA #1 : STA o_on + 1,Y
    BNE nx
.hide
    LDA #0 : STA o_on + 1,Y
.nx INY : CPY #4 : BNE lp
    \ BP_UpdateCurrentIBallSpriteFrame
    DEC ib_fc : BNE out
    LDA #5 : STA ib_fc
    LDA ib_blink : BEQ out
    INC ib_fr : LDA ib_fr : CMP #4 : BNE out
    LDA #0 : STA ib_fr
    DEC ib_blink
.out RTS
}


\ ---------------------------------------------------------------
\ Gilby's shots: three bullets (objects 5-7), fired the way he is pushed
\ ---------------------------------------------------------------
.bl_y  EQUB 0, 0, 0
.bl_xl EQUB 0, 0, 0
.bl_xh EQUB 0, 0, 0
.bl_t  EQUB 0, 0, 0
.bl_vx EQUB 0, 0, 0
.bl_vy EQUB 0, 0, 0
.bslot EQUB 0
.tvx   EQUB 0
.tvy   EQUB 0

.bp_spawn
{
    LDX #2
.f  LDA bl_y,X : BEQ got
    DEX : BPL f
    RTS
.got
    LDA gx_lo : STA bl_xl,X : LDA gx_hi : STA bl_xh,X
    LDA #&70 : STA bl_y,X
    LDA #&10 : STA bl_t,X
    LDA #0 : STA bl_vy,X : STA bl_vx,X
    LDA lastjoy : AND #1 : BNE nd
    LDA #&FD : STA bl_vy,X : BNE hz
.nd LDA lastjoy : AND #2 : BNE hz
    LDA #3 : STA bl_vy,X
.hz LDA lastjoy : AND #4 : BNE nr
    LDA #&FD : STA bl_vx,X : RTS
.nr LDA lastjoy : AND #8 : BNE out
    LDA #3 : STA bl_vx,X
.out RTS
}

\ BP_UpdateBulletSprites
.bp_bullets
{
    LDX #2
.lp
    STX bslot
    LDA bl_y,X : BNE live
    LDA #0 : STA o_on + 5,X
    JMP nx
.live
    \ the tile under it decides how it drifts
    LDA bl_xh,X : LSR A : LDA bl_xl,X : ROR A
    SEC : SBC #6 : LSR A : LSR A : TAY
    LDA bl_y,X : SEC : SBC #&26 : LSR A : LSR A : LSR A
    CLC : ADC top : AND #31 : TAX
    LDA mirlo,X : STA mp : LDA mirhi,X : STA mp + 1
    LDA (mp),Y : AND #&3F : TAY
    LDX bslot
    LDA bl_vx,X : STA tvx
    LDA bl_vy,X : STA tvy
    LDA bp_effects,Y : AND #15 : BEQ e1
    CMP #15 : BNE e0
    INC tvy : INC tvy : INC tvy : INC tvy
.e0 DEC tvy : DEC tvy
.e1 LDA bp_effects,Y : AND #&F0 : BEQ e2
    CMP #&F0 : BEQ e3
    INC tvx : INC tvx : INC tvx : INC tvx
.e3 DEC tvx : DEC tvx
.e2
    LDA tvx : BPL px
    LDA #&FF : BNE pw
.px LDA #0
.pw STA tmp
    LDA bl_xl,X : CLC : ADC tvx : STA bl_xl,X
    LDA bl_xh,X : ADC tmp : STA bl_xh,X
    LDA bl_y,X : CLC : ADC tvy : STA bl_y,X
    DEC bl_t,X : BNE show
    LDA #0 : STA bl_y,X : STA bl_vx,X : STA bl_vy,X
    STA o_on + 5,X
    JMP nx
.show
    \ the picture: column x/4 - 6, line y - 34, if it is on the screen
    LDA bl_xh,X : LSR A : LDA bl_xl,X : ROR A : LSR A
    SEC : SBC #6 : BCC hide
    CMP #75 : BCS hide
    STA o_x + 5,X
    LDA bl_y,X : SEC : SBC #34 : BCC hide
    CMP #141 : BCS hide
    STA o_y + 5,X
    LDA #40 : STA o_img + 5,X
    LDA #1 : STA o_on + 5,X
    BNE nx
.hide
    LDA #0 : STA o_on + 5,X
.nx
    LDX bslot
    DEX : BMI done
    JMP lp
.done RTS
}

\ sC5FF: a bullet that meets the iBall stuns it
.bp_hitcheck
{
    LDX #2
.lp
    LDA bl_y,X : BEQ nx
    SEC : SBC iby : BPL a1
    EOR #&FF : CLC : ADC #1
.a1 CMP #&10 : BPL nx
    LDA bl_xh,X : LSR A : LDA bl_xl,X : ROR A : STA tmp
    LDA ibx_hi : LSR A : LDA ibx_lo : ROR A
    SEC : SBC tmp : BPL a2
    EOR #&FF : CLC : ADC #1
.a2 CMP #&10 : BPL nx
    LDA #0 : STA bl_y,X : STA o_on + 5,X
    LDA stunlen : STA ib_stun
    LDA #4 : STA ib_blink
    INC ib_bonus : BNE ok
    DEC ib_bonus
.ok STX bslot2
    LDA #2 : JSR bp_sound
    LDX bslot2
.nx DEX : BPL lp
    RTS
.bslot2 EQUB 0
}

\ ---------------------------------------------------------------
\ Sprites: 24 x 21 pictures, 6 bytes x 21 lines, drawn into the screen with
\ their background saved. Objects: 0 Gilby, 1-4 the iBall. (The faces along
\ the bottom are not sprites here: they are a panel copied into three
\ ring rows each time the window moves.)
\ ---------------------------------------------------------------
NOBJ = 8
SPR_LINES = 21
SPR_BYTES = 6
SPR_SIZE  = SPR_LINES * SPR_BYTES
SAVEBASE  = &0E00               \ NOBJ x 126 bytes of saved background
GILBY_Y   = 78                  \ top line of Gilby in the window (sprite y $80 on the C64)

.o_on    SKIP NOBJ              \ 1: shown
.o_x     SKIP NOBJ              \ byte column
.o_y     SKIP NOBJ              \ window line of the top
.o_img   SKIP NOBJ              \ picture
.s_on    SKIP NOBJ * 2          \ drawn now (two sets: one for each screen buffer)
.s_x     SKIP NOBJ * 2
.s_y     SKIP NOBJ * 2
.s_img   SKIP NOBJ * 2
.s_top   SKIP NOBJ * 2          \ the window's top row when drawn
.sb      EQUB 0                 \ 0 or NOBJ: the bbuf buffer's set
.si      EQUB 0
.bbuf    EQUB 1                 \ the buffer the CPU draws into (0 main, 1 shadow)
.hb_top  EQUB 0, 0              \ the top row each buffer has been brought up to
.pdirty  EQUB 1, 1              \ the faces need drawing in this buffer
.ob      EQUB 0

.sv_lo FOR o, 0, NOBJ * 2 - 1 : EQUB LO(SAVEBASE + o * SPR_SIZE) : NEXT
.sv_hi FOR o, 0, NOBJ * 2 - 1 : EQUB HI(SAVEBASE + o * SPR_SIZE) : NEXT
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

\ X = object: draw it, keeping what is under it. The picture is cut into
\ pieces that lie in one character row each; every piece patches the
\ unrolled line code below with the row's screen addresses.
.yy EQUB 0
.wl EQUB 0
.rem EQUB 0
.segn EQUB 0
.seg_x EQUB 0

\ dst = the address of byte column 0 of the sprite on this window line's
\ character row (the line within it comes from X)
.bp_row_base
{
    LDA wl : LSR A : LSR A : LSR A : CLC : ADC top : AND #31 : TAX
    LDA rowlo,X : CLC : ADC sp_xoff : STA dst
    LDA rowhi,X : ADC sp_xoff + 1 : STA dst + 1
    RTS
}

\ A = lines wanted in this piece: the lines left in the character row, at most
.bp_seg_len
{
    LDA wl : AND #7 : STA seg_x
    EOR #7 : CLC : ADC #1
    CMP rem : BCC ok
    LDA rem
.ok STA segn
    LDA rem : SEC : SBC segn : STA rem
    LDA wl : CLC : ADC segn : STA wl
    RTS
}

.bp_draw_obj
{
    STX ob
    TXA : CLC : ADC sb : STA si
    LDX ob : LDY si
    LDA o_x,X : STA s_x,Y : JSR bp_set_xoff
    LDX ob : LDY si
    LDA top : STA s_top,Y
    LDA o_y,X : STA s_y,Y
    LDA o_img,X : STA s_img,Y : TAY
    JSR bp_crop
    LDA img_dlo,Y : STA gd : LDA img_dhi,Y : STA gd + 1
    LDA bp_img_mask,Y : TAY
    LDA msk_lo,Y : STA gm : LDA msk_hi,Y : STA gm + 1
    LDY si
    LDA sv_lo,Y : STA sv : LDA sv_hi,Y : STA sv + 1
    LDA #1 : STA s_on,Y
.seg
    JSR bp_row_base
    JSR bp_patch_draw
    JSR bp_seg_len
    LDX seg_x : LDY yy
    JSR dl_line
    STY yy
    LDA rem : BNE seg
    RTS
}

\ Y = picture: wl = its first used line, rem = lines used, yy = their data index
\ bp_crop takes the window line from o_y,X, bp_crop2 from A
.bp_crop
    LDA o_y,X
.bp_crop2
    CLC : ADC bp_l0,Y : STA wl
    LDA bp_l1,Y : SEC : SBC bp_l0,Y : CLC : ADC #1 : STA rem
    LDA bp_l0,Y : ASL A : STA tmp : ASL A : CLC : ADC tmp : STA yy
    RTS

.bp_patch_draw
{
    LDX #0
.lp
    LDA dst : STA dl_units + 1,X : STA dl_units + 10,X
    LDA dst + 1 : STA dl_units + 2,X : STA dl_units + 11,X
    LDA dst : CLC : ADC #8 : STA dst : BCC nc : INC dst + 1
.nc TXA : CLC : ADC #13 : TAX : CPX #(13 * SPR_BYTES) : BNE lp
    RTS
}

\ segn lines of 6 bytes: X = line in the character row, Y = data index
.dl_line
.dl_units
FOR uc, 0, SPR_BYTES - 1
    LDA &FFFF,X : STA (sv),Y : AND (gm),Y : ORA (gd),Y : STA &FFFF,X : INY
NEXT
    INX : DEC segn : BNE dl_line
    RTS

\ X = object: put back what it covered in this buffer
.bp_erase_obj
{
    STX ob
    TXA : CLC : ADC sb : STA si : TAY
    LDA #0 : STA s_on,Y
    LDA s_x,Y : JSR bp_set_xoff
    LDY si
    LDA sv_lo,Y : STA sv : LDA sv_hi,Y : STA sv + 1
    LDA s_y,Y : STA tmp2 : LDA s_img,Y : TAY
    LDA tmp2 : JSR bp_crop2
.seg
    JSR bp_row_base
    JSR bp_patch_erase
    JSR bp_seg_len
    LDX seg_x : LDY yy
    JSR el_line
    STY yy
    LDA rem : BNE seg
    RTS
}

.bp_patch_erase
{
    LDX #0
.lp
    LDA dst : STA el_units + 3,X
    LDA dst + 1 : STA el_units + 4,X
    LDA dst : CLC : ADC #8 : STA dst : BCC nc : INC dst + 1
.nc INX : INX : INX : INX : INX : INX : CPX #(6 * SPR_BYTES) : BNE lp
    RTS
}

.el_line
.el_units
FOR uc, 0, SPR_BYTES - 1
    LDA (sv),Y : STA &FFFF,X : INY
NEXT
    INX : DEC segn : BNE el_line
    RTS


\ if anything changed (a picture, or the window) every picture comes off
\ (last drawn first) and they all go on again
.bp_erase_all
{
    LDX bbuf : LDA top : CMP hb_top,X : BNE chg
    LDX #NOBJ - 1
.chk
    TXA : CLC : ADC sb : TAY
    LDA s_on,Y : BEQ off
    LDA o_on,X : BEQ chg
    LDA o_x,X : CMP s_x,Y : BNE chg
    LDA o_y,X : CMP s_y,Y : BNE chg
    LDA o_img,X : CMP s_img,Y : BNE chg
    BEQ nx
.off
    LDA o_on,X : BNE chg
.nx DEX : BPL chk
    RTS
.chg
    JMP bp_erase_drawn
}

.bp_erase_drawn
{
    LDA top : PHA
    LDX #NOBJ - 1
.lp
    TXA : CLC : ADC sb : TAY
    LDA s_on,Y : BEQ n2
    LDA s_top,Y : STA top
    STX ob2 : JSR bp_erase_obj : LDX ob2
.n2 DEX : BPL lp
    PLA : STA top
    RTS
.ob2 EQUB 0
}

.bp_draw_all
{
    LDX #0
.lp
    TXA : CLC : ADC sb : TAY
    LDA o_on,X : BEQ nx
    LDA s_on,Y : BNE nx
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
\ Bring the bbuf buffer's rows and faces up to the window the game is at now
.bp_sync
{
    LDX bbuf : LDA hb_top,X : STA oldt
    LDA top : SEC : SBC oldt : AND #31 : STA sy_d
    BEQ same
    JMP moved
.same
    LDA pdirty,X : BEQ nope
    JMP put
.nope RTS
.moved
    LDA sy_d : CMP #16 : BCS up
    \ the content moved up sy_d rows: the first rows of the old faces go black
    CMP #3 : BCC dm : LDA #3
.dm TAX : LDA #PANEL_ROW : JSR clrn
    LDA #0 : STA sy_k
.bl LDA oldt : CLC : ADC #25 : CLC : ADC sy_k : AND #31 : TAX : JSR bp_blank_row
    INC sy_k : LDA sy_k : CMP sy_d : BNE bl
    LDA #0 : STA sy_k
.dn LDA oldt : CLC : ADC #19 : CLC : ADC sy_k : AND #31 : TAX : JSR bp_draw_row
    INC sy_k : LDA sy_k : CMP sy_d : BNE dn
    JMP put
.up
    \ the content moved down sy_e rows: sy_e new rows at the top, sy_e rows blanked below
    LDA #32 : SEC : SBC sy_d : STA sy_e
    CMP #3 : BCC um : LDA #3
.um STA tmp3 : TAX
    LDA #3 : SEC : SBC tmp3 : CLC : ADC #PANEL_ROW : JSR clrn
    LDA #0 : STA sy_k
.u1 LDA top : CLC : ADC sy_k : AND #31 : TAX : JSR bp_draw_row
    LDA top : CLC : ADC #19 : CLC : ADC sy_k : AND #31 : TAX : JSR bp_blank_row
    INC sy_k : LDA sy_k : CMP sy_e : BNE u1
.put
    JSR bp_panel_put
    LDX bbuf : LDA top : STA hb_top,X : LDA #0 : STA pdirty,X
.out RTS
\ black the three face rows of the old window
.clrn
    CLC : ADC oldt : AND #31 : STA tmp3
    STX sy_k
.c1 LDA tmp3 : JSR bp_panel_clear
    INC tmp3 : LDA tmp3 : AND #31 : STA tmp3
    DEC sy_k : BNE c1
    RTS
.oldt EQUB 0
.sy_d EQUB 0
.sy_e EQUB 0
.sy_k EQUB 0
.tmp3 EQUB 0
}

\ Just after a vsync: show the buffer just drawn (its window start and the
\ shadow/main switch together), and draw into the other
.fbits EQUB 1, 4
.bp_flip
{
    LDX top
    LDA crtc_hi,X : STA PEND_HI
    LDA crtc_lo,X : STA PEND_LO
    LDA bbuf : EOR #1 : STA bbuf
    LDA &FE34 : AND #&FA : LDX bbuf : ORA fbits,X : STA PEND_ACC
    LDA #1 : STA PEND
.sp LDA PEND : BNE sp               \ the vsync event (below) does the switch
    RTS
}

.bp_select
{
    SEI
    LDA &FE34 : AND #&FA
    LDX bbuf : ORA bits,X
    STA &FE34
    CLI
    RTS
.bits EQUB 1, 4                 \ bbuf 0: CPU main, show shadow; bbuf 1: CPU shadow, show main
}

.bp_frame
{
    INC &0BFC
    LDA elapsed : STA nlog
.lg
    JSR bp_scroll
    JSR bp_input
    JSR bp_move
    JSR bp_auto
    JSR bp_collide
    JSR bp_timer
    JSR bp_hitcheck
    JSR bp_enemy
    JSR bp_bullets
    DEC nlog : BEQ lgd
    JMP lg
.lgd
    JSR bp_sound_tick
    JSR bp_place
    LDX bbuf : LDA sbase,X : STA sb
    JSR bp_erase_all
    JSR bp_sync
    JMP bp_draw_all
.sbase EQUB 0, NOBJ
.nlog EQUB 0
}
.elapsed EQUB 1

\ vsync events count frames in &0BFB (the game logic runs once per frame
\ that has gone by, however long drawing took)
VSYNCS = &0BFB
\ (not &0BF0-&0BF6: that is BOUNTY, kept from one bonus phase to the next.
\ The flip state once lived there and turned the bounty into control codes.)
PEND = &0BE0                    \ a flip waits to be done at the next vsync
PEND_HI = &0BE1
PEND_LO = &0BE2
PEND_ACC = &0BE3
LASTV = &0BE4                   \ VSYNCS when the last flip was done
.ev_code
    CMP #4 : BNE evr
    INC VSYNCS
    LDA PEND : BEQ evr
    LDA VSYNCS : SEC : SBC LASTV : CMP #2 : BCC evr     \ (at least two vsyncs between flips)
    PHA
    LDA #12 : STA &FE00 : LDA PEND_HI : STA &FE01
    LDA #13 : STA &FE00 : LDA PEND_LO : STA &FE01
    LDA PEND_ACC : STA &FE34
    LDA #0 : STA PEND
    PLA
.evr RTS
.ev_end
ASSERT &0BA0 + ev_end - ev_code <= PEND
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
    LDA #0 : STA PEND
    LDA VSYNCS : STA LASTV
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

ALIGN 256
INCLUDE "build/bonus_data.asm"
.bonus_end
SAVE "BONUS", &8000, bonus_end
