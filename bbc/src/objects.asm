\ Sprites: the two Gilbies, and the six sprites of each planet that the
\ wave code (waves.asm) moves: two bullets and four attack ships. They are
\ drawn by the compiled routines from tools/make_sprites.py (sideways RAM),
\ which save what they cover and can put it back, so sprites can go over
\ the planets and the stars.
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

\ Slots: 0 = Gilby, 1 = lower Gilby (drawn upside down), 2-7 = the upper
\ planet's C64 sprites 1-6 (bullets 1-2, ships 3-6), 8-13 = the lower
\ planet's. Drawn from slot 13 down to 0, so lower slots are in front,
\ as lower sprite numbers are on the C64.
NUM_OBJ  = 14
HIDDEN   = &FF          \ obj_img for nothing to draw
MAX_X    = 160 - 14     \ widest sprite is 7 bytes when shifted

\ ---------------------------------------------------------------
\ Per frame: move everything, then erase and redraw the hidden buffer

.update_objects
{
    \ Gilby (gilby.asm), and the lower Gilby mirrored
    JSR gilby_frame
    LDA g_sprite : STA obj_img
    TAX : LDA gilby_lower,X : STA obj_img+1
    LDA g_y : SEC : SBC #58 - BOX_OFFSET : STA obj_y
    LDA #187 : SEC : SBC obj_y : STA obj_y+1     \ mirrored box
    LDA #GILBY_X : STA obj_x
    LDA #160 - 12 - GILBY_X : STA obj_x+1
    \ the world scrolls at Gilby's speed (C64 sign: positive = left)
    LDA #0 : SEC : SBC c_speed : STA speed
    RTS
}

\ Remove what the hidden buffer showed last time, in the opposite order to
\ drawing, by running each sprite's restore routine: it puts back the
\ bytes its draw routine saved (see tools/make_sprites.py). This must run
\ before sync_back scrolls the buffer, while the band memory and line
\ tables still match what was drawn.
.erase_objects
{
    LDX #0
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
    LDA er_sx,X : TAX
    JSR call_sprite
.next
    LDX slot
    INX
    CPX #NUM_OBJ
    BNE obj
    RTS
}

\ Point ptr at sprite line Y (C = 0, stays 0): the compact sprite
\ routines call this instead of doing it inline (tools/make_sprites.py)
.sp_line
    LDA (sp_lines),Y : ADC sp_x : STA ptr
    LDA (sp_lineh),Y : ADC sp_x+1 : STA ptr+1
    RTS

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
    LDA back : BEQ e0
    LDA #NUM_OBJ
.e0
    STA ebase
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
    \ nothing to do if this buffer's tables already match its offsets
    LDX back
    LDA up_ofs : CMP bl_up_lo,X : BNE changed
    LDA up_ofs+1 : CMP bl_up_hi,X : BNE changed
    LDA lo_ofs : CMP bl_lo_lo,X : BNE changed
    LDA lo_ofs+1 : CMP bl_lo_hi,X : BNE changed
    RTS
.changed
    LDA up_ofs : STA bl_up_lo,X
    LDA up_ofs+1 : STA bl_up_hi,X
    LDA lo_ofs : STA bl_lo_lo,X
    LDA lo_ofs+1 : STA bl_lo_hi,X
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

\ The offsets each buffer's band line tables were last built for (&FF:
\ never built)
.bl_up_lo EQUB &FF, &FF
.bl_up_hi EQUB &FF, &FF
.bl_lo_lo EQUB &FF, &FF
.bl_lo_hi EQUB &FF, &FF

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
    LDX #NUM_OBJ - 1
.obj
    STX slot
    LDA obj_img,X
    CMP #HIDDEN
    BEQ next
    JSR draw_one
.next
    LDX slot
    DEX
    BPL obj
    RTS
}

.draw_one
{
    \ the sprite's own colour (enemies; see tools/make_sprites.py)
    LDA obj_own,X : STA own_l
    LSR A : STA own_r
    ORA own_l : STA own_lr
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
    \ line table pointers. The lower Gilby (slot 1) is drawn upside down
    \ by reading the table backwards: his sprite row k lands on line
    \ y + 4 - k instead of y - 16 + k.
    LDA slot : CMP #1 : BEQ flipped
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
    \ remember it for erasing this buffer next time
    TXA : CLC : ADC ebase : TAX
    TYA : CLC : ADC #1 : STA er_r,X
    LDA sp_lines : STA er_ll,X
    LDA sp_lines+1 : STA er_lh,X
    LDA sp_lineh+1 : STA er_hh,X
    LDA sp_x : STA er_xl,X
    LDA sp_x+1 : STA er_xh,X
    \ save area: Gilbies buffer * 2 + slot, the rest buffer * 12 + slot - 2
    LDA slot : CMP #2 : BCS other
    LDA back : ASL A : ORA slot
    JMP area
.other
    SBC #2                      \ C = 1
    STA tmp
    LDA back : BEQ o0
    LDA #12
.o0
    CLC : ADC tmp
.area
    STA er_sx,X
    TAX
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
\ Object state, by slot (see NUM_OBJ)
.obj_img EQUB IMG_GILBY_RIGHT, IMG_GILBY_LEFT
         FOR i, 2, NUM_OBJ - 1 : EQUB HIDDEN : NEXT
.obj_x   SKIP NUM_OBJ
.obj_y   SKIP NUM_OBJ
.obj_own SKIP NUM_OBJ       \ own_l for the sprite's own colour

\ What each buffer drew: index = buffer * NUM_OBJ + slot
.er_r  SKIP 2 * NUM_OBJ     \ routine index + 1, or 0 for nothing drawn
.er_ll SKIP 2 * NUM_OBJ     \ sp_lines low (= sp_lineh low)
.er_lh SKIP 2 * NUM_OBJ     \ sp_lines high
.er_hh SKIP 2 * NUM_OBJ     \ sp_lineh high
.er_xl SKIP 2 * NUM_OBJ
.er_xh SKIP 2 * NUM_OBJ
.er_sx SKIP 2 * NUM_OBJ     \ save area (X for the routines)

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
