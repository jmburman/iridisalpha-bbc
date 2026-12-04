\ The title screen's moving parts, loaded as TITLEX into &0400-&07F4,
\ which the game uses for ship save blocks (so the title loads it each time):
\ the starfield, the Gilby caterpillar and the cycling colours of the
\ bottom half's palette. Called from title.asm (bank 4).
\
\ The caterpillar is drawn with the beam out of the way. The picture is
\ MODE 2 down to line 95 and the text below; the sprites are in lines
\ 152-194, which the beam reaches (40 + line) x 64us after the vsync.
\ tx_frame, right after the title's mode split (6ms), moves everything and
\ draws it; tx_erase, at the end of the loop, waits until the beam has gone
\ past (15ms) and takes it away again, last drawn first.

TX_ORG  = &0400
SAVE_AT = &0A00                 \ the caterpillar's save areas (planar, see below)
WORK    = &0B00                 \ the frame being drawn: 4 columns of data, 4 of mask

tp = &B0                        \ 2: screen pointer
tq = &B2                        \ 2: temporary

ORG TX_ORG
GUARD &07F4

.tx_start
.tx_frame JMP frame
.tx_erase JMP erase
.tx_init  JMP init

\ ---- the bottom half's palette: logical 1 takes the next rainbow colour
.pal
{
    LDA phase : AND #15 : TAY
    LDA title_rainbow,Y : EOR #7 : STA gv + 1
    LDA phase : CLC : ADC #8 : AND #15 : TAY
    LDA title_rainbow,Y : EOR #7 : STA gv + 2       \ logical 2: the opposite colour
    LDX #15
.lp
    LDA tx_ixh,X : STA tmpv
    LDY tx_grp,X : LDA gv,Y : ORA tmpv : STA tx_pal1,X
    DEX : BPL lp
    RTS
}
.gv   EQUB 7, 0, 6, 0
.tmpv EQUB 0

.frame
{
    JSR title_keys              \ hs_data.asm (bank 4)
    JSR pal
    JSR stars
    LDA gph : CMP #1 : BNE still
    JSR cater_move
    JMP cater_draw
.still
    RTS
}
\ 0: erase it (late in the frame), 1: move and draw it (early in the next),
\ 2: leave it alone. So it is on screen for 2 frames in 3, and only the
\ frame in which it is away can show a tear.
.gph EQUB 0

\ tp += column * 8 (A = column)
.add_col
{
    STA tq : LDA #0
    ASL tq : ROL A : ASL tq : ROL A : ASL tq : ROL A
    STA tq + 1
    LDA tp : CLC : ADC tq : STA tp
    LDA tp + 1 : ADC tq + 1 : STA tp + 1
    RTS
}

\ tp = the screen address of line A, column 0 (MODE 1 rows from &3000)
.line_addr
{
    PHA
    LSR A : LSR A : LSR A : TAY
    PLA : AND #7 : CLC : ADC row_lo,Y : STA tp
    LDA row_hi,Y : STA tp + 1
    RTS
}
.row_lo FOR r, 0, 31 : EQUB LO(&3000 + r * 640) : NEXT
.row_hi FOR r, 0, 31 : EQUB HI(&3000 + r * 640) : NEXT

\ ---- the starfield: 3 pixel dashes of two lines, drawn into empty bytes
\ only, which move right 4 pixels every ts_rate frames
TNS = 9
.stars
{
    LDX #TNS - 1
.sl
    DEC s_cnt,X : BNE sn
    LDA ts_rate,X : STA s_cnt,X
    JSR s_erase
    INC ts_col,X : LDA ts_col,X : CMP #80 : BCC ok
    LDA #0 : STA ts_col,X
.ok
    JSR s_draw
.sn
    DEX : BPL sl
    RTS
}
.s_addr
{
    LDA ts_line,X : JSR line_addr
    LDA ts_col,X : JMP add_col
}
.s_draw
{
    LDA #0 : STA s_on,X
    JSR s_addr
    LDY #0 : LDA (tp),Y : BNE d1
    LDA ts_pat,X : STA (tp),Y
    LDA #1 : STA s_on,X
.d1
    LDY #1 : LDA (tp),Y : BNE d2
    LDA ts_pat,X : STA (tp),Y
    LDA s_on,X : ORA #2 : STA s_on,X
.d2
    RTS
}
.s_erase
{
    LDA s_on,X : BEQ done
    JSR s_addr
    LDA s_on,X : LSR A : BCC e1
    LDY #0 : LDA (tp),Y : CMP ts_pat,X : BNE e1
    LDA #0 : STA (tp),Y
.e1
    LDA s_on,X : AND #2 : BEQ e2
    LDY #1 : LDA (tp),Y : CMP ts_pat,X : BNE e2
    LDA #0 : STA (tp),Y
.e2
    LDA #0 : STA s_on,X
.done
    RTS
}
.s_cnt EQUB 1, 1, 1, 1, 1, 1, 1, 1, 1
.s_on  EQUB 0, 0, 0, 0, 0, 0, 0, 0, 0

