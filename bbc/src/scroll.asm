\ Iridis Alpha for the BBC Master 128
\ Step 2: split-screen hardware scrolling test ("vertical rupture").
\
\ The 6845 CRTC is reprogrammed several times per TV frame, so the
\ picture is made of five short CRTC frames, each with its own screen
\ start address. That lets the two planet bands scroll in opposite
\ directions by hardware, like the C64 game does with $D016 splits.
\
\   section  rows (char)  what                 scrolls
\   TOP      0-5   (6)    sky                  no
\   UPPER    6-9   (4)    upper planet         left
\   MID      10-11 (2)    gap                  no
\   LOWER    12-15 (4)    lower planet         right
\   BOTTOM   16-38 (23)   panel rows 16-24,    no
\                         then blank + vsync
\
\ Total 39 rows x 8 lines = 312 lines, the normal 50Hz frame.
\ User VIA timer 1, started once at a vsync and then free-running,
\ interrupts once near the start of each section.

{
OSWRCH  = &FFEE
OSBYTE  = &FFF4
IRQ1V   = &0204
IRQ_A   = &FC           \ MOS saves A here on IRQ entry

CRTC_REG  = &FE00
CRTC_DATA = &FE01
SYSVIA_IFR = &FE4D
UVIA_T1CL  = &FE64
UVIA_T1CH  = &FE65
UVIA_T1LL  = &FE66
UVIA_T1LH  = &FE67
UVIA_ACR   = &FE6B
UVIA_IFR   = &FE6D
UVIA_IER   = &FE6E

ROW_BYTES = 640
ROW_US    = 512         \ 8 scanlines x 64us

\ Screen memory layout (MODE 2, 20K, &3000-&7FFF)
TOP_ADDR    = &3000                     \ 6 rows
MID_ADDR    = TOP_ADDR + 6 * ROW_BYTES  \ 2 rows (&3F00)
BOTTOM_ADDR = MID_ADDR + 2 * ROW_BYTES  \ 9 rows (&4400)
BAND_BYTES  = 4 * ROW_BYTES             \ 2560
SLACK_STEPS = 280                       \ scroll steps before a band resets
SLACK       = SLACK_STEPS * 8           \ 2240 bytes
UPPER_BASE  = BOTTOM_ADDR + 9 * ROW_BYTES   \ &5A80
LOWER_BASE  = UPPER_BASE + BAND_BYTES + SLACK \ &6D40, ends at &8000

\ Timer 1 interrupt times after vsync, in us. Interrupt k fires early in
\ section k and writes that section's own R4 (vertical total), R6 and R7,
\ which the CRTC checks on the last scanline of each row, plus the start
\ address of section k+1, which the CRTC latches when that section begins.
\ So each interrupt has from the start of its section until the last
\ scanline of the section's last row: at least 2 rows (1024us).
\ The vsync poll exits about 2 scanlines into vsync and MOS IRQ entry takes
\ about 2 more, so aiming 1 scanline in lands about 5 scanlines in.
\ Vsync is at global row 31; global row g starts (g + 8) MOD 39 rows on.
LEAD = 64
T_TOP    = (8 + 0) * ROW_US + LEAD       \ TOP, rows 0-5
T_UPPER  = (8 + 6) * ROW_US + LEAD       \ UPPER, rows 6-9
T_MID    = (8 + 10) * ROW_US + LEAD      \ MID, rows 10-11
T_LOWER  = (8 + 12) * ROW_US + LEAD      \ LOWER, rows 12-15
T_BOTTOM = (8 + 16) * ROW_US + LEAD      \ BOTTOM, rows 16-38
FRAME_US = 312 * 64                      \ 19968us: 312 lines of 64us

\ Intervals between the interrupts. They add up to exactly one frame.
\ In continuous mode a latch value of N gives a period of N+2 us.
D_TOP_UPPER    = T_UPPER - T_TOP
D_UPPER_MID    = T_MID - T_UPPER
D_MID_LOWER    = T_LOWER - T_MID
D_LOWER_BOTTOM = T_BOTTOM - T_LOWER
D_BOTTOM_TOP   = FRAME_US - (T_BOTTOM - T_TOP)

\ zero page
ptr      = &70
tptr     = &72
step     = &74          \ which section the next timer interrupt is for
save_x   = &75
cnt      = &76
rows     = &77
up_ofs   = &78          \ 2 bytes: upper band scroll steps used (0..280)
lo_ofs   = &7A          \ 2 bytes: lower band steps left (280..0)
up_left  = &7C          \ texture column at the upper band's left edge
lo_left  = &7D          \ texture column at the lower band's left edge
flip     = &7E          \ non-zero: draw texture upside down (lower planet)
col      = &7F

ORG &1900
GUARD &3000

.start
    LDA #22 : JSR OSWRCH
    LDA #2  : JSR OSWRCH
    LDX #0
.cur
    LDA vdu_cursor_off,X
    JSR OSWRCH
    INX
    CPX #10
    BNE cur

    JSR draw_static

    \ Draw both bands at their starting positions
    LDA #0 : STA up_ofs : STA up_ofs+1 : STA up_left
    LDA #LO(SLACK_STEPS) : STA lo_ofs
    LDA #HI(SLACK_STEPS) : STA lo_ofs+1
    LDA #0 : STA lo_left
    JSR set_upper_start
    JSR redraw_upper
    JSR set_lower_start
    JSR redraw_lower

    \ Install the interrupt handler
    SEI
    LDA IRQ1V   : STA old_irq1v
    LDA IRQ1V+1 : STA old_irq1v+1
    LDA #LO(irq) : STA IRQ1V
    LDA #HI(irq) : STA IRQ1V+1
    LDA #&40 : STA UVIA_ACR     \ T1 continuous, no PB7
    LDA #&7F : STA UVIA_IER     \ all user VIA interrupts off...
    LDA #&C0 : STA UVIA_IER     \ ...then T1 on
    \ Move vsync to global row 31 so the layout above adds up
    LDA #7 : STA CRTC_REG
    LDA #31 : STA CRTC_DATA
    \ Interlace off (the MOS default R8=1 adds half a line every other
    \ field), so every frame is exactly 312 lines and the timer stays locked
    LDA #8 : STA CRTC_REG
    LDA #0 : STA CRTC_DATA
    \ Start the timer chain exactly at a vsync. Interrupts stay off while
    \ we poll, so there's no IRQ latency in the start time. From then on
    \ timer 1 runs free in continuous mode with intervals adding up to
    \ exactly one frame, so it stays locked to the CRTC.
    LDA #2 : STA SYSVIA_IFR     \ clear any old vsync flag
.wait_vsync
    LDA SYSVIA_IFR
    AND #2
    BEQ wait_vsync
    LDA #LO(T_TOP) : STA UVIA_T1LL
    LDA #HI(T_TOP) : STA UVIA_T1CH      \ loads counter, starts T1
    LDA #LO(D_TOP_UPPER - 2) : STA UVIA_T1LL
    LDA #HI(D_TOP_UPPER - 2) : STA UVIA_T1LH
    LDA #0 : STA step
    CLI

.main_loop
    LDA #19 : JSR OSBYTE        \ wait for vsync: both bands are off-screen
    JSR scroll_upper
    JSR scroll_lower
    JMP main_loop

\ ---------------------------------------------------------------
\ Interrupts

.irq
    LDA UVIA_IFR
    AND #&40
    BNE timer
    \ not ours
.pass_on
    JMP (old_irq1v)

.timer
    LDA UVIA_T1CL               \ clears the T1 flag
    STX save_x
    LDX step
    \ This section's total rows, display end and vsync rows, then the
    \ start address of the next section
    LDA #4 : STA CRTC_REG
    LDA r4_table,X : STA CRTC_DATA
    LDA #6 : STA CRTC_REG
    LDA r6_table,X : STA CRTC_DATA
    LDA #7 : STA CRTC_REG
    LDA r7_table,X : STA CRTC_DATA
    LDA #12 : STA CRTC_REG
    LDA start_hi,X : STA CRTC_DATA
    LDA #13 : STA CRTC_REG
    LDA start_lo,X : STA CRTC_DATA
    \ Latch for the interval after next
    LDA latch_lo,X : STA UVIA_T1LL
    LDA latch_hi,X : STA UVIA_T1LH
    INX
    CPX #5
    BCC no_wrap
    LDX #0
.no_wrap
    STX step
    LDX save_x
    LDA IRQ_A
    RTI

\ Per section: TOP, UPPER, MID, LOWER, BOTTOM. Interrupt k is in section k.
.r4_table EQUB 5, 3, 1, 3, 22
.r6_table EQUB 127, 127, 127, 127, 9
.r7_table EQUB 127, 127, 127, 127, 15
\ Start address (/8) of the section after section k. UPPER (entry 0)
\ and LOWER (entry 2) are rewritten by the main loop as the bands scroll.
.start_hi EQUB 0, HI(MID_ADDR DIV 8), 0, HI(BOTTOM_ADDR DIV 8), HI(TOP_ADDR DIV 8)
.start_lo EQUB 0, LO(MID_ADDR DIV 8), 0, LO(BOTTOM_ADDR DIV 8), LO(TOP_ADDR DIV 8)
\ Interval latched by each section's interrupt: the one after next
.latch_lo
    EQUB LO(D_UPPER_MID - 2), LO(D_MID_LOWER - 2), LO(D_LOWER_BOTTOM - 2)
    EQUB LO(D_BOTTOM_TOP - 2), LO(D_TOP_UPPER - 2)
.latch_hi
    EQUB HI(D_UPPER_MID - 2), HI(D_MID_LOWER - 2), HI(D_LOWER_BOTTOM - 2)
    EQUB HI(D_BOTTOM_TOP - 2), HI(D_TOP_UPPER - 2)

.old_irq1v EQUW 0

\ ---------------------------------------------------------------
\ Scrolling

\ start = UPPER_BASE + up_ofs * 8, stored /8 for the CRTC
.set_upper_start
{
    CLC
    LDA up_ofs   : ADC #LO(UPPER_BASE DIV 8) : TAY
    LDA up_ofs+1 : ADC #HI(UPPER_BASE DIV 8)
    SEI
    STA start_hi+0
    STY start_lo+0
    CLI
    RTS
}

.set_lower_start
{
    CLC
    LDA lo_ofs   : ADC #LO(LOWER_BASE DIV 8) : TAY
    LDA lo_ofs+1 : ADC #HI(LOWER_BASE DIV 8)
    SEI
    STA start_hi+2
    STY start_lo+2
    CLI
    RTS
}

\ ptr = band start address from the CRTC value in start_hi/lo,X
.start_to_ptr
{
    LDA start_lo,X : STA ptr
    LDA start_hi,X : STA ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    RTS
}

\ Upper planet: content moves left, new column appears on the right.
.scroll_upper
{
    INC up_left
    INC up_ofs
    BNE nc
    INC up_ofs+1
.nc
    LDA up_ofs+1 : CMP #HI(SLACK_STEPS + 1) : BNE no_reset
    LDA up_ofs   : CMP #LO(SLACK_STEPS + 1) : BNE no_reset
    LDA #0 : STA up_ofs : STA up_ofs+1
    JSR set_upper_start
    JMP redraw_upper
.no_reset
    JSR set_upper_start
    LDX #0
    JSR start_to_ptr
    \ right-hand column: start + 632
    CLC
    LDA ptr : ADC #LO(ROW_BYTES - 8) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES - 8) : STA ptr+1
    LDA up_left : CLC : ADC #79
    LDX #0
    JMP draw_column
}

.redraw_upper
{
    LDX #0
    JSR start_to_ptr
    LDA up_left : STA col
    LDX #0
    JMP redraw_band
}

\ Lower planet: content moves right, new column appears on the left.
.scroll_lower
{
    DEC lo_left
    LDA lo_ofs : ORA lo_ofs+1
    BNE no_reset
    LDA #LO(SLACK_STEPS) : STA lo_ofs
    LDA #HI(SLACK_STEPS) : STA lo_ofs+1
    JSR set_lower_start
    JMP redraw_lower
.no_reset
    LDA lo_ofs : BNE nb
    DEC lo_ofs+1
.nb
    DEC lo_ofs
    JSR set_lower_start
    LDX #2
    JSR start_to_ptr
    LDA lo_left
    LDX #1
    JMP draw_column
}

.redraw_lower
{
    LDX #2
    JSR start_to_ptr
    LDA lo_left : STA col
    LDX #1
    JMP redraw_band
}

\ Draw 80 columns from texture column col onwards at ptr. X = flip.
.redraw_band
{
    STX flip
    LDA #80 : STA cnt
.lp
    LDA ptr : PHA : LDA ptr+1 : PHA
    LDA col
    LDX flip
    JSR draw_column
    PLA : STA ptr+1 : PLA : STA ptr
    CLC
    LDA ptr : ADC #8 : STA ptr
    BCC nc
    INC ptr+1
.nc
    INC col
    DEC cnt
    BNE lp
    RTS
}

\ Draw texture column A (mod 64) as one byte-column, 4 char rows deep,
\ at ptr. X non-zero = use the upside-down texture. Corrupts ptr.
.draw_column
{
    AND #63
    \ tptr = texture + A * 32 (or texture_flip)
    LDY #0 : STY tptr+1
    ASL A : ASL A : ASL A : ASL A : ROL tptr+1 : ASL A : ROL tptr+1
    STA tptr
    LDA tptr+1
    CPX #0
    BNE flipped
    CLC
    ADC #HI(texture)
    JMP got
.flipped
    CLC
    ADC #HI(texture_flip)
.got
    STA tptr+1
    FOR r, 0, 3
        FOR l, 0, 7
            LDY #r*8+l
            LDA (tptr),Y
            LDY #l
            STA (ptr),Y
        NEXT
        IF r < 3
            CLC
            LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
            LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
        ENDIF
    NEXT
    RTS
}

\ ---------------------------------------------------------------
\ Static areas: stars in TOP, stripes in BOTTOM rows 0-8

.draw_static
{
    \ TOP: a dot every 53 bytes
    LDA #LO(TOP_ADDR) : STA ptr
    LDA #HI(TOP_ADDR) : STA ptr+1
    LDX #72                     \ 72 x 53 = 3816 < 3840
.stars
    LDY #0
    TXA : AND #7 : TAY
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

    \ BOTTOM: 9 rows of panel stripes, 80 cells of 8 bytes each
    LDA #LO(BOTTOM_ADDR) : STA ptr
    LDA #HI(BOTTOM_ADDR) : STA ptr+1
    LDA #9 : STA rows
.prow
    LDA #80 : STA cnt
.pcell
    LDX rows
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
    DEC cnt
    BNE pcell
    DEC rows
    BNE prow
    RTS
}


.star_colours
    PIX 7, 0 : PIX 0, 6 : PIX 3, 0 : PIX 0, 7
    PIX 5, 0 : PIX 0, 7 : PIX 6, 0 : PIX 0, 3
.panel_colours
    PIX 1, 1 : PIX 3, 3 : PIX 2, 2 : PIX 6, 6 : PIX 4, 4
    PIX 5, 5 : PIX 1, 1 : PIX 3, 3 : PIX 2, 2

.vdu_cursor_off EQUB 23,1,0,0,0,0,0,0,0,0

\ 64 columns x 32 lines, column-major. A rolling planet surface.
ALIGN &100
.texture
FOR c, 0, 63
    h = 10 + 6 * SIN(c * 2 * PI / 64) + 3 * SIN(c * 6 * PI / 64)
    FOR y, 0, 31
        ground = (y >= h)
        cl = ground AND (1 + ((y DIV 3 + c DIV 4) MOD 7))
        cr = ground AND (1 + ((y DIV 3 + c DIV 4 + (y MOD 2)) MOD 7))
        PIX cl, cr
    NEXT
NEXT

\ The same texture upside down, for the mirrored lower planet
.texture_flip
FOR c, 0, 63
    h = 10 + 6 * SIN(c * 2 * PI / 64) + 3 * SIN(c * 6 * PI / 64)
    FOR yy, 0, 31
        y = 31 - yy
        ground = (y >= h)
        cl = ground AND (1 + ((y DIV 3 + c DIV 4) MOD 7))
        cr = ground AND (1 + ((y DIV 3 + c DIV 4 + (y MOD 2)) MOD 7))
        PIX cl, cr
    NEXT
NEXT

.end
SAVE "SCROLL", start, end
}
