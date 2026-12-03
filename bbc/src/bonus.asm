\ The bonus phase (the C64's bonusphase.asm), a separate program that is
\ loaded from the disc into sideways RAM bank 5 (over the planet's sprites)
\ when it is earned. It owns the machine while it runs: no game code is
\ needed. When it ends the planet is loaded again (flow_bonus_done in
\ warp.asm), which sets the game up as at the start of a life.
\
\ Called by flow_bonus (warp.asm, bank 4) with the MOS in charge (the split
\ is stopped) and the filing system ready.

CLEAR &8000, &C000
ORG &8000
GUARD &C000

TRAMP = &0900                   \ main RAM: a bank switch cannot be run from the bank
OSWORD = &FFF1

.bonus_start
    JSR bp_entry_screen
    JMP bp_exit

\ ---------------------------------------------------------------
\ Back to the game: bank 4, then the warp code reloads the planet
\ ---------------------------------------------------------------
.bp_exit
{
    LDX #tr_end - tr
.cp LDA tr,X : STA TRAMP,X
    DEX : BPL cp
    JMP TRAMP
.tr
    LDA #4 : STA &F4 : STA &FE30
    JMP flow_bonus_done
.tr_end
}

\ ---------------------------------------------------------------
\ "STAND BY TO ENTER BONUS PHASE, HOTSHOT.." over rainbow colours
\ (the C64's DisplayEnterBonusRoundScreen)
\ ---------------------------------------------------------------
.bp_entry_screen
{
    LDX #0
.v  LDA vdu,X : JSR OSWRCH
    INX : CPX #vdu_end - vdu : BNE v
    LDA #0 : STA frame
.lp
    LDA #19 : JSR OSBYTE_VSYNC
    LDA frame : LSR A : AND #7 : TAX
    LDA #19 : JSR OSWRCH
    LDA #0 : JSR OSWRCH
    LDA rainbow,X : JSR OSWRCH
    LDA #0 : JSR OSWRCH : JSR OSWRCH : JSR OSWRCH
    INC frame
    LDA frame : CMP #160 : BNE lp
    RTS
.frame EQUB 0
.rainbow EQUB 1, 3, 2, 6, 4, 5, 7, 4        \ red, yellow, green, cyan, blue, magenta, white, blue
.vdu
    EQUB 22, 1                              \ MODE 1
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0      \ no cursor
    EQUB 19, 1, 7, 0, 0, 0                  \ text colour white
    EQUB 17, 1
    EQUB 31, 0, 12
    EQUS "STAND BY TO ENTER BONUS PHASE, HOTSHOT.."
.vdu_end
}

.OSBYTE_VSYNC
    LDX #0 : LDY #0 : JMP OSBYTE

.bonus_end
SAVE "BONUS", &8000, bonus_end
