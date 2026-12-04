\ The game's flow between lives, in bank 4 (included by panel.asm).
\
\ .start (slice.asm) jumps to flow_boot. Each life runs game_run (main
\ RAM), which builds the screen, starts the split and runs the main
\ loop. When Gilby's explosion ends (SetUpLevelRestart), panel_frame
\ jumps to flow_life_over, which stops the split and shows the C64's
\ PlayerKilled screen in MODE 1, then starts the next life or ends the
\ game. The stack is reset at each of these points.

.flow_boot
{
    \ keep Gilby's starting state for each new life
    LDX #joy - g_state - 1
.cp
    LDA g_state,X : STA gilby_start,X
    DEX
    BPL cp
    LDA #6 : JSR OSWRCH         \ !BOOT turned VDU output off (VDU 21)
    JMP flow_start              \ title.asm
}

.flow_new_game
{
    LDX #&FF : TXS
    JSR new_game_state
    LDA #0 : STA attractModeCountdown
    LDA #LO(read_joystick) : STA joy_call + 1
    LDA #HI(read_joystick) : STA joy_call + 2
    JMP flow_life
}

.new_game_state
{
    LDA #2 : STA gilbiesLeft    \ three Gilbies, as gilbiesLeft starts on the C64
    JSR waves_init
    JSR panel_new
    LDA #0
    STA pointsEarnedTopPlanetByte1 : STA pointsEarnedTopPlanetByte2
    STA pointsEarnedBottomPlanetByte1 : STA pointsEarnedBottomPlanetByte2
    RTS
}

.flow_life
{
    LDX #&FF : TXS
    JSR life_reset
    LDA #22 : JSR OSWRCH
    LDA #2 : JSR OSWRCH
    LDX #0
.vdu
    LDA vdu_init,X
    JSR OSWRCH
    INX
    CPX #vdu_init_end - vdu_init
    BNE vdu
    LDA SYSVIA_IER : STA saved_ier
    LDA ACCCON : ORA #8 : STA ACCCON    \ HAZEL in (hazel.asm)
    JMP game_run
}

\ What the C64 sets up again for a new life (SetupSpritesAndSound,
\ SetUpGameScreen, PerformPlanetWarp, SetUpGilbySprite)
.life_reset
{
    LDA #0
    STA gilbyHasJustDied
    STA levelRestartInProgress
    STA gilbyExploding
    STA currentEntropy
    LDX #8                      \ (PerformPlanetWarp)
    STX upperPlanetEntropyStatus
    STX lowerPlanetEntropyStatus
    LDX #1                      \ panel colours back (SetUpGameScreen)
    STX controlPanelColorDoesntNeedUpdating
    STX controlPanelIsGrey
    LDX #2 * NUM_OBJ - 1
.er
    STA er_r,X                  \ nothing drawn in either buffer yet
    DEX
    BPL er
    LDA #&07 : STA pal_sets + PAL_GAME
    LDX #8
.ships
    LDA #EXPLOSION_START
    STA upperPlanetAttackShipSpritesLoadedFromBackingData - 1,X
    LDA #BLANK_SPRITE
    STA upperPlanetAttackShipSpriteAnimationEnd - 1,X
    DEX
    BNE ships
    LDX #3
.sv
    LDA upperPlanetAttackShipSpritesLoadedFromBackingData,X
    STA upperPlanetAttackShip3SpriteValue,X
    LDA lowerPlanetAttackShipSpritesLoadedFromBackingData,X
    STA lowerPlanetAttackShip3SpriteValue,X
    DEX
    BNE sv
    LDX #joy - g_state - 1
.g
    LDA gilby_start,X : STA g_state,X
    DEX
    BPL g
    JMP entry_begin             \ (entry.asm: sound_reset, then the level-start sequence)
}
.gilby_start SKIP joy - g_state
.saved_ier EQUB 0

