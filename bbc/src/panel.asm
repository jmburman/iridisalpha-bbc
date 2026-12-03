\ The control panel: the C64's panel code, ported line for line with its
\ screen and colour RAM writes going to PANEL_CH / PANEL_COL
\ (panel_defs.asm), and a renderer that draws changed cells into both
\ screen buffers. Lives in bank 4 from &8000 (loaded as GAME).
\
\ Rows 21 and 24 (text) are MODE 1, rows 22 and 23 (the energy and core
\ bars) MODE 2; split.asm switches the ULA per row. Each C64 character is
\ 16 bytes either way: two byte columns of 8 lines.

ORG &8000
GUARD &9800
.panel_cells
    SKIP 256                    \ PANEL_CH
    SKIP 256                    \ PANEL_COL
.shown_ch  SKIP 160             \ what each buffer shows (both alike)
.shown_col SKIP 160
.game_start
ASSERT game_start = &8340       \ tools/make_sprites.py boot line


\ Copy the C64 panel to the cells and draw all of it (both buffers)
\ A new game's panel: zero scores (the score digits live in PANEL_CH)
.panel_new
{
    LDX #159
.cp
    LDA controlPanelDataTable,X : STA PANEL_CH,X
    LDA controlPanelColors,X : STA PANEL_COL,X
    DEX
    CPX #&FF
    BNE cp
    RTS
}

\ Each life: full bars, and every cell drawn into both buffers
.panel_init
{
    JSR InitializeEnergyBars
    JSR WriteInitialWarpStateToScreen
    JSR DrawPlanetProgressPointers
    JSR MapPlanetProgressToLevelText
    LDX #159
.all
    JSR panel_cell
    DEX
    CPX #&FF
    BNE all
    RTS
}

\ Once a frame: the C64 main loop's score update and panel colour
\ check, the raster interrupt's UpdateControlPanelColors, then draw a
\ row's changed cells.
.panel_frame
{
    \ the explosion is over: on to the next life (flow.asm)
    LDA levelRestartInProgress : BEQ alive
    JMP flow_life_over
.alive
    \ the end of attract mode (title.asm)
    LDA attractModeSelected : BEQ playing
    LDA attractModeCountdown : BNE playing
    JMP flow_attract_over
.playing
    JSR InitializePlanetEntropyStatus
    JSR UpdateDisplayedScoringRate
    JSR UpdateScores
    LDA controlPanelColorDoesntNeedUpdating
    BEQ no_colour
    JSR UpdateControlPanelColor
.no_colour
    JSR UpdateControlPanelColors
    JSR sn_update
}
\ fall through
.panel_refresh
{
    \ looks at up to 40 cells from where it stopped, and draws at most
    \ three changed ones (each is about 0.3ms)
    LDA #3 : STA budget
    LDX next_cell
    LDY #40
.lp
    LDA PANEL_CH,X : CMP shown_ch,X : BNE draw
    LDA PANEL_COL,X : CMP shown_col,X : BEQ same
.draw
    DEC budget : BMI stop
    STY count
    JSR panel_cell
    LDY count
.same
    INX
    CPX #160
    BNE in_range
    LDX #0
.in_range
    DEY
    BNE lp
.stop
    STX next_cell
    RTS
.count EQUB 0
.budget EQUB 0
}
.next_cell EQUB 0

