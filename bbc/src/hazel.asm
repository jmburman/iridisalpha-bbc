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
    EQUB &01, &01, &01, &01, &01, &01       \ (the C64's last six: Gilby's speed reaches 26 once the lower planet is awake)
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

\ ---- Original or enhanced: the E key switches. Enhancements are the
\ BBC port's own changes to what the C64 does (a bug or a rough edge we
\ would rather not copy); with enhanced = 0 the game is the C64's. So far:
\   - the panel isn't greyed while Gilby is high (panel.asm)
\ A yellow E in the panel shows enhanced mode.
KEY_E = &DD                     \ INKEY -35
.enhance_frame
{
    JSR snd_keys
    JSR cheat_frame
    SEI
    LDA #3 : STA SYSVIA_ORB     \ keyboard auto-scan off
    LDA #&7F : STA SYSVIA_DDRA
    LDA #(KEY_E EOR &FF) : STA SYSVIA_ORA_NH
    LDA SYSVIA_ORA_NH
    LDX #&0B : STX SYSVIA_ORB   \ auto-scan back on
    CLI
    ASL A : LDA #0 : ROL A      \ 1 if E is down (bit 7)
    TAX
    BEQ released
    LDA enh_down : BNE shown    \ still held
    LDA enhanced : EOR #1 : STA enhanced
    JMP shown
.released
.shown
    STX enh_down
    LDA enhanced : BEQ off
    LDA #&45 : STA PANEL_CH + 57
    LDA #YELLOW : STA PANEL_COL + 57
    RTS
.off
    LDA #&20 : STA PANEL_CH + 57
    RTS
}
.enhanced EQUB 0

\ A = key code EOR &FF, X = its edge slot (kept): Z clear if the key has
\ just gone down
.kedge
{
    SEI
    PHA : LDA #3 : STA SYSVIA_ORB
    LDA #&7F : STA SYSVIA_DDRA
    PLA : STA SYSVIA_ORA_NH
    LDA SYSVIA_ORA_NH
    LDY #&0B : STY SYSVIA_ORB
    CLI
    ASL A : LDA #0 : ROL A              \ 1 if down
    TAY
    LDA sk_edge,X : EOR #&FF : STA sk_edge,X : TYA : AND sk_edge,X : PHA
    TYA : STA sk_edge,X : PLA
    RTS
}
.sk_edge EQUB 0, 0, 0, 0, 0, 0, 0, 0

