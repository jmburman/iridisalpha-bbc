\ Split-screen engine code. Needs split_defs.asm included first, at the
\ top level; include this after ORG.

\ Call with interrupts enabled, after the screen is drawn.
.split_start
{
    SEI
    LDA IRQ1V   : STA split_old_irq1v
    LDA IRQ1V+1 : STA split_old_irq1v+1
    LDA #LO(split_irq) : STA IRQ1V
    LDA #HI(split_irq) : STA IRQ1V+1
    \ The game reads the keyboard itself and keeps its own time, so the
    \ MOS only needs vsync (CA1, for OSBYTE 19): the System VIA's 100Hz
    \ timer and keyboard interrupts are turned off.
    LDA #&7F : STA SYSVIA_IER
    LDA #&82 : STA SYSVIA_IER
    LDA #&40 : STA UVIA_ACR     \ T1 continuous
    LDA #&7F : STA UVIA_IER
    LDA #&E0 : STA UVIA_IER     \ T1 and T2 interrupts on
    LDA #7 : STA CRTC_REG       \ vsync at global row 31
    LDA #31 : STA CRTC_DATA
    LDA #8 : STA CRTC_REG       \ no interlace: every frame 312 lines
    LDA #0 : STA CRTC_DATA
    \ Wait for two vsyncs: if the CRTC was on row 31 when R7 changed, the
    \ first one can come mid-frame and the split would never lock.
    LDY #2
.sync
    LDA #2 : STA SYSVIA_IFR
.wait
    LDA SYSVIA_IFR
    AND #2
    BEQ wait
    DEY
    BNE sync
    LDA #LO(T_TOP) : STA UVIA_T1LL
    LDA #HI(T_TOP) : STA UVIA_T1CH
    LDA #LO(D_TOP_UPPER - 2) : STA UVIA_T1LL
    LDA #HI(D_TOP_UPPER - 2) : STA UVIA_T1LH
    LDA #0 : STA split_step
    CLI
    RTS
}

.split_irq
{
    LDA UVIA_IFR
    AND #&40
    BNE timer
    LDA UVIA_IFR
    AND #&20
    BNE ula
    JMP (split_old_irq1v)
\ T2 (started as the bottom section begins): switch the ULA to MODE 1
\ for the rows from split_m1 down (sharp text, like the C64's hi-res
\ characters), then back to MODE 2 once the display has ended.
.ula
    TXA : PHA
    LDA UVIA_T2CL               \ clears the interrupt
    LDA ula_phase : EOR #1 : STA ula_phase
    BEQ to_mode2
    \ palette first: on the blank line before, MODE 2 only shows entry 0
    \ (black in both), but MODE 1 would show stale entries as dots
    LDX #15
.p1
    LDA pal_mode1,X : STA ULA_PAL
    DEX
    BPL p1
    LDA #ULA_MODE1 : STA ULA_CTRL
    LDA split_m2 : STA UVIA_T2CL
    LDA split_m2+1 : STA UVIA_T2CH
    BNE out                     \ always (delays are over 255)
.to_mode2
    LDA #ULA_MODE2 : STA ULA_CTRL
    LDX #15
.p2
    LDA pal_mode2,X : STA ULA_PAL
    DEX
    BPL p2
.out
    PLA : TAX
    LDA IRQ_A
    RTI
.timer
    LDA UVIA_T1CL
    TXA : PHA
    LDX split_step
    LDA #4 : STA CRTC_REG
    LDA split_r4,X : STA CRTC_DATA
    LDA #6 : STA CRTC_REG
    LDA split_r6,X : STA CRTC_DATA
    LDA #7 : STA CRTC_REG
    LDA split_r7,X : STA CRTC_DATA
    LDA #12 : STA CRTC_REG
    LDA split_start_hi,X : STA CRTC_DATA
    LDA #13 : STA CRTC_REG
    LDA split_start_lo,X : STA CRTC_DATA
    LDA split_latch_lo,X : STA UVIA_T1LL
    LDA split_latch_hi,X : STA UVIA_T1LH
    CPX #4                      \ the bottom section is starting
    BNE not_bottom
    INC split_frames            \ once a frame: the game's clock
    LDA split_m1 : STA UVIA_T2CL
    LDA split_m1+1 : STA UVIA_T2CH
.not_bottom
    INX
    CPX #5
    BCC no_wrap
    LDX #0
.no_wrap
    STX split_step
    PLA : TAX
    LDA IRQ_A
    RTI
}

.split_step EQUB 0
.split_frames EQUB 0
.ula_phase EQUB 0
\ Palettes: physical colour EOR 7, with the entry number on top
\ MODE 2: as vdu_init sets them. MODE 1: black, red, yellow, white (in
\ four-colour modes each colour is four palette entries).
.pal_mode2
    EQUB &07, &16, &23, &35, &46, &50, &64, &71, &87, &96, &A5, &B4, &C3, &D2, &E1, &F0
.pal_mode1
    EQUB &07, &17, &26, &36, &47, &57, &66, &76, &84, &94, &A0, &B0, &C4, &D4, &E0, &F0
\ T2 delays: from the bottom section's start to the MODE 1 switch, and
\ from there to the switch back (set by waves.asm: set_bottom_mode)
.split_m1 EQUW 2 * ROW_US - 384
.split_m2 EQUW 8 * ROW_US
.split_old_irq1v EQUW 0
.split_r4 EQUB 5, 3, 1, 3, 22
.split_r6 EQUB 127, 127, 127, 127, BOTTOM_ROWS
.split_r7 EQUB 127, 127, 127, 127, 15
\ Start address (/8) of the section after section k
.split_start_hi EQUB 0, HI(MID_ADDR DIV 8), 0, HI(BOTTOM_ADDR DIV 8), HI(TOP_ADDR DIV 8)
.split_start_lo EQUB 0, LO(MID_ADDR DIV 8), 0, LO(BOTTOM_ADDR DIV 8), LO(TOP_ADDR DIV 8)
.split_latch_lo
    EQUB LO(D_UPPER_MID - 2), LO(D_MID_LOWER - 2), LO(D_LOWER_BOTTOM - 2)
    EQUB LO(D_BOTTOM_TOP - 2), LO(D_TOP_UPPER - 2)
.split_latch_hi
    EQUB HI(D_UPPER_MID - 2), HI(D_MID_LOWER - 2), HI(D_LOWER_BOTTOM - 2)
    EQUB HI(D_BOTTOM_TOP - 2), HI(D_TOP_UPPER - 2)

split_upper_hi = split_start_hi + 0
split_upper_lo = split_start_lo + 0
split_lower_hi = split_start_hi + 2
split_lower_lo = split_start_lo + 2
