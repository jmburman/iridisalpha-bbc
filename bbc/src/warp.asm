\ Warping to another planet (bank 4, included by waves.asm).
\
\ The game stops as it does when Gilby dies (split_stop, text_mode), the
\ new planet's files are loaded by OSCLI (the commands are in warp_cmds.asm,
\ made by tools/make_warp.py): its picture into bank 7, its sprite set into
\ banks 4-7, and its wave records, which wait at &0E00 and are copied into
\ the slot in HAZEL (wavedata.asm). Then the game carries on as after a
\ death (flow_life), with the score and Gilbies as they were.
\
\ Both planets always show the same planet (Jools's decision), so both
\ progress pointers take the new planet's number.
\
\ For now the W cheat key (hazel.asm) calls flow_warp, to the next planet.

WAVE_STAGE = &0E00          \ the wave records wait here (main RAM, not the NMI space &0D00)
\ (checked below)

\ W cheat: the next planet, then carry on playing
.flow_warp
{
    LDX warp_n : INX
    CPX #5 : BCC ok
    LDX #0
.ok
    LDA #0
    BEQ flow_warp_to
}

\ A new game or the attract mode while another planet's data is loaded:
\ back to planet 1 first, then start again (waves_init calls this)
.flow_warp_new
    LDX #0
    LDA #1

\ X = the planet (0-4); A = 1 to start a new game afterwards, 0 to carry on
.flow_warp_to
{
    STA warp_new
    STX warp_to
    LDX #&FF : TXS
    JSR split_stop
    JSR text_mode
    LDX #8 : LDY #11 : JSR txt_pos
    LDA #LO(txtWarping) : LDX #HI(txtWarping)
    LDY #17 : JSR txt_white
    LDX #8 : LDY #29 : JSR txt_pos
    LDA warp_to : CLC : ADC #&31 : JSR txt_char
    \ the game has used the NMI space (&0D00) for ship save areas: tell
    \ the filing system it is no longer the owner, so it puts its code back
    LDA #&8F : LDX #&0C : LDY #&FF : JSR OSBYTE
    \ run this planet's load commands
    LDX warp_to
    LDA warp_start,X : STA warp_i
.next
    LDY warp_i
    LDA warp_tab + 1,Y : BEQ loaded
    PHA
    LDX warp_tab,Y
    PLA : TAY
    JSR OSCLI
    INC warp_i : INC warp_i
    JMP next
.loaded
    \ the wave records from the staging area into HAZEL's slot
    LDA ACCCON : ORA #8 : STA ACCCON
    LDX #0
    LDY #12
.cp
    LDA WAVE_STAGE,X
    STA WAVEDATA_ORG,X
    INX
    BNE cp
    INC cp + 2
    INC cp + 5
    DEY
    BNE cp
    LDA #HI(WAVE_STAGE) : STA cp + 2                 \ ready for next time
    LDA #HI(WAVEDATA_ORG) : STA cp + 5
    \ the planet's colours (logical 1-3 of the game's palette)
    LDX warp_to
    STX warp_n
    LDA planet_pal1,X : STA pal_sets + PAL_GAME + 15
    LDA planet_pal2,X : STA pal_sets + PAL_GAME + 1
    LDA planet_pal3,X : STA pal_sets + PAL_GAME + 12
    STX topPlanetPointerIndex : STX bottomPlanetPointerIndex
    STX oldTopPlanetIndex : STX oldBottomPlanetIndex
    LDA warp_new : BEQ carry_on
    LDA #0 : STA warp_new
    LDA attractModeSelected : BEQ new
    JMP flow_attract
.new
    JMP flow_new_game
.carry_on
    JSR set_speed_limit
    JSR MapPlanetProgressToLevelText
    JMP flow_life
}
\ The planets' colours: C64 $D022 (logical 1), $D023 (2) and the surface
\ colour (3) as BBC palette entries (backgroundColor1/2ForPlanets and
\ surfaceColorsForPlanets, C64 lines 8167-8171)
.planet_pal1 EQUB &16, &10, &14, &13, &15
.planet_pal2 EQUB &23, &27, &20, &24, &27
.planet_pal3 EQUB &35, &36, &32, &30, &32
.warp_new EQUB 0
.warp_to EQUB 0
.warp_n EQUB 0
.warp_i EQUB 0
.txtWarping EQUS "WARPING TO PLANET "
INCLUDE "build/warp_cmds.asm"
INCLUDE "bbc/src/hs_data.asm"
.warp_end
PRINT "waves end at", ~warp_end
\ASSERT
