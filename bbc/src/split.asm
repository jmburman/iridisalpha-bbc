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
    LDA #&C0 : STA UVIA_IER     \ T1 interrupt on
    LDA #7 : STA CRTC_REG       \ vsync at global row 31
    LDA #31 : STA CRTC_DATA
    LDA #8 : STA CRTC_REG       \ no interlace: every frame 312 lines
    LDA #0 : STA CRTC_DATA
    LDA #2 : STA SYSVIA_IFR
.wait
    LDA SYSVIA_IFR
    AND #2
    BEQ wait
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
    JMP (split_old_irq1v)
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
