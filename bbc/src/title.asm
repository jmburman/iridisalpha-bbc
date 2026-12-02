\ The title screen, its music and attract mode (bank 4, included by
\ panel.asm). The picture is TITLE on the disc (tools/make_title.py),
\ which !BOOT also shows as the loading screen.

OSCLI = &FFF7

.flow_start
{
    LDX #&FF : TXS
    LDA #0 : STA attractModeSelected
    JSR sound_reset
    JSR text_mode
    LDX #LO(load_title) : LDY #HI(load_title)
    JSR OSCLI
    \ the last game's score (lastBlastScore)
    LDX #20 : LDY #15 : JSR txt_pos
    LDA #LO(txtFinalScoreValue + 2) : LDX #HI(txtFinalScoreValue + 2)
    LDY #7 : JSR txt_white
    LDA #0 : STA f7PressedOrTimedOutToAttractMode
    LDA #&0F : JSR OSBYTE_FLUSH
.loop
    LDA #19 : JSR OSBYTE
    JSR PlayTitleScreenMusic
    JSR title_colours
    \ RETURN starts a game (the C64's fire button)
    LDA #&81 : LDX #&B6 : LDY #&FF : JSR OSBYTE
    CPX #&FF : BEQ play
    \ any other key keeps the title up (TitleScreenCheckInput)
    LDA #&79 : LDX #&10 : JSR OSBYTE
    CPX #&FF : BEQ no_key
    LDA #0 : STA f7PressedOrTimedOutToAttractMode
.no_key
    \ after four tunes, attract mode
    LDA f7PressedOrTimedOutToAttractMode
    CMP #4 : BNE loop
    JMP flow_attract
.play
    JMP flow_new_game
.load_title
    EQUS "LOAD TITLE 3000", 13
}

\ OSBYTE 15 (A), X = 0: flush the input buffers
.OSBYTE_FLUSH
    LDX #0
    JMP OSBYTE

\ Every 4 frames the letters (logical colour 2) take the next colour of
\ titleScreenColorsArray, as the C64's sprite letters do; the stripes
\ (colour 1) follow half a cycle behind
.title_colours
{
    DEC interval : BNE title_done
    LDA #4 : STA interval
    INC phase
    LDA phase : AND #15 : TAX
    LDA title_rainbow,X : LDX #2 : JSR set_colour
    LDA phase : CLC : ADC #8 : AND #15 : TAX
    LDA title_rainbow,X : LDX #1
}
\ fall through
\ VDU 19, X, A, 0, 0, 0
.set_colour
{
    PHA
    LDA #19 : JSR OSWRCH
    TXA : JSR OSWRCH
    PLA : JSR OSWRCH
    LDA #0 : JSR OSWRCH : JSR OSWRCH : JMP OSWRCH
}
.title_done RTS
.interval EQUB 4
.phase EQUB 0
\ titleScreenColorsArray as BBC colours: red, orange, yellow, green,
\ light blue, purple, blue, grey 1, then back
.title_rainbow
    EQUB 1, 1, 3, 2, 6, 5, 4, 7, 7, 4, 5, 6, 2, 3, 1, 1

\ ---------------------------------------------------------------
\ Attract mode: a game on planet 1 with both planets awake, played by
\ GenerateJoystickInputForAttractMode until attractModeCountdown runs
\ out or a key is pressed (C64 lines 6465-6481, 8960-9030)

.flow_attract
{
    LDX #&FF : TXS
    LDA #&FF : STA attractModeSelected : STA attractModeCountdown
    JSR new_game_state
    LDA #0 : STA lowerPlanetActivated : STA lo_dorm
    JSR set_speed_limit
    LDA #LO(attract_joy) : STA joy_call + 1
    LDA #HI(attract_joy) : STA joy_call + 2
    JMP flow_life
}

\ Back to the title from a game
.flow_attract_over
    LDX #&FF : TXS
    JSR split_stop
    JMP flow_start

\ In place of read_joystick (gilby.asm) during attract mode
.attract_joy
{
    JSR read_joystick
    LDA joy : BEQ none
    LDA attractModeCountdown : BEQ none
    LDA #2 : STA attractModeCountdown
.none
    JSR GenerateJoystickInputForAttractMode
    LDA attractModeCountdown : BEQ zero
    DEC attractModeCountdown
.zero
    \ C64 joystick bits (0 = pressed) as joy's (1 = pressed)
    LDA randomJoystickInput : EOR #&1F : AND #&1F
    STA joy
    RTS
}

.randomJoystickInputCounter EQUB &09
.randomJoystickInput        EQUB &09
.GenerateJoystickInputForAttractMode
{
    LDA attractModeCountdown
    BNE go
    RTS
.go
    DEC randomJoystickInputCounter
    BNE same
    JSR PutProceduralByteInAccumulatorRegister
    AND #&1F
    ORA #&01
    STA randomJoystickInputCounter
    LDA randomJoystickInput
    EOR #&0F
    STA randomJoystickInput
.same
    RTS
}
