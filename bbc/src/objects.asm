\ Sprites for the slice: the two Gilbies and six saucers, drawn by the
\ compiled routines from tools/make_sprites.py (sideways RAM, &9800).
\
\ Sprites only fly in the skies for now: TOP (lines 0-47) above the upper
\ planet and BOTTOM lines 128-175 below the lower one. Those areas are
\ black apart from the stars, so a sprite is erased by zeroing the bytes
\ it covered, and the stars are plotted again every frame.
\
\ Each screen buffer remembers what it drew (er_*), because the buffer
\ being drawn into last showed the sprites from two frames ago.

SPR_TABLE = &9800       \ see tools/make_sprites.py; image numbers are in
SPR_LO    = SPR_TABLE           \ build/sprite_defs.asm
SPR_HI    = SPR_TABLE + &80
SPR_H     = SPR_TABLE + &100
SPR_W     = SPR_TABLE + &180
SPR_FIRST = SPR_TABLE + &200
SPR_BANK  = SPR_TABLE + &280
SPR_LAST  = SPR_TABLE + &300
SPR_RLO   = SPR_TABLE + &380
SPR_RHI   = SPR_TABLE + &400

NUM_OBJ  = 8            \ 0 = Gilby, 1 = lower Gilby, 2-4 saucers, 5-7 lower saucers
MAX_X    = 160 - 14     \ widest sprite is 7 bytes when shifted
LOW_MIRROR = 187        \ lower y = LOW_MIRROR - upper y mirrors a sprite box
                        \ about the middle of the screen (display line
                        \ L shows as 175 - L)
SAUCER_TOP = 12         \ saucer y range: drawn lines 2 to 45
SAUCER_BOTTOM = 50

\ ---------------------------------------------------------------
\ Per frame: move everything, then erase and redraw the hidden buffer

.update_objects
{
    \ Gilby (gilby.asm), and the lower Gilby mirrored
    JSR gilby_frame
    LDA g_sprite : STA obj_img
    TAX : LDA gilby_lower,X : STA obj_img+1
    LDA g_y : SEC : SBC #58 - BOX_OFFSET : STA obj_y
    LDA #GILBY_X : STA obj_x
    \ the world scrolls at Gilby's speed (C64 sign: positive = left)
    LDA #0 : SEC : SBC c_speed : STA speed

    \ Saucers: own drift, minus the world's movement, bouncing up and down
    LDX #2
.saucer
    LDA moved : ASL A : STA tmp         \ pixels the world moved this frame
    SEC
    LDA obj_x,X : SBC tmp
    CLC : ADC obj_dx,X
    \ wrap round the screen width; the step is at most a few pixels, so
    \ a result of 200 or more went below 0
    CMP #MAX_X + 1 : BCC x_ok
    CMP #200 : BCS below
    SEC : SBC #MAX_X + 1        \ (CMP #200 left C = 0)
    JMP x_ok
.below
    CLC : ADC #MAX_X + 1
.x_ok
    STA obj_x,X
    \ y bounce
    LDA obj_y,X : CLC : ADC obj_dy,X : STA obj_y,X
    CMP #SAUCER_TOP : BCC flip_dy
    CMP #SAUCER_BOTTOM : BCC y_ok
.flip_dy
    LDA #0 : SEC : SBC obj_dy,X : STA obj_dy,X
.y_ok
    INX
    CPX #5
    BNE saucer

    \ The lower sky mirrors the upper one, both ways
    LDX #0
    JSR mirror
    LDX #2
.mirrors
    JSR mirror
    INX
    CPX #5
    BNE mirrors
    RTS

\ object X+1 (or X+3 for saucers) = object X mirrored into the lower sky
.mirror
    TXA : BNE saucer_pair
    LDY #1
    BNE do_mirror
.saucer_pair
    TXA : CLC : ADC #3 : TAY
    LDA #IMG_SAUCER : STA obj_img,Y
.do_mirror
    LDA #160 - 12 : SEC : SBC obj_x,X : STA obj_x,Y
    LDA #LOW_MIRROR : SEC : SBC obj_y,X : STA obj_y,Y
    RTS
}

\ Remove what the hidden buffer showed last time, newest first, by
\ running each sprite's restore routine: it puts back the bytes its draw
\ routine saved (see tools/make_sprites.py). This must run before
\ sync_back scrolls the buffer, while the band memory and line tables
\ still match what was drawn.
.erase_objects
{
    LDX #NUM_OBJ - 1
.obj
    STX slot
    TXA : CLC : ADC ebase : TAX
    LDY er_r,X : BEQ next
    LDA #0 : STA er_r,X
    DEY
    LDA SPR_RLO,Y : STA sp_vec
    LDA SPR_RHI,Y : STA sp_vec+1
    LDA er_ll,X : STA sp_lines : STA sp_lineh
    LDA er_lh,X : STA sp_lines+1
    LDA er_hh,X : STA sp_lineh+1
    LDA er_xl,X : STA sp_x
    LDA er_xh,X : STA sp_x+1
    JSR call_sprite
.next
    LDX slot
    DEX
    BPL obj
    RTS
}

