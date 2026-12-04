\ Attack waves: Jeff Minter's wave interpreter (ACONT) and the routines
\ that move, animate and collide the attack ships and Gilby's bullets,
\ ported from the C64 source (c64/src/iridisalpha.asm) with the same
\ labels, data layout and logic. Each section below says which C64 lines
\ it came from. The C64 code is 6502 already, so the port is mostly
\ syntax; the changes are:
\
\ - sprite registers are not written here: objects.asm reads these
\   tables each frame and draws the sprites (see map_wave_sprites);
\ - sound, the score and energy displays, warping and the level entry
\   sequence are not ported yet: their routines are stubs (RTS) and the
\   sound pointers are dummies;
\ - zero page moves to &B0-&B9, and Gilby's variables are the ones in
\   gilby.asm (g_y, c_speed, g_state, g_sprite).
\
\ Lives in sideways RAM bank 4 from WAVES_ORG (loaded as WAVES), with the
\ wave data (wave_data.asm, from tools/extract_waves.py).

ORG WAVES_ORG
GUARD SPRITE4_ORG
.waves_start
INCLUDE "bbc/src/wavedata.asm"      \ equates only; the records are in HAZEL
INCLUDE "bbc/src/random_page.asm"

\ C64 zero page
bulletOffsetRate         = &B0
currentMSBXPosOffset     = &B1
currentShipWaveDataLoPtr = &B2
currentShipWaveDataHiPtr = &B3
tempVarStorage           = &B4
tempLoPtr3               = &B5
tempHiPtr3               = &B6
tmpPtrLo                 = &B7
levelDataPtrLo           = &B8
levelDataPtrHi           = &B9

\ C64 constants (constants.asm)
AIRBORNE             = G_AIR
JOYSTICK_FIRE        = &10
LASER_BULLET         = &EC
EXPLOSION_START      = &ED
BLANK_SPRITE         = &F0
GILBY_AIRBORNE_LEFT  = IMG_GILBY_LEFT      \ compared with g_sprite
GILBY_AIRBORNE_RIGHT = IMG_GILBY_RIGHT

BLACK = 0 : WHITE = 1 : RED = 2 : CYAN = 3 : PURPLE = 4 : GREEN = 5
BLUE = 6 : YELLOW = 7 : ORANGE = 8 : BROWN = 9 : LTRED = 10 : GRAY1 = 11
GRAY2 = 12 : LTGREEN = 13 : LTBLUE = 14 : GRAY3 = 15

\ Gilby's variables
currentGilbySpeed   = c_speed
currentGilbySprite  = g_sprite
gilbyCurrentState   = g_state

\ Set up the tables for a new game on planet 1 level 1
.waves_init
{
    LDA warp_n : BEQ planet1
    JMP flow_warp_new           \ another planet is loaded: planet 1 first
.planet1
    \ As the C64 starts a game (DetectGameOrAttractMode, EnterMainControlLoop):
    \ planet 1 above and below, level 1, the lower planet dormant
    JSR InitializePlanetProgressArrays
    LDA #1
    STA currentTopPlanet : STA currentBottomPlanet
    STA lowerPlanetActivated
    LDA #&80 : STA lo_dorm
    LDA #0
    STA oldTopPlanetIndex : STA oldBottomPlanetIndex
    STA topPlanetPointerIndex : STA bottomPlanetPointerIndex
    STA bonusBountiesEarned : STA bonusAwarded
    STA currentStepsBetweenTopPlanetAttackWaves
    STA currentStepsBetweenBottomPlanetAttackWaves
    STA levelEntrySequenceActive
    STA lo_wake : STA lo_wake+1
    JSR set_speed_limit
    JMP MapPlanetProgressToLevelText
}

\ Gilby's top speed: $0C while the lower planet is dormant, $18 once it
\ is active (the C64's AccelerateGilbyLeft / AccelerateGilbyRight)
.set_speed_limit
{
    LDX #0
    LDA lowerPlanetActivated : BEQ active
    INX
.active
    LDA speed_limits,X : STA gilbySpeedLimit
    LDA speed_limits+2,X : STA gilbySpeedLimit+1
    \ and where the bottom rows switch to MODE 1 (split.asm): from the
    \ text row while the lower planet is dormant, from the panel once
    \ its ships can fly below it
    SEI
    LDA m1_lo,X : STA split_m1
    LDA m1_hi,X : STA split_m1+1
    LDA ev0,X : STA split_ev0
    CLI
    RTS
.speed_limits
    EQUB &18, &0C, &E6, &F4
    \ active: the panel's changes from row 21; dormant: from row 18 (the
    \ text). Delays count from the bottom section's start (row 16).
.m1_lo EQUB LO(5 * ROW_US - EV_FIRST), LO(2 * ROW_US - EV_FIRST)
.m1_hi EQUB HI(5 * ROW_US - EV_FIRST), HI(2 * ROW_US - EV_FIRST)
.ev0   EQUB 1, 0
}
.gilbySpeedLimit EQUB &18, &E6

\ Each buffer's lower band waiting to be drawn, since the lower planet
\ woke up (bit 7 set)
.lo_wake EQUB 0, 0

\ Called after sync_back: wake the hidden buffer's lower band if needed
.wake_lower
{
    LDX back
    LDA lo_wake,X : BPL done
    LDA #0 : STA lo_wake,X
    JSR clear_text_row
    LDA #&FF : STA twin_on
    JSR redraw_lower_far
.done
    RTS
}

\ The dormant lower planet (DrawLowerPlanetWhileInactive): a strip of
\ surface on its third row, the warp gate, and a line of text in the
\ bottom section. Called by full_redraw instead of redraw_lower, with the
\ lower band at offset 0, where it then stays until the planet wakes.
.draw_dormant
{
    \ clear the band (its first 2560 bytes are what offset 0 shows)
    LDA #HI(LOWER_BASE) : STA ptr+1
    LDY #0 : STY ptr
    TYA
.clr
    STA (ptr),Y
    INY
    BNE clr
    INC ptr+1
    LDX ptr+1
    CPX #HI(LOWER_BASE + BAND_BYTES)
    BNE clr
    \ surface strip, band row 2 (C64 row 14)
    LDX #39
.surf
    LDA dormant_surface,X : STA tmp
    LDA #2 : JSR dormant_tile
    DEX
    BPL surf
    \ warp gate: 4 x 4 characters at columns 4-7
    LDX #15
.gate
    LDA dormant_gate,X : STA tmp
    TXA : PHA
    AND #3 : CLC : ADC #4 : TAX         \ column
    PLA : PHA : LSR A : LSR A           \ row
    JSR dormant_tile
    PLA : TAX
    DEX
    BPL gate
    \ text, C64 row 18 = row 2 of the bottom section
    \ in white, with the panel's glyphs (flow.asm: txt_char)
    LDA #&FF : STA pmask
    LDX #39
.text
    JSR text_cell
    LDA ptr : STA pp : LDA ptr+1 : STA pp+1
    TXA : PHA
    LDA dormant_text,X
    JSR txt_char
    PLA : TAX
    DEX
    BPL text
    RTS
}

\ ptr = row 2 of the bottom section, character column X
.text_cell
{
    LDA #0 : STA ptr+1
    TXA
    ASL A : ASL A : ROL ptr+1 : ASL A : ROL ptr+1 : ASL A : ROL ptr+1
    CLC : ADC #LO(BOTTOM_ADDR + 2 * ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(BOTTOM_ADDR + 2 * ROW_BYTES) : STA ptr+1
    RTS
}

\ Blank the text row (before the lower band is drawn for real)
.clear_text_row
{
    LDX #39
.lp
    JSR text_cell
    LDA #0
    LDY #15
.c
    STA (ptr),Y
    DEY
    BPL c
    DEX
    BPL lp
    RTS
}

\ Copy planet tile tmp to lower band row A, character column X (keeps X)
.dormant_tile
{
    TAY
    LDA #0 : STA ptr+1
    TXA
    ASL A : ASL A : ROL ptr+1 : ASL A : ROL ptr+1 : ASL A : ROL ptr+1
    CLC : ADC row_lo,Y : STA ptr
    LDA ptr+1 : ADC row_hi,Y : STA ptr+1
    LDA #0 : STA src+1
    LDA tmp
    ASL A : ASL A : ROL src+1 : ASL A : ROL src+1 : ASL A : ROL src+1
    CLC : ADC #LO(TILES_UP) : STA src
    LDA src+1 : ADC #HI(TILES_UP) : STA src+1
    JMP copy16                  \ the tiles are in the planet's bank
.row_lo
    FOR r, 0, 3 : EQUB LO(LOWER_BASE + r * ROW_BYTES) : NEXT
.row_hi
    FOR r, 0, 3 : EQUB HI(LOWER_BASE + r * ROW_BYTES) : NEXT
}


\ C64 surfaceDataInactiveLowerPlanet, secondLevelSurfaceDataInactivePlanet
\ (in row order) and textForInactiveLowerPlanet (screen codes)
.dormant_surface
    EQUB &01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&01,&03
    EQUB &01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&01,&03,&1D,&1F
    EQUB &00,&02,&00,&02,&00,&02,&00,&02
.dormant_gate
    EQUB &30,&32,&38,&3A,&31,&33,&39,&3B,&34,&36,&3C,&3E,&35,&37,&3D,&3F
.dormant_text
    EQUB &20,&20,&17,&01,&12,&10,&20,&07,&01,&14,&05,&20,&20,&20,&20,&20
    EQUB &20,&20,&07,&09,&0C,&02,&19,&20,&20,&20,&03,&0F,&12,&05,&20,&20
    EQUB &0E,&0F,&14,&2D,&03,&0F,&12,&05