\ Draw cell X (kept) into both buffers
.panel_cell
{
    JSR cell_addr : STY crow
    \ glyph: characters &00-&3F are 0-63, &80-&BF are 64-127
    LDA #0 : STA pg+1
    LDA PANEL_CH,X : STA shown_ch,X
    AND #&80 : LSR A : STA tmpc
    LDA PANEL_CH,X : AND #&3F : ORA tmpc
    ASL A : ASL A : ROL pg+1 : ASL A : ROL pg+1
    ADC #LO(panel_glyphs) : STA pg
    LDA pg+1 : ADC #HI(panel_glyphs) : STA pg+1
    \ colour and mode
    LDA PANEL_COL,X : STA shown_col,X
    AND #15 : TAY
    LDA crow
    CMP #1 : BEQ two
    CMP #2 : BEQ two
    LDA cm1,Y : STA pmask
    LDA #0 : STA poff
    BEQ build
.two
    LDA cm2,Y : STA pmask
    LDA #16 : STA poff
.build
    LDY #7
.lp
    STY ty
    LDA (pg),Y : STA tmpc
    LSR A : LSR A : LSR A : LSR A
    ORA poff : TAY
    LDA nibs,Y : AND pmask
    LDY ty : STA cellbuf,Y
    LDA tmpc : AND #15
    ORA poff : TAY
    LDA nibs,Y : AND pmask
    LDY ty : STA cellbuf + 8,Y
    DEY
    BPL lp
    \ into main RAM's screen, then shadow's
    LDA ACCCON : PHA
    AND #&FB : STA ACCCON
    JSR copy_cell
    PLA : PHA
    ORA #4 : STA ACCCON
    JSR copy_cell
    PLA : STA ACCCON
    RTS
.copy_cell
    LDY #15
.cc
    LDA cellbuf,Y : STA (pp),Y
    DEY
    BPL cc
    RTS
}
.tmpc  EQUB 0
.ty    EQUB 0
.poff  EQUB 0
.pmask EQUB 0
.cellbuf SKIP 16

\ Four C64 pixels (a nibble) as a byte: MODE 1 keeps all four, MODE 2
\ ORs them in pairs. The colour mask then picks the colour's bits.
.nibs
    FOR n, 0, 15 : EQUB (n * 16) OR n : NEXT
    FOR n, 0, 15
        EQUB (((n AND 12) <> 0) AND &AA) OR (((n AND 3) <> 0) AND &55)
    NEXT
\ C64 colour -> MODE 1 colour (0 black, 1 red, 2 yellow, 3 white) mask
MACRO M1 c
    EQUB (((c AND 2) <> 0) AND &F0) OR (((c AND 1) <> 0) AND &0F)
ENDMACRO
.cm1
    \ black white red cyan purple green blue yellow
    M1 0 : M1 3 : M1 1 : M1 3 : M1 1 : M1 2 : M1 1 : M1 2
    \ orange brown ltred grey1 grey2 ltgreen ltblue grey3
    M1 2 : M1 1 : M1 1 : M1 1 : M1 3 : M1 2 : M1 3 : M1 3
\ C64 colour -> MODE 2 palette entry (split.asm PAL_PANEL2: 1 green,
\ 2 red, 3 cyan, 4 blue, 5 magenta, 8 yellow, 10 white) mask
MACRO M2 e
    EQUB (((e AND 8) <> 0) AND &C0) OR (((e AND 4) <> 0) AND &30) OR (((e AND 2) <> 0) AND &0C) OR (((e AND 1) <> 0) AND &03)
ENDMACRO
.cm2
    M2 0 : M2 10 : M2 2 : M2 3 : M2 5 : M2 1 : M2 4 : M2 8
    M2 8 : M2 2 : M2 5 : M2 4 : M2 10 : M2 1 : M2 3 : M2 10

\ pp = the screen address of cell X (kept), Y = its row (0-3)
.cell_addr
{
    TXA
    LDY #0
.row
    CMP #40 : BCC col
    SBC #40
    INY
    BNE row
.col
    STA pp
    LDA #0 : STA pp+1
    ASL pp : ROL pp+1 : ASL pp : ROL pp+1
    ASL pp : ROL pp+1 : ASL pp : ROL pp+1   \ column x 16
    LDA pp : CLC : ADC row_lo,Y : STA pp
    LDA pp+1 : ADC row_hi,Y : STA pp+1
    RTS
.row_lo FOR r, 0, 3 : EQUB LO(PANEL_ADDR + r * ROW_BYTES) : NEXT
.row_hi FOR r, 0, 3 : EQUB HI(PANEL_ADDR + r * ROW_BYTES) : NEXT
}
.crow EQUB 0