\ Call the sprite routine at sp_vec for routine index Y, in its own
\ sideways RAM bank; keeps X (the save area)
.call_sprite
{
    LDA SPR_BANK,Y
    CMP #DATA_BANK
    BNE other_bank
    CLC
    JMP (sp_vec)
.other_bank
    \ page in the routine's bank, then the planet data's again
    STA ROMSEL_COPY : STA ROMSEL
    CLC
    JSR call
    LDA #DATA_BANK : STA ROMSEL_COPY : STA ROMSEL
    RTS
.call
    JMP (sp_vec)
}

\ Per frame, before erasing: point the line tables, the sprite routines'
\ pointers and ebase at the hidden buffer's own copies
.select_tables
{
    LDA back : ASL A : ASL A : CLC : ADC #HI(LINES)
    STA tlo+1
    ADC #1
    STA thi+1
    LDA back : ASL A : ASL A : ASL A : STA ebase
    RTS
}

\ Fill both buffers' tables from the template: normal, and reversed
\ (entry 255 - L for line L) for drawing upside down
.init_tables
{
    LDX #0
.lp
    TXA : EOR #&FF : TAY
    LDA line_lo,X
    STA LINES,X : STA LINES + &400,X
    STA LINES + &200,Y : STA LINES + &600,Y
    LDA line_hi,X
    STA LINES + &100,X : STA LINES + &500,X
    STA LINES + &300,Y : STA LINES + &700,Y
    INX
    BNE lp
    LDA #0 : STA tlo : STA thi : STA trlo : STA trhi
    RTS
}

\ After sync_back: the band lines of the hidden buffer's tables follow its
\ scroll offsets (up_ofs, lo_ofs). Only the Gilbies go over the bands:
\ the upper one uses the normal table, the lower one (upside down) both.
\ Each character row starts on a multiple of 8, so a row's 8 lines share
\ a high byte and their low bytes never carry. Each buffer has its own
\ unrolled row routines, so every store is a plain indexed one.
.update_band_lines
{
    JSR upper_ptr
    LDX #UPPER_LINE
.urow
    CLC
    LDA ptr
    LDY back : BNE u1
    JSR band_row_0
    JMP unext
.u1
    JSR band_row_1
.unext
    JSR next_row
    TXA : CLC : ADC #8 : TAX
    CPX #UPPER_LINE + 32
    BNE urow

    JSR lower_ptr
    LDX #LOWER_LINE
.lrow
    TXA : EOR #&FF : SEC : SBC #7 : TAY     \ reversed index of line X+7
    LDA back : BNE l1
    CLC : LDA ptr
    JSR band_lrow_0
    JMP lnext
.l1
    CLC : LDA ptr
    JSR band_lrow_1
.lnext
    JSR next_row
    TXA : CLC : ADC #8 : TAX
    CPX #LOWER_LINE + 32
    BNE lrow
    RTS

.next_row
    CLC
    LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
    RTS
}

\ One upper band row: lines X to X+7 start at A (low, C = 0) and ptr+1
MACRO BAND_ROW base
    FOR k, 0, 7
        STA base + k,X
        IF k < 7
            ADC #1
        ENDIF
    NEXT
    LDA ptr+1
    FOR k, 0, 7
        STA base + &100 + k,X
    NEXT
    RTS
ENDMACRO

\ One lower band row: also into the reversed tables, from index Y down
MACRO BAND_LROW base
    FOR k, 0, 7
        STA base + k,X
        STA base + &200 + 7 - k,Y
        IF k < 7
            ADC #1
        ENDIF
    NEXT
    LDA ptr+1
    FOR k, 0, 7
        STA base + &100 + k,X
        STA base + &300 + 7 - k,Y
    NEXT
    RTS
ENDMACRO

.band_row_0  BAND_ROW LINES
.band_row_1  BAND_ROW LINES + &400
.band_lrow_0 BAND_LROW LINES
.band_lrow_1 BAND_LROW LINES + &400

\ Draw every object into the hidden buffer and remember it there
.draw_objects
{
    LDX #0
.obj
    STX slot
    JSR draw_one
    LDX slot
    INX
    CPX #NUM_OBJ
    BNE obj
    RTS
}

