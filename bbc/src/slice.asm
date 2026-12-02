\ Iridis Alpha for the BBC Master 128
\ Step 3: playable slice, part 1 - the real planet 1 surface, scrolling
\ by hardware in both bands, under keyboard control.
\
\ Keys: Z = fly left, X = fly right. Speed builds up while held.
\
\ Needs PLANET1 (tools/make_planet.py) loaded into sideways RAM bank 4
\ at &8000; !BOOT does *SRLOAD PLANET1 8000 4.

OSWRCH  = &FFEE
OSBYTE  = &FFF4
ROMSEL  = &FE30
ROMSEL_COPY = &F4

INCLUDE "bbc/src/split_defs.asm"

DATA_BANK = 4
TILES_UP  = &8000       \ 64 tiles x 16 bytes
TILES_LO  = &8400       \ same, flipped vertically
MAP       = &8800       \ 4 layers x &400 char codes (0-63)
PLANET_BYTES = 984 * 2  \ surface length in byte columns

MID_OFS   = SLACK_STEPS DIV 2

KEY_Z     = &9E         \ INKEY -98
KEY_X     = &BD         \ INKEY -67

MAX_SPEED = 24          \ in 1/16 byte per frame: 1.5 bytes/frame max

\ zero page
ptr     = &70           \ screen pointer
src     = &72           \ tile pointer
mp      = &74           \ map pointer
wx      = &76           \ 2: world byte column at the upper band's left edge
yc      = &78           \ 2: byte column being drawn
up_ofs  = &7A           \ 2: upper band offset in steps (0..280)
lo_ofs  = &7C           \ 2: lower band offset in steps (0..280)
speed   = &7E           \ signed, 1/16 byte per frame
frac    = &7F           \ signed sub-byte position
rowc    = &80
col     = &81
tmp     = &82           \ 2
decay   = &84

ORG &1900
GUARD &3000

.start
    LDA #22 : JSR OSWRCH
    LDA #2  : JSR OSWRCH
    LDX #0
.vdu
    LDA vdu_init,X
    JSR OSWRCH
    INX
    CPX #vdu_init_end - vdu_init
    BNE vdu

    \ Page in the planet data
    SEI
    LDA #DATA_BANK : STA ROMSEL_COPY : STA ROMSEL
    CLI

    JSR draw_static

    LDA #0 : STA wx : STA wx+1 : STA speed : STA frac : STA decay
    LDA #LO(MID_OFS) : STA up_ofs : STA lo_ofs
    LDA #HI(MID_OFS) : STA up_ofs+1 : STA lo_ofs+1
    JSR redraw_upper
    JSR redraw_lower

    JSR split_start

.main_loop
    LDA #19 : JSR OSBYTE        \ wait for vsync
    JSR read_keys
    JSR move_world
    JMP main_loop

INCLUDE "bbc/src/split.asm"

\ ---------------------------------------------------------------
\ Controls

.read_keys
{
    LDA #&81 : LDX #KEY_Z : LDY #&FF : JSR OSBYTE
    CPX #&FF
    BNE not_left
    LDA speed
    CMP #LO(-MAX_SPEED)
    BEQ done
    DEC speed
    JMP done
.not_left
    LDA #&81 : LDX #KEY_X : LDY #&FF : JSR OSBYTE
    CPX #&FF
    BNE not_right
    LDA speed
    CMP #MAX_SPEED
    BEQ done
    INC speed
    JMP done
.not_right
    \ no key: drift back towards a standstill every 4 frames
    INC decay
    LDA decay
    AND #3
    BNE done
    LDA speed
    BEQ done
    BMI neg
    DEC speed
    JMP done
.neg
    INC speed
.done
    RTS
}

\ frac += speed, then step the world one byte column per 16 units
.move_world
{
    CLC
    LDA frac
    ADC speed
    STA frac
.again
    LDA frac
    BMI negative
    CMP #16
    BCC done
    SEC : SBC #16 : STA frac
    JSR step_right
    JMP again
.negative
    CMP #LO(-15)
    BCS done                    \ -15..-1: not a full step yet
    CLC : ADC #16 : STA frac
    JSR step_left
    JMP again
.done
    RTS
}

\ ---------------------------------------------------------------
\ Scrolling. Flying right moves the world right: the upper band scrolls
\ left (new column on its right) and the mirrored lower band scrolls
\ right (new column on its left). Both new columns show world column
\ wx + 79.