\ M: music on/off, S: sound effects on/off (the same mutes as the title's)
.snd_keys
{
    LDX #0 : LDA #(&9A EOR &FF) : JSR kedge
    BEQ s
    LDA mutes : EOR #15 : STA mutes
.s  INX : LDA #(&AE EOR &FF) : JSR kedge
    BEQ done
    LDA mutes + 1 : EOR #15 : STA mutes + 1
.done RTS
}

\ Cheats, each its own key (a red letter in the panel shows it is on):
\   L infinite Gilbies    P infinite energy (the store never runs down, so
\   no death by depletion or overload)    N skips a level (upper planet)
\   if either is on
.cheat_frame
{
    LDX #6 : LDA #(&8F EOR &FF) : JSR kedge : BEQ noesc
    JMP flow_attract_over       \ ESCAPE: back to the title
.noesc
    LDX #7 : LDA #(&EF EOR &FF) : JSR kedge : BEQ noq
    LDA #0 : STA gilbiesLeft    \ Q: quit the game, as the C64's Q does
    JMP flow_life_over          \ (the end of a life with none left)
.noq
    JSR pause_check             \ F1: pause
    \ Hard mode ("UGH!"): flying down into the land is fatal. The C64's
    \ difference between easy and hard is only that collision.
    LDA difficulty : BEQ nohard
    LDA g_state : CMP #G_AIR : BNE nohard
    LDA g_over_land : BEQ nohard
    LDA g_y : CMP #&6B : BCC nohard
    LDA levelEntrySequenceActive : ORA gilbyHasJustDied
    ORA attractModeCountdown : BNE nohard
    LDA #3 : STA reasonGilbyDied
    JMP GilbyDied
.nohard
    LDX #2 : LDA #(&A9 EOR &FF) : JSR kedge : BEQ p
    LDA cheat : EOR #1 : STA cheat
.p  INX : LDA #(&C8 EOR &FF) : JSR kedge : BEQ ind
    LDA cheat : EOR #2 : STA cheat
.ind
    LDX #1
.il LDA #&20 : STA PANEL_CH + 58,X
    LDA cheat : AND mask,X : BEQ nx
    LDA letter,X : STA PANEL_CH + 58,X
    LDA #RED : STA PANEL_COL + 58,X
.nx DEX : BPL il
    LDA cheat : AND #1 : BEQ e
    LDA #2 : STA gilbiesLeft
.e  LDA cheat : AND #2 : BEQ n
    LDA #&80 : STA updateEnergyStorageInterval
.n  LDA cheat : BEQ done
    LDX #4 : LDA #(&DE EOR &FF) : JSR kedge : BEQ nn
    JMP flow_warp               \ W: the next planet (warp.asm)
.nn LDX #5 : LDA #(&AA EOR &FF) : JSR kedge : BEQ done
    LDX oldTopPlanetIndex
    LDA #1 : STA enemiesKilledTopPlanetsSinceLastUpdate,X
    JMP UpdateTopPlanetProgressData
.done
    RTS
.mask EQUB 1, 2
.letter EQUB &4C, &50
}
.cheat EQUB 0
.enh_down EQUB 0

\ ---- The starfield (C64 lines 5526-5545, 6176-6210, 6345-6380).
\ The C64 moves one sprite down the screen with its raster interrupts:
\ every 6 lines it shows one star, a 2-line dash. Stars 0-6 are above
\ the upper planet's surface and 11-14 below the lower one's (7-10 fall
\ in the gap, where the interrupts skip them, and the lower ones only
\ show once the lower planet is awake). Each star moves by Gilby's speed
\ every 2, 3 or 4 frames, the slow ones darker, and the dashes get longer
\ as Gilby speeds up. Sprite 7 is behind the planets, so a star is only
\ drawn into empty screen bytes.

\ Once a tick (waves_frame): ScrollStarfieldAndThenPlanets
.ScrollStarfield
{
    LDX #&0F
    LDA #&00
    STA starFieldAnimationRate
    LDA currentGilbySpeed
    BPL lp
    LDA #&FF
    STA starFieldAnimationRate
.lp
    DEC starFieldCurrentStateArray,X
    BNE next
    LDA star_rate - 1,X
    STA starFieldCurrentStateArray,X
    LDA starFieldXPosArray - 1,X
    CPX #&08
    BMI upper
    SEC
    SBC currentGilbySpeed
    STA starFieldXPosArray - 1,X
    LDA starFieldXPosMSBArray - 1,X
    SBC starFieldAnimationRate
    JMP msb
.upper
    CLC
    ADC currentGilbySpeed
    STA starFieldXPosArray - 1,X
    LDA starFieldXPosMSBArray - 1,X
    ADC starFieldAnimationRate
.msb
    AND #&01
    STA starFieldXPosMSBArray - 1,X
.next
    DEX
    BNE lp
    RTS
}
.starFieldAnimationRate EQUB 0
.starFieldXPosArray
    EQUB &44, &CD, &9F, &F7, &EF, &7F, &79, &2D, &9D, &D5, &01, &79, &96, &FB, &C0
.starFieldXPosMSBArray
    EQUB &01, &00, &01, &00, &01, &01, &00, &01, &00, &00, &00, &01, &00, &01, &00
\ (the C64's starFieldInitialStateArray: frames between moves)
.star_rate
    EQUB 2, 3, 4, 3, 2, 3, 4, 3, 2, 3, 4, 3, 2, 2, 3
.starFieldCurrentStateArray
    EQUB 4, 2, 3, 4, 3, 2, 3, 4, 3, 2, 3, 4, 3, 2, 2, 3

\ Once a frame, before draw_objects (slice.asm main loop): move this
\ buffer's stars to where they are now. erase_objects has already put
\ back what the sprites covered.
NS = 11                         \ stars drawn (star_index)
.stars_frame
{
    LDA back : BEQ b0
    LDA #NS
.b0
    STA st_base
    \ dash length from Gilby's speed (DrawParallaxOfStarfieldInGilbyDirection)
    LDA currentGilbySpeed : BPL pos
    EOR #&FF : CLC : ADC #1
.pos
    LSR A : LSR A
    CMP #6 : BCC wok
    LDA #6
.wok
    TAX : LDA star_width,X : STA st_width
    \ the lower stars only once the lower planet is awake
    LDX #NS - 1
    LDA lowerPlanetActivated : BEQ all
    LDX #6
.all
    STX st_si
.star
    LDA st_si : CLC : ADC st_base : STA st_j
    LDX st_si
    LDY star_index,X
    \ MODE 2 pixel (x - 24) / 2, if on screen
    LDA starFieldXPosArray,Y : SEC : SBC #24 : STA st_px
    LDA starFieldXPosMSBArray,Y : SBC #0
    BCC off
    LSR A : ROR st_px
    LDA st_px : CMP #160 : BCC on
.off
    LDA #&FF : STA st_px
.on
    \ nothing to do if it is drawn like this already
    LDX st_j
    LDA st_px : CMP e_key,X : BNE changed
    LDA st_width : CMP e_w,X : BEQ next
.changed
    JSR star_erase
    LDX st_j
    LDA st_px : STA e_key,X
    LDA st_width : STA e_w,X
    LDA st_px : CMP #&FF : BEQ next
    JSR star_draw
.next
    DEC st_si
    BMI done
    JMP star
.done
    RTS
}

\ Take the star j away: each byte that still holds it (planet bytes
\ never do: they use logical colours 0-7, the stars 12-15)
.star_erase
{
    LDX st_j
    LDA e_n,X : BEQ none
    STA st_n
    LDA #0 : STA e_n,X
    LDA e_p1lo,X : STA ptr
    LDA e_p1hi,X : STA ptr+1
    LDA e_p2lo,X : STA ptr2
    LDA e_p2hi,X : STA ptr2+1
    LDA e_col,X : STA st_colour
    LDA e_cov,X : TAX
    LDY #0
.eb
    LDA star_cov,X : AND st_colour : STA st_pat
    LDA (ptr),Y : CMP st_pat : BNE e1
    LDA #0 : STA (ptr),Y
.e1
    LDA (ptr2),Y : CMP st_pat : BNE e2
    LDA #0 : STA (ptr2),Y
.e2
    TYA : CLC : ADC #8 : TAY
    INX
    DEC st_n
    BNE eb
.none
    RTS
}

\ Draw the star si (j in this buffer) at pixel st_px: two lines of up to
\ 3 bytes, into empty bytes only (sprite 7 is behind the planets)
.star_draw
{
    \ colour by speed: rate 2 light grey (white), 3 grey (cyan), 4 dark
    \ grey (blue)
    LDX st_si
    LDY star_index,X
    LDX star_rate,Y
    LDA star_colour - 2,X : STA st_colour
    \ its bytes: star_cov from cov_start (by odd pixel and length),
    \ not past the right edge
    LDA st_px : AND #1 : ASL A : ASL A : CLC : ADC st_width : TAX
    LDA cov_start - 1,X : STA st_cov
    LDA cov_n - 1,X : STA st_n
    LDA st_px : LSR A : STA st_col
    CLC : ADC st_n : SEC : SBC #80 : BCC fits
    BEQ fits
    EOR #&FF : SEC : ADC st_n : STA st_n    \ n - (col + n - 80)
.fits
    LDA #0 : STA st_col8 + 1
    LDA st_col : ASL A : ASL A : ASL A : ROL st_col8 + 1
    STA st_col8
    \ its two lines: the second one byte on unless the first ends its
    \ character row
    LDX st_si
    LDY star_line,X
    LDA (tlo),Y : CLC : ADC st_col8 : STA ptr
    LDA (thi),Y : ADC st_col8 + 1 : STA ptr+1
    TYA : AND #7 : CMP #7 : BEQ new_row
    LDA ptr : CLC : ADC #1 : STA ptr2   \ (low 3 bits were not 7)
    LDA ptr+1 : STA ptr2+1
    JMP drawn
.new_row
    INY
    LDA (tlo),Y : CLC : ADC st_col8 : STA ptr2
    LDA (thi),Y : ADC st_col8 + 1 : STA ptr2+1
.drawn
    LDX st_j
    LDA ptr : STA e_p1lo,X
    LDA ptr+1 : STA e_p1hi,X
    LDA ptr2 : STA e_p2lo,X
    LDA ptr2+1 : STA e_p2hi,X
    LDA st_colour : STA e_col,X
    LDA st_cov : STA e_cov,X
    LDA st_n : STA e_n,X
    LDX st_cov
    LDY #0
.db
    LDA star_cov,X : AND st_colour : STA st_pat
    LDA (ptr),Y : BNE d1
    LDA st_pat : STA (ptr),Y
.d1
    LDA (ptr2),Y : BNE d2
    LDA st_pat : STA (ptr2),Y
.d2
    TYA : CLC : ADC #8 : TAY
    INX
    DEC st_n
    BNE db
    RTS
}

\ Called when a buffer is built (slice.asm): no stars drawn in it yet
.stars_reset
{
    LDX #2 * NS - 1
.lp
    LDA #0 : STA e_n,X : STA e_w,X
    LDA #&FF : STA e_key,X
    DEX
    BPL lp
    RTS
}

.st_base   EQUB 0
.st_j      EQUB 0
.st_n      EQUB 0
.st_si     EQUB 0
.st_width  EQUB 1
.st_colour EQUB 0
.st_pat    EQUB 0
.st_px     EQUB 0
.st_col    EQUB 0
.st_col8   EQUB 0, 0
.st_cov    EQUB 0
\ the stars drawn, then their screen lines. The C64 spreads them over
\ the whole play area, behind the planets; here the bands scroll, so a
\ star can't sit in one. The 7 upper ones share the sky above the
\ upper planet (rows 0-5) and the 4 lower ones the sky below the lower
\ planet (rows 16-20), in the C64's top to bottom order.
.star_index EQUB 0, 1, 2, 3, 4, 5, 6, 11, 12, 13, 14
.star_line
    EQUB 6, 12, 18, 24, 30, 36, 42
    EQUB 130, 139, 148, 157
\ starfieldSpriteAnimationData's dash length in MODE 2 pixels, by speed / 4
.star_width EQUB 1, 2, 2, 3, 3, 4, 4
\ logical 15 (white), 14 (cyan), 12 (blue) in both pixels of a byte
.star_colour EQUB &FF, &FC, &F0
\ pixel masks of a dash's bytes, by (odd start x 4) + length - 1
.star_cov
    EQUB &AA, &FF, &FF, &AA, &FF, &FF           \ even: 1, 2, 3 (2), 4 (2)
    EQUB &55, &55, &AA, &55, &FF, &55, &FF, &AA \ odd: 1, 2 (2), 3 (2), 4 (3)
.cov_start EQUB 0, 1, 2, 4, 6, 7, 9, 11
.cov_n     EQUB 1, 1, 2, 2, 1, 2, 2, 3
\ per buffer and star: its lines' addresses, colour, masks and bytes
.e_p1lo SKIP 2 * NS
.e_p1hi SKIP 2 * NS
.e_p2lo SKIP 2 * NS
.e_p2hi SKIP 2 * NS
.e_col  SKIP 2 * NS
.e_cov  SKIP 2 * NS
.e_n    SKIP 2 * NS
.e_key  SKIP 2 * NS
.e_w    SKIP 2 * NS

.hazel_end
ASSERT hazel_end <= WAVEDATA_ORG    \ then the wave records, then the ships' save blocks (objects.asm)
PRINT "HAZEL free:", WAVEDATA_ORG - hazel_end, "bytes"

\ Planet 1's wave records (wavedata.asm describes the slot)
ORG WAVEDATA_ORG
INCLUDE "bbc/src/wavedata_1.asm"
ASSERT wd_end - WAVEDATA_ORG <= WAVEDATA_SIZE
SAVE "WAVE1", WAVEDATA_ORG, wd_end

CLEAR &0E00, HAZEL_LOAD + HAZEL_END - HAZEL_ORG
COPYBLOCK hazel_start, wd_end, HAZEL_LOAD
ORG &0E00
.hazel_copy
{
    SEI
    LDA ACCCON : PHA
    ORA #8 : STA ACCCON
    LDY #HI(wd_end - hazel_start + 255)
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
SAVE "HAZEL", &0E00, HAZEL_LOAD + wd_end - hazel_start, hazel_copy