\ Put the MOS back in charge: its interrupt handler and System VIA
\ interrupts, and no User VIA timers
.split_stop
{
    SEI
    LDA ACCCON : AND #&F7 : STA ACCCON  \ HAZEL out, the MOS back in
    LDA split_old_irq1v : STA IRQ1V
    LDA split_old_irq1v + 1 : STA IRQ1V + 1
    LDA #&7F : STA UVIA_IER : STA SYSVIA_IER
    LDA saved_ier : ORA #&80 : STA SYSVIA_IER
    LDA #0 : STA UVIA_ACR
    CLI
    LDA #15 : JSR OSBYTE_FLUSH      \ flush the keys pressed in the game
    JMP nmi_fix                     \ hs_data.asm: the disc's NMI code back
}

\ MODE 1 in main RAM, no cursor, colour 2 magenta (the C64's purple)
.text_mode
{
    LDA ACCCON : AND #&FA : STA ACCCON
    LDX #0
.lp
    LDA vdu_text,X
    JSR OSWRCH
    INX
    CPX #vdu_text_end - vdu_text
    BNE lp
    RTS
.vdu_text
    EQUB 22, 1
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0
    EQUB 19, 2, 5, 0, 0, 0
.vdu_text_end
}

\ The C64's PlayerKilled (lines 4009-4100)
.flow_life_over
{
    LDX #&FF : TXS
    LDA attractModeSelected : BEQ playing
    JMP flow_attract_over
.playing
    JSR split_stop
    JSR text_mode
    DEC gilbiesLeft
    BPL alive
    JMP flow_game_over
.alive
    JSR PutProceduralByteInAccumulatorRegister
    AND #7
    JSR restart_text
    \ "GILBIES LEFT: n.."
    LDX #6 : LDY #9 : JSR txt_pos
    LDA #LO(txtGilbiesLeft + 1) : LDX #HI(txtGilbiesLeft + 1)
    LDY #20 : JSR txt_white
    LDX #6 : LDY #25 : JSR txt_pos
    LDA gilbiesLeft : CLC : ADC #&31
    JSR txt_char
    \ why, in red
    LDX #17 : LDY #15 : JSR txt_pos
    LDA #&0F : STA pmask
    LDA reasonGilbyDied
    ASL A : STA tmpc : ASL A : ASL A : ADC tmpc   \ x 10
    ADC #LO(txtReasonGilbyDied) : PHA
    LDA #HI(txtReasonGilbyDied) : ADC #0 : TAX
    PLA
    LDY #10 : JSR txt_str
    \ and some encouragement
    JSR PutProceduralByteInAccumulatorRegister
    AND #7 : ORA #8
    JSR restart_text
    LDA #200 : JSR wait_frames      \ about the C64's 4 seconds
    JMP flow_life
}

\ The C64's DisplayGameOver, without its progress map: the two planets'
\ scores added up (as AnimateFinalScoreTally adds them)
.flow_game_over
{
    LDA #0 : STA tmpc
    LDX #6
.sum
    LDA PANEL_CH + 13,X
    CLC : ADC PANEL_CH + 133,X
    CLC : ADC tmpc
    SEC : SBC #&30
    LDY #0
    CMP #&3A : BCC digit
    SBC #10
    INY
.digit
    STA txtFinalScoreValue + 2,X
    STY tmpc
    DEX
    BPL sum
    LDX #10 : LDY #14 : JSR txt_pos
    LDA #LO(txtGameOver) : LDX #HI(txtGameOver)
    LDY #11 : JSR txt_white
    LDX #12 : LDY #14 : JSR txt_pos
    LDA #LO(txtFinalScore) : LDX #HI(txtFinalScore)
    LDY #11 : JSR txt_white
    LDX #14 : LDY #14 : JSR txt_pos
    LDA #&F0 : STA pmask
    LDA #LO(txtFinalScoreValue) : LDX #HI(txtFinalScoreValue)
    LDY #11 : JSR txt_str
    LDA #250 : JSR wait_frames
    LDA #100 : JSR wait_frames
    JMP hs_game_over            \ warp.asm: high scores, then the title
}

\ Restart message A (0-15) from txtRestartLevelMsg: 0-7 on row 4,
\ 8-15 on row 8, as DrawRestartLevelText puts them
.restart_text
{
    PHA
    LDX #4
    AND #8 : BEQ top
    LDX #8
.top
    LDY #9 : JSR txt_pos
    PLA
    ASL A : ASL A : STA tmpc    \ x 20, C = bit 8
    ASL A : ASL A : ADC tmpc
    PHP
    CLC : ADC #LO(txtRestartLevelMsg) : STA src
    LDA #HI(txtRestartLevelMsg) : ADC #0
    PLP : ADC #0 : TAX
    LDA src
    LDY #20
}
\ fall through
.txt_white
    PHA : LDA #&FF : STA pmask : PLA
\ fall through
\ Y characters from X:A (C64 text, ASCII or screen codes) at pp
.txt_str
{
    STA src : STX src + 1
    STY tcount
    LDA #0 : STA tindex
.lp
    LDY tindex
    LDA (src),Y
    JSR txt_char
    INC tindex
    LDA tindex
    CMP tcount
    BNE lp
    RTS
}
.tcount EQUB 0
.tindex EQUB 0

\ pp = MODE 1 screen address of C64 row X, column Y (the C64's 25 rows
\ in the middle of MODE 1's 32)
.txt_pos
{
    TXA : CLC : ADC #3 : TAX
    LDA #0 : STA pp + 1
    TYA
    ASL A : ASL A : ASL A
    ASL A : ROL pp + 1          \ column x 16
    STA pp
    TXA : LSR A : STA tmpc      \ row x 640 = row x 512 + row x 128
    LDA #0 : ROR A
    CLC : ADC pp : STA pp
    LDA pp + 1 : ADC tmpc : STA pp + 1
    TXA : ASL A
    CLC : ADC pp + 1 : ADC #&30 : STA pp + 1
    RTS
}

\ Draw C64 character A (low 6 bits) at pp in colour mask pmask, then
\ move pp on a cell
.txt_char
{
    AND #&3F
    LDX #0 : STX pg + 1
    ASL A : ASL A : ASL A : ROL pg + 1
    ADC #LO(panel_glyphs) : STA pg
    LDA pg + 1 : ADC #HI(panel_glyphs) : STA pg + 1
    LDY #7
.lp
    LDA (pg),Y : STA ty
    LSR A : LSR A : LSR A : LSR A : TAX
    LDA nibs,X : AND pmask
    STA (pp),Y
    LDA ty : AND #15 : TAX
    LDA nibs,X : AND pmask
    PHA
    TYA : ORA #8 : TAY
    PLA
    STA (pp),Y
    TYA : AND #7 : TAY
    DEY
    BPL lp
    LDA pp : CLC : ADC #16 : STA pp
    BCC done
    INC pp + 1
.done
    RTS
}

\ Wait A vsyncs, playing the sound effects
.wait_frames
{
    STA tcount
.lp
    LDA #19 : JSR OSBYTE
    JSR PlaySoundEffects
    JSR sn_update
    DEC tcount
    BNE lp
    RTS
}


.txtGilbiesLeft     EQUB 0 : EQUS "  GILBIES LEFT: 0.. "
.txtRestartLevelMsg EQUS "TAKE OUT THAT BRIDGE% % I BET THAT HURT!"
                    EQUS "GOT YOU, SPACE CADET%% SUPPERS READY! %%"
                    EQUS "ZAPPED AGAIN........ONE DESTRUCTED DROID"
                    EQUS "YOU BLEW THAT ONE!..ARE YOU NERVOUS??..."
                    EQUS "GO GIVE THEM HELL!!!GO FORTH AND KILL!!!"
                    EQUS "HAPPY HUNTING, ACE!!SEEK AND ANNIHILATE!"
                    EQUS "YAK SEZ GO ZAP 'EM!!FLY FAST AND MEAN..."
                    EQUS "LASERBLAZE THE SCUM!HEAVY METAL THUNDER"
                    EQUB &21
.txtReasonGilbyDied EQUS "DEPLETED..OVERLOAD..ENTROPY...HIT SOMMAT"
.txtGameOver        EQUS "GAME OVER.."
.txtFinalScore      EQUS "FINAL SCORE"
.txtFinalScoreValue EQUS "  0000000  "
