\ Sprites: the two Gilbies, and the six sprites of each planet that the
\ wave code (waves.asm) moves: two bullets and four attack ships. Gilby's
\ flying frames are compiled routines from tools/make_sprites.py
\ (sideways RAM); everything else is drawn by the generic plotter below
\ from per-byte tables. Both save what they cover and can put it back, so
\ sprites can go over the planets and the stars.
\
\ Each screen buffer remembers what it drew (er_*), because the buffer
\ being drawn into last showed the sprites from two frames ago.

\ The routine table (SPR_LO, SPR_HI, SPR_FIRST, SPR_BANK, SPR_RLO, SPR_RHI,
\ SPR_ODD) is at &9800 in bank 4; build/sprite_defs.asm has its addresses.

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

\ ---------------------------------------------------------------
\ The generic plotter. A stub next to the image data (in its sideways RAM
\ bank) calls gdraw or grest with A/Y = the data, X = a ship's save
\ block (0-23), or gdraw_g / grest_g for a Gilby frame with X = his save
\ area offset at &0E00. The data (tools/make_sprites.py, generic()):
\ N bytes, L lines, L x (line, end index), then N screen offsets, masks,
\ data bytes and own-colour masks. Each byte: save what is on screen,
\ mask it, add the image and the own-colour pixels in own_lr.
\ About 49 cycles a byte; the code patches its own table addresses.
gp   = &8E                      \ 2: image data
gend = &9B                      \ index after the line's last byte
gl   = &9C                      \ lines left
glp  = &9D                      \ offset of the next line in the header
gt   = &AD
gx   = &AE                      \ X on entry, given back on exit
gown = &AF                      \ bit 7 set: the image has no own-colour pixels

.gdraw_g
    STX gx : STA gp
    TXA : STA gs1+1 : STA gs3+1
    LDA #&0E : STA gs1+2 : STA gs3+2
    JMP gd2
.gdraw
    STX gx : STA gp
    LDA gsave_lo,X : STA gs1+1 : STA gs3+1
    LDA gsave_hi,X : STA gs1+2 : STA gs3+2
.gd2
    STY gp+1
    JSR gsetup
    BIT gown : BPL with_own
    \ copy the table addresses into the loop without own-colour pixels
    LDA go1+1 : STA go3+1 : LDA go1+2 : STA go3+2
    LDA gm1+1 : STA gm3+1 : LDA gm1+2 : STA gm3+2
    LDA gd1+1 : STA gd3+1 : LDA gd1+2 : STA gd3+2
.nl
    JSR gline
.nb
.go3 LDY &FFFF,X
    LDA (ptr),Y
.gs3 STA &FFFF,X
.gm3 AND &FFFF,X
.gd3 ORA &FFFF,X
    STA (ptr),Y
    INX
    CPX gend
    BNE nb
    DEC gl
    BNE nl
    LDX gx
    RTS
.with_own
.dl
    JSR gline
.db
.go1 LDY &FFFF,X
    LDA (ptr),Y
.gs1 STA &FFFF,X
.gm1 AND &FFFF,X
.gd1 ORA &FFFF,X
    STA gt
.gw1 LDA &FFFF,X
    AND own_lr
    ORA gt
    STA (ptr),Y
    INX
    CPX gend
    BNE db
    DEC gl
    BNE dl
    LDX gx
    RTS

.grest_g
    STX gx : STA gp
    TXA : STA gs2+1 : LDA #&0E : STA gs2+2
    JMP gr2
.grest
    STX gx : STA gp
    LDA gsave_lo,X : STA gs2+1
    LDA gsave_hi,X : STA gs2+2
.gr2
    STY gp+1
    JSR gsetup
.rl
    JSR gline
.rb
.ro1 LDY &FFFF,X
.gs2 LDA &FFFF,X
    STA (ptr),Y
    INX
    CPX gend
    BNE rb
    DEC gl
    BNE rl
    LDX gx
    RTS

\ Point the loops at the image's tables; X = 0, first line next
.gsetup
{
    LDY #1 : LDA (gp),Y : STA gown     \ bit 7: no own-colour pixels
    AND #&7F : STA gl
    ASL A : ADC #2              \ header: 2 + 2 * L (L < 128, so C = 0)
    ADC gp : STA go1+1 : STA ro1+1
    LDA gp+1 : ADC #0 : STA go1+2 : STA ro1+2
    LDY #0 : LDA (gp),Y : STA gt          \ N
    CLC : LDA go1+1 : ADC gt : STA gm1+1
    LDA go1+2 : ADC #0 : STA gm1+2
    CLC : LDA gm1+1 : ADC gt : STA gd1+1
    LDA gm1+2 : ADC #0 : STA gd1+2
    CLC : LDA gd1+1 : ADC gt : STA gw1+1
    LDA gd1+2 : ADC #0 : STA gw1+2
    LDA #2 : STA glp
    LDX #0
    RTS
}

\ ptr = the next line's screen address, gend = its end index
.gline
{
    LDY glp : LDA (gp),Y : TAY
    CLC
    LDA (sp_lines),Y : ADC sp_x : STA ptr
    LDA (sp_lineh),Y : ADC sp_x+1 : STA ptr+1
    LDY glp : INY
    LDA (gp),Y : STA gend
    INY : STY glp
    RTS
}

\ The ships' save blocks (GEN_BLOCK bytes): free low memory once loaded,
\ and the end of HAZEL (paged in all through play). Not &0900-&0BFF: a
\ ship below or between the bands draws into the spare page SPARE
\ (line_tables.asm), which its width spills over, up to about &0B90.
HAZEL_GEN = &D900 - 5 * GEN_BLOCK
MACRO GBLOCKS f
    FOR b, 0, 23
        IF b < 11
            a = &0400 + b * GEN_BLOCK
        ELIF b < 16
            a = HAZEL_GEN + (b - 11) * GEN_BLOCK
        ELSE
            a = &0F00 + (b - 16) * GEN_BLOCK
        ENDIF
        IF f = 0
            EQUB LO(a)
        ELSE
            EQUB HI(a)
        ENDIF
    NEXT
ENDMACRO
.gsave_lo GBLOCKS 0
.gsave_hi GBLOCKS 1
ASSERT &0400 + 11 * GEN_BLOCK <= &0800 AND &0F00 + 8 * GEN_BLOCK <= &1200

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
    \ routine: the image's, or the next one at an odd x if it has an odd
    \ copy (SPR_ODD); without one it draws a pixel to the left
    LDY obj_img,X
    LDA obj_x,X : LSR A : BCC even
    LDA SPR_ODD,Y : BEQ even
    INY
.even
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
    LDA slot : CMP #1 : BNE upright
    BIT lo_dorm : BPL flipped      \ (a dormant lower Gilby stands upright)
.upright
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
    \ save area: Gilbies (buffer * 2 + slot) * 64, the rest (generic
    \ blocks) buffer * 12 + slot - 2
    LDA slot : CMP #2 : BCS other
    LDA back : ASL A : ORA slot
    LSR A : ROR A : ROR A       \ * 64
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