\ Gilby's death (C64 iridisalpha.asm lines 3749-3950). The explosion
\ uses the six bullet slots on each planet; when it ends,
\ levelRestartInProgress takes the game to flow_life_over (flow.asm).
TEARDROP_EXPLOSION1 = &FC
.reasonGilbyDied EQUB 0
.GilbyDied
{
    LDA #1 : STA gilbyHasJustDied
    LDA levelRestartInProgress : BNE done
    LDA attractModeCountdown : BNE done
    LDX #0
.init
    LDA #TEARDROP_EXPLOSION1 : STA explosionSprite
    LDA #0 : STA gilbyExplosionColorIndex
    STA explosionXPosOffset1,X
    INX
    CPX #3
    BNE init
    LDA #1 : STA gilbyExploding
    LDA #3 : STA starFieldInitialStateArray - 1
    JSR snd_died
    LDX #&23
.done
    RTS
}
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
.mapPlanetEntropyToColor  EQUB WHITE, YELLOW, CYAN, GREEN, PURPLE
.explosionXPosOffSet      EQUB &02, &06, &00
.explosionXPosOffset1     EQUB &50, &A0, &40
.explosionSprite          EQUB &FE
.gilbyExplosionColorIndex EQUB &08
.explosionInProgress      EQUB &0A
.levelRestartInProgress   EQUB 0
.gilbiesLeft              EQUB 2

\ Runs instead of the attack waves while Gilby is dead: the explosion
\ waits while the background flashes (gilbyExploding), then spreads
\ out from Gilby, changing colour every 10 frames; after 8 colours the
\ life is over.
.ProcessGilbyExplosion
{
    LDA gilbyExploding
    BEQ exploding
    RTS
.exploding
    INC explosionXPosOffset1
    INC explosionXPosOffset1 + 1
    INC explosionXPosOffset1 + 1
    LDA explosionXPosOffset1 + 2
    CLC : ADC #4
    STA explosionXPosOffset1 + 2
    LDX #0
.lp
    LDA explosionSprite
    STA upperPlanetGilbyBulletSpriteValue,X
    STA lowerPlanetGilbyBulletSpriteValue,X
    LDY gilbyExplosionColorIndex
    \ (indices 5-7 read on into the next table, as on the C64; only the
    \ low nibble is a colour)
    LDA mapPlanetEntropyToColor,Y : AND #15
    STA upperPlanetGilbyBulletColor,X
    STA lowerPlanetGilbyBulletColor,X
    LDA gilbyVerticalPositionUpperPlanet
    STA upperPlanetGilbyBulletYPos,X
    EOR #&FF
    CLC : ADC #&0C
    STA lowerPlanetGilbyBulletYPos,X
    LDA #0
    STA upperPlanetGilbyBulletMSBXPosValue,X
    STA lowerPlanetAttackShip2MSBXPosValue,X
    CPX #3
    BPL left
    LDA #&B0
    CLC : ADC explosionXPosOffset1,X
    STA upperPlanetGilbyBulletXPos,X
    STA lowerPlanetAttackShip2XPos,X
    BCC next
    LDA gilbyBulletMSBXPosOffset,X
    STA upperPlanetGilbyBulletMSBXPosValue,X
    STA lowerPlanetAttackShip2MSBXPosValue,X
    JMP next
.left
    LDA #&B0
    SEC : SBC explosionXPosOffSet,X
    STA upperPlanetGilbyBulletXPos,X
    STA lowerPlanetAttackShip2XPos,X
.next
    INX
    CPX #6
    BNE lp

    INC explosionSprite
    LDA explosionSprite
    CMP #TEARDROP_EXPLOSION1 + 3
    BNE animating
    LDA #TEARDROP_EXPLOSION1
    STA explosionSprite
.animating
    DEC explosionInProgress
    BNE done
    LDA #&0A : STA explosionInProgress
    INC gilbyExplosionColorIndex
    LDA gilbyExplosionColorIndex
    STA gilbyExploding
    LDY #2 : STY starFieldInitialStateArray - 1
    CMP #8
    BNE done
    JMP SetUpLevelRestart
.done
    RTS
}

\ The C64's SetUpLevelRestart, as far as this port needs: clear the
\ explosion and end the life (flow.asm sets the level up again)
.SetUpLevelRestart
{
    LDX #0
    LDA #&C0
.lp
    STA upperPlanetGilbyBulletSpriteValue,X
    STA lowerPlanetGilbyBulletSpriteValue,X
    INX
    CPX #6
    BNE lp
    LDA #1 : STA levelRestartInProgress
    JMP snd_restart
}

