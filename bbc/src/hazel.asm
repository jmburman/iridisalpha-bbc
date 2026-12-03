\ Code in HAZEL, the Master's 8K of filing system RAM at &C000-&DFFF.
\
\ The DFS keeps its workspace in &C000-&C5FF and the MOS its own in
\ &D900-&DFFF; &C600-&D8FF is left alone (checked in jsbeeb by filling
\ it with junk and loading TITLE again). HAZEL is paged in (ACCCON bit
\ 3, Y) for the whole of play: flow_life sets it and split_stop clears
\ it, as the MOS's VDU code, which HAZEL hides, is only used between
\ lives. During play the MOS only runs code above &E000 (also checked in
\ jsbeeb).
\
\ The file HAZEL holds a copier at &0E00 and this code after it at
\ &0F00; !BOOT runs it before SLICE loads over that space.

HAZEL_ORG = &C600
HAZEL_END = &D900
HAZEL_LOAD = &0F00

ORG HAZEL_ORG
GUARD HAZEL_END
.hazel_start

\ ---- C64 iridisalpha.asm lines 4299-4400: entropy. The planet Gilby
\ is on stays at 8; the other one loses a step every 16 x 256 passes of
\ the C64's main loop, and Gilby dies when it goes past 0. The C64's
\ loop runs several times a frame; this runs once a frame, so a pass
\ here counts as ENTROPY_PASSES / 256 of the C64's (a guess at the
\ C64's speed: a step every 10 seconds or so)
ENTROPY_PASSES = 32
.InitializePlanetEntropyStatus
{
    LDA lowerPlanetActivated : BNE entropy_done
    LDA #&08
    LDX setToZeroIfOnUpperPlanet : BEQ upper
    STA lowerPlanetEntropyStatus : BNE skip
.upper
    STA upperPlanetEntropyStatus
.skip
    DEC entropyUpdateRate : BNE UpdateDisplayedEntropyStatus
    LDA #ENTROPY_PASSES : STA entropyUpdateRate
    DEC entropyDisplayUpdateRate : BNE UpdateDisplayedEntropyStatus
    LDA #&10 : STA entropyDisplayUpdateRate
    LDA #&00 : STA currentEntropy
    \ the planet Gilby isn't on (X = 0 upper, 1 lower)
    TAX
    LDA setToZeroIfOnUpperPlanet : BNE other
    INX
.other
    DEC upperPlanetEntropyStatus,X
    BNE nz
    INC currentEntropy
.nz
    LDA upperPlanetEntropyStatus,X
    CMP #&FF : BNE UpdateDisplayedEntropyStatus
    LDA #&02
    STA reasonGilbyDied \ Entropy
    JMP GilbyDied
}
\ The two planets' entropy as the colours of the panel's corner cells
.UpdateDisplayedEntropyStatus
{
    LDX #1
.lp
    LDA #&08 : SEC : SBC upperPlanetEntropyStatus,X : TAY
    LDA mapPlanetEntropyToColor,Y
    LDY entropy_cells,X
    STA PANEL_COL,Y : STA PANEL_COL + 1,Y
    STA PANEL_COL + 40,Y : STA PANEL_COL + 41,Y
    DEX
    BPL lp
}
.entropy_done RTS
.entropy_cells            EQUB 0, 80
.entropyUpdateRate        EQUB &A3
.entropyDisplayUpdateRate EQUB &23
\ ---- C64 iridisalpha.asm lines 4266-4297: the points multiplier, which
\ depends on Gilby's speed, shown as "#n" in the panel (LINE22_COL23)
.UpdateDisplayedScoringRate
{
    LDA #&23 : STA PANEL_CH + 63
    LDA #WHITE : STA PANEL_COL + 63
    LDA currentGilbySpeed
    BPL pos
    EOR #&FF
    CLC : ADC #&01
.pos
    TAX
    LDA scoreToScoringRateMap,X
    TAY
    LDA scoringRateToScoreMap,Y
    CLC : ADC #&30
    STA PANEL_CH + 64
    LDA scoreColors,Y
    STA PANEL_COL + 64
    STY lastRegisteredScoringRate
    RTS
}
.scoreToScoringRateMap
    EQUB &00, &00, &01, &01, &01, &01, &02, &02
    EQUB &02, &02, &02, &02, &02, &02, &03, &03
    EQUB &04, &04, &03, &02, &02, &01, &01, &01
    EQUB &01, &01, &01, &01, &01, &01
.scoringRateToScoreMap EQUB &00, &01, &02, &04, &08
.scoreColors EQUB BLUE, PURPLE, GREEN, YELLOW, WHITE


\ ---- C64 iridisalpha.asm lines 6125-6140 and 6283-6295: the Gilby you
\ control is coloured by his planet's energy, flickering while a ship
\ drains it; the other one is grey (blue here, as the panel's grey is).
\ The colour is the sprite's own colour (obj_own, objects.asm).
.SetGilbyColours
{
    LDA gilbyHasJustDied : BNE done
    \ processJoystickFrameRate on the C64 is 1 and 2 on alternate frames
    LDA flicker : EOR #3 : STA flicker
    LDX currEnergyTop
    LDA energyLevelToGilbyColorMap,X
    LDX extraAmountToDecreaseEnergyByTopPlanet : BEQ top
    LDA flicker
.top
    LDY setToZeroIfOnUpperPlanet : BEQ top_on
    LDA #GRAY1
.top_on
    TAX : LDA gilby_own,X : STA obj_own
    LDX currEnergyBottom
    LDA energyLevelToGilbyColorMap,X
    LDX extraAmountToDecreaseEnergyByBottomPlanet : BEQ bottom
    LDA flicker
.bottom
    LDY setToZeroIfOnUpperPlanet : BNE bottom_on
    LDA #GRAY1
.bottom_on
    TAX : LDA gilby_own,X : STA obj_own + 1
.done
    RTS
}
.flicker EQUB 1
.energyLevelToGilbyColorMap EQUB &00, &06, &02, &04, &05, &03, &07, &01
\ own_l for each C64 colour (logical 8 + the BBC colour), greys as blue
.gilby_own
    EQUB &80, &AA, &82, &A8, &A2, &88, &A0, &8A
    EQUB &82, &82, &A2, &A0, &A0, &88, &A8, &A0

.hazel_end
PRINT "HAZEL free:", HAZEL_END - hazel_end, "bytes"

CLEAR &0E00, HAZEL_LOAD + HAZEL_END - HAZEL_ORG
COPYBLOCK hazel_start, hazel_end, HAZEL_LOAD
ORG &0E00
.hazel_copy
{
    SEI
    LDA ACCCON : PHA
    ORA #8 : STA ACCCON
    LDY #HI(hazel_end - hazel_start + 255)
.page
    LDX #0
.lp
    LDA HAZEL_LOAD,X
    STA HAZEL_ORG,X
    INX
    BNE lp
    INC lp + 2
    INC lp + 5
    DEY
    BNE page
    PLA : STA ACCCON
    CLI
    RTS
}
ASSERT P% <= HAZEL_LOAD
SAVE "HAZEL", &0E00, HAZEL_LOAD + hazel_end - hazel_start, hazel_copy
