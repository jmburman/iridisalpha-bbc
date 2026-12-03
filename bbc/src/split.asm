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
    BEQ not_timer
    JMP timer
.not_timer
    LDA UVIA_IFR
    AND #&20
    BNE ula
    JMP (split_old_irq1v)
\ T2 (started as the bottom section begins): steps through a list of
\ palette and ULA mode changes down the bottom rows. The control panel
\ is MODE 1 for its text rows (sharp, like the C64's hi-res characters)
\ and MODE 2 for its two coloured bar rows; the dormant lower planet's
\ text is MODE 1 too. Each change rewrites all 16 palette entries (64us,
\ about one scanline, done on the last line of the row before), then
\ the mode. The last change puts the game's MODE 2 back for the next
\ frame.
.ula
    TXA : PHA : TYA : PHA
    LDA UVIA_T2CL               \ clears the interrupt
    LDX ula_ev
    LDY ev_pal,X
    FOR i, 0, 15
        LDA pal_sets + i,Y : STA ULA_PAL
    NEXT
    LDA ev_ctrl,X : STA ULA_CTRL
    LDA ev_dhi,X : BEQ last
    LDY ev_dlo,X : STY UVIA_T2CL : STA UVIA_T2CH
    INX : STX ula_ev
.last
    PLA : TAY : PLA : TAX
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
    LDA split_ev0 : STA ula_ev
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
.ula_ev EQUB 0
\ Palettes: physical colour EOR 7, with the entry number on top
\ GAME: MODE 2 as vdu_init sets it. PANEL1: MODE 1 black, red, yellow,
\ white (four-colour modes use four entries per colour). PANEL2: MODE 2
\ with the same entries for red, yellow and white, plus green (1), cyan
\ (3), blue (4) and magenta (5) for the bars (panel.asm). Entries 3, 4,
\ 5 and 1 go last: in MODE 1 a blank byte's right two pixels show entry
\ 1 (and coloured ones 3-5), so changing them while the row above is
\ still drawing would leave a dotted line.
.pal_sets
PAL_GAME = 0
    EQUB &07, &23, &64, &71, &87, &96, &A5, &B4, &C3, &D2, &E1, &F0, &35, &46, &50, &16
PAL_PANEL1 = 16
    EQUB &07, &26, &66, &76, &84, &94, &A0, &B0, &C4, &D4, &E0, &F0, &36, &47, &57, &17
PAL_PANEL2 = 32
    EQUB &07, &26, &66, &76, &84, &94, &A0, &B0, &C4, &D4, &E0, &F0, &31, &43, &52, &15
PAL_PANEL1B = 48                \ row 24: blue in place of red (its icon)
    EQUB &07, &23, &63, &73, &84, &94, &A0, &B0, &C4, &D4, &E0, &F0, &33, &47, &57, &17
\ The C64 greys the whole panel (ResetControlPanelToGrey) while Gilby is
\ high on the screen. The BBC has no grey, so every colour becomes blue:
\ GREY1 for the MODE 1 rows, GREY2 for the MODE 2 bars.
PAL_GREY1 = 64
    EQUB &07, &23, &63, &73, &83, &93, &A3, &B3, &C3, &D3, &E3, &F3, &33, &47, &57, &17
PAL_GREY2 = 80
    EQUB &07, &23, &63, &73, &83, &93, &A3, &B3, &C3, &D3, &E3, &F3, &33, &43, &53, &13
\ The changes, in order. Delay: to the next change (0: the last). The
\ dormant planet's list starts at 0 (its text at row 18); the awake one
\ at 1. EV_ADJ: from a change's interrupt to its T2 restart.
EV_ADJ = 119
.ev_pal  EQUB PAL_PANEL1, PAL_PANEL1, PAL_PANEL2, PAL_PANEL1B, PAL_GAME
.ev_ctrl EQUB ULA_MODE1,  ULA_MODE1,  ULA_MODE2,  ULA_MODE1,  ULA_MODE2
.ev_dlo  EQUB LO(3 * ROW_US - EV_ADJ), LO(ROW_US - EV_ADJ), LO(2 * ROW_US - EV_ADJ), LO(ROW_US - EV_ADJ), 0
.ev_dhi  EQUB HI(3 * ROW_US - EV_ADJ), HI(ROW_US - EV_ADJ), HI(2 * ROW_US - EV_ADJ), HI(ROW_US - EV_ADJ), 0
\ From the bottom section's start to the first change, and the first
\ change's index (set by waves.asm: set_speed_limit)
EV_FIRST = 428                  \ measured: a line early, after the interrupts land
.split_m1 EQUW 5 * ROW_US - EV_FIRST
.split_ev0 EQUB 1
.split_old_irq1v EQUW 0
.split_r4 EQUB 5, 3, 1, 3, 22
.split_r6 EQUB 127, 127, 1, 127, BOTTOM_ROWS   \ MID: row 0 (blank memory), then off
.split_r7 EQUB 127, 127, 127, 127, 15
\ Start address (/8) of the section after section k
.split_start_hi EQUB 0, HI(BLANK_ADDR DIV 8), 0, HI(BOTTOM_ADDR DIV 8), HI(TOP_ADDR DIV 8)
.split_start_lo EQUB 0, LO(BLANK_ADDR DIV 8), 0, LO(BOTTOM_ADDR DIV 8), LO(TOP_ADDR DIV 8)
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