INCLUDE "bbc/src/flow.asm"
INCLUDE "bbc/src/sn.asm"
INCLUDE "bbc/src/title.asm"
INCLUDE "bbc/src/title_music.asm"
energyChangeCounter = tmpc
gilbyIsOverLand = g_over_land

INCLUDE "build/panel_data.asm"
\ ---- C64 iridisalpha.asm lines 2874-2891
\-------------------------------------------------------
\ DrawPlanetProgressPointers
\-------------------------------------------------------
.DrawPlanetProgressPointers
    LDX #&0A
    LDA #&20
.b523C
    STA PANEL_CH + 29,X
    STA PANEL_CH + 149,X
    DEX
    BNE b523C

    LDX topPlanetPointerIndex
    LDY planetProgressPointersOffsets,X
    LDA #&98 \ Top world progress pointer
    STA PANEL_CH + 29,Y
    LDX bottomPlanetPointerIndex
    LDY planetProgressPointersOffsets,X
    LDA #&99 \ Bottom world progress pointer
    STA PANEL_CH + 149,Y
    RTS
\ ---- C64 iridisalpha.asm lines 2906-2907
.controlPanelIsGrey
    EQUB &01
.planetProgressPointersOffsets
    EQUB &01,&03,&05,&07,&09
\ ---- C64 iridisalpha.asm lines 2908-3021

\-------------------------------------------------------
\ UpdateControlPanelColors
\-------------------------------------------------------
.UpdateControlPanelColors
    LDA gilbyVerticalPositionUpperPlanet
    CMP #&50
    BMI b52A7
    LDA #&01
    STA controlPanelColorDoesntNeedUpdating
.b5290
    RTS

.RestoreControlPanelColors
    LDA controlPanelIsGrey
    BEQ b5290

    \ (the BBC swaps the panel rows' palettes rather than redrawing
    \ every cell, which would take a second: see split.asm, PAL_GREY1)
    LDA #PAL_PANEL1 : STA ev_pal + 1
    LDA #PAL_PANEL2 : STA ev_pal + 2
    LDA #PAL_PANEL1B : STA ev_pal + 3

    LDA #&00
    STA controlPanelIsGrey
.b52A6
    RTS

.b52A7
    LDA controlPanelIsGrey
    BNE b52A6
    LDA #&02
    STA controlPanelColorDoesntNeedUpdating
    RTS

.ResetControlPanelToGrey
    LDA #PAL_GREY1 : STA ev_pal + 1 : STA ev_pal + 3
    LDA #PAL_GREY2 : STA ev_pal + 2
    LDA #&01
    STA controlPanelIsGrey
    RTS

\-------------------------------------------------------
\ UpdateControlPanelColor
\-------------------------------------------------------
.UpdateControlPanelColor
    LDY #&00
    STY controlPanelColorDoesntNeedUpdating
    CMP #&01
    BEQ RestoreControlPanelColors
    BNE ResetControlPanelToGrey

.controlPanelColorDoesntNeedUpdating
    EQUB &00

screenTmpPtrLo = &BA
screenTmpPtrHi = &BB
\-------------------------------------------------------
\ WriteInitialWarpStateToScreen
\ Writes storage for top and bottom planets to $0763 and $07B3
\-------------------------------------------------------
.WriteInitialWarpStateToScreen
    LDA #HI(PANEL_CH + 27)
    STA screenTmpPtrHi \ Actually the hi ptr here
    LDA #LO(PANEL_CH + 27)
    STA screenTmpPtrLo \ Actually the lo ptr here

    \ For the top planet
    LDX topPlanetPointerIndex
    JSR UpdateWarpStateOnScreen

    \ For the bottom planet
    LDA #LO(PANEL_CH + 107)
    STA screenTmpPtrLo
    LDX bottomPlanetPointerIndex

