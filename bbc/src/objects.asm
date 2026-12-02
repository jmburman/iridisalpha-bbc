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

\ Remove what the hidden buffer showed last time, newest first. The
\ Gilbies (slots 0 and 1) can fly over the planets, so they put back the
\ bytes saved from under them; the saucers stay in the black sky and are
\ simply zeroed. This must run before sync_back scrolls the buffer, while
\ the band memory still matches the saved bytes.
.erase_objects
{
    LDX #NUM_OBJ - 1
.obj
    STX slot
    TXA : CLC : ADC ebase : TAY
    LDA er_h,Y : BNE used
    JMP next
.used
    STA rowc
    LDA er_w,Y : STA col        \ 6 or 7 bytes wide
    LDA er_xl,Y : STA sp_x
    LDA er_xh,Y : STA sp_x+1
    LDA er_y,Y : STA eline
    LDA #0 : STA er_h,Y
    CPX #2 : BCS zero_line
    JSR restore_rect
    JMP done_obj
.zero_line
    LDY eline
    CLC
    LDA (tlo),Y : ADC sp_x : STA ptr
    LDA (thi),Y : ADC sp_x+1 : STA ptr+1
    LDA #0
    LDX col : CPX #7 : BNE z6
    LDY #48 : STA (ptr),Y
.z6
    FOR c, 5, 0, -1
        LDY #c * 8 : STA (ptr),Y
    NEXT
    INC eline
    DEC rowc
    BNE zero_line
.done_obj
    LDX slot
.next
    DEX
    BMI done
    JMP obj
.done
    RTS
}

\ Save area for slot (0 or 1) in buffer back: one page each, &0E00-&11FF
\ (A = &0E + back * 2 + slot)

\ Put back the saved bytes under a Gilby (rowc lines, col bytes, from line
\ eline at sp_x)
.rs_line
    LDY eline
    CLC
    LDA (tlo),Y : ADC sp_x : STA ptr
    LDA (thi),Y : ADC sp_x+1 : STA ptr+1
    LDA col : CMP #7 : BNE rs_units + 8
.rs_units
    FOR c, 6, 0, -1
        LDY #c * 8 : LDA &0E00,X : STA (ptr),Y : INX
    NEXT
    INC eline
    DEC rowc
    BNE rs_line
    RTS
.restore_rect
    LDA back : ASL A : ORA slot : CLC : ADC #&0E
    FOR c, 0, 6
        STA rs_units + c * 8 + 4
    NEXT
    LDX #0
    JMP rs_line

\ Save the bytes a Gilby is about to cover (same parameters)
.sv_line
    LDY eline
    CLC
    LDA (tlo),Y : ADC sp_x : STA ptr
    LDA (thi),Y : ADC sp_x+1 : STA ptr+1
    LDA col : CMP #7 : BNE sv_units + 8
.sv_units
    FOR c, 6, 0, -1
        LDY #c * 8 : LDA (ptr),Y : STA &0E00,X : INX
    NEXT
    INC eline
    DEC rowc
    BNE sv_line
    RTS
.save_rect
    LDA back : ASL A : ORA slot : CLC : ADC #&0E
    FOR c, 0, 6
        STA sv_units + c * 8 + 6
    NEXT
    LDX #0
    JMP sv_line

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
\ a high byte and their low bytes never carry.
.update_band_lines
{
    LDA tlo+1 : CLC : ADC #2 : STA trlo+1
    ADC #1 : STA trhi+1
    JSR upper_ptr
    LDY #UPPER_LINE
    LDA #4 : STA rowc
.urow
    LDX #8
    LDA ptr : STA tmp
.uln
    LDA tmp : STA (tlo),Y
    LDA ptr+1 : STA (thi),Y
    INC tmp
    INY
    DEX
    BNE uln
    JSR next_row
    BNE urow

    JSR lower_ptr
    LDY #LOWER_LINE
    LDA #4 : STA rowc
.lrow
    LDX #8
    LDA ptr : STA tmp
.lln
    LDA tmp : STA (tlo),Y
    LDA ptr+1 : STA (thi),Y
    TYA : EOR #&FF : TAY
    LDA tmp : STA (trlo),Y
    LDA ptr+1 : STA (trhi),Y
    TYA : EOR #&FF : TAY
    INC tmp
    INY
    DEX
    BNE lln
    JSR next_row
    BNE lrow
    RTS

.next_row
    CLC
    LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
    DEC rowc
    RTS
}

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
    STA sp_lines : STA sp_lineh : STA top_line
    LDA tlo+1 : STA sp_lines+1
    LDA thi+1 : STA sp_lineh+1
    JMP record
.flipped
    \ start at the reversed table's index for the bottom line,
    \ 255 - (y - 12 - first)
    LDA #11 : SEC : SBC obj_y,X : CLC : ADC SPR_FIRST,Y
    STA sp_lines : STA sp_lineh
    LDA obj_y,X : SEC : SBC #12 : SEC : SBC SPR_LAST,Y : STA top_line
    LDA tlo+1 : CLC : ADC #2 : STA sp_lines+1
    ADC #1 : STA sp_lineh+1
.record
    \ remember it for erasing this buffer next time
    TXA : CLC : ADC ebase : TAX
    LDA top_line : STA er_y,X
    LDA sp_x : STA er_xl,X
    LDA sp_x+1 : STA er_xh,X
    LDA SPR_H,Y : STA er_h,X
    LDA SPR_W,Y : STA er_w,X
    LDA slot : CMP #2 : BCS no_save
    \ a Gilby: save what's underneath first
    LDA SPR_H,Y : STA rowc
    LDA SPR_W,Y : STA col
    LDA top_line : STA eline
    TYA : PHA
    JSR save_rect
    PLA : TAY
.no_save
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

\ Plot the stars (all fixed for now) into the hidden buffer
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

\ What each buffer drew: index = buffer * 8 + object
.er_y  SKIP 16
.er_xl SKIP 16
.er_xh SKIP 16
.er_h  SKIP 16
.er_w  SKIP 16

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