.draw_one
{
    \ routine index = image * 2 + (x AND 1)
    LDA obj_x,X : AND #1 : STA tmp
    LDA obj_img,X : ASL A : ORA tmp : TAY
    LDA SPR_LO,Y : STA sp_vec
    LDA SPR_HI,Y : STA sp_vec+1
    \ sp_x = (x DIV 2) * 8
    LDA #0 : STA sp_x+1
    LDA obj_x,X : AND #&FE
    ASL A : ROL sp_x+1
    ASL A : ROL sp_x+1
    STA sp_x
    \ line table pointers. The lower planet's sprites (slots 1 and 5-7)
    \ are drawn upside down by reading the table backwards: their sprite
    \ row k lands on line y + 4 - k instead of y - 16 + k.
    LDA slot : CMP #1 : BEQ flipped
    CMP #5 : BCS flipped
    LDA obj_y,X : CLC : ADC SPR_FIRST,Y
    STA sp_lines : STA sp_lineh
    LDA tlo+1 : STA sp_lines+1
    LDA thi+1 : STA sp_lineh+1
    JMP record
.flipped
    \ start at the reversed table's index for the bottom line,
    \ 255 - (y - 12 - first)
    LDA #11 : SEC : SBC obj_y,X : CLC : ADC SPR_FIRST,Y
    STA sp_lines : STA sp_lineh
    LDA tlo+1 : CLC : ADC #2 : STA sp_lines+1
    ADC #1 : STA sp_lineh+1
.record
    \ remember it for erasing this buffer next time; X = save area
    TXA : CLC : ADC ebase : TAX
    TYA : CLC : ADC #1 : STA er_r,X
    LDA sp_lines : STA er_ll,X
    LDA sp_lines+1 : STA er_lh,X
    LDA sp_lineh+1 : STA er_hh,X
    LDA sp_x : STA er_xl,X
    LDA sp_x+1 : STA er_xh,X
    JMP call_sprite
}

\ Plot the stars (all fixed for now) into the hidden buffer. Sprites put
\ back what they cover, so this only runs when a buffer is built.
.plot_stars
    FOR j, 0, 71
        LDA #((j MOD 4 = 0) AND &AA) OR ((j MOD 4 = 1) AND &55) OR ((j MOD 4 = 2) AND &22) OR ((j MOD 4 = 3) AND &14)
        STA TOP_ADDR + 53 * j
    NEXT
    RTS

\ ---------------------------------------------------------------
\ Object state: Gilby, lower Gilby, three saucers, three lower saucers

.obj_img EQUB IMG_GILBY_RIGHT, IMG_GILBY_LEFT, IMG_SAUCER, IMG_SAUCER, IMG_SAUCER
         EQUB IMG_SAUCER, IMG_SAUCER, IMG_SAUCER
.obj_x   EQUB 67, 81, 20, 70, 120, 0, 0, 0
.obj_y   EQUB 0, 0, 16, 30, 44, 0, 0, 0
.obj_dx  EQUB 0, 0, 1, LO(-1), 2, 0, 0, 0
.obj_dy  EQUB 0, 0, 1, LO(-1), 1, 0, 0, 0

\ What each buffer drew: index = buffer * 8 + object (= save area)
.er_r  SKIP 16          \ routine index + 1, or 0 for nothing drawn
.er_ll SKIP 16          \ sp_lines low (= sp_lineh low)
.er_lh SKIP 16          \ sp_lines high
.er_hh SKIP 16          \ sp_lineh high
.er_xl SKIP 16
.er_xh SKIP 16

\ Template for the screen address of each display line. Band lines are
\ filled in per buffer by update_band_lines; lines past the bottom sky
\ point at a spare page so a stray sprite can't hurt the panel.
SPARE = &0900           \ RS423 and cassette buffers, unused here
UPPER_LINE = 48         \ first display line of each band
LOWER_LINE = 96
LINES  = &1200          \ line tables, 4 pages per buffer (&1200-&19FF):
                        \ lo, hi, reversed lo, reversed hi
ALIGN &100
.line_lo
    FOR l, 0, 255
        r = l DIV 8
        a = ((r < 6) AND (TOP_ADDR + r * ROW_BYTES + (l MOD 8))) OR ((r >= 6) AND (r < 10) AND SPARE) OR ((r >= 10) AND (r < 12) AND (MID_ADDR + (r - 10) * ROW_BYTES + (l MOD 8))) OR ((r >= 12) AND (r < 16) AND SPARE) OR ((r >= 16) AND (r < 22) AND (BOTTOM_ADDR + (r - 16) * ROW_BYTES + (l MOD 8))) OR ((r >= 22) AND SPARE)
        EQUB LO(a)
    NEXT
.line_hi
    FOR l, 0, 255
        r = l DIV 8
        a = ((r < 6) AND (TOP_ADDR + r * ROW_BYTES + (l MOD 8))) OR ((r >= 6) AND (r < 10) AND SPARE) OR ((r >= 10) AND (r < 12) AND (MID_ADDR + (r - 10) * ROW_BYTES + (l MOD 8))) OR ((r >= 12) AND (r < 16) AND SPARE) OR ((r >= 16) AND (r < 22) AND (BOTTOM_ADDR + (r - 16) * ROW_BYTES + (l MOD 8))) OR ((r >= 22) AND SPARE)
        EQUB HI(a)
    NEXT