\-------------------------------------------------------
\ UpdateWarpStateOnScreen
\-------------------------------------------------------
.UpdateWarpStateOnScreen
    TXA
    ASL A
    ASL A
    CLC
    ADC #&9A
    LDY #&00
    STA (screenTmpPtrLo),Y
    LDY #&28
    CLC
    ADC #&01
    STA (screenTmpPtrLo),Y
    LDY #&01
    CLC
    ADC #&01
    STA (screenTmpPtrLo),Y
    LDY #&29
    CLC
    ADC #&01
    STA (screenTmpPtrLo),Y
    LDA #HI(PANEL_COL)          \ C64: colour RAM, $DB
    STA screenTmpPtrHi
    LDA warpEffectForPlanet,X
    LDY #&00
    STA (screenTmpPtrLo),Y
    INY
    STA (screenTmpPtrLo),Y
    LDY #&28
    STA (screenTmpPtrLo),Y
    INY
    STA (screenTmpPtrLo),Y
    LDA #HI(PANEL_CH)           \ C64: back to screen RAM's page
    STA screenTmpPtrHi
    RTS

.warpEffectForPlanet
    EQUB &07,&04,&0E,&08,&0A
\ ---- C64 iridisalpha.asm lines 3026-3107
\-------------------------------------------------------
\ UpdateScores
\-------------------------------------------------------
.UpdateScores
    LDA pointsEarnedTopPlanetByte2
    BNE b532F
    LDA pointsEarnedTopPlanetByte1
    BEQ b5350

    \ Update the top planet score
.b532F
    LDX #&06
.b5331
    INC PANEL_CH + 12,X
    LDA PANEL_CH + 12,X
    CMP #&3A
    BNE b5343
    LDA #&30
    STA PANEL_CH + 12,X
    DEX
    BNE b5331

.b5343
    DEC pointsEarnedTopPlanetByte1
    LDA pointsEarnedTopPlanetByte1
    CMP #&FF
    BNE b5350
    DEC pointsEarnedTopPlanetByte2

.b5350
    LDA pointsEarnedBottomPlanetByte2
    BNE b535A
    LDA pointsEarnedBottomPlanetByte1
    BEQ b537B

    \ Update the bottom planet score.
.b535A
    LDX #&06
.b535C
    INC PANEL_CH + 132,X
    LDA PANEL_CH + 132,X
    CMP #&3A
    BNE b536E
    LDA #&30
    STA PANEL_CH + 132,X
    DEX
    BNE b535C
.b536E
    DEC pointsEarnedBottomPlanetByte1
    LDA pointsEarnedBottomPlanetByte1
    CMP #&FF
    BNE b537B
    DEC pointsEarnedBottomPlanetByte2
.b537B
    RTS

\-------------------------------------------------------
\ InitializeEnergyBars
\-------------------------------------------------------
.InitializeEnergyBars
    LDX #&03
    STX currEnergyTop
    STX currEnergyBottom
.b5384
    LDA #&80 \ Char for energy bars
    STA PANEL_CH + 43,X
    STA PANEL_CH + 83,X
    LDA #&20
    STA PANEL_CH + 47,X
    STA PANEL_CH + 87,X
    DEX
    CPX #&FF
    BNE b5384

    STA PANEL_CH + 51
    STA PANEL_CH + 91
    LDA #&00
    STA currCoreEnergyLevel
    LDX #&0E
    LDA #&20
.b53A8
    STA PANEL_CH + 92,X
    DEX
    BNE b53A8
    LDA #&87
    STA PANEL_CH + 93
.b53B3
    RTS

.currEnergyTop
    EQUB &03
.currEnergyBottom
    EQUB &03
.currCoreEnergyLevel
    EQUB &00
\ ---- C64 iridisalpha.asm lines 3110-3323
\-------------------------------------------------------
\ DecreaseEnergyStorage
\-------------------------------------------------------
.DecreaseEnergyStorage
    DEC updateEnergyStorageInterval
    BNE b53B3
    LDA #&04
    STA updateEnergyStorageInterval

    LDA extraAmountToDecreaseEnergyByTopPlanet
    BEQ UpdateEnergyStorageBottomPlanet

    \Color the 'Energy' label.
    DEC extraAmountToDecreaseEnergyByTopPlanet
    LDX extraAmountToDecreaseEnergyByTopPlanet
    LDA energyLabelColors,X
    LDY #&04
