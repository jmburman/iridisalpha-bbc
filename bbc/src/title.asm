\ The title screen, its music and attract mode (bank 4, included by
\ panel.asm). The picture is TITLE on the disc (tools/make_title.py),
\ which !BOOT also shows as the loading screen.

OSCLI = &FFF7

.flow_start
{
    LDX #&FF : TXS
    LDA #0 : STA attractModeSelected
    \ Escape is an ordinary key: it used to break out with 'Bad program'
    LDA #229 : LDX #1 : LDY #0 : JSR OSBYTE
    LDA #&7C : JSR OSBYTE
    JSR sound_reset
    JSR text_mode
    LDX #LO(load_tx) : LDY #HI(load_tx)         \ the moving parts (titlex.asm)
    JSR OSCLI
    JSR tx_init                 \ and its pictures
    JSR title_letters
    LDX #LO(load_title) : LDY #HI(load_title)
    JSR OSCLI
    \ the last game's score (lastBlastScore)
    LDX #20 : LDY #15 : JSR txt_pos
    LDA #LO(txtFinalScoreValue + 2) : LDX #HI(txtFinalScoreValue + 2)
    LDY #7 : JSR txt_white
    LDA #0 : STA f7PressedOrTimedOutToAttractMode
    LDA #&0F : JSR OSBYTE_FLUSH
.loop
    JSR title_frame
    JSR tx_frame                \ titlex.asm: stars and caterpillar
    JSR PlayTitleScreenMusic
    JSR title_colours
    JSR tx_erase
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
    JMP hs_attract              \ the high scores, then attract mode
.play
    JMP flow_new_game
.load_title
    EQUS "LOAD TITLE2 3000", 13
.load_tx
    EQUS "LOAD TITLEX 400", 13
}

\ OSBYTE 15 (A), X = 0: flush the input buffers
.OSBYTE_FLUSH
    LDX #0
    JMP OSBYTE

\ The title picture (TITLE2): its top 12 character rows are in MODE 2's
\ 16 colours (the stripes in logical colours 1-6, the six letters 8-13,
\ white 14), the rest in MODE 1. Once a frame, from the vsync, switch to
\ MODE 2 and its palette, then at line 96 back to MODE 1 and its palette.
\ Interrupts are off meanwhile. The vsync flag is the System VIA's; the
\ timer (User VIA T2) counts microseconds from it to line 96: 40 lines
\ from the vsync to the first line, then 96 of 64us.
TITLE_SPLIT = 7964

.title_frame
{
    SEI
    LDA #2 : STA SYSVIA_IFR
.vs
    BIT SYSVIA_IFR : BEQ vs
    LDA #LO(TITLE_SPLIT) : STA UVIA_T2CL
    LDA #HI(TITLE_SPLIT) : STA UVIA_T2CH
    LDA #ULA_MODE2 : STA ULA_CTRL
    LDX #15
.p2
    LDA title_pal2,X : STA ULA_PAL
    DEX : BPL p2
.w
    LDA UVIA_IFR : AND #&20 : BEQ w
    LDA #ULA_MODE1 : STA ULA_CTRL
    LDX #15
.p1
    LDA tx_pal1,X : STA ULA_PAL
    DEX : BPL p1
    CLI
    RTS
}

\ Every 4 frames the letters take the next colours of titleScreenColorsArray
\ (each letter one place on, as the C64's sprites are)
.title_colours
{
    DEC interval : BNE title_done
    LDA #4 : STA interval
    INC phase
}
\ fall through
\ Palette entries 8-13 (logical colours of the letters) for this phase
.title_letters
{
    LDX #5
.lp
    TXA : CLC : ADC phase : AND #15 : TAY
    LDA title_rainbow,Y : EOR #7
    STA tmpc
    TXA : CLC : ADC #8 : ASL A : ASL A : ASL A : ASL A
    ORA tmpc
    STA title_pal2 + 8,X
    DEX : BPL lp
}
.title_done RTS
.interval EQUB 4
.phase EQUB 0
\ (title_rainbow and title_pal2 are in titlex.asm, to save room here)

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
