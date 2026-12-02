\ Iridis Alpha for the BBC Master 128
\ Step 2: feasibility benchmarks.
\
\ Times three workloads in MODE 2 by counting vsyncs (50 per second)
\ over 50 repeats, then prints the average time per repeat in ms:
\
\   A. 8 software sprites, 12x21 pixels, masked draw + erase
\   B. 16 of the same sprites
\   C. software redraw of both planet surfaces (2 bands x 4 char rows)
\
\ One frame at 50Hz is 20.0ms of CPU time; at 25Hz it's 40.0ms.

{
OSWRCH  = &FFEE
OSBYTE  = &FFF4
EVNTV   = &0220

SCREEN    = &3000
ROW_BYTES = 640
REPEATS   = 50

SPR_W     = 6           \ bytes per sprite line (12 MODE 2 pixels)
SPR_H     = 21          \ lines, same as a C64 sprite

UPPER_BAND = SCREEN + 8 * ROW_BYTES    \ char rows 8-11
LOWER_BAND = SCREEN + 14 * ROW_BYTES   \ char rows 14-17

\ zero page
ptr       = &70         \ 2 bytes: screen pointer
tptr      = &72         \ 2 bytes: tile pointer
vsyncs    = &74         \ 2 bytes: incremented by the vsync event
count     = &76         \ repeats left
lines     = &77
nspr      = &78         \ sprites in this test
idx       = &79
row       = &7A
col       = &7B
num       = &7C         \ 2 bytes: number to print
digits    = &7E         \ 1 byte: digit counter

ORG &1900
GUARD &3000

.start
    LDA #22 : JSR OSWRCH
    LDA #2  : JSR OSWRCH
    JSR cursor_off

    \ Install the vsync event handler and enable event 4 (vsync)
    SEI
    LDA EVNTV   : STA old_evntv
    LDA EVNTV+1 : STA old_evntv+1
    LDA #LO(vsync_event) : STA EVNTV
    LDA #HI(vsync_event) : STA EVNTV+1
    CLI
    LDA #14 : LDX #4 : JSR OSBYTE

    \ A: 8 sprites
    LDA #8 : STA nspr
    JSR start_timer
.loop_a
    JSR draw_sprites
    JSR erase_sprites
    DEC count
    BNE loop_a
    JSR stop_timer
    LDA num : STA result_a : LDA num+1 : STA result_a+1

    \ B: 16 sprites
    LDA #16 : STA nspr
    JSR start_timer
.loop_b
    JSR draw_sprites
    JSR erase_sprites
    DEC count
    BNE loop_b
    JSR stop_timer
    LDA num : STA result_b : LDA num+1 : STA result_b+1

    \ C: both planet surfaces
    JSR start_timer
.loop_c
    JSR draw_planets
    DEC count
    BNE loop_c
    JSR stop_timer
    LDA num : STA result_c : LDA num+1 : STA result_c+1

    \ Leave the last planet frame on screen, plus one set of sprites
    LDA #16 : STA nspr
    JSR draw_sprites

    \ Disable vsync event, restore the vector
    LDA #13 : LDX #4 : JSR OSBYTE
    SEI
    LDA old_evntv   : STA EVNTV
    LDA old_evntv+1 : STA EVNTV+1
    CLI

    \ Print results
    LDX #LO(txt_a) : LDY #HI(txt_a) : JSR print
    LDA result_a : STA num : LDA result_a+1 : STA num+1 : JSR print_ms
    LDX #LO(txt_b) : LDY #HI(txt_b) : JSR print
    LDA result_b : STA num : LDA result_b+1 : STA num+1 : JSR print_ms
    LDX #LO(txt_c) : LDY #HI(txt_c) : JSR print
    LDA result_c : STA num : LDA result_c+1 : STA num+1 : JSR print_ms
    LDX #LO(txt_end) : LDY #HI(txt_end) : JSR print
.hang
    JMP hang

\ ---------------------------------------------------------------
\ Timing

.vsync_event
    CMP #4
    BNE ve_out
    INC vsyncs
    BNE ve_out
    INC vsyncs+1
.ve_out
    RTS

\ Wait for a fresh vsync, then zero the counter.
.start_timer
    LDA #REPEATS : STA count
    LDA vsyncs
.st_wait
    CMP vsyncs
    BEQ st_wait
    SEI
    LDA #0 : STA vsyncs : STA vsyncs+1
    CLI
    RTS

\ num = vsyncs * 4 = tenths of a ms per repeat (20ms * 10 / 50 repeats)
.stop_timer
    SEI
    LDA vsyncs : STA num
    LDA vsyncs+1 : STA num+1
    CLI
    ASL num : ROL num+1
    ASL num : ROL num+1
    RTS

\ ---------------------------------------------------------------
\ Sprites: generic masked plot, byte-aligned X, any Y.

\ Point ptr at screen byte for sprite idx
.sprite_addr
{
    LDX idx
    LDA spr_y,X
    LSR A : LSR A : LSR A
    TAY                         \ char row
    LDA spr_y,X
    AND #7
    CLC
    ADC row_lo,Y
    STA ptr
    LDA row_hi,Y
    ADC #0
    STA ptr+1
    CLC
    LDA ptr
    ADC spr_xo_lo,X             \ byte column x 8
    STA ptr
    LDA ptr+1
    ADC spr_xo_hi,X
    STA ptr+1
    RTS
}

\ Move ptr down one pixel line
MACRO DOWN_ONE_LINE
{
    LDA ptr
    AND #7
    CMP #7
    BEQ new_row
    INC ptr
    JMP done
.new_row
    CLC
    LDA ptr
    ADC #LO(ROW_BYTES - 7)
    STA ptr
    LDA ptr+1
    ADC #HI(ROW_BYTES - 7)
    STA ptr+1
.done
}
ENDMACRO

.draw_sprites
{
    LDA nspr
    STA idx
.each
    DEC idx
    JSR sprite_addr
    LDX #0
    LDA #SPR_H
    STA lines
.line
    FOR i, 0, SPR_W-1
        LDY #i*8
        LDA (ptr),Y
        AND spr_mask+i,X
        ORA spr_data+i,X
        STA (ptr),Y
    NEXT
    TXA
    CLC
    ADC #SPR_W
    TAX
    DOWN_ONE_LINE
    DEC lines
    BNE line
    LDA idx
    BNE each
    RTS
}

.erase_sprites
{
    LDA nspr
    STA idx
.each
    DEC idx
    JSR sprite_addr
    LDA #SPR_H
    STA lines
.line
    LDA #0
    FOR i, 0, SPR_W-1
        LDY #i*8
        STA (ptr),Y
    NEXT
    DOWN_ONE_LINE
    DEC lines
    BNE line
    LDA idx
    BNE each
    RTS
}

\ ---------------------------------------------------------------
\ Planets: redraw 2 bands x 4 char rows x 40 tiles. Each tile is a
\ C64 multicolour character: 4 fat pixels = 2 bytes wide, 8 lines,
\ i.e. 16 consecutive screen bytes in MODE 2.

.draw_planets
{
    LDA #LO(UPPER_BAND) : STA ptr
    LDA #HI(UPPER_BAND) : STA ptr+1
    JSR draw_band
    LDA #LO(LOWER_BAND) : STA ptr
    LDA #HI(LOWER_BAND) : STA ptr+1
    \ fall through
.draw_band
    LDA #0 : STA idx            \ index into tile map
    LDA #4 : STA row
.each_row
    LDA #40 : STA col
.each_tile
    LDX idx
    LDA planet_map,X            \ tile number 0..15
    ASL A : ASL A : ASL A : ASL A
    STA tptr
    LDA #HI(tiles)
    STA tptr+1
    FOR i, 0, 15
        LDY #i
        LDA (tptr),Y
        STA (ptr),Y
    NEXT
    CLC
    LDA ptr : ADC #16 : STA ptr
    BCC nc
    INC ptr+1
.nc
    INC idx
    DEC col
    BEQ row_done
    JMP each_tile
.row_done
    DEC row
    BEQ band_done
    JMP each_row
.band_done
    RTS
}

\ ---------------------------------------------------------------
\ Text output

.cursor_off
{
    LDX #0
.lp
    LDA vdu_cursor_off,X
    JSR OSWRCH
    INX
    CPX #10
    BNE lp
    RTS
}

\ Print string at (Y,X) terminated by &FF
.print
{
    STX tptr : STY tptr+1
    LDY #0
.lp
    LDA (tptr),Y
    CMP #&FF
    BEQ done
    JSR OSWRCH
    INY
    BNE lp
.done
    RTS
}

\ Print num (tenths) as "NN.N" followed by "ms"
.print_ms
{
    LDA #0 : STA digits
    LDX #0                      \ power index
.power
    LDY #0                      \ digit value
.sub
    LDA num
    SEC
    SBC pow_lo,X
    PHA
    LDA num+1
    SBC pow_hi,X
    BCC done_digit
    STA num+1
    PLA
    STA num
    INY
    JMP sub
.done_digit
    PLA
    TYA
    BNE show                    \ non-zero digit: always show
    LDA digits
    BNE show                    \ already started printing
    CPX #3                      \ always show units digit (power index 3)
    BCC skip
.show
    TYA
    ORA #'0'
    JSR OSWRCH
    INC digits
.skip
    CPX #3
    BNE no_point
    LDA #'.'
    JSR OSWRCH
.no_point
    INX
    CPX #5
    BNE power
    LDA #'m' : JSR OSWRCH
    LDA #'s' : JSR OSWRCH
    RTS
}

.pow_lo EQUB LO(10000), LO(1000), LO(100), LO(10), LO(1)
.pow_hi EQUB HI(10000), HI(1000), HI(100), HI(10), HI(1)

.vdu_cursor_off EQUB 23,1,0,0,0,0,0,0,0,0

.txt_a  EQUB 31,0,0, 17,7 : EQUS "8 sprites:  " : EQUB 17,3, &FF
.txt_b  EQUB 31,0,1, 17,7 : EQUS "16 sprites: " : EQUB 17,3, &FF
.txt_c  EQUB 31,0,2, 17,7 : EQUS "2 planets:  " : EQUB 17,3, &FF
.txt_end EQUB 31,0,3, 17,6 : EQUS "1 frame = 20.0ms" : EQUB &FF

.old_evntv EQUW 0
.result_a  EQUW 0
.result_b  EQUW 0
.result_c  EQUW 0

\ Start address of each character row
.row_lo
FOR r, 0, 31
    EQUB LO(SCREEN + r * ROW_BYTES)
NEXT
.row_hi
FOR r, 0, 31
    EQUB HI(SCREEN + r * ROW_BYTES)
NEXT

\ 16 sprite positions spread over the play area (x in bytes, y in lines)
.spr_xo_lo
FOR i, 0, 15
    EQUB LO(8 * ((i * 12 + 2 + (i DIV 6) * 4) MOD 72))
NEXT
.spr_xo_hi
FOR i, 0, 15
    EQUB HI(8 * ((i * 12 + 2 + (i DIV 6) * 4) MOD 72))
NEXT
.spr_y EQUB 40,46,52,58,64,70,108,114, 120,126,150,156,162,168,174,186

\ MODE 2 byte helpers: L = left pixel colour, R = right pixel colour
MACRO PIX l, r
    lb = (l AND 8) * 16 + (l AND 4) * 8 + (l AND 2) * 4 + (l AND 1) * 2
    rb = (r AND 8) * 8 + (r AND 4) * 4 + (r AND 2) * 2 + (r AND 1)
    EQUB lb + rb
ENDMACRO

\ A 12x21 diamond sprite. Colour 0 is transparent.
\ Pixel (px,py) is inside if |px-5.5| + |py-10| * 0.6 < 6
.spr_data
FOR py, 0, SPR_H-1
    FOR bx, 0, SPR_W-1
        dy = ABS(py - 10) * 0.6
        dl = ABS(bx*2 - 5.5) + dy
        dr = ABS(bx*2 + 1 - 5.5) + dy
        cl = (dl < 6) AND (1 + (py MOD 7))
        cr = (dr < 6) AND (1 + ((py + 3) MOD 7))
        PIX cl, cr
    NEXT
NEXT

\ AND mask: keep background where the sprite pixel is transparent
.spr_mask
FOR py, 0, SPR_H-1
    FOR bx, 0, SPR_W-1
        dy = ABS(py - 10) * 0.6
        dl = ABS(bx*2 - 5.5) + dy
        dr = ABS(bx*2 + 1 - 5.5) + dy
        EQUB &FF - ((dl < 6) AND &AA) - ((dr < 6) AND &55)
    NEXT
NEXT

\ 16 tiles of 16 bytes, page aligned so tile*16 is the low byte
ALIGN &100
.tiles
FOR t, 0, 15
    FOR b, 0, 15
        c1 = (t AND 7) OR 1
        c2 = ((t + 3) AND 7)
        line = b AND 7
        IF line < (t AND 7)
            PIX 0, 0
        ELIF (b AND 1)
            PIX c1, c2
        ELSE
            PIX c2, c1
        ENDIF
    NEXT
NEXT

\ 160-entry tile map per band (4 rows x 40)
.planet_map
FOR i, 0, 159
    EQUB (i * 7 + (i DIV 40) * 3) AND 15
NEXT

.end
SAVE "BENCH", start, end
}