.b53D3
    STA PANEL_COL + 2,Y
    DEY
    BNE b53D3

    LDX currEnergyTop
    INC PANEL_CH + 43,X
    LDA PANEL_CH + 43,X
    CMP #&88
    BNE UpdateEnergyStorageBottomPlanet
    LDA #&20
    STA PANEL_CH + 43,X
    DEX
    STX currEnergyTop
    CPX #&FF
    BNE UpdateEnergyStorageBottomPlanet

.GilbyDiedBecauseEnergyDepleted
    LDA #&00
    STA reasonGilbyDied \ Energy Depleted
    JMP GilbyDied
    \ Returns

.UpdateEnergyStorageBottomPlanet
    LDA extraAmountToDecreaseEnergyByBottomPlanet
    BEQ b542B

    DEC extraAmountToDecreaseEnergyByBottomPlanet
    LDX extraAmountToDecreaseEnergyByBottomPlanet

    LDA energyLabelColors,X
    LDY #&04
.b540B
    STA PANEL_COL + 122,Y
    DEY
    BNE b540B

    LDX currEnergyBottom
    INC PANEL_CH + 83,X
    LDA PANEL_CH + 83,X
    CMP #&88
    BNE b542B
    LDA #&20
    STA PANEL_CH + 83,X
    DEX
    STX currEnergyBottom
    CPX #&FF
    BEQ GilbyDiedBecauseEnergyDepleted
.b542B
    RTS

.energyLabelColors
    EQUB WHITE,BLUE,RED,PURPLE,GREEN,CYAN,YELLOW,WHITE
    EQUB BLACK,BLUE,RED,PURPLE,GREEN,CYAN,YELLOW,WHITE
    EQUB BLUE
.updateEnergyStorageInterval
    EQUB &01

\-------------------------------------------------------
\ DepleteEnergyTop
\-------------------------------------------------------
.DepleteEnergyTop
    STX temporaryStorageForXRegister
    LDX currEnergyTop
    INC PANEL_CH + 43,X
    LDA PANEL_CH + 43,X
    CMP #&88
    BNE b547B
    LDA #&20
    STA PANEL_CH + 43,X
    DEX
    STX currEnergyTop
    CPX #&FF
    BNE b547B
.b545B
    JMP GilbyDiedBecauseEnergyDepleted

\-------------------------------------------------------
\ DepleteEnergyBottom
\-------------------------------------------------------
.DepleteEnergyBottom
    STX temporaryStorageForXRegister
    LDX currEnergyBottom
    INC PANEL_CH + 83,X
    LDA PANEL_CH + 83,X
    CMP #&88
    BNE b547B
    LDA #&20
    STA PANEL_CH + 83,X
    DEX
    STX currEnergyBottom
    CMP #&FF
    BEQ b545B
.b547B
    LDX temporaryStorageForXRegister
    RTS

\-------------------------------------------------------
\ GilbyDiesFromExcessEnergy
\-------------------------------------------------------
.GilbyDiesFromExcessEnergy
    LDA #&01
    STA reasonGilbyDied \ Overload (too much energy)
    JMP GilbyDied

\-------------------------------------------------------
\ IncreaseEnergyTop
\-------------------------------------------------------
.IncreaseEnergyTop
    STX temporaryStorageForXRegister
    LDX currEnergyTop
    DEC PANEL_CH + 43,X
    LDA PANEL_CH + 43,X
    CMP #&7F
    BNE b547B
    LDA #&80
    STA PANEL_CH + 43,X
    INX
    STX currEnergyTop
    CPX #&08
    BEQ GilbyDiesFromExcessEnergy
    LDA #&87
    STA PANEL_CH + 43,X
    BNE b547B

\-------------------------------------------------------
\ IncreaseEnergyBottom
\-------------------------------------------------------
.IncreaseEnergyBottom
    STX temporaryStorageForXRegister
    LDX currEnergyBottom
    DEC PANEL_CH + 83,X
    LDA PANEL_CH + 83,X
    CMP #&7F
    BNE b547B
    LDA #&80
    STA PANEL_CH + 83,X
    INX
    STX currEnergyBottom
    CPX #&08
    BEQ GilbyDiesFromExcessEnergy
    LDA #&87
    STA PANEL_CH + 83,X
    BNE b547B