.step_right
{
    \ wx = wx + 1 (wrap)
    INC wx : BNE nc : INC wx+1
.nc
    LDA wx+1 : CMP #HI(PLANET_BYTES) : BNE w_ok
    LDA wx : CMP #LO(PLANET_BYTES) : BNE w_ok
    LDA #0 : STA wx : STA wx+1
.w_ok
    \ upper band: offset + 1
    INC up_ofs : BNE nc2 : INC up_ofs+1
.nc2
    LDA up_ofs+1 : CMP #HI(SLACK_STEPS + 1) : BNE up_ok
    LDA up_ofs : CMP #LO(SLACK_STEPS + 1) : BNE up_ok
    JSR reset_upper
    JMP lower
.up_ok
    JSR set_upper
    LDA #79 : JSR world_col     \ yc = wx + 79
    JSR upper_ptr
    LDA #79 : JSR ptr_add_col
    JSR draw_upper_col
.lower
    \ lower band: offset - 1
    LDA lo_ofs : ORA lo_ofs+1
    BNE lo_ok
    JMP reset_lower
.lo_ok
    LDA lo_ofs : BNE nb : DEC lo_ofs+1
.nb
    DEC lo_ofs
    JSR set_lower
    LDA #79 : JSR world_col
    JSR lower_ptr
    JMP draw_lower_col
}

.step_left
{
    \ wx = wx - 1 (wrap)
    LDA wx : ORA wx+1 : BNE dec_ok
    LDA #LO(PLANET_BYTES) : STA wx
    LDA #HI(PLANET_BYTES) : STA wx+1
.dec_ok
    LDA wx : BNE nb : DEC wx+1
.nb
    DEC wx
    \ upper band: offset - 1
    LDA up_ofs : ORA up_ofs+1
    BNE up_ok
    JSR reset_upper
    JMP lower
.up_ok
    LDA up_ofs : BNE nb2 : DEC up_ofs+1
.nb2
    DEC up_ofs
    JSR set_upper
    LDA #0 : JSR world_col      \ yc = wx
    JSR upper_ptr
    JSR draw_upper_col
.lower
    \ lower band: offset + 1
    INC lo_ofs : BNE nc : INC lo_ofs+1
.nc
    LDA lo_ofs+1 : CMP #HI(SLACK_STEPS + 1) : BNE lo_ok
    LDA lo_ofs : CMP #LO(SLACK_STEPS + 1) : BNE lo_ok
    JMP reset_lower
.lo_ok
    JSR set_lower
    LDA #0 : JSR world_col
    JSR lower_ptr
    LDA #79 : JSR ptr_add_col
    JMP draw_lower_col
}

.reset_upper
    LDA #LO(MID_OFS) : STA up_ofs
    LDA #HI(MID_OFS) : STA up_ofs+1
    JMP redraw_upper

.reset_lower
    LDA #LO(MID_OFS) : STA lo_ofs
    LDA #HI(MID_OFS) : STA lo_ofs+1
    JMP redraw_lower

\ Tell the split engine where the bands start now
.set_upper
{
    CLC
    LDA up_ofs   : ADC #LO(UPPER_BASE DIV 8) : TAY
    LDA up_ofs+1 : ADC #HI(UPPER_BASE DIV 8)
    SEI
    STA split_upper_hi
    STY split_upper_lo
    CLI
    RTS
}

.set_lower
{
    CLC
    LDA lo_ofs   : ADC #LO(LOWER_BASE DIV 8) : TAY
    LDA lo_ofs+1 : ADC #HI(LOWER_BASE DIV 8)
    SEI
    STA split_lower_hi
    STY split_lower_lo
    CLI
    RTS
}

\ ptr = band start address (CRTC value x 8)
.upper_ptr
{
    LDA up_ofs : STA ptr
    LDA up_ofs+1 : STA ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    CLC
    LDA ptr : ADC #LO(UPPER_BASE) : STA ptr
    LDA ptr+1 : ADC #HI(UPPER_BASE) : STA ptr+1
    RTS
}

.lower_ptr
{
    LDA lo_ofs : STA ptr
    LDA lo_ofs+1 : STA ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    CLC
    LDA ptr : ADC #LO(LOWER_BASE) : STA ptr
    LDA ptr+1 : ADC #HI(LOWER_BASE) : STA ptr+1
    RTS
}

\ ptr += A * 8 (A = byte column 0..79)
.ptr_add_col
{
    STA tmp
    LDA #0 : STA tmp+1
    ASL tmp : ROL tmp+1
    ASL tmp : ROL tmp+1
    ASL tmp : ROL tmp+1
    CLC
    LDA ptr : ADC tmp : STA ptr
    LDA ptr+1 : ADC tmp+1 : STA ptr+1
    RTS
}

\ yc = (wx + A) MOD PLANET_BYTES
.world_col
{
    CLC
    ADC wx : STA yc
    LDA wx+1 : ADC #0 : STA yc+1
    LDA yc+1 : CMP #HI(PLANET_BYTES) : BCC ok
    BNE sub
    LDA yc : CMP #LO(PLANET_BYTES) : BCC ok
.sub
    SEC
    LDA yc : SBC #LO(PLANET_BYTES) : STA yc
    LDA yc+1 : SBC #HI(PLANET_BYTES) : STA yc+1
.ok
    RTS
}

\ Full band redraws (on reset, about 24ms each)
.redraw_upper
{
    JSR set_upper
    LDA #0 : STA col
.lp
    LDA col : JSR world_col
    JSR upper_ptr
    LDA col : JSR ptr_add_col
    JSR draw_upper_col
    INC col
    LDA col : CMP #80
    BNE lp
    RTS
}