\ ---- the caterpillar: the C64's jumping Gilbies (RecalculateJumpingGilbyPositions)
NG = 5
.cater_move
{
    LDX #NG - 1
.cm
    LDA gil_y0,X : SEC : SBC gil_o0,X : STA gil_y0,X
    DEC gil_o0,X : LDA gil_o0,X : CMP #&F8 : BNE m1
    LDA #8 : STA gil_o0,X
    LDA #&D0 : STA gil_y0,X
.m1
    INC gil_x0,X : LDA gil_x0,X : CMP #&C0 : BNE m2
    LDA #8 : STA gil_x0,X
.m2
    DEX : BPL cm
    RTS
}

\ tp = where sprite X's line 0, column 0 goes; C = 1 if it is on screen
.place
{
    LDA gil_x0,X : CMP #10 : BCC no : CMP #164 : BCS no
    LSR A : SEC : SBC #5 : STA tcol
    LDA gil_y0,X : SEC : SBC #18
    JSR line_addr
    LDA tcol : JSR add_col
    SEC : RTS
.no
    CLC : RTS
}
.tcol EQUB 0

\ point the draw and erase loops at sprite X's save area: column k of it
\ is at SAVE_AT + k * 64 + X * 12
.patch
{
    JSR patch_colour
    LDA save_off,X
    STA sv0 + 1 : STA rv0 + 1 : CLC : ADC #64
    STA sv1 + 1 : STA rv1 + 1 : CLC : ADC #64
    STA sv2 + 1 : STA rv2 + 1 : CLC : ADC #64
    STA sv3 + 1 : STA rv3 + 1
    RTS
}
.save_off EQUB 0, 12, 24, 36, 48

.cater_draw
{
    INC gtick
    LDA gtick : LSR A : LSR A : AND #3
    CMP cur_f : BEQ same
    STA cur_f : TAY
    LDA fr_lo,Y : STA tq : LDA fr_hi,Y : STA tq + 1
    LDY #95
.cp
    LDA (tq),Y : STA WORK,Y : DEY : BPL cp
    JSR gil_swap
.same
    LDX #NG - 1
.cd
    LDA #0 : STA g_on,X
    STX gi
    JSR place : BCC nx
    JSR patch
    LDX gi
    LDA tp : STA gp_lo,X : LDA tp + 1 : STA gp_hi,X
    LDA #1 : STA g_on,X
    JSR g_draw
.nx
    LDX gi
    DEX : BPL cd
    RTS
}
.gtick EQUB 0
.cur_f EQUB &FF
.gi    EQUB 0
.g_on  EQUB 0, 0, 0, 0, 0
.gp_lo EQUB 0, 0, 0, 0, 0
.gp_hi EQUB 0, 0, 0, 0, 0
.fr_lo FOR f, 0, 3 : EQUB LO(gil_data + f * 96) : NEXT
.fr_hi FOR f, 0, 3 : EQUB HI(gil_data + f * 96) : NEXT

\ tp = tp + the next line's offset (a character row is 8 lines of 1 byte)
.next_line
{
    LDA tp : AND #7 : CMP #7 : BEQ nr
    INC tp : RTS
.nr
    LDA tp : CLC : ADC #&79 : STA tp
    LDA tp + 1 : ADC #2 : STA tp + 1
    RTS
}