\-------------------------------------------------------
\ UpdateCoreEnergyLevel
\-------------------------------------------------------
.UpdateCoreEnergyLevel
    LDX currCoreEnergyLevel
    CPX #&FF
    BNE UpdateCoreGraphic
    INX
    STX currCoreEnergyLevel
    LDA #&87
    STA PANEL_CH + 93
.UpdateCoreGraphic
    DEC PANEL_CH + 93,X
    LDA PANEL_CH + 93,X
    CMP #&7F
    BNE ReturnFromCoreEnergyLevel
    LDA #&80
    STA PANEL_CH + 93,X
    INX
    CPX #&0E
    BEQ MaybeEarnedBonusPhase

.FinalizeLevelAndReturn
    LDA #&87
    STA PANEL_CH + 93,X
    STX currCoreEnergyLevel
    RTS

.MaybeEarnedBonusPhase
    LDA lowerPlanetActivated
    BEQ EarnedBonusPhase
    DEX
    JMP FinalizeLevelAndReturn

.EarnedBonusPhase
    INC bonusPhaseEarned
.ReturnFromCoreEnergyLevel
    RTS

.bonusPhaseEarned
    EQUB &00
\-------------------------------------------------------
\ IncreaseCoreEnergyLevel
\-------------------------------------------------------
.IncreaseCoreEnergyLevel
    LDX currCoreEnergyLevel
    CPX #&FF
    BEQ b5528
    INC PANEL_CH + 93,X
    LDA PANEL_CH + 93,X
    CMP #&88
    BNE ReturnFromCoreEnergyLevel
    LDA #&20
    STA PANEL_CH + 93,X
    DEX
    STX currCoreEnergyLevel
    CPX #&FF
    BNE ReturnFromCoreEnergyLevel
.b5528
    RTS

\ ---- C64 iridisalpha.asm lines 3325-3393

\-------------------------------------------------------
\ UpdateCoreEnergyValues
\-------------------------------------------------------
.UpdateCoreEnergyValues
    LDA gilbyIsOverLand
    BNE b5530
.b552F
    RTS

.b5530
    LDA gilbyCurrentState
    BNE b552F
    LDA currEnergyTop
    CMP #&04
    BPL b5547
    JSR IncreaseCoreEnergyLevel
    BEQ b554D
    JSR IncreaseEnergyTop
    JMP b554D

.b5547
    JSR UpdateCoreEnergyLevel
    JSR DepleteEnergyTop
.b554D
    LDA currEnergyBottom
    CMP #&04
    BPL b555C
    JSR IncreaseCoreEnergyLevel
    BEQ b552F
    JMP IncreaseEnergyBottom

.b555C
    JSR UpdateCoreEnergyLevel
    JMP DepleteEnergyBottom

\-------------------------------------------------------
\ IncreaseEnergyTopOnly
\-------------------------------------------------------
.IncreaseEnergyTopOnly
    \ Byte 35; Energy increase multiplier.
    LDY #35
    LDA (currentShipWaveDataLoPtr),Y
    BEQ NormalTopEnergyIncrease
    STA energyChangeCounter
.EnergyTopIncreaseLoop
    JSR IncreaseEnergyTop
    DEC energyChangeCounter
    BNE EnergyTopIncreaseLoop
    RTS

.NormalTopEnergyIncrease
    JMP IncreaseEnergyTop
    \Returns

\-------------------------------------------------------
\ IncreaseEnergyBottomOnly
\-------------------------------------------------------
.IncreaseEnergyBottomOnly
    \ Byte 35; Energy increase multiplier.
    LDY #35
    LDA (currentShipWaveDataLoPtr),Y
    BEQ NormalBottomEnergyIncrease
    STA energyChangeCounter
.EnergyBottomIncreaseLoop
    JSR IncreaseEnergyBottom
    DEC energyChangeCounter
    BNE EnergyBottomIncreaseLoop
    RTS

.NormalBottomEnergyIncrease
    JMP IncreaseEnergyBottom
    \Returns


.game_end
SAVE "GAME", game_start, game_end