\ Once a frame, in the C64's order (PerformMainGameUpdate): the wave
\ interpreter, then movement, bullets and the lower planet's bullets.
.waves_frame
{
    \ Gilby flew through a warp gate (gilby.asm): to the planet the
    \ progress pointer shows, if it is not the one we are on
    \ (the C64 only counts the gate's two middle characters, &77 and &7D;
    \ all four, &75-&7F, are easier to hit at Gilby's speed)
    LDA g_gate : CMP #&35 : BEQ gate
    CMP #&37 : BEQ gate
    CMP #&3D : BEQ gate
    CMP #&3F : BNE no_gate
.gate
    LDA #0 : STA g_gate
    LDA g_y : CMP #&50 : BCC no_gate    \ high up the panel is grey: no warp
    LDA levelEntrySequenceActive : ORA attractModeCountdown
    ORA gilbyHasJustDied : ORA levelRestartInProgress : BNE no_gate
    LDA cheat : BEQ plain           \ (a cheat is on: always the next planet, to try them)
    LDX warp_n : INX : CPX #5 : BCC go
    LDX #0 : BEQ go
.plain
    LDX topPlanetPointerIndex : CPX warp_n : BEQ no_gate
.go
    LDA #0
    JMP flow_warp_to
.no_gate
    LDA g_y : STA gilbyVerticalPositionUpperPlanet
    LDA joy : EOR #&FF : STA joystickInput
    JSR PlaySoundEffects
    JSR ScrollStarfield         \ hazel.asm
    JSR entry_frame             \ entry.asm: the level-start sequence
    JSR PerformMainGameProcessing
    JSR UpdateAndAnimateAttackShips
    JSR UpdateBulletPositions
    \ the lower planet woke up (CheckProgressInPlanet): draw its band in
    \ both buffers and let Gilby go full speed
    LDA lowerPlanetActivated : BNE asleep
    BIT lo_dorm : BPL asleep
    LDA #0 : STA lo_dorm
    LDA #&80 : STA lo_wake : STA lo_wake+1
    JSR set_speed_limit
.asleep
    \ the background flash (C64 lines 6059-6066): gilbyExploding is the
    \ colour, for as many frames as starFieldInitialStateArray - 1 says.
    \ The game's palette is set again each frame (split.asm), so this
    \ changes its entry 0.
    \ The storm alarm (C64 FlashBorderAndBackground): while the
    \ neglected planet's entropy is at its last step, a white flash
    \ every third frame
    LDA currentEntropy : BEQ no_entropy
    LDA borderFlashControl1 : BNE black
    DEC borderFlashControl2 : BNE no_flash
    LDA #1 : STA borderFlashControl1
    LDA #&00 : BEQ set          \ white
.black
    DEC borderFlashControl1 : BNE no_flash
    LDA #2 : STA borderFlashControl2
    LDA #&07 : BNE set          \ black
.no_entropy
    LDA gilbyExploding : BEQ no_flash
    DEC starFieldInitialStateArray - 1
    BNE flash
    LDA #0 : STA gilbyExploding
.flash
    AND #7 : TAX
    LDA flash_pal,X
.set
    STA pal_sets + PAL_GAME
.no_flash
    RTS
\ C64 colours 0-7 as palette entry 0 (physical colour EOR 7)
.flash_pal EQUB &07, &00, &06, &01, &02, &05, &03, &04
}

\ Copy the C64 sprite tables into the slots (as the C64's
\ DrawUpperPlanetAttackShips / DrawLowerPlanetAttackShips write the
\ sprite registers). C64 x (9 bits, 24 = left edge) becomes MODE 2 pixels
\ (x - 24) / 2. Upper y: box top line = y - 58, as for Gilby. Lower y: the
\ C64 mirrors the planets about y = $117 / 2, so the box top is y - 66.
\ Sprites partly off the top or sides are not drawn.
.map_wave_sprites
{
    \ a dead Gilby is only his explosion (the C64's PaintGilbySprite)
    LDA gilbyHasJustDied : BEQ alive
    LDA #HIDDEN : STA obj_img : STA obj_img+1
.alive
    JSR SetGilbyColours         \ hazel.asm
    LDY #6
.upper
    LDA upperPlanetAttackShipsXPosArray,Y : STA tmp
    LDA upperPlanetAttackShipsMSBXPosArray,Y
    AND attackShipsMSBXPosOffsetArray,Y
    JSR c64_x
    CMP #255 : BEQ u_hide
    STA obj_x+1,Y
    LDA upperPlanetAttackShipsYPosArray,Y
    SEC : SBC #58 : BCC u_hide
    ADC #BOX_OFFSET - 1         \ C = 1
    STA obj_y+1,Y
    LDA upperPlanetAttackShipsColorArray,Y : TAX
    LDA upperPlanetAttackShipsSpriteValueArray,Y
    JSR enemy_image
    BCS u_hide
    STA obj_img+1,Y
    LDA ENEMY_OWN,X : STA obj_own+1,Y
    JMP u_next
.u_hide
    LDA #HIDDEN : STA obj_img+1,Y
.u_next
    DEY
    BNE upper

    \ the dormant lower planet shows no ships. The C64 still shows Gilby
    \ there (sprite 0 parked at y $90, DrawLowerPlanet is skipped): the
    \ same sprite as the upper one, turning with it
    LDA lowerPlanetActivated : BEQ lower_on
    LDA obj_img : STA obj_img+1
    \ (here 8 lines lower: the C64's gap between the planets has no
    \ memory on the BBC, so his box starts at the lower band's top)
    LDA #94 + BOX_OFFSET : STA obj_y+1
    LDA #GILBY_X : STA obj_x+1
    LDA #HIDDEN
    LDY #6
.hide
    STA obj_img+7,Y
    DEY
    BNE hide
    RTS
.lower_on
    LDY #6
.lower
    LDA lowerPlanetAttackShipsXPosArray+1,Y : STA tmp
    LDA lowerPlanetGilbyBulletMSBXPosValue,Y
    AND attackShipsMSBXPosOffsetArray,Y
    JSR c64_x
    CMP #255 : BEQ l_hide
    STA obj_x+7,Y
    LDA lowerPlanetAttackShipsYPosArray,Y
    SEC : SBC #66 : BCC l_hide
    ADC #BOX_OFFSET - 1
    \ Gilby's own bullets (slots 1 and 2): the lower Gilby is a flipped
    \ box, so his nose is lower in it than the C64's y suggests
    CPY #3 : BCS l_ok
    LDX gilbyHasJustDied : BNE l_ok
    ADC #BULLET_FIX
.l_ok
    STA obj_y+7,Y
    LDA lowerPlanetAttackShipsColorArray,Y : TAX
    LDA lowerPlanetAttackShipsSpriteValueArray,Y
    JSR enemy_image
    BCS l_hide
    STA obj_img+7,Y
    LDA ENEMY_OWN,X : STA obj_own+7,Y
    JMP l_next
.l_hide
    LDA #HIDDEN : STA obj_img+7,Y
.l_next
    DEY
    BNE lower
    RTS

BULLET_FIX = 16

\ A = MODE 2 x for C64 x (tmp, plus 256 if A <> 0), or 255 if it is
\ off screen
.c64_x
    CMP #1 : LDA #0 : ROL A : STA tmp+1
    LDA tmp : SEC : SBC #24 : STA tmp
    LDA tmp+1 : SBC #0
    BMI off
    LSR A
    LDA tmp : ROR A
    CMP #MAX_X + 1 : BCS off
    RTS
.off
    LDA #255
    RTS
}

\ A = image number for C64 sprite value A; C set if there is none. The
\ caller takes the colour from ENEMY_OWN (see tools/make_sprites.py).
.enemy_image
{
    STY tmp
    TAY
    LDA ENEMY_LUT,Y
    LDY tmp
    CMP #HIDDEN
    BEQ none
    CLC
    RTS
.none
    SEC
    RTS
}

\ Variables the C64 keeps elsewhere
.gilbyVerticalPositionUpperPlanet EQUB &3F
.gilbyVerticalPositionLowerPlanet EQUB &CA
.joystickInput               EQUB &FF
.levelEntrySequenceActive    EQUB 0
.attractModeCountdown        EQUB 0
.pauseModeSelected           EQUB 0
.gilbyHasJustDied            EQUB 0
.lowerPlanetActivated        EQUB 1
.progressDisplaySelected EQUB 0
.bonusAwarded EQUB 0
.unusedVariable3 EQUB 0
.enemiesKilledBottomPlanetSinceLastUpdate EQUB 0
.unusedVariable1 EQUB 0
.enemiesKilledTopPlanetSinceLastUpdate EQUB 0
.oldBottomPlanetIndex EQUB 0
.oldTopPlanetIndex EQUB 0
.topPlanetPointerIndex       EQUB 0
.bottomPlanetPointerIndex    EQUB 0
.gilbyExploding              EQUB 0, 0
.currentEntropy              EQUB 0
.upperPlanetEntropyStatus    EQUB 0
.lowerPlanetEntropyStatus    EQUB 0
.extraAmountToDecreaseEnergyByTopPlanet    EQUB 0
.extraAmountToDecreaseEnergyByBottomPlanet EQUB 0
.pointsEarnedTopPlanetByte1      EQUB 0
.pointsEarnedTopPlanetByte2      EQUB 0
.pointsEarnedBottomPlanetByte1   EQUB 0
.pointsEarnedBottomPlanetByte2   EQUB 0
.lastRegisteredScoringRate   EQUB 1
.bonusBountiesEarned         EQUB 0
    EQUB 0
.starFieldInitialStateArray  EQUB 0
.pointsToAddToPointsEarnedByte2 EQUB 0
.temporaryStorageForXRegister EQUB 0

\ The sound effects playing (sound.asm): primary and secondary, in the
\ C64's order
.primarySoundEffectLoPtr     EQUB LO(setVolumeToMax)
.primarySoundEffectHiPtr     EQUB HI(setVolumeToMax)
.secondarySoundEffectLoPtr   EQUB LO(setVolumeToMax)
.secondarySoundEffectHiPtr   EQUB HI(setVolumeToMax)


\ Level progress (the level number goes in levelDigitsTop/Bottom, as
\ the C64 puts it on screen, for the panel to show when it is ported)

\ ---- C64 iridisalpha.asm lines 3394-3632
.updateLevelForBottomPlanet
    EQUB &01
.currentLevelInCurrentPlanet
    EQUB &09
\-------------------------------------------------------
\ UpdateLevelText
\-------------------------------------------------------
.UpdateLevelText
    LDA #&01
    STA hasEnteredNewLevel
    LDA updateLevelForBottomPlanet
    BNE b55BD

    LDA #&30
    STA levelDigitsTop
    STA levelDigitsTop + 1
    LDX currentLevelInCurrentPlanet
    BEQ b55B6

    \ Update the current level (top planet)
.b55A1
    INC levelDigitsTop + 1
    LDA levelDigitsTop + 1
    CMP #&3A
    BNE b55B3
    LDA #&30
    STA levelDigitsTop + 1
    INC levelDigitsTop
.b55B3
    DEX
    BNE b55A1

.b55B6
    LDA oldTopPlanetIndex
    PHA
    JMP UpdateLevelData


    \ Update the current level (bottom planet)
.b55BD
    LDA #&30
    STA levelDigitsBottom
    STA levelDigitsBottom + 1
    LDX currentLevelInCurrentPlanet
    BEQ b55DF

.b55CA
    INC levelDigitsBottom + 1
    LDA levelDigitsBottom + 1
    CMP #&3A
    BNE b55DC
    LDA #&30
    STA levelDigitsBottom + 1
    INC levelDigitsBottom
.b55DC
    DEX
    BNE b55CA
.b55DF
    LDA oldBottomPlanetIndex
    PHA

\-------------------------------------------------------
\ UpdateLevelData
\-------------------------------------------------------
.UpdateLevelData
    LDA #LO(levelDataPerPlanet)
    STA levelDataPtrLo
    LDA #HI(levelDataPerPlanet)
    STA levelDataPtrHi

    \ Get the current planet
    PLA
    \ Both planets always show the same planet and the slot holds only
    \ that planet's levels, so the planet number is not needed

.b55FF
    LDA currentLevelInCurrentPlanet
    ASL A
    TAY
    LDA (levelDataPtrLo),Y
    PHA
    INY
    LDA (levelDataPtrLo),Y
    PHA
    LDA updateLevelForBottomPlanet
    BNE b5644

    \ Update the level data for the top planet
    PLA
    STA topPlanetLevelDataLoPtr
    STA levelDataPtrLo
    PLA
    STA topPlanetLevelDataHiPtr
    STA levelDataPtrHi
    LDY #&26
    LDX oldTopPlanetIndex
    LDA enemiesKilledTopPlanetsSinceLastUpdate,X
    BEQ b5628
    BNE b562A

    \ Byte 38: (Index $26) Number of ships in wave.
    \ Y is $26
.b5628
    LDA (levelDataPtrLo),Y
.b562A
    STA enemiesKilledTopPlanetsSinceLastUpdate,X
    LDA enemiesKilledTopPlanetSinceLastUpdate
    BNE b5638
    LDA enemiesKilledTopPlanetsSinceLastUpdate,X
    STA enemiesKilledTopPlanetSinceLastUpdate
.b5638
    DEY
    \ Byte 37: (Index $25) Number of waves in data.
    LDA (levelDataPtrLo),Y
    STA topPlanetStepsBetweenAttackWaveUpdates
    LDA #&00
    STA unusedVariable1
    RTS

    \ Update the level data for the bottom planet.
.b5644
    PLA
    STA bottomPlanetLevelDataLoPtr
    STA levelDataPtrLo
    PLA
    STA bottomPlanetLevelDataHiPtr
    STA levelDataPtrHi
    LDY #&26
    LDX oldBottomPlanetIndex
    LDA enemiesKilledBottomPlanetsSinceLastUpdate,X
    BEQ b565C
    BNE b565E
.b565C
    LDA (levelDataPtrLo),Y
.b565E
    STA enemiesKilledBottomPlanetsSinceLastUpdate,X
    LDA enemiesKilledBottomPlanetSinceLastUpdate
    BNE b566C
    LDA enemiesKilledBottomPlanetsSinceLastUpdate,X
    STA enemiesKilledBottomPlanetSinceLastUpdate
.b566C
    DEY
    LDA (levelDataPtrLo),Y
    STA bottomPlanetStepsBetweenAttackWaveUpdates
    LDA #&00
    STA unusedVariable3
    RTS

\-------------------------------------------------------
\ UpdateTopPlanetProgressData
\-------------------------------------------------------
.UpdateTopPlanetProgressData
    STX temporaryStorageForXRegister
    LDX oldTopPlanetIndex
    DEC enemiesKilledTopPlanetsSinceLastUpdate,X
    LDA enemiesKilledTopPlanetSinceLastUpdate
    BNE b568C
    LDA enemiesKilledTopPlanetsSinceLastUpdate,X
    STA enemiesKilledTopPlanetSinceLastUpdate
.b568C
    LDA enemiesKilledTopPlanetsSinceLastUpdate,X
    BNE ReturnFromPlanetProgress
    INC currentLevelInTopPlanets,X
    LDA currentLevelInTopPlanets,X
    CMP #&14
    BCC b569E
    LDA #&13 : STA currentLevelInTopPlanets,X
.b569E
    LDA #&04
    STA gilbyExploding
    LDA #&03
    STA starFieldInitialStateArray - &01
    LDA currentLevelInTopPlanets,X
    STA currentLevelInCurrentPlanet
    LDA #&00
    STA updateLevelForBottomPlanet
    JSR CheckProgressInPlanet
    JSR UpdateLevelText
.ReturnFromPlanetProgress
    LDX temporaryStorageForXRegister
    RTS

\-------------------------------------------------------
\ UpdateBottomPlanetProgressData
\-------------------------------------------------------
.UpdateBottomPlanetProgressData
    STX temporaryStorageForXRegister
    LDX oldBottomPlanetIndex
    DEC enemiesKilledBottomPlanetsSinceLastUpdate,X
    LDA enemiesKilledBottomPlanetSinceLastUpdate
    BNE b56D1
    LDA enemiesKilledBottomPlanetsSinceLastUpdate,X
    STA enemiesKilledBottomPlanetSinceLastUpdate
.b56D1
    LDA enemiesKilledBottomPlanetsSinceLastUpdate,X
    BNE ReturnFromPlanetProgress
    INC currentLevelInBottomPlanets,X
    LDA currentLevelInBottomPlanets,X
    CMP #&14
    BCC b56E3
    LDA #&13 : STA currentLevelInBottomPlanets,X
.b56E3
    LDA #&04
    STA gilbyExploding
    LDA #&03
    STA starFieldInitialStateArray - &01
    LDA currentLevelInBottomPlanets,X
    STA currentLevelInCurrentPlanet
    LDA #&01
    STA updateLevelForBottomPlanet
    JSR CheckProgressInPlanet
    JSR UpdateLevelText
    JMP ReturnFromPlanetProgress

\-------------------------------------------------------
\ InitializePlanetProgressArrays
\-------------------------------------------------------
.InitializePlanetProgressArrays
    LDX #&05
    LDA #&00
.b5705
    STA bottomPlanetLevelDataHiPtr,X
    STA enemiesKilledBottomPlanetsSinceLastUpdatePtr,X
    STA currentLevelInTopPlanetsPtr,X
    STA enemiesKilledTopPlanetsSinceLastUpdatePtr,X
    DEX
    BNE b5705
    RTS

\-------------------------------------------------------
\ MapPlanetProgressToLevelText
\-------------------------------------------------------
.MapPlanetProgressToLevelText
    LDX topPlanetPointerIndex
    LDA currentLevelInTopPlanets,X
    STA currentLevelInCurrentPlanet
    LDA #&00
    STA updateLevelForBottomPlanet
    JSR UpdateLevelText
    INC updateLevelForBottomPlanet
    LDX bottomPlanetPointerIndex
    LDA currentLevelInBottomPlanets,X
    STA currentLevelInCurrentPlanet
    JMP UpdateLevelText


\ ---- C64 iridisalpha.asm CheckProgressInPlanet, CheckProgressInBottomPlanet
\ CheckProgressInPlanet
\-------------------------------------------------------
.b5751                          \ (the RTS ending CalculatePointsForByte2 on the C64)
    RTS
.CheckProgressInPlanet
    LDX #&09
    LDA attractModeCountdown
    BNE b5751
    LDA #&13
.b575C
    CMP currentLevelInTopPlanets,X
    BNE b5767
    DEX
    BPL b575C
    INC bonusAwarded
.b5767
    LDA bonusBountiesEarned
    BNE b5751
    LDX oldTopPlanetIndex
    LDY currentTopPlanet
    LDX #&00
.b5774
    LDA enemiesKilledBottomPlanetsSinceLastUpdatePtr,Y
    CMP everyThirdLevelInPlanet,X
    BMI b578E
    INX
    DEY
    BNE b5774
    LDX currentTopPlanet
    CPX currentBottomPlanet
    BEQ b5791
    INX
    CPX currentBottomPlanet
    BEQ b5791
.b578E
    JMP CheckProgressInBottomPlanet

.b5791
    LDA currentTopPlanet
    CMP #&05
    BEQ b578E
    INC currentTopPlanet
    INC progressDisplaySelected
    LDA #&00
    STA lowerPlanetActivated
    JMP CheckProgressInBottomPlanet

.everyThirdLevelInPlanet
    EQUB &03,&06,&09,&0C,&0F
\-------------------------------------------------------
\ CheckProgressInBottomPlanet
\-------------------------------------------------------
.CheckProgressInBottomPlanet
    LDY currentBottomPlanet
    LDX #&00
.b57B0
    LDA currentLevelInTopPlanetsPtr,Y
    CMP everyThirdLevelInPlanet,X
    BMI b57CA
    INX
    DEY
    BNE b57B0
    LDX currentBottomPlanet
    CPX currentTopPlanet
    BEQ b57CB
    INX
    CPX currentTopPlanet
    BEQ b57CB
.b57CA
    RTS

.b57CB
    LDA currentBottomPlanet
    CMP #&05
    BEQ b57CA
    INC currentBottomPlanet
    INC progressDisplaySelected
    LDA #&00
    STA lowerPlanetActivated
    RTS


\ ---- C64 iridisalpha.asm lines 1384-1434

.hasEnteredNewLevel
    EQUB &01
.yPosMovementPatternForShips1
    EQUB &01, &02, &04, &08, &0A, &0C, &0E, &10
    EQUB &10, &10, &10, &10, &10, &10, &10, &14
.yPosMovementPatternForShips2
    EQUB &FF, &FE, &FC, &F9, &F7, &F5, &F3, &F1
    EQUB &F0, &F0, &F0, &F0, &F0, &F0, &F0, &EC

nullPtr = 0
    \ This is a pointer table for the data for each of the 4 active ships on the
    \ top planet and the bottom planet. It gets updated as ships die and levels
    \ change.
activeShipsWaveDataLoPtrArray = P%-&02
    \ Pointers to top planet ships.
    EQUB LO(planet1Level1Data2ndStage), LO(planet1Level1Data2ndStage), LO(planet1Level1Data2ndStage), LO(planet1Level1Data2ndStage)
    EQUB LO(nullPtr), LO(nullPtr) \ These two are always zero. This makes it easy
    \ to use an 'AND #$08'Â on the index to check
    \ if it is pointing to a top planet ship or a
    \ bottom planet one. Note that the array actually starts two bytes
    \ ahead of the first value ('= *-$02' above). THis means the first 4 are
    \ reference with index 2,3,4,5 rather than 0,1,2,3.
    \ Pointers to bottom planet ships.
    EQUB LO(planet1Level1Data2ndStage), LO(planet1Level1Data2ndStage), LO(planet1Level1Data), LO(planet1Level1Data)
activeShipsWaveDataHiPtrArray = P%-&02
    \ Pointers to top planet ships.
    EQUB HI(planet1Level1Data2ndStage), HI(planet1Level1Data2ndStage), HI(planet1Level1Data2ndStage), HI(planet1Level1Data2ndStage)
    EQUB HI(nullPtr), HI(nullPtr)
    \ Pointers to bottom planet ships.
    EQUB HI(planet1Level1Data2ndStage), HI(planet1Level1Data2ndStage), HI(planet1Level1Data), HI(planet1Level1Data)

    \ This is level data, one entry for each level per planet
indexForYPosMovementForUpperPlanetAttackShips = P%-&02
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
.someKindOfRateLimitingForAttackWaves
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    EQUB &00, &00
.updateRateForAttackShips
    EQUB &00, &00, &02, &02, &02, &02, &00, &00
    EQUB &02, &02
.rateForSwitchingToAlternateEnemy
    EQUB &02, &02, &00, &00, &00, &00, &FF, &FF
    EQUB &00, &00

.hasReachedSecondWaveAttackShips
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    EQUB &00, &00

.hasReachedThirdWaveAttackShips
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    EQUB &00, &00
.shipsThatHaveBeenHitByABullet
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    EQUB &00, &00
.shipHasAlreadyBeenHitByGilby
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    EQUB &00, &00, &00, &00
.previousAttackShipIndex
    EQUB &04
.nextShipOffset
    EQUB &00
.soundEffectInProgress
    EQUB &00, &01, &00, &01, &00, &00, &01, &00
\ ---- C64 iridisalpha.asm lines 1476-1527
    \ SetXToIndexOfShipThatNeedsReplacing
    \
    \ Searches activeShipsWaveDataHiPtrArray for an entry with zeroized ptrs
    \ indicating that the ship has been killed and needs to be replaced.
    \ Stores the index of the ships that needs replacing in the X register.
    \-------------------------------------------------------
.SetXToIndexOfShipThatNeedsReplacing
    LDA activeShipsWaveDataHiPtrArray,X
    BEQ FoundOneSoReturn
    LDA levelEntrySequenceActive
    BNE ReturnFromSearchingForShips
    INX

    \ Have we tried all the top planet ships without finding one
    \ that is dead (i.e. pointer set to zeros) and needs replacing?
    CPX #&06
    BEQ ReturnFromSearchingForShips
    \ Have we tried all the bottom planet ships without finding one
    \ that is dead (i.e. pointer set to zeros) and needs replacing?
    CPX #&0C
    BEQ ReturnFromSearchingForShips

    \ Keep checking.
    BNE SetXToIndexOfShipThatNeedsReplacing

.ReturnFromSearchingForShips
    LDA #&00
    RTS

.FoundOneSoReturn
    LDA #&FF

.ReturnEarly
    RTS

.topPlanetLevelDataLoPtr
    EQUB &A0
.topPlanetLevelDataHiPtr
    EQUB &A0
.bottomPlanetLevelDataLoPtr
    EQUB &58
.bottomPlanetLevelDataHiPtr
    EQUB &1E
.enemiesKilledTopPlanetsSinceLastUpdate
    EQUB &28, &00, &00, &00
.enemiesKilledTopPlanetsSinceLastUpdatePtr
    EQUB &00
.enemiesKilledBottomPlanetsSinceLastUpdate
    EQUB &18, &00, &00, &00
.enemiesKilledBottomPlanetsSinceLastUpdatePtr
    EQUB &00
.currentLevelInTopPlanets
    EQUB &06, &02, &06, &0A
.currentLevelInTopPlanetsPtr
    EQUB &08
.currentLevelInBottomPlanets
    EQUB &09, &0E, &0A, &0B, &01
.topPlanetStepsBetweenAttackWaveUpdates
    EQUB &04
.bottomPlanetStepsBetweenAttackWaveUpdates
    EQUB &04
.currentStepsBetweenTopPlanetAttackWaves
    EQUB &00
.currentStepsBetweenBottomPlanetAttackWaves
    EQUB &00

    \-------------------------------------------------------
\ ---- C64 iridisalpha.asm lines 1528-2770
    \ PerformMainGameProcessing
    \-------------------------------------------------------
.PerformMainGameProcessing
    LDA levelEntrySequenceActive
    BNE MainGameProcReturnEarly
    LDA gilbyHasJustDied
    BEQ MainGameGilbyAlive

    JMP ProcessGilbyExplosion
    \Returns

.MainGameGilbyAlive
    JSR PerformMainAttackWaveProcessing
    JSR UpdateAttackShipsPosition
    JSR DetectAttackShipCollisionWithGilby
    JSR DecreaseEnergyStorage
    JSR UpdateCoreEnergyValues
    DEC gameSequenceCounter
    BEQ GetNewWaveDataForAnyDeadShips
.MainGameProcReturnEarly
    RTS

.gameSequenceCounter
    EQUB &14

    \-------------------------------------------------------
    \ GetNewWaveDataForAnyDeadShips
    \-------------------------------------------------------
.GetNewWaveDataForAnyDeadShips
    LDA #&20
    STA gameSequenceCounter
    LDX #&02
    JSR SetXToIndexOfShipThatNeedsReplacing
    BEQ b4A1F \ Didn't find any dead ships to replace.

    LDA topPlanetStepsBetweenAttackWaveUpdates
    CMP currentStepsBetweenTopPlanetAttackWaves
    BEQ b4A1F \ Skips updating waves for top planet.

    LDA topPlanetLevelDataLoPtr
    STA activeShipsWaveDataLoPtrArray,X
    LDA topPlanetLevelDataHiPtr
    STA activeShipsWaveDataHiPtrArray,X
    TXA
    TAY
    JSR UpdateCurrentShipWaveDataPtrs
    INC currentStepsBetweenTopPlanetAttackWaves

.b4A1F
    LDX #&08
    JSR SetXToIndexOfShipThatNeedsReplacing
    BEQ ReturnEarly \ Skips updating waves for bottom planet.

    LDA bottomPlanetStepsBetweenAttackWaveUpdates
    CMP currentStepsBetweenBottomPlanetAttackWaves
    BEQ ReturnEarly \ Skips updating waves for bottom planet.

    LDA bottomPlanetLevelDataLoPtr
    STA activeShipsWaveDataLoPtrArray,X
    LDA bottomPlanetLevelDataHiPtr
    STA activeShipsWaveDataHiPtrArray,X
    TXA
    CLC
    ADC #&02
    TAY
    INC currentStepsBetweenBottomPlanetAttackWaves
    \ Falls through

    \-------------------------------------------------------
    \ UpdateCurrentShipWaveDataPtrs
    \-------------------------------------------------------
.UpdateCurrentShipWaveDataPtrs
    LDA activeShipsWaveDataLoPtrArray,X
    STA currentShipWaveDataLoPtr
    LDA activeShipsWaveDataHiPtrArray,X
    STA currentShipWaveDataHiPtr
    LDA #&00
    STA updatingWaveData
    STA shipHasAlreadyBeenHitByGilby,X
    \ Y contains the index of the previous enemy ship.
    STY previousAttackShipIndex
    \ Falls through

    \-------------------------------------------------------
    \ GetWaveDataForNewShip
    \ Loads the wave data for the current wave from level_data.asm and level_data2.asm.
    \ currentShipWaveDataLoPtr is a reference to one of the data chunks in those
    \ files.
    \-------------------------------------------------------
.GetWaveDataForNewShip
    \ X is the index of the ship in activeShipsWaveDataLoPtrArray
    LDY #&00
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipsColorArray + &01,X

    \ Byte 6 ($06): Usually an update rate for the attack ships.
    LDY #&06
    LDA (currentShipWaveDataLoPtr),Y
    STA rateForSwitchingToAlternateEnemy,X

    \ Byte 11; Some kind of rate limit.
    LDY #11
    LDA (currentShipWaveDataLoPtr),Y
    STA someKindOfRateLimitingForAttackWaves,X

    LDA #&00
    STA indexForYPosMovementForUpperPlanetAttackShips,X

    \ Byte 15; Update Rate for Attack Waves
    LDY #15
    LDA (currentShipWaveDataLoPtr),Y
    STA updateRateForAttackShips,X

    \ Byte 1 (Index $01): Sprite value for the attack ship for the upper planet.
    LDY #&01
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipsSpriteValueArray + &01,X

    \ Store the sprite value in the storage used to reload the game
    \ from pause mode or a restart.
    TXA
    TAY
    LDX orderForUpdatingPositionOfAttackShips,Y
    \ Byte 1 (Index $01): Sprite value for the attack ship for the upper planet.
    LDY #&01
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipSpritesLoadedFromBackingData,X

    \ Byte 2 (Index $02): The 'end' sprite value for the attack ship's animation
    \ for the upper planet.
    LDY #&02
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipSpriteAnimationEnd,X

    \ Byte 3 (Index $03): The animation frame rate for the attack ship.
    LDY #&03
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipAnimationFrameRate,X
    STA upperPlanetAttackShipInitialFrameRate,X

    \ Check if we're on the upper planet.
    TXA
    AND #&04
    BEQ WaveDataOnUpperPlanet

    \ We're on the lower planet.
    INY
    \ Y is now 4
    \ Byte 4 (Index $04): Sprite value for the attack ship for the lower planet.
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipSpritesLoadedFromBackingData,X

    INY
    \ Y is now 5
    \ Byte 5 (Index $05): The 'end' sprite value for the ship's lower planet animation.
    LDA (currentShipWaveDataLoPtr),Y
    STA upperPlanetAttackShipSpriteAnimationEnd,X

    TXA
    TAY
    LDA indexForActiveShipsWaveData,X
    TAY
    LDA upperPlanetAttackShipSpritesLoadedFromBackingData,X
    STA upperPlanetAttackShipsSpriteValueArray + &01,Y

.WaveDataOnUpperPlanet
    \ Y is now 18 ($12) - Byte 18 in the wave data
    \ which is the x-pos movement for the attack ship.
    LDY #18
    LDA (currentShipWaveDataLoPtr),Y
    CMP #&80
    \ Ignore if the upper bit is set.
    BEQ GetYPosMovement
    STA xPosMovementForUpperPlanetAttackShip,X

.GetYPosMovement
    INY
    \ Y is now 19 ($13) - Byte 19. This has the Y-Pos movement for the
    \ attack ship.
    LDA (currentShipWaveDataLoPtr),Y
    CMP #&80
    \ Ignore if the upper bit is set.
    BEQ GetXPosFrameRate
    AND #&F0
    CMP #&20
    BEQ b4AD6
    \ Y is still 19 ($13) - Byte 19.
    \ This has the Y-Pos movement for the attack ship.
    LDA (currentShipWaveDataLoPtr),Y
    JMP LoadYPosForAttackShip

.b4AD6
    TXA
    STX temporaryStorageForXRegister
    AND #&04
    BNE LowerBitOfYPosSet
    \ Y is still 19 ($13) - Byte 19.
    \ This has the Y-Pos movement for the attack ship.
    LDA (currentShipWaveDataLoPtr),Y
    AND #&0F
    TAX
    LDA yPosMovementPatternForShips2,X
    LDX temporaryStorageForXRegister
    JMP LoadYPosForAttackShip

    \ Y is still 19 ($13) - Byte 19.
    \ This has the Y-Pos movement for the attack ship.
.LowerBitOfYPosSet
    LDA (currentShipWaveDataLoPtr),Y
    AND #&0F
    TAX
    LDA yPosMovementPatternForShips1,X
    LDX temporaryStorageForXRegister

.LoadYPosForAttackShip
    STA yPosMovementForUpperPlanetAttackShips,X

.GetXPosFrameRate
    INY
    \ Y is now 20 ($14) - Byte 20.
    \ X Pos Frame Rate for the Attack ship.
    LDA (currentShipWaveDataLoPtr),Y
    CMP #&80
    \ Ignore if the upper bit is set.
    BEQ GetYPosFrameRate

    STA upperPlanetInitialXPosFrameRateForAttackShip,X
    STA upperPlanetXPosFrameRateForAttackShip,X

.GetYPosFrameRate
    INY
    \ Y is now 21 ($15) - Byte 21.
    \ Y Pos Frame Rate for the Attack ship.
    LDA (currentShipWaveDataLoPtr),Y
    CMP #&80
    \ Ignore if the upper bit is set.
    BEQ MaybeSetInitialRandomPositionsOfEnemy

    STA upperPlanetInitialYPosFrameRateForAttackShips,X
    STA upperPlanetYPosFrameRateForAttackShips,X

.MaybeSetInitialRandomPositionsOfEnemy
    LDA #&01
    LDA updatingWaveData
    BEQ SetInitialRandomPositionsOfEnemy
    RTS

    \ Set the initial Y Position of the new attack ships.
    \ This is random.
previousAttackShipIndexTmp = tmpPtrLo
.SetInitialRandomPositionsOfEnemy
    LDY previousAttackShipIndex
    LDA indexForActiveShipsWaveData,X
    TAX
    LDA attackShipsMSBXPosOffsetArray + &01,X
    STA upperPlanetAttackShipsMSBXPosArray + &01,Y
    JSR PutProceduralByteInAccumulatorRegister
    AND #&7F
    CLC
    ADC #&20
    STA upperPlanetAttackShipsXPosArray + &01,Y

    \ Are we on the upper or lower planet?
    TYA
    AND #&08
    BNE SetInitialRandomPositionLowerPlanet

.SetInitialRandomPositionUpperPlanet
    JSR PutProceduralByteInAccumulatorRegister
    AND #&3F
    CLC
    ADC #&40
    STA upperPlanetAttackShipsYPosArray + &01,Y

    STY previousAttackShipIndexTmp
    \ Byte 6 ($06): Usually an update rate for the attack ships.
    LDY #&06
    LDA (currentShipWaveDataLoPtr),Y
    BNE ReturnFromLoadingWaveDataEarly

    \ Byte 8 ($08): Default initiation Y position for the enemy.
    LDY #&08
    LDA (currentShipWaveDataLoPtr),Y
    BEQ ReturnFromLoadingWaveDataEarly

    LDA #&6C
    LDY previousAttackShipIndexTmp
    STA upperPlanetAttackShipsYPosArray + &01,Y

.ReturnFromLoadingWaveDataEarly
    RTS

.SetInitialRandomPositionLowerPlanet
    JSR PutProceduralByteInAccumulatorRegister
    AND #&3F
    CLC
    ADC #&98
    STA upperPlanetAttackShipsYPosArray + &01,Y

    STY previousAttackShipIndexTmp
    \ Byte 6 ($06): Determines if the inital Y Position of the ship is random or uses a default.
    LDY #&06
    LDA (currentShipWaveDataLoPtr),Y
    BNE ReturnFromLoadingWaveData

    \ Byte 8 ($08): A Hi-Ptr to wave data normally but treated here .
    LDY #&08
    LDA (currentShipWaveDataLoPtr),Y
    BEQ ReturnFromLoadingWaveData

    \ Set Y Pos to $90 if we have wave data in Bytes 8-9.
    LDA #&90
    LDY previousAttackShipIndexTmp
    STA upperPlanetAttackShipsYPosArray + &01,Y

.ReturnFromLoadingWaveData
    RTS

.orderForUpdatingPositionOfAttackShips
    EQUB &00, &00, &00, &01, &02, &03, &00, &00
    EQUB &04, &05, &06, &07
.indexForActiveShipsWaveData
    EQUB &02, &03, &04, &05, &08, &09, &0A, &0B
.indexIntoUpperPlanetAttackShipXPosAndYPosArray
    EQUB &00, &00, &02, &03, &04, &05, &00, &00
    EQUB &0A, &0B, &0C, &0D
.indexIntoUpperPlanetAttackShipsYPosArray
    EQUB &02, &03, &04, &05, &0A, &0B, &0C, &0D
.indexIntoYPosMovementForUpperPlanetAttackShips
    EQUB &00, &00, &00, &01, &02, &03, &00, &00
    EQUB &00, &00, &04, &05, &06, &07
.indexIntoAttackWaveDataHiPtrArray
    EQUB &00, &00, &02, &03, &04, &05, &00, &00
    EQUB &00, &00, &08, &09, &0A, &0B
    \-------------------------------------------------------
    \ PerformMainAttackWaveProcessing
    \-------------------------------------------------------
.PerformMainAttackWaveProcessing
    LDY #&00
    LDA pauseModeSelected
    BEQ UpdateEnemyStateLoop
    RTS

    \ This loop updates the state of each of the 8 attack ships
    \ that are active at any one time tracked by activeShipsWaveDataLoPtrArray. It's 4 for the
    \ top planet, and 4 for the bottom planet.
.UpdateEnemyStateLoop
    LDX indexForActiveShipsWaveData,Y
    LDA activeShipsWaveDataHiPtrArray,X
    \ When there is no ship (anymore) for an entry its pointer will be zeroes.
    BEQ NoShipToUpdate
    STY tempVarStorage
    JSR ProcessAttackWaveDataForActiveShip
    LDY tempVarStorage
.NoShipToUpdate
    INY
    CPY #&08
    BNE UpdateEnemyStateLoop

    LDA hasEnteredNewLevel
    BEQ ReturnFromMainWave
    LDA #&00
    STA currentStepsBetweenTopPlanetAttackWaves
    STA currentStepsBetweenBottomPlanetAttackWaves
    STA hasEnteredNewLevel
.ReturnFromMainWave
    RTS

    \-------------------------------------------------------
    \ ProcessAttackWaveDataForActiveShip
    \-------------------------------------------------------
.ProcessAttackWaveDataForActiveShip
    \ X is the current value in indexForActiveShipsWaveData
    STA currentShipWaveDataHiPtr
    LDA activeShipsWaveDataLoPtrArray,X
    STA currentShipWaveDataLoPtr
    LDA hasEnteredNewLevel
    BEQ StillOnSameLevel

    \ We've entered a new level.
    \ Get the wave data from the wave data store and return
    LDA #HI(attackWaveData)
    STA currentShipWaveDataHiPtr
    LDA #LO(attackWaveData)
    STA currentShipWaveDataLoPtr
    JMP GetWaveDataForShipForNewLevel
    \ Returns


.StillOnSameLevel
    LDA shipsThatHaveBeenHitByABullet,X
    BNE UpdateScoresAfterHittingShipWithBullet
    JMP CheckForCollisionsBeforeUpdatingCurrentShipsWaveData
    \ Returns

    \-------------------------------------------------------
    \ UpdateScoresAfterHittingShipWithBullet
    \-------------------------------------------------------
.UpdateScoresAfterHittingShipWithBullet
    LDA #&00
    STA shipsThatHaveBeenHitByABullet,X

    LDA #LO(newPlanetSound)
    STA secondarySoundEffectLoPtr
    LDA #HI(newPlanetSound)
    STA secondarySoundEffectHiPtr
    JSR ResetRepetitionForSecondarySoundEffect
    LDA #&1C
    STA soundEffectInProgress

    \ Did the bullet hit a ship on the top planet or bottom planet?
    TXA
    PHA
    AND #&08
    BNE BulletHitShipOnBottomPlanet

    \ Bullet hit a ship on the top planet.

    \ Hitting the warp gate increments the planet for warp.
    LDA levelEntrySequenceActive
    BNE AddPointsForHittingEnemy
    LDA attractModeCountdown
    BNE AddPointsForHittingEnemy
    INC topPlanetPointerIndex
    LDA topPlanetPointerIndex
    CMP currentTopPlanet
    BNE AddPointsForHittingEnemy

    LDA #&00
    STA topPlanetPointerIndex
    \ Get the points multiplier for hitting enemies in this level
    \ from the wave data.
.AddPointsForHittingEnemy
    \ Byte 34
    LDY #34
    LDA (currentShipWaveDataLoPtr),Y
    JSR CalculatePointsForByte2
    CLC
    ADC pointsEarnedTopPlanetByte1
    STA pointsEarnedTopPlanetByte1
    LDA pointsEarnedTopPlanetByte2
    ADC pointsToAddToPointsEarnedByte2
    STA pointsEarnedTopPlanetByte2
    JMP ContinueCalculatingScoreFromHit

    \ Bullet hit a ship on the bottom planet.
.BulletHitShipOnBottomPlanet
    \ Hitting the warp gate increments the planet for warp.
    LDA levelEntrySequenceActive
    BNE AddPointsForHittingEnemyLowerPlanet
    LDA attractModeCountdown
    BNE AddPointsForHittingEnemyLowerPlanet
    INC bottomPlanetPointerIndex
    LDA bottomPlanetPointerIndex
    CMP currentBottomPlanet
    BNE AddPointsForHittingEnemyLowerPlanet

    LDA #&00
    STA bottomPlanetPointerIndex
    \ Get the points multiplier for hitting enemies in this level
    \ from the wave data.
.AddPointsForHittingEnemyLowerPlanet
    \ Byte 34
    LDY #34
    LDA (currentShipWaveDataLoPtr),Y
    JSR CalculatePointsForByte2
    CLC
    ADC pointsEarnedBottomPlanetByte1
    STA pointsEarnedBottomPlanetByte1
    LDA pointsEarnedBottomPlanetByte2
    ADC pointsToAddToPointsEarnedByte2
    STA pointsEarnedBottomPlanetByte2

.ContinueCalculatingScoreFromHit
    JSR DrawPlanetProgressPointers
    PLA
    TAX
    \ Get the points multiplier for hitting enemies in this level
    \ from the wave data.
    LDY #34
    LDA (currentShipWaveDataLoPtr),Y
    BEQ LoadExplosionAnimation
    LDA attractModeCountdown
    BNE LoadExplosionAnimation

    \ Are we on the bottom planet?
    TXA
    AND #&08
    BNE UpdateProgressBottomPlanet

    \ We're on the top planet.
    JSR IncreaseEnergyTopOnly
    JSR UpdateTopPlanetProgressData
    JMP LoadExplosionAnimation

.UpdateProgressBottomPlanet
    JSR UpdateBottomPlanetProgressData
    JSR IncreaseEnergyBottomOnly

    \ Byte 29: Load the explosion animation, if there is one. For most
    \ enemies this is the spinning rings defined by spinningRings.
.LoadExplosionAnimation
    LDY #29
    LDA (currentShipWaveDataLoPtr),Y
    BEQ CheckForCollisionsBeforeUpdatingCurrentShipsWaveData
    \ There's a Hi Ptr for the explosion animation, so decrement
    \ Y to point it at the Lo Ptr and load the ptrs as the new
    \ wave data for the enemy.
    DEY
    JMP UpdateWaveDataPointersForCurrentEnemy
    \Returns

    \-------------------------------------------------------
    \ CheckForCollisionsBeforeUpdatingCurrentShipsWaveData
    \-------------------------------------------------------
.CheckForCollisionsBeforeUpdatingCurrentShipsWaveData
    \ X is the current value in indexForActiveShipsWaveData
    \ We're checking if this is the first time the ship has been hit by the gilby.
    \ If so, there may be a new state for the enemy to turn into, e.g. a licker ship
    \ seed turning into a licker ship.
    LDA shipHasAlreadyBeenHitByGilby,X
    BEQ JumpToGetNewShipDataFromDataStore

    LDA #&00
    STA shipHasAlreadyBeenHitByGilby,X

    \ Byte 31: Check if there is another set of wave data to get for this wave when it is first hit.
    LDY #31
    LDA (currentShipWaveDataLoPtr),Y
    BEQ JumpToGetNewShipDataFromDataStore

    \ Byte 14 (Index $0E): Controls the rate at which new enemies are added?
    \ Is there a rate at which new enemies are added?
    LDY #14
    LDA (currentShipWaveDataLoPtr),Y
    BEQ CheckCollisionType

    TXA
    AND #&08 \ Is X pointing to lower planet ships?
    BNE DecrementStepsThenCheckCollisionsForBottomPlanet

    \ X is pointing to a top planet ship.
    DEC currentStepsBetweenTopPlanetAttackWaves
    JMP CheckCollisionType
    \ Returns

    \-------------------------------------------------------
    \ JumpToGetNewShipDataFromDataStore
    \-------------------------------------------------------
.JumpToGetNewShipDataFromDataStore
    JMP GetNewShipDataFromDataStore
    \ Returns

    \-------------------------------------------------------
    \ DecrementStepsThenCheckCollisionsForBottomPlanet
    \-------------------------------------------------------
.DecrementStepsThenCheckCollisionsForBottomPlanet
    DEC currentStepsBetweenBottomPlanetAttackWaves
    \ Falls through
    \-------------------------------------------------------
    \ CheckCollisionType
    \-------------------------------------------------------
.CheckCollisionType
    \ Byte 36: Does an exploded version of the enemy allow us to warp to the
    \ other planet?
    LDY #36
    LDA (currentShipWaveDataLoPtr),Y
    BNE MaybeTransferToOtherPlanet
    JMP UpdateEnergyLevelsAfterCollision
    \Returns

    \-------------------------------------------------------
    \ MaybeTransferToOtherPlanet
    \-------------------------------------------------------
.MaybeTransferToOtherPlanet
    LDA joystickInput
    AND #JOYSTICK_FIRE
    BEQ JumpToGetNewShipDataFromDataStore

    \ Fire not pressed while passing through explosion ring so can
    \ transfer to other planet
    LDA lowerPlanetActivated
    BNE JumpToGetNewShipDataFromDataStore

    LDA setToZeroIfOnUpperPlanet
    BNE TransferToTheUpperPlanet \ BNE, so branch if setToZeroIfOnUpperPlanet is not $00.

    \ Transfer to the lower planet.
    JSR ResetRepetitionForPrimarySoundEffect
    LDA #LO(transferToLowerPlanetSoundEffect)
    STA primarySoundEffectLoPtr
    LDA #HI(transferToLowerPlanetSoundEffect)
    STA primarySoundEffectHiPtr

    \ We're setting setToZeroIfOnUpperPlanet to $08 here to
    \ indicate we're now on the lower planet.
    LDA #&08
    \ We always branch to InitializeStateAfterPlanetTransfer
    \ since A is always $08 here.
    BNE InitializeStateAfterPlanetTransfer

.TransferToTheUpperPlanet
    JSR ResetRepetitionForPrimarySoundEffect
    LDA #LO(transferToUpperPlanetSoundEffect)
    STA primarySoundEffectLoPtr
    LDA #HI(transferToUpperPlanetSoundEffect)
    STA primarySoundEffectHiPtr

    \ We're setting setToZeroIfOnUpperPlanet to $00 here to
    \ indicate we're now on the upper planet.
    LDA #&00
.InitializeStateAfterPlanetTransfer
    STA setToZeroIfOnUpperPlanet
    LDA #&00
    STA currentEntropy
    LDA #&08
    STA upperPlanetEntropyStatus
    STA lowerPlanetEntropyStatus
    LDA #&05
    STA gilbyExploding
    LDA #&04
    STA starFieldInitialStateArray - &01
    \ Falls through

    \-------------------------------------------------------
    \ UpdateEnergyLevelsAfterCollision
    \-------------------------------------------------------
.UpdateEnergyLevelsAfterCollision
    \ Byte 35: Check if the enemy saps energy from the gilby?
    LDY #35
    LDA (currentShipWaveDataLoPtr),Y
    BEQ NoMultiplierAppliedToCollision

    LDA #LO(shipCollidedWithGilbySound)
    STA primarySoundEffectLoPtr
    LDA #HI(shipCollidedWithGilbySound)
    STA primarySoundEffectHiPtr
    JSR ResetRepetitionForPrimarySoundEffect
    LDA #&0E
    STA gilbyExploding
    LDA #&02
    STA starFieldInitialStateArray - &01
    LDA currentGilbySpeed
    EOR #&FF
    CLC
    ADC #&01
    STA currentGilbySpeed

    LDA setToZeroIfOnUpperPlanet
    BEQ EnergyUpdateTopPlanet

    LDA extraAmountToDecreaseEnergyByBottomPlanet
    BNE NoMultiplierAppliedToCollision
    \ Y is still 35.
    LDA (currentShipWaveDataLoPtr),Y
    JSR AugmentAmountToDecreaseEnergyByBountiesEarned
    STA extraAmountToDecreaseEnergyByBottomPlanet
    BNE NoMultiplierAppliedToCollision

.EnergyUpdateTopPlanet
    LDA extraAmountToDecreaseEnergyByTopPlanet
    BNE NoMultiplierAppliedToCollision
    \ Y is still 35.
    LDA (currentShipWaveDataLoPtr),Y
    JSR AugmentAmountToDecreaseEnergyByBountiesEarned
    STA extraAmountToDecreaseEnergyByTopPlanet

.NoMultiplierAppliedToCollision
    \ Byte 30: Hi/Lo Ptr for the Explosion Sprite
    LDY #30
    JMP UpdateWaveDataPointersForCurrentEnemy
    \ Returns

    \-------------------------------------------------------
    \ GetNewShipDataFromDataStore
    \-------------------------------------------------------
.GetNewShipDataFromDataStore
    LDA hasReachedSecondWaveAttackShips,X
    BEQ No2ndWaveData

    LDA #&00
    STA hasReachedSecondWaveAttackShips,X

    \ Byte 25: The 2nd stage of wave data for this enemy.
    LDY #25
    LDA (currentShipWaveDataLoPtr),Y
    BEQ No2ndWaveData

    DEY
    JMP UpdateWaveDataPointersForCurrentEnemy

.No2ndWaveData
    LDA hasReachedThirdWaveAttackShips,X
    BEQ No3rdWaveData

    LDA #&00
    STA hasReachedThirdWaveAttackShips,X

    \ Byte 27: The 3rd stage of wave data for this enemy.
    LDY #27
    LDA (currentShipWaveDataLoPtr),Y
    BEQ No3rdWaveData

    DEY
    JMP UpdateWaveDataPointersForCurrentEnemy

.No3rdWaveData
    LDA joystickInput
    AND #&10
    BNE No4thWaveData

    \ Fire is pressed.

    \ Byte 33: Check if we should load extra stage data for this enemy.
    \ FIXME: When this is set it would incorrectly expect there
    \ to be a hi/lo ptr in $20 and $21, when there isn't.
    LDY #33
    LDA (currentShipWaveDataLoPtr),Y
    BEQ No4thWaveData
    DEY
    JMP UpdateWaveDataPointersForCurrentEnemy
    \ Returns

.No4thWaveData
    LDA updateRateForAttackShips,X
    BEQ UpdateAttackShipDataForNewShip
    DEC updateRateForAttackShips,X
    BNE UpdateAttackShipDataForNewShip
    \ Byte 14: Controls the rate at which new enemies are added.
    \ This is only set when the current ship data is defaultExplosion
    \ so in most cases we will go straight to SwitchToAlternatingWaveData.
    LDY #14
    LDA (currentShipWaveDataLoPtr),Y
    BEQ SwitchToAlternatingWaveData

    \ Are we on the top or bottom planet?
    TXA
    AND #&08
    BNE NewShipDataForBottomPlanet

    \ We're on the top planet.
    DEC currentStepsBetweenTopPlanetAttackWaves
    JMP SwitchToAlternatingWaveData

.NewShipDataForBottomPlanet
    DEC currentStepsBetweenBottomPlanetAttackWaves

.SwitchToAlternatingWaveData
    LDY #16

    \-------------------------------------------------------
    \ UpdateWaveDataPointersForCurrentEnemy
    \-------------------------------------------------------
.UpdateWaveDataPointersForCurrentEnemy
    \ Byte 16  Y has been set to 16 above, so we're pulling in the pointer
    \ to the second tranche of wave data for this level.
    \ Or Y has been set by the caller.
    LDA (currentShipWaveDataLoPtr),Y
    PHA
    INY
    \ Byte 17
    LDA (currentShipWaveDataLoPtr),Y

    \ If we have a nullPtr then there's no wave data to get
    \ so the enemy ship can be cleared out and we can return.
    BEQ ClearDeadShipFromLevelData

    STA activeShipsWaveDataHiPtrArray,X
    STA currentShipWaveDataHiPtr
    PLA
    STA currentShipWaveDataLoPtr
    STA activeShipsWaveDataLoPtrArray,X
    \ Falls through

    \-------------------------------------------------------
    \ GetWaveDataForShipForNewLevel
    \-------------------------------------------------------
.GetWaveDataForShipForNewLevel
    LDA #&FF
    STA updatingWaveData
    JSR GetWaveDataForNewShip
    LDA #&00
    STA updatingWaveData
    RTS

    \-------------------------------------------------------
    \ ClearDeadShipFromLevelData
    \-------------------------------------------------------
.ClearDeadShipFromLevelData
    LDA #&F0
    STA upperPlanetAttackShipsSpriteValueArray + &01,X
    PHA
    LDA #&00
    STA activeShipsWaveDataHiPtrArray,X
    LDY orderForUpdatingPositionOfAttackShips,X
    PLA
    STA upperPlanetAttackShipSpritesLoadedFromBackingData,Y
    LDA #&F1
    STA upperPlanetAttackShipSpriteAnimationEnd,Y
    PLA
    RTS

.positionRelativeToGilby
    EQUB &00
.updatingWaveData
    EQUB &00
.currentTopPlanet
    EQUB &01
.currentBottomPlanet
    EQUB &01

newMovementHiPtr = tempHiPtr3
newMovementLoPtr = tempLoPtr3

    \-------------------------------------------------------
    \ UpdateAttackShipDataForNewShip
    \-------------------------------------------------------
.UpdateAttackShipDataForNewShip
    \ This section up to MaybeQuicklyGravitatesToGilby is unused
    \ because Bytes 9 and 10 are never actually set. This also means
    \ Byte 11 is never used because someKindOfRateLimitingForAttackWaves
    \ is only ever referenced here.
    \ It looks like Byte 11 contains a value X so that for every Xth ship
    \ we add here Bytes 9 and 10 are used to set its initial position on the
    \ screen and an initial frame rate for the enemy. For this to work Bytes 9
    \ and 10 would have to contain the Hi/Lo Ptr to an address to Bytes 18-21
    \ in this or another set of level data.

    \ Byte 10:
    LDY #10
    LDA (currentShipWaveDataLoPtr),Y
    BEQ MaybeQuicklyGravitatesToGilby

.UnusedRoutine
    \ As above, this section is never reached because Byte 10 is never set.
    DEC someKindOfRateLimitingForAttackWaves,X
    BNE MaybeQuicklyGravitatesToGilby

    \ Store Bytes 10 and 11 in tempLoPtr3 and newMovementHiPtr respectively.
    STA newMovementHiPtr
    DEY
    \ Byte 9: Y is now $09.
    LDA (currentShipWaveDataLoPtr),Y
    STA newMovementLoPtr

    \ Byte 11 in the wave data defines some kind of rate limiting.
    LDY #11
    LDA (currentShipWaveDataLoPtr),Y
    STA someKindOfRateLimitingForAttackWaves,X

    \ newMovementLoPtr would have pointed to some section of Bytes 18-21
    \ in another set of leval data. So it would get loaded here to
    \ populate the behaviour for the attack wave.
    LDY indexForYPosMovementForUpperPlanetAttackShips,X
    LDA orderForUpdatingPositionOfAttackShips,X
    TAX
    LDA (newMovementLoPtr),Y
    CMP #&80
    BEQ SkipLoadingWaveData

    \ Load Byte 18, the X Pos movememnt.
    LDA (newMovementLoPtr),Y
    STA xPosMovementForUpperPlanetAttackShip,X

    \ Load Byte 19, the Y Pos movement.
    INY
    LDA (newMovementLoPtr),Y
    STA yPosMovementForUpperPlanetAttackShips,X

    \ Load Byte 20, the X Pos framerate.
    INY
    LDA (newMovementLoPtr),Y
    STA upperPlanetInitialXPosFrameRateForAttackShip,X
    STA upperPlanetXPosFrameRateForAttackShip,X

    \ Load Byte 21, the Y Pos framerate.
    INY
    LDA (newMovementLoPtr),Y
    STA upperPlanetInitialYPosFrameRateForAttackShips,X
    STA upperPlanetYPosFrameRateForAttackShips,X

    INY
    LDA indexForActiveShipsWaveData,X
    TAX
    TYA
    STA indexForYPosMovementForUpperPlanetAttackShips,X
    JMP MaybeQuicklyGravitatesToGilby

    \ Load the Lo Ptr for Wave data, but this is never used.
    \ We never here because $0A in the wave data is never set either.
.SkipLoadingWaveData
    LDY #&0C
    LDA indexForActiveShipsWaveData,X
    TAX
    JMP UpdateWaveDataPointersForCurrentEnemy

.MaybeQuicklyGravitatesToGilby
    \ Byte 23:  Does the enemy gravitate quickly towards the gilby when it is shot?
    LDY #23
    LDA (currentShipWaveDataLoPtr),Y
    BEQ MaybeStickyAttackShipBehaviour

    \ After being destroyed the enemy gravitates quickly towards the gilby.
    \ There are two types of behaviour $01 or $23.
    CLC
    ADC gilbyVerticalPositionUpperPlanet
    STA positionRelativeToGilby
    LDA orderForUpdatingPositionOfAttackShips,X
    TAX
    LDA upperPlanetYPosFrameRateForAttackShips,X
    CMP #&01
    BNE NoVerticalMovementRequired
    \ Y is still 23.
    LDA (currentShipWaveDataLoPtr),Y
    CMP #&23
    BNE b4E96
    LDA #&77
    STA positionRelativeToGilby
.b4E96
    TXA
    AND #&04
    BEQ b4EA6
    LDA #&FF
    SEC
    SBC positionRelativeToGilby
    ADC #&07
    STA positionRelativeToGilby
.b4EA6
    LDA indexIntoUpperPlanetAttackShipsYPosArray,X
    TAX
    LDA upperPlanetAttackShipsYPosArray + &01,X
    PHA
    LDA indexIntoYPosMovementForUpperPlanetAttackShips,X
    TAX
    PLA
    \ Now decide whether to move up or down.
    CMP positionRelativeToGilby
    BEQ NoVerticalMovementRequired
    BMI MoveDownToGilby
.MoveUpToGilby
    DEC yPosMovementForUpperPlanetAttackShips,X
    DEC yPosMovementForUpperPlanetAttackShips,X
.MoveDownToGilby
    INC yPosMovementForUpperPlanetAttackShips,X
.NoVerticalMovementRequired
    LDA indexForActiveShipsWaveData,X
    TAX

.MaybeStickyAttackShipBehaviour
    \ Byte 22: Does the enemy have the stickiness behaviour?
    LDY #22
    LDA (currentShipWaveDataLoPtr),Y
    BEQ MaybeSwitchToAlternateEnemyPattern

    \ The enemy is sticky, so make it stick to the gilby.
    CLC
    ADC #&58
    STA positionRelativeToGilby
    LDA orderForUpdatingPositionOfAttackShips,X
    TAX
    LDA upperPlanetXPosFrameRateForAttackShip,X
    CMP #&01
    BNE NoHorizontalMovementRequired
    LDA indexIntoUpperPlanetAttackShipsYPosArray,X
    TAX
    CLC
    LDA upperPlanetAttackShipsMSBXPosArray + &01,X
    BEQ b4EE9
    SEC
.b4EE9
    LDA upperPlanetAttackShipsXPosArray + &01,X
    ROR A
    PHA
    LDA indexIntoYPosMovementForUpperPlanetAttackShips,X
    TAX
    PLA
    CMP positionRelativeToGilby
    BMI MoveRightToGilby
.MoveLeftToGilby
    DEC xPosMovementForUpperPlanetAttackShip,X
    DEC xPosMovementForUpperPlanetAttackShip,X
.MoveRightToGilby
    INC xPosMovementForUpperPlanetAttackShip,X
.NoHorizontalMovementRequired
    LDA indexForActiveShipsWaveData,X
    TAX

.MaybeSwitchToAlternateEnemyPattern
    \ Byte 6 ($06): Usually an update rate for the attack ships.
    LDY #&06
    LDA (currentShipWaveDataLoPtr),Y
    BEQ EarlyReturnFromAttackShipBehaviour

    DEC rateForSwitchingToAlternateEnemy,X
    BNE EarlyReturnFromAttackShipBehaviour

    \ Byte 6 ($06): Usually an update rate for the attack ships.
    LDA (currentShipWaveDataLoPtr),Y
    STA rateForSwitchingToAlternateEnemy,X

    \ Push the current ship's position data onto the stack.
    TXA
    PHA
    LDY indexIntoUpperPlanetAttackShipXPosAndYPosArray,X
    LDA upperPlanetAttackShipsXPosArray + &01,Y
    PHA
    LDA upperPlanetAttackShipsMSBXPosArray + &01,Y
    PHA
    LDA upperPlanetAttackShipsYPosArray + &01,Y
    PHA

    \ Are we on the top or bottom planet?
    TXA
    AND #&08
    BNE LowerPlanetAttackShipBehaviour

    \ We're on the upper planet.
    LDX #&02
.ProcessAttackShipBehaviour
    JSR SetXToIndexOfShipThatNeedsReplacing
    BEQ ResetAndReturnFromAttackShipBehaviour

    \ Pop the current ship's position data from the stack and
    \ populate it into the new ship's position.
    LDY indexIntoUpperPlanetAttackShipXPosAndYPosArray,X
    PLA
    STA upperPlanetAttackShipsYPosArray + &01,Y
    PLA
    BEQ MSBXPosOffsetIzZero

    LDA attackShipsMSBXPosOffsetArray + &01,X
.MSBXPosOffsetIzZero
    STA upperPlanetAttackShipsMSBXPosArray + &01,Y
    PLA
    STA upperPlanetAttackShipsXPosArray + &01,Y
    PLA

    \ Byte 7 of Wave Data gets loaded now. Bytes 7 and 8
    \ contain the hi/lo ptrs to the alternate enemy data.
    LDY #&07
    JMP UpdateWaveDataPointersForCurrentEnemy

.LowerPlanetAttackShipBehaviour
    LDX #&08
    BNE ProcessAttackShipBehaviour

.ResetAndReturnFromAttackShipBehaviour
    PLA
    PLA
    PLA
    PLA
    TAX

.EarlyReturnFromAttackShipBehaviour
    RTS

.EarlyReturnFromAttackShipsPosition
    RTS

.setToZeroIfOnUpperPlanet
    EQUB &00
.currentAttackShipXPos
    EQUB &00
.currentAttackShipYPos
    EQUB &00, &00
    \-------------------------------------------------------
    \ UpdateAttackShipsPosition
    \-------------------------------------------------------
.UpdateAttackShipsPosition
    LDA setToZeroIfOnUpperPlanet
    TAY
    AND #&08 \ Checks if we're on the lower planet.
    BEQ DontAdjustForLowerPlanet

    \ Decrement Y twice if setToZeroIfOnUpperPlanet has an $08.
    \ i.e. we are on the lower planet.
    DEY
    DEY

.DontAdjustForLowerPlanet
    LDA upperPlanetAttackShipsMSBXPosArray + &01,Y
    BMI b4F89
    LDY setToZeroIfOnUpperPlanet
    LDA upperPlanetAttackShipsMSBXPosArray + &01,Y
    CLC
    BEQ b4F74
    SEC
.b4F74
    LDA upperPlanetAttackShipsXPosArray + &01,Y
    ROR A
    STA currentAttackShipXPos
    LDA upperPlanetAttackShipsYPosArray + &01,Y
    STA currentAttackShipYPos
    LDA #&00
    STA nextShipOffset
    JSR UpdateAttackShipsMSBXPosition
.b4F89
    LDA upperPlanetAttackShipsMSBXPosArray + &02,Y
    BMI EarlyReturnFromAttackShipsPosition
    CLC
    BEQ b4F92
    SEC
.b4F92
    LDA upperPlanetAttackShipsXPosArray + &02,Y
    ROR A
    STA currentAttackShipXPos
    LDA upperPlanetAttackShipsYPosArray + &02,Y
    STA currentAttackShipYPos
    LDA #&01
    STA nextShipOffset
    \ Falls through

    \-------------------------------------------------------
    \ UpdateAttackShipsMSBXPosition
    \-------------------------------------------------------
.UpdateAttackShipsMSBXPosition
    TYA
    TAX
    INX
    INX

.UpdateAttackShipsMSBXPositionLoop
    STX tempLoPtr3
    LDA indexIntoAttackWaveDataHiPtrArray,X
    TAX
    LDA activeShipsWaveDataHiPtrArray,X
    BNE b4FB6
    JMP SkipRestofMXBPositionUpdates

.b4FB6
    LDX tempLoPtr3
    CLC
    LDA upperPlanetAttackShipsMSBXPosArray + &01,X
    BEQ b4FBF
    SEC
.b4FBF
    LDA upperPlanetAttackShipsXPosArray + &01,X
    ROR A
    SEC
    SBC currentAttackShipXPos
    BPL b4FCB
    EOR #&FF
.b4FCB
    CMP #&08
    BMI b4FD2
    JMP SkipRestofMXBPositionUpdates

.b4FD2
    LDA upperPlanetAttackShipsYPosArray + &01,X
    SEC
    SBC currentAttackShipYPos
    BPL b4FDD
    EOR #&FF
.b4FDD
    CMP #&10
    BMI b4FE4
    JMP SkipRestofMXBPositionUpdates

.b4FE4
    LDA indexIntoAttackWaveDataHiPtrArray,X
    TAX
    LDA activeShipsWaveDataLoPtrArray,X
    STA currentShipWaveDataLoPtr
    LDA activeShipsWaveDataHiPtrArray,X
    STA currentShipWaveDataHiPtr
    STY tempVarStorage

    \ Byte 29: Load the explosion animation for the enemy.
    LDY #29
    LDA (currentShipWaveDataLoPtr),Y
    LDY tempVarStorage
    CMP #&00
    BEQ SkipRestofMXBPositionUpdates

    \ Bullet hit an attack ship
    LDA #&FF
    STA shipsThatHaveBeenHitByABullet,X
    TYA
    PHA
    CLC
    ADC nextShipOffset
    TAY
    LDX tempLoPtr3
    TYA
    AND #&08
    BEQ b5013
    DEY
    DEY
.b5013
    LDA #&FF
    STA upperPlanetAttackShipsMSBXPosArray + &01,Y
    PLA
    TAY
    RTS

.SkipRestofMXBPositionUpdates
    LDX tempLoPtr3
    INX
    CPX #&06
    BEQ CollisionReturnEarly
    CPX #&0E
    BEQ CollisionReturnEarly
    JMP UpdateAttackShipsMSBXPositionLoop

.CollisionReturnEarly
    RTS

    \-------------------------------------------------------
    \ DetectAttackShipCollisionWithGilby
    \-------------------------------------------------------
.DetectAttackShipCollisionWithGilby
    LDY #&00
    LDA levelEntrySequenceActive
    BNE CollisionReturnEarly
    LDA attractModeCountdown
    BNE CollisionReturnEarly

    LDA setToZeroIfOnUpperPlanet
    BEQ b503C

    \ Incrememnt Y if on lower planet.
    INY

.b503C
    LDX setToZeroIfOnUpperPlanet
    \ X is now $00 if on upper planet, $08 if on lower planet.
    INX
    INX
    \ X is now $02 if on upper planet, $10 if on lower planet.

.CheckCollisionsLoop
    CLC
    LDA upperPlanetAttackShipsMSBXPosArray + &01,X
    BEQ b5048
    SEC
.b5048
    LDA upperPlanetAttackShipsXPosArray + &01,X
    ROR A
    SEC
    SBC #&58
    BPL b5053
    EOR #&FF
.b5053
    CMP #&08
    BMI b505A
    JMP GoToNextShip

.b505A
    LDA upperPlanetAttackShipsYPosArray + &01,X
    SEC
    \ Y is set to $01 above if we are on the lower planet, so this
    \ will reference gilbyVerticalPositionLowerPlanet.
    SBC gilbyVerticalPositionUpperPlanet,Y
    BPL b5065
    EOR #&FF
.b5065
    CMP #&08
    BMI b506C
    JMP GoToNextShip

tempXStorage = tempLoPtr3
.b506C
    STX tempXStorage
    LDA indexIntoAttackWaveDataHiPtrArray,X
    TAX
    LDA #&FF
    STA shipHasAlreadyBeenHitByGilby,X
    LDX tempXStorage

.GoToNextShip
    INX
    CPX #&06
    BEQ ExitRTS
    CPX #&0E
    BEQ ExitRTS
    JMP CheckCollisionsLoop

.ExitRTS
    RTS
\ ---- C64 iridisalpha.asm lines 7159-7162
.PutProceduralByteInAccumulatorRegister
randomIntToIncrement = P%+&01
    LDA randomPlanetData
    INC randomIntToIncrement
    RTS
\ ---- C64 iridisalpha.asm lines 5460-5510
.colorsForAttackShips
.backgroundColorsForPlanets
    EQUB BLACK, WHITE, RED, CYAN, PURPLE, GREEN, BLUE, YELLOW
    EQUB ORANGE, BROWN, LTRED, GRAY1, GRAY2, LTGREEN, LTBLUE, GRAY3
.unusedByte1
    EQUB &04
.unusedByte2
    EQUB &05
    EQUB &00

upperPlanetAttackShipsXPosArray = P%-&01
.upperPlanetGilbyBulletXPos
    EQUB &A8
.upperPlanetAttackShip2XPos
    EQUB &A0, &98, &90, &88, &80, &00

lowerPlanetAttackShipsXPosArray = P%-&01
.lowerPlanetAttackShip1XPos
    EQUB &00
.lowerPlanetAttackShip2XPos
    EQUB &B8
.lowerPlanetAttackShip3XPos
    EQUB &C0, &C8, &D0, &D8, &E0

upperPlanetAttackShipsSpriteValueArray = P%-&01
.upperPlanetGilbyBulletSpriteValue
    EQUB &D3
.upperPlanetAttackShip2SpriteValue
    EQUB &D3
.upperPlanetAttackShip3SpriteValue
    EQUB &D3, &D3, &D3, &D3

lowerPlanetAttackShipsSpriteValueArray = P%-&01
.lowerPlanetGilbyBulletSpriteValue
    EQUB &E6
.lowerPlanetAttackShip2SpriteValue
    EQUB &E6
.lowerPlanetAttackShip3SpriteValue
    EQUB &E6, &E6, &E6, &E6

upperPlanetAttackShipsMSBXPosArray = P%-&01
.upperPlanetGilbyBulletMSBXPosValue
    EQUB &00
.upperPlanetAttackShip2MSBXPosValue
    EQUB &00, &00, &00, &00, &00

    EQUB &FF
lowerPlanetAttackShipsMSBXPosArray = P%-&01
.lowerPlanetGilbyBulletMSBXPosValue
    EQUB &FF
.lowerPlanetAttackShip2MSBXPosValue
    EQUB &00
.lowerPlanetAttackSHip3MSBXPosValue
    EQUB &00, &00, &00, &00

.upperPlanetAttackShipsColorArray
    EQUB &00
.upperPlanetGilbyBulletColor
    EQUB &02, &08, &07, &05, &0E
.lowerPlanetAttackShipsColorArray
    EQUB &04
.lowerPlanetGilbyBulletColor
    EQUB &02, &08, &07, &05, &0E
    EQUB &04

upperPlanetAttackShipsYPosArray = P%-&01
.upperPlanetGilbyBulletYPos
    EQUB &3D
.upperPlanetAttackShip2YPos
    EQUB &3D, &3D, &3D, &3D, &3D
.upperPlanetAttackShip3YPos
    EQUB &00, &00

lowerPlanetAttackShipsYPosArray = P%-&01
.lowerPlanetGilbyBulletYPos
    EQUB &CA
.lowerPlanetAttackShip2YPos
    EQUB &CA, &CA, &CA, &CA, &CA

\ ---- C64 iridisalpha.asm lines 5992-5997

.attackShipsXPosArray
    EQUB &FD, &FB, &F7, &EF, &DF, &BF
attackShipsMSBXPosOffsetArray = P%-&01
.gilbyBulletMSBXPosOffset
    EQUB &02
.attackShip2MSBXPosOffsetArray
    EQUB &04, &08, &10, &20, &40, &02, &04, &08
    EQUB &10, &20, &40
\ ---- C64 iridisalpha.asm lines 7817-8088
.bulletDirectionArray
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
.bulletFrameRate
    EQUB &01
    \-------------------------------------------------------
    \ ProcessFireButtonPressed
    \-------------------------------------------------------
.ProcessFireButtonPressed
    \ Check if fire pressed
    LDA joystickInput
    AND #&10
    BEQ b767E

    \ Fire not pressed
    LDA #&01
    STA bulletFrameRate
.b767D
    RTS

    \Fire has been pressed
.b767E
    LDX #&00
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    BMI b76A8
    LDX #&06
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    BMI b76A8
    LDX #&01
    DEC bulletFrameRate
    BNE b767D
    LDA #&06
    STA bulletFrameRate
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    BPL b76A0
    JSR b76A8
.b76A0
    LDX #&07
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    BMI b76A8
    RTS

    \ X is always zero in here?
.b76A8
    LDA #&B5
    STA upperPlanetGilbyBulletXPos,X
    LDA #&00
    STA upperPlanetGilbyBulletMSBXPosValue,X
    LDA gilbyVerticalPositionUpperPlanet
    CLC
    ADC #&04
    STA upperPlanetGilbyBulletYPos,X
    LDA #&E7 \ Gilby's ground based bullet
    STA upperPlanetGilbyBulletSpriteValue,X
    LDA currentGilbySpeed
    EOR #&FF
    STA bulletDirectionArray,X
    INC bulletDirectionArray,X
    LDA #&FA
    STA upperPlanetGilbyBulletNextYPosArray,X

    LDA soundEffectInProgress
    BNE b76DF

    LDA #LO(bulletSoundEffect)
    STA secondarySoundEffectLoPtr
    LDA #HI(bulletSoundEffect)
    STA secondarySoundEffectHiPtr

.b76DF
    LDA gilbyCurrentState
    CMP #AIRBORNE
    BNE b7717

    \ The gilby is in the air
    LDA soundEffectInProgress
    BNE b76F8
    JSR ResetRepetitionForSecondarySoundEffect
    LDA #LO(airborneBulletSoundEffect)
    STA secondarySoundEffectLoPtr
    LDA #HI(airborneBulletSoundEffect)
    STA secondarySoundEffectHiPtr

.b76F8
    LDA gilbyVerticalPositionUpperPlanet
    CLC
    ADC #&06
    STA upperPlanetGilbyBulletYPos,X
    LDA #&B1
    STA upperPlanetGilbyBulletXPos,X
    LDA #&EC \ Gilby's in-flight bullet
    STA upperPlanetGilbyBulletSpriteValue,X

    LDA currentGilbySprite
    CMP #GILBY_AIRBORNE_LEFT
    BNE b7718

    \ Gilby is left-facing.
    LDA #&F5
    STA bulletDirectionArray,X
.b7717
    RTS

.b7718
    CMP #GILBY_AIRBORNE_RIGHT
    BNE b7722

    \ Gilby is right-facing.
    LDA #&0B
    STA bulletDirectionArray,X
    RTS

    \ Gilby is ground-based?
.b7722
    LDA #&FF
    STA upperPlanetGilbyBulletMSBXPosValue,X
    JMP ResetUpperPlanetBullet
    \Returns

    \-------------------------------------------------------
    \ CheckBulletPositions
    \-------------------------------------------------------
.CheckBulletPositions
    LDA #&00
    STA currentMSBXPosOffset
    STA bulletOffsetRate
    LDA pauseModeSelected
    BEQ b7736
    RTS

.b7736
    LDA bulletDirectionArray,X
    BEQ b776F
    BPL b7741
    LDA #&FF
    STA bulletOffsetRate
.b7741
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    BEQ b7748
    INC currentMSBXPosOffset
.b7748
    LDA upperPlanetGilbyBulletXPos,X
    CLC
    ADC bulletDirectionArray,X
    STA upperPlanetGilbyBulletXPos,X
    LDA currentMSBXPosOffset
    ADC bulletOffsetRate
    STA currentMSBXPosOffset
    LDA currentMSBXPosOffset
    AND #&01
    BEQ b7761
    LDA gilbyBulletMSBXPosOffset,X
.b7761
    STA upperPlanetGilbyBulletMSBXPosValue,X
    BEQ b7770
    LDA upperPlanetGilbyBulletXPos,X
    AND #&F0
    CMP #&30
    BEQ b7777
.b776F
    RTS

.b7770
    LDA upperPlanetGilbyBulletXPos,X
    AND #&F0
    BNE b776F
.b7777
    LDA #&FF
    STA upperPlanetGilbyBulletMSBXPosValue,X
    PLA
    PLA
    JSR ResetUpperPlanetBullet
    JMP UpdateBulletSpriteAndReturnIfRequired

.upperPlanetGilbyBulletNextYPosArray
    EQUB &00, &00, &00, &00, &00, &00, &00, &00
    \-------------------------------------------------------
    \ UpdateBulletPositions
    \-------------------------------------------------------
.UpdateBulletPositions
    LDX #&00
    LDA gilbyHasJustDied
    BEQ UpdateNextBullet
.UpdateBulletReturnEarly
    RTS

.UpdateNextBullet
    LDA levelEntrySequenceActive
    BNE UpdateBulletReturnEarly
    LDA upperPlanetGilbyBulletMSBXPosValue,X
    CMP #&FF
    BEQ b77A9
    JSR UpdateUpperPlanetBulletPosition
    JSR CheckBulletPositions
    JMP UpdateBulletSpriteAndReturnIfRequired

.b77A9
    LDA #BLANK_SPRITE
    STA upperPlanetGilbyBulletSpriteValue,X
    \-------------------------------------------------------
    \ UpdateBulletSpriteAndReturnIfRequired
    \-------------------------------------------------------
.UpdateBulletSpriteAndReturnIfRequired
    INX
    CPX #&08
    BEQ JumpToUpdateBulletSpriteAndReturn
    CPX #&02
    BNE UpdateNextBullet
    LDX #&06
    JMP UpdateNextBullet

.JumpToUpdateBulletSpriteAndReturn
    JMP UpdateBulletSpriteAndReturn

.upperPlanetBulletYPosUpdateCounterArray
    EQUB &03, &03, &03, &03, &03, &03, &03, &03
    \-------------------------------------------------------
    \ UpdateUpperPlanetBulletPosition
    \-------------------------------------------------------
.UpdateUpperPlanetBulletPosition
    LDA upperPlanetGilbyBulletSpriteValue,X
    CMP #LASER_BULLET
    BEQ ReturnEarlyFromBullet

    \ There's a bullet to update.
    LDA upperPlanetGilbyBulletYPos,X
    CLC
    ADC upperPlanetGilbyBulletNextYPosArray,X
    STA upperPlanetGilbyBulletYPos,X
    DEC upperPlanetBulletYPosUpdateCounterArray,X
    BNE b77E5
    LDA #&03
    STA upperPlanetBulletYPosUpdateCounterArray,X
    INC upperPlanetGilbyBulletNextYPosArray,X
.b77E5
    LDA upperPlanetGilbyBulletYPos,X
    AND #&F8
    CMP #&78
    BEQ b77F2
    CMP #&88
    BNE ReturnEarlyFromBullet
.b77F2
    LDA #&FF
    STA upperPlanetGilbyBulletMSBXPosValue,X
    JSR ResetUpperPlanetBullet
    PLA
    PLA
    JMP UpdateBulletSpriteAndReturnIfRequired

    \-------------------------------------------------------
    \ ResetUpperPlanetBullet
    \-------------------------------------------------------
.ResetUpperPlanetBullet
    LDA #&F0
    STA upperPlanetGilbyBulletSpriteValue,X
    LDA #&FF
    STA upperPlanetGilbyBulletXPos,X
    LDA #&00
    STA upperPlanetGilbyBulletYPos,X
.ReturnEarlyFromBullet
    RTS

    \-------------------------------------------------------
    \ UpdateBulletSpriteAndReturn
    \-------------------------------------------------------
.UpdateBulletSpriteAndReturn
    LDX #&00
.b7811
    LDA #&FF
    SEC
    SBC upperPlanetAttackShip3YPos,X
    ADC #&17
    STA lowerPlanetGilbyBulletYPos,X
    LDA lowerPlanetAttackShipsXPosArray,X
    EOR #&FF
    STA bulletOffsetRate
    LDA lowerPlanetAttackShipsMSBXPosArray,X
    BEQ b782A
    LDA #&01
.b782A
    EOR #&FF
    STA currentMSBXPosOffset
    INC currentMSBXPosOffset
    LDA #&6F
    CLC
    ADC bulletOffsetRate
    STA lowerPlanetAttackShip2XPos,X
    LDA currentMSBXPosOffset
    ADC #&00
    AND #&01
    STA currentMSBXPosOffset
    BEQ b7845
    LDA gilbyBulletMSBXPosOffset,X
.b7845
    STA lowerPlanetAttackShip2MSBXPosValue,X
    INX
    CPX #&02
    BNE b7811
    RTS
\ ---- C64 iridisalpha.asm lines 8697-8962
.ResetRepetitionForPrimarySoundEffect
    LDA #&00
    STA repetitionsForPrimarySoundEffect
    RTS

    \-------------------------------------------------------
    \ ResetRepetitionForSecondarySoundEffect
    \-------------------------------------------------------
.ResetRepetitionForSecondarySoundEffect
    LDA #&00
    STA repetitionsForSecondarySoundEffect
.b7C96
    RTS

    \-------------------------------------------------------
    \ UpdateAndAnimateAttackShips
    \-------------------------------------------------------
.UpdateAndAnimateAttackShips
    LDX #&04
    LDA gilbyHasJustDied
    BNE b7C96
    LDA levelEntrySequenceActive
    BNE b7C96
.b7CA3
    LDA upperPlanetAttackShip2MSBXPosValue,X
    BMI b7CC2
    LDA upperPlanetAttackShip2XPos,X
    LDY currentGilbySpeed
    BMI b7CF0
    CLC
    ADC currentGilbySpeed
    STA upperPlanetAttackShip2XPos,X
    BCC b7CC2

.j7CB9
    LDA upperPlanetAttackShip2MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA upperPlanetAttackShip2MSBXPosValue,X
.b7CC2
    LDA lowerPlanetAttackSHip3MSBXPosValue,X
    BMI b7CE1
    LDA lowerPlanetAttackShip3XPos,X
    LDY currentGilbySpeed
    BMI b7D07
    SEC
    SBC currentGilbySpeed
    STA lowerPlanetAttackShip3XPos,X
    BCS b7CE1

.j7CD8
    LDA lowerPlanetAttackSHip3MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA lowerPlanetAttackSHip3MSBXPosValue,X
.b7CE1
    LDA pauseModeSelected
    BNE b7CE9
    JSR UpdateAttackShipsXAndYPositions
.b7CE9
    JSR AnimateAttackShipSprites
    DEX
    BNE b7CA3
    RTS

.b7CF0
    PHA
    TYA
    EOR #&FF
    STA attackShipOffsetRate
    INC attackShipOffsetRate
    PLA
    SEC
    SBC attackShipOffsetRate
    STA upperPlanetAttackShip2XPos,X
    BCS b7CC2
    JMP j7CB9

.b7D07
    PHA
    TYA
    EOR #&FF
    STA attackShipOffsetRate
    INC attackShipOffsetRate
    PLA
    CLC
    ADC attackShipOffsetRate
    STA lowerPlanetAttackShip3XPos,X
    BCC b7CE1
    JMP j7CD8

.attackShipOffsetRate
    EQUB &10
.upperPlanetInitialXPosFrameRateForAttackShip
    EQUB &01, &01, &01, &01
.lowerPlanetInitialXPosFrameRateForAttackShip
    EQUB &01, &01, &01, &01
.upperPlanetXPosFrameRateForAttackShip
    EQUB &01, &01, &01, &01
.lowerPlanetXPosFrameRateForAttackShip
    EQUB &01, &01, &01, &01
.upperPlanetInitialYPosFrameRateForAttackShips
    EQUB &01, &01, &01, &01
.lowerPlanetInitialYPosFrameRateForAttackShips
    EQUB &01, &01, &01, &01
.upperPlanetYPosFrameRateForAttackShips
    EQUB &01, &01, &01, &01
.lowerPlanetYPosFrameRateForAttackShips
    EQUB &01, &01, &01, &01

    \-------------------------------------------------------
    \ UpdateAttackShipsXAndYPositions
    \-------------------------------------------------------
.UpdateAttackShipsXAndYPositions
    DEC upperPlanetYPosFrameRateForAttackShips - &01,X
    BNE b7D79
    LDA upperPlanetInitialYPosFrameRateForAttackShips - &01,X
    STA upperPlanetYPosFrameRateForAttackShips - &01,X
    LDA yPosMovementForUpperPlanetAttackShips - &01,X
    CLC
    ADC upperPlanetAttackShip2YPos,X
    STA upperPlanetAttackShip2YPos,X
    AND #&F0
    CMP #&70
    BEQ b7D6A
    CMP #&00
    BNE b7D79
    LDA #&10
    STA upperPlanetAttackShip2YPos,X
    LDA #&01
    STA hasReachedSecondWaveAttackShips + &01,X
    BNE b7D74
.b7D6A
    LDA #&6D
    STA upperPlanetAttackShip2YPos,X
    LDA #&01
    STA hasReachedThirdWaveAttackShips + &01,X
.b7D74
    LDA #&00
    STA yPosMovementForUpperPlanetAttackShips - &01,X
.b7D79
    DEC lowerPlanetYPosFrameRateForAttackShips - &01,X
    BNE b7DB4
    LDA lowerPlanetInitialYPosFrameRateForAttackShips - &01,X
    STA lowerPlanetYPosFrameRateForAttackShips - &01,X
    LDA yPosMovementForLowerPlanetAttackShips - &01,X
    CLC
    ADC lowerPlanetAttackShip2YPos,X
    STA lowerPlanetAttackShip2YPos,X
    AND #&F0
    BEQ b7DA5
    LDA lowerPlanetAttackShip2YPos,X
    CMP #&99
    BPL b7DB4
    LDA #&99
    STA lowerPlanetAttackShip2YPos,X
    LDA #&01
    STA hasReachedThirdWaveAttackShips +&07,X
    BNE b7DAF
.b7DA5
    LDA #&FF
    STA lowerPlanetAttackShip2YPos,X
    LDA #&01
    STA hasReachedSecondWaveAttackShips + &07,X
.b7DAF
    LDA #&00
    STA yPosMovementForLowerPlanetAttackShips - &01,X
.b7DB4
    DEC upperPlanetXPosFrameRateForAttackShip - &01,X
    BNE DecrementXPosFrameRateLowerPlanet

    LDA upperPlanetInitialXPosFrameRateForAttackShip - &01,X
    STA upperPlanetXPosFrameRateForAttackShip - &01,X

    LDA xPosMovementForUpperPlanetAttackShip - &01,X
    BMI UpperBitSetOnXPosMovement

    CLC
    ADC upperPlanetAttackShip2XPos,X
    STA upperPlanetAttackShip2XPos,X
    BCC DecrementXPosFrameRateLowerPlanet
    LDA upperPlanetAttackShip2MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA upperPlanetAttackShip2MSBXPosValue,X
    JMP DecrementXPosFrameRateLowerPlanet

.UpperBitSetOnXPosMovement
    \ This creates a decelerating effect on the attack ship's movement.
    \ Used by the licker ship wave in planet 1 for example.
    EOR #&FF
    STA attackShipOffsetRate
    INC attackShipOffsetRate
    LDA upperPlanetAttackShip2XPos,X
    SEC
    SBC attackShipOffsetRate
    STA upperPlanetAttackShip2XPos,X
    BCS DecrementXPosFrameRateLowerPlanet

    LDA upperPlanetAttackShip2MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA upperPlanetAttackShip2MSBXPosValue,X

.DecrementXPosFrameRateLowerPlanet
    DEC lowerPlanetXPosFrameRateForAttackShip - &01,X
    BNE ReturnFromUpdateXYPositions

    LDA lowerPlanetInitialXPosFrameRateForAttackShip - &01,X
    STA lowerPlanetXPosFrameRateForAttackShip - &01,X
    LDA xPosMovementForLowerPlanetAttackShip - &01,X
    BMI UpperBitSetOnXPosMovementLowerPlanet

    CLC
    ADC lowerPlanetAttackShip3XPos,X
    STA lowerPlanetAttackShip3XPos,X
    BCC ReturnFromUpdateXYPositions
    LDA lowerPlanetAttackSHip3MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA lowerPlanetAttackSHip3MSBXPosValue,X
    JMP ReturnFromUpdateXYPositions

.UpperBitSetOnXPosMovementLowerPlanet
    EOR #&FF
    STA attackShipOffsetRate
    INC attackShipOffsetRate
    LDA lowerPlanetAttackShip3XPos,X
    SEC
    SBC attackShipOffsetRate
    STA lowerPlanetAttackShip3XPos,X
    BCS ReturnFromUpdateXYPositions
    LDA lowerPlanetAttackSHip3MSBXPosValue,X
    EOR attackShip2MSBXPosOffsetArray,X
    STA lowerPlanetAttackSHip3MSBXPosValue,X

.ReturnFromUpdateXYPositions
    RTS

.xPosMovementForUpperPlanetAttackShip
    EQUB &06, &06, &06, &06
.xPosMovementForLowerPlanetAttackShip
    EQUB &06, &06, &06, &06
.yPosMovementForUpperPlanetAttackShips
    EQUB &FF, &FF, &FF, &FF
.yPosMovementForLowerPlanetAttackShips
    EQUB &00, &00, &01, &01
.upperPlanetAttackShipSpritesLoadedFromBackingData
    EQUB EXPLOSION_START, EXPLOSION_START, EXPLOSION_START, EXPLOSION_START
.lowerPlanetAttackShipSpritesLoadedFromBackingData
    EQUB EXPLOSION_START, EXPLOSION_START, EXPLOSION_START, EXPLOSION_START
.upperPlanetAttackShipSpriteAnimationEnd
    EQUB BLANK_SPRITE, BLANK_SPRITE, BLANK_SPRITE, BLANK_SPRITE
.lowerPlanetAttackShipSpriteAnimationEnd
    EQUB BLANK_SPRITE, BLANK_SPRITE, BLANK_SPRITE, BLANK_SPRITE
.upperPlanetAttackShipAnimationFrameRate
    EQUB &01, &01, &01, &01
.lowerPlanetAttackShipAnimationFrameRate
    EQUB &01, &01, &01, &01
.upperPlanetAttackShipInitialFrameRate
    EQUB &03, &03, &03, &03
.lowerPlanetAttackShipInitialFrameRate
    EQUB &03, &03, &03, &03
    \-------------------------------------------------------
    \ AnimateAttackShipSprites
    \-------------------------------------------------------
.AnimateAttackShipSprites
    LDA pauseModeSelected
    BEQ AnimateUpperPlanetAttackShips
    RTS

.AnimateUpperPlanetAttackShips
    DEC upperPlanetAttackShipAnimationFrameRate - &01,X
    BNE AnimateLowerPlanetAttackShips

    LDA upperPlanetAttackShipInitialFrameRate - &01,X
    STA upperPlanetAttackShipAnimationFrameRate - &01,X
    INC upperPlanetAttackShip2SpriteValue,X
    LDA upperPlanetAttackShip2SpriteValue,X

    \ Reached the end of the animation?
    CMP upperPlanetAttackShipSpriteAnimationEnd - &01,X
    BNE AnimateLowerPlanetAttackShips

    \ Reset the animation sprite back to the start.
    LDA upperPlanetAttackShipSpritesLoadedFromBackingData - &01,X
    STA upperPlanetAttackShip2SpriteValue,X

.AnimateLowerPlanetAttackShips
    DEC lowerPlanetAttackShipAnimationFrameRate - &01,X
    BNE DontAnimateLowerPlanetAttackShip

    LDA lowerPlanetAttackShipInitialFrameRate - &01,X
    STA lowerPlanetAttackShipAnimationFrameRate - &01,X
    INC lowerPlanetAttackShip2SpriteValue,X
    LDA lowerPlanetAttackShip2SpriteValue,X

    \ Reached the end of the animation?
    CMP lowerPlanetAttackShipSpriteAnimationEnd - &01,X
    BNE DontAnimateLowerPlanetAttackShip

    \ Reset the animation sprite back to the start.
    LDA lowerPlanetAttackShipSpritesLoadedFromBackingData - &01,X
    STA lowerPlanetAttackShip2SpriteValue,X
.DontAnimateLowerPlanetAttackShip
    RTS

\ ---- C64 iridisalpha.asm lines 3636-3652
.CalculatePointsForByte2
    LDX lastRegisteredScoringRate
    BNE b573C
    TXA
    RTS

.b573C
    CPX #&01
    BEQ b5744
    ASL A
    DEX
    BNE b573C

.b5744
    CLC
    ASL A
    PHA
    PHP
    LDA #&00
    PLP
    ADC #&00
    STA pointsToAddToPointsEarnedByte2
    PLA
    RTS
\ ---- C64 iridisalpha.asm lines 3737-3747
.AugmentAmountToDecreaseEnergyByBountiesEarned
    STY tempStorageForYRegister
    LDY bonusBountiesEarned
    CLC
    ADC amountToDecreaseEnergyByOffsetArray,Y
    LDY tempStorageForYRegister
    RTS

.tempStorageForYRegister
    EQUB &23
.amountToDecreaseEnergyByOffsetArray
    EQUB &00, &0A, &14, &1E, &28, &32, &3C, &46
    EQUB &50

.borderFlashControl2 EQUB &02
.borderFlashControl1 EQUB &01

INCLUDE "bbc/src/sound.asm"

\ Cursor off; planet 1 palette: C64 brown -> red, light blue -> blue,
\ light green char colour (green in multicolour mode) -> green.
\ Sprites: 4 = red ($D025), 5 = white ($D026), 6 = Gilby (yellow for
\ now), 7 = saucers (cyan for now).
.vdu_init
    EQUB 23,1,0,0,0,0,0,0,0,0
    EQUB 19,1,1,0,0,0
    EQUB 19,2,4,0,0,0
    EQUB 19,3,2,0,0,0
    EQUB 19,4,1,0,0,0
    EQUB 19,5,7,0,0,0
    EQUB 19,6,3,0,0,0
    EQUB 19,7,6,0,0,0
    FOR p, 0, 7                 \ 8-15: steady colours 0-7 for the attack
        EQUB 19, 8 + p, p, 0, 0, 0  \ ships (see tools/make_sprites.py)
    NEXT
.vdu_init_end


INCLUDE "bbc/src/warp.asm"
.waves_end
SAVE "WAVES", waves_start, waves_end