\ Save what is on screen, mask it, add the sprite: 12 lines of 4 bytes
.g_draw
    LDX #0
.gdl
    LDY #0  : LDA (tp),Y
.sv0 STA &0A00,X
    AND WORK + 48,X : .od0 ORA WORK,X : STA (tp),Y
    LDY #8  : LDA (tp),Y
.sv1 STA &0A00,X
    AND WORK + 60,X : .od1 ORA WORK + 12,X : STA (tp),Y
    LDY #16 : LDA (tp),Y
.sv2 STA &0A00,X
    AND WORK + 72,X : .od2 ORA WORK + 24,X : STA (tp),Y
    LDY #24 : LDA (tp),Y
.sv3 STA &0A00,X
    AND WORK + 84,X : .od3 ORA WORK + 36,X : STA (tp),Y
    JSR next_line
    INX : CPX #12 : BNE gdl
    RTS
.g_erase
    LDX #0
.gel
    LDY #0  : .rv0 LDA &0A00,X : STA (tp),Y
    LDY #8  : .rv1 LDA &0A00,X : STA (tp),Y
    LDY #16 : .rv2 LDA &0A00,X : STA (tp),Y
    LDY #24 : .rv3 LDA &0A00,X : STA (tp),Y
    JSR next_line
    INX : CPX #12 : BNE gel
    RTS

\ once the beam is past the sprites (T2 started at the split: 7964us, so
\ T2 high = &E5 is 15ms after the vsync), take them away, first drawn last
.erase
{
    LDA gph : BEQ now
    CMP #2 : BNE next
    LDA #&FF : STA gph
.next
    INC gph
    RTS
.now
.wait
    LDA UVIA_T2CH : CMP #&E5 : BCS wait
    LDX #0
.el
    STX gi
    LDA g_on,X : BEQ nx
    LDA gp_lo,X : STA tp : LDA gp_hi,X : STA tp + 1
    JSR patch
    JSR g_erase
    LDX gi
    LDA #0 : STA g_on,X
.nx
    LDX gi
    INX : CPX #NG : BNE el
    INC gph
    RTS
}

\ titleScreenColorsArray as BBC colours: red, orange (red), yellow, green,
\ light blue, purple, blue, grey 1 (white), then back
.title_rainbow
    EQUB 1, 1, 3, 2, 6, 5, 4, 7, 7, 4, 5, 6, 2, 3, 1, 1
\ ULA palette for MODE 2: (logical << 4) OR (physical EOR 7)
.title_pal2
    EQUB &07, &16, &24, &35, &41, &52, &63, &77
    EQUB &87, &97, &A7, &B7, &C7, &D7, &E0, &F7

\ the caterpillar's pictures are a file of their own, TITLEG, at &0F00
.init
    LDX #LO(load_g) : LDY #HI(load_g)
    JSR OSCLI
    JMP title_draw_diff
.load_g EQUS "LOAD TITLEG F00", 13
GILDATA = &0F00

INCLUDE "build/titlex_data.asm"
.tx_end
PRINT "TITLEX ends at", ~tx_end, "free", &07F4 - tx_end
SAVE "TITLEX", tx_start, tx_end

CLEAR GILDATA, GILDATA + 512
ORG GILDATA
.gil_start
INCLUDE "build/titleg_data.asm"
\ the same picture with logical colours 1 and 2 swapped (nibbles swapped)
.gil_swap
{
    LDY #47
.sw
    LDA WORK,Y
    CMP #&80 : ROL A : CMP #&80 : ROL A : CMP #&80 : ROL A : CMP #&80 : ROL A
    STA WORK + 96,Y : DEY : BPL sw
    RTS
}
\ every other segment is drawn in the other colour (WORK + 96 holds its data)
.patch_colour
{
    TXA : AND #1 : BEQ a0
    LDA #96 : BNE a1
.a0 LDA #0
.a1 CLC : ADC #LO(WORK) : STA od0 + 1
    CLC : ADC #12 : STA od1 + 1
    CLC : ADC #12 : STA od2 + 1
    CLC : ADC #12 : STA od3 + 1
    RTS
}

.gil_end
SAVE "TITLEG", gil_start, gil_end