.redraw_lower
{
    JSR set_lower
    LDA #0 : STA col
.lp
    LDA #79 : SEC : SBC col     \ lower column j shows world column wx+79-j
    JSR world_col
    JSR lower_ptr
    LDA col : JSR ptr_add_col
    JSR draw_lower_col
    INC col
    LDA col : CMP #80
    BNE lp
    RTS
}

\ mp = map entry for char yc DIV 2 in layer 0
.map_ptr
{
    LDA yc+1 : LSR A : STA mp+1
    LDA yc : ROR A : STA mp
    LDA mp+1 : CLC : ADC #HI(MAP) : STA mp+1
    RTS
}

\ Copy one 8-byte half-tile from src to ptr, then ptr moves down one row
MACRO COPY8
    FOR l, 0, 7
        LDY #l
        LDA (src),Y
        STA (ptr),Y
    NEXT
    CLC
    LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
ENDMACRO

\ Upper band column: rows 0-3 = layers 0-3, normal tiles, half = yc AND 1
.draw_upper_col
{
    JSR map_ptr
    LDA #0 : STA rowc
.lp
    LDY #0
    LDA (mp),Y                  \ char 0..63
    \ src = TILES_UP + ch*16 + half*8
    STA tmp
    LSR A : LSR A : LSR A : LSR A
    CLC : ADC #HI(TILES_UP)
    STA src+1
    LDA tmp
    ASL A : ASL A : ASL A : ASL A
    STA src
    LDA yc : AND #1
    BEQ left_half
    LDA src : ORA #8 : STA src
.left_half
    COPY8
    \ next layer: map pointer + &400
    LDA mp+1 : CLC : ADC #4 : STA mp+1
    INC rowc
    LDA rowc : CMP #4
    BEQ done
    JMP lp
.done
    RTS
}

\ Lower band column: rows 0-3 = layers 3-0, flipped tiles, and the half
\ is swapped because the columns run right to left.
.draw_lower_col
{
    JSR map_ptr
    LDA mp+1 : CLC : ADC #12 : STA mp+1     \ start at layer 3
    LDA #0 : STA rowc
.lp
    LDY #0
    LDA (mp),Y
    STA tmp
    LSR A : LSR A : LSR A : LSR A
    CLC : ADC #HI(TILES_LO)
    STA src+1
    LDA tmp
    ASL A : ASL A : ASL A : ASL A
    STA src
    LDA yc : AND #1
    BNE left_half
    LDA src : ORA #8 : STA src
.left_half
    COPY8
    LDA mp+1 : SEC : SBC #4 : STA mp+1
    INC rowc
    LDA rowc : CMP #4
    BEQ done
    JMP lp
.done
    RTS
}

\ ---------------------------------------------------------------
\ Static parts: a few stars in TOP and MID, placeholder panel stripes

.draw_static
{
    LDA #LO(TOP_ADDR) : STA ptr
    LDA #HI(TOP_ADDR) : STA ptr+1
    LDX #72
.stars
    TXA : AND #3 : TAY
    LDA star_colours,Y
    LDY #0
    STA (ptr),Y
    CLC
    LDA ptr : ADC #53 : STA ptr
    BCC nc1
    INC ptr+1
.nc1
    DEX
    BNE stars

    LDA #LO(BOTTOM_ADDR) : STA ptr
    LDA #HI(BOTTOM_ADDR) : STA ptr+1
    LDA #9 : STA rowc
.prow
    LDA #80 : STA col
.pcell
    LDX rowc
    LDA panel_colours-1,X
    LDY #7
.pbyte
    STA (ptr),Y
    DEY
    BPL pbyte
    CLC
    LDA ptr : ADC #8 : STA ptr
    BCC nc2
    INC ptr+1
.nc2
    DEC col
    BNE pcell
    DEC rowc
    BNE prow
    RTS
}

.star_colours
    PIX 7, 0 : PIX 0, 6 : PIX 5, 0 : PIX 0, 7
.panel_colours
    PIX 4, 4 : PIX 0, 0 : PIX 6, 6 : PIX 0, 0 : PIX 5, 5
    PIX 0, 0 : PIX 6, 6 : PIX 0, 0 : PIX 4, 4

\ Cursor off; planet 1 palette: C64 brown -> red, light blue -> blue,
\ light green char colour (green in multicolour mode) -> green.
\ Logical 4-7 are left for sprites and the panel.
.vdu_init
    EQUB 23,1,0,0,0,0,0,0,0,0
    EQUB 19,1,1,0,0,0
    EQUB 19,2,4,0,0,0
    EQUB 19,3,2,0,0,0
    EQUB 19,4,4,0,0,0
    EQUB 19,5,5,0,0,0
    EQUB 19,6,6,0,0,0
    EQUB 19,7,7,0,0,0
.vdu_init_end

.end
SAVE "SLICE", start, end
