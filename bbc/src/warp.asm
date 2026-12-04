\ Warping to another planet (bank 4, included by waves.asm).
\
\ The game stops as it does when Gilby dies (split_stop, text_mode), the
\ new planet's files are loaded (the list is in warp_cmds.asm, made by
\ tools/make_warp.py; wload *LOADs each to &3000 and copies it into its bank,
\ about 10 s a warp where *SRLOAD took 35): its picture into bank 7, its
\ sprite set into banks 4-7, and its wave records, which wait at &0E00 and are copied into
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
    \ (the cheat skips the planets' order, and the C64 only wakes the lower
    \ planet from progress on planet 1, so wake it here)
    STA lowerPlanetActivated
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
    CPX #5 : BCC in_range       \ the C64's pointer counts on past 4 once
    LDX #0                      \ the cheats unlock more planets than there are
.in_range
    STX warp_to
    LDX #&FF : TXS
    JSR split_stop
    JSR text_mode
    \ The message goes on the shadow screen, which stays on show while the
    \ files load into main RAM at &3000 (see wload)
    \ (CPU on shadow first, shown only once it is cleared and written:
    \ shadow still holds the last game or bonus picture)
    LDA ACCCON : ORA #4 : STA ACCCON
    JSR wclr
    LDX #8 : LDY #11 : JSR txt_pos
    LDA #LO(txtWarping) : LDX #HI(txtWarping)
    LDY #17 : JSR txt_white
    LDX #8 : LDY #29 : JSR txt_pos
    LDA warp_to : CLC : ADC #&31 : JSR txt_char
    LDA #19 : JSR OSBYTE                \ wait for vsync, then show it
    LDA ACCCON : AND #&FB : ORA #1 : STA ACCCON
    LDX #wcopy_end - wcopy - 1
.cpc LDA wcopy,X : STA WCOPY,X
    DEX : BPL cpc
    \ run this planet's load commands
    LDX warp_to
    LDA warp_start,X : STA warp_i
.next
    LDY warp_i
    LDA warp_tab + 1,Y : BEQ loaded
    TAX
    LDA warp_tab,Y
    JSR wload
    INC warp_i : INC warp_i
    JMP next
.loaded
    \ main RAM's screen holds the last file loaded: clear it before the
    \ game shows it again
    JSR wclr
    LDA #19 : JSR OSBYTE                \ show it (black), then clear shadow too
    LDA ACCCON : AND #&FE : ORA #4 : STA ACCCON
    JSR wclr
    LDA ACCCON : AND #&FB : STA ACCCON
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
    \ the planets up to this one count as reached (the W cheat can jump
    \ ahead). Shooting a warp gate counts the pointer up until it equals
    \ currentTopPlanet; from past it, it ran on through 255 and the panel
    \ showed levels and planet icons read from all over memory.
    INX
    CPX currentTopPlanet : BCC t_ok : STX currentTopPlanet
.t_ok
    CPX currentBottomPlanet : BCC b_ok : STX currentBottomPlanet
.b_ok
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
\ clear &3000-&7FFF (main or shadow, as ACCCON has it)
.wclr
{
    LDA #0 : TAY
    LDX #&50
.clr STA &3000,Y : INY : BNE clr
    INC clr + 2 : DEX : BNE clr
    LDA #&30 : STA clr + 2
    RTS
}
\ X:A = a warp_cmds entry: bank, destination page, name or command, CR
OSFILE = &FFDD
WCOPY = &0900                   \ main RAM (up to &093F): the copy pages banks, so it cannot run from one
.wload
{
    STA rd + 1 : STX rd + 2
    LDY #0 : JSR rd : STA wbank
    INY : JSR rd : STA wdest
    \ the name or command goes to main RAM: the filing system pages its own
    \ ROM over this bank, so it cannot read anything here
.nm INY : JSR rd : STA WNAME - 2,Y
    CMP #13 : BNE nm
    LDA #LO(WNAME) : STA wblk : LDA #HI(WNAME) : STA wblk + 1
    LDA wbank : BNE file
    LDX #LO(WNAME) : LDY #HI(WNAME) : JMP OSCLI
.file
    LDA #5 : LDX #LO(wblk) : LDY #HI(wblk) : JSR OSFILE          \ its length
    LDA wblk + 10 : STA WLO
    LDA wblk + 11 : STA wpages
    LDA #0 : STA wblk + 2 : STA wblk + 6
    LDA #&30 : STA wblk + 3
    LDA #&FF : STA wblk + 4 : STA wblk + 5
    LDA #&FF : LDX #LO(wblk) : LDY #HI(wblk) : JSR OSFILE        \ *LOAD it to &3000
    LDA wbank : LDX wpages : LDY wdest
    JMP WCOPY
.rd LDA &FFFF,Y : RTS
}
wblk = &0940                    \ OSFILE's block and the name, beside WCOPY (main RAM)
WNAME = &0960
WLO = &0952                      \ the length's low byte, after wblk (main RAM)
.wbank EQUB 0
.wdest EQUB 0
.wpages EQUB 0
\ copied to WCOPY: X pages and WLO bytes from &3000 to page Y of bank A,
\ then bank 4 again. Exactly the file's length: whole pages would run past
\ its end into whatever follows it in the bank.
.wcopy
    STY WCOPY + wc_dst - wcopy + 2
    STA &F4 : STA &FE30
    LDA #&30 : STA WCOPY + wc_src - wcopy + 2
    LDY #0
.wc_lp
    CPX #0 : BNE wc_src
    CPY WLO : BEQ wc_done
.wc_src
    LDA &3000,Y
.wc_dst
    STA &8000,Y
    INY : BNE wc_lp
    INC WCOPY + wc_src - wcopy + 2
    INC WCOPY + wc_dst - wcopy + 2
    DEX : JMP WCOPY + wc_lp - wcopy
.wc_done
    LDA #4 : STA &F4 : STA &FE30
    RTS
.wcopy_end
ASSERT wcopy_end - wcopy <= &40

\ The bonus phase (bonus.asm): load it into bank 5, switch to it. The code
\ that switches banks runs from main RAM (TRAMP).
.flow_breakout
    LDA #1 : STA bonus_kind
    JMP flow_bonus_go
.flow_bonus
    LDA #0 : STA bonus_kind
.flow_bonus_go
{
    LDX #&FF : TXS
    LDA enhanced : STA &0BFA                \ the bonus phase draws its enhanced version (before split_stop pages HAZEL out)
    JSR split_stop
    LDA IRQ1V : STA bonus_irq : LDA IRQ1V + 1 : STA bonus_irq + 1   \ the MOS's, for the way back
    JSR text_mode
    \ *LOAD it into the (blacked out) screen at &4000, then copy it into bank 5.
    \ *SRLOAD took 16.6 s for BONUS in jsbeeb, a plain *LOAD 3.7 s.
    LDX #0
.bl LDA blank,X : JSR OSWRCH
    INX : CPX #blank_end - blank : BNE bl
    LDX #LO(cmd) : LDY #HI(cmd)
    LDA bonus_kind : BEQ go
    LDX #LO(cmd2) : LDY #HI(cmd2)
.go JSR OSCLI
    LDX #tr_end - tr
.cp LDA tr,X : STA &0900,X
    DEX : BPL cp
    JMP &0900
.tr                                     \ runs at &0900: 64 pages from &4000 to bank 5
    LDA #5 : STA &F4 : STA &FE30
    LDX #&40
    LDY #0
.trc
    LDA &4000,Y : STA &8000,Y
    INY : BNE trc
    INC &0900 + trc - tr + 2
    INC &0900 + trc - tr + 5
    DEX : BNE trc
    JMP &8000
.tr_end
.blank EQUB 19, 1, 0, 0, 0, 0, 19, 2, 0, 0, 0, 0, 19, 3, 0, 0, 0, 0
.blank_end
.cmd EQUS "LOAD BONUS 4000", 13
.cmd2 EQUS "LOAD BRKOUT 4000", 13
}

\ The bonus phase is over (bonus.asm): the same planet again, then play on
.bonus_irq EQUW 0
.bonus_kind EQUB 0
.flow_bonus_done
    LDA bonus_irq : STA split_old_irq1v         \ (the bonus phase has trashed main RAM)
    LDA bonus_irq + 1 : STA split_old_irq1v + 1
    LDA &0BFD : BEQ no_life
    LDA #0 : STA &0BFD
    INC gilbiesLeft
    LDA gilbiesLeft : CMP #4 : BNE no_life
    DEC gilbiesLeft
.no_life
    LDX warp_n
    LDA #0
    JMP flow_warp_to

\ F1: pause (hazel.asm cheat_frame calls this once a frame). The game
\ stops until F1 is pressed again; the sound chip is silenced meanwhile.
.pause_check
{
    \ every level of every planet done (CheckProgressInPlanet): the C64
    \ shows its new bonus at the next restart; here at once
    LDA bonusAwarded : BEQ nonew
    LDA gilbyHasJustDied : ORA levelRestartInProgress : BNE nonew
    JMP flow_newbonus
.nonew
    LDA bonusPhaseEarned : BEQ nobp
    LDA gilbyHasJustDied : ORA levelRestartInProgress : BNE nobp
    LDA #0 : STA bonusPhaseEarned
    LDA enhanced : BNE brk
    JMP flow_bonus
.brk JMP flow_breakout
.nobp
    LDA cheat : BEQ nob
    LDA #&64 : JSR key_down : BEQ nok       \ B (with a cheat on): the bonus phase
    JMP flow_bonus
.nok
    LDA #&53 : JSR key_down : BEQ nog       \ G: the end of the game (the new bonus)
    JMP flow_newbonus
.nog
    LDA #&46 : JSR key_down : BEQ nob       \ K: Breakout
    JMP flow_breakout
.nob
    LDA #&71 : JSR key_down : BEQ out
    LDA #&9F : JSR sn_write
    LDA #&BF : JSR sn_write
    LDA #&DF : JSR sn_write
    LDA #&FF : JSR sn_write
.rel1
    LDA #&71 : JSR key_down : BNE rel1
.wait
    LDA #&71 : JSR key_down : BEQ wait
.rel2
    LDA #&71 : JSR key_down : BNE rel2
.out
    RTS
}
\ A = the key's matrix number: Z clear if it is down (read straight from
\ the keyboard matrix)
.key_down
{
    SEI
    PHA
    LDA #3 : STA SYSVIA_ORB
    LDA #&7F : STA SYSVIA_DDRA
    PLA : STA SYSVIA_ORA_NH
    LDA SYSVIA_ORA_NH
    LDX #&0B : STX SYSVIA_ORB
    CLI
    AND #&80
    RTS
}
\ The end of the game (the C64's StartTheGame with bonusAwarded set, and
\ DisplayNewBonus). Once all ten planet halves reach level 20, eight Gilbies
\ dance around "BONUS 10000" until SPACE. The bonus bounty gains its digit
\ (the C64 counts up from the fourth of seven digits), bonusBountiesEarned
\ goes up (energy drains faster, back to normal after 8 rounds) and every
\ planet starts again from level 1. G (with a cheat on) comes straight here.
NB_BOUNTY = &0BF0               \ the bonus phase's bounty digits (bonus.asm BOUNTY)
.flow_newbonus
{
    LDX #&FF : TXS
    JSR split_stop
    JSR hs_quiet
    LDX #0
.v  LDA nb_vdu,X : JSR OSWRCH
    INX : CPX #nb_vdu_end - nb_vdu : BNE v
    \ the bounty: digits '0' if it was never set (no bonus phase played yet)
    LDX #6
.chk LDA NB_BOUNTY,X : CMP #&30 : BCC zero : CMP #&3A : BCS zero
    DEX : BPL chk
    BMI add
.zero
    LDX #6 : LDA #&30
.z  STA NB_BOUNTY,X : DEX : BPL z
.add
    LDX #3
.inc INC NB_BOUNTY,X : LDA NB_BOUNTY,X : CMP #&3A : BNE counted
    LDA #&30 : STA NB_BOUNTY,X
    DEX : BNE inc
.counted
    INC bonusBountiesEarned
    LDA bonusBountiesEarned : AND #7 : STA bonusBountiesEarned
    LDA #0 : STA bonusAwarded : STA nb_ix : STA nb_iy
    LDA #224 : JSR nb_draw
.frame
    LDA #19 : JSR OSBYTE : LDA #19 : JSR OSBYTE : LDA #19 : JSR OSBYTE
    LDA #32 : JSR nb_draw
    INC nb_iy
    LDA nb_iy : LSR A : BCS same
    INC nb_ix
.same
    LDA #224 : JSR nb_draw
    LDA #&62 : JSR key_down : BEQ frame \ SPACE
.rel LDA #&62 : JSR key_down : BNE rel
    JSR InitializePlanetProgressArrays
    JSR MapPlanetProgressToLevelText
    JMP flow_life
}
\ the eight Gilbies as text characters: A = 224 to draw them, 32 to rub out
.nb_draw
{
    STA nb_ch
    LDX #7
.d  LDA #17 : JSR OSWRCH : LDA nb_col,X : JSR OSWRCH
    LDA #31 : JSR OSWRCH
    TXA : ASL A : ASL A : ASL A : ADC nb_ix : AND #63 : TAY
    LDA nb_pos,Y : LSR A : LSR A : LSR A : JSR OSWRCH                  \ column 1-17
    TXA : ASL A : ASL A : ASL A : ADC nb_iy : ADC #16 : AND #63 : TAY
    LDA nb_pos,Y : LSR A : LSR A : LSR A
    EOR #&FF : SEC : ADC #24 : JSR OSWRCH                              \ row 8-24
    LDA nb_ch : JSR OSWRCH
    DEX : BPL d
    RTS
}
.nb_ch EQUB 0
.nb_ix EQUB 0
.nb_iy EQUB 0
\ RED, LTRED, ORANGE, YELLOW, GREEN, LTBLUE, PURPLE, BLUE as MODE 2 colours
.nb_col EQUB 1, 7, 3, 3, 2, 6, 5, 4      \ (no MODE 2 orange or light red: white for one)
\ bonusGilbiesPositionArray (C64 line 5105)
.nb_pos
    EQUB &40,&46,&4C,&52,&58,&5E,&63,&68,&6D,&71,&75,&78,&7B,&7D,&7E,&7F
    EQUB &80,&7F,&7E,&7D,&7B,&78,&75,&71,&6D,&68,&63,&5E,&58,&52,&4C,&46
    EQUB &40,&39,&33,&2D,&27,&21,&1C,&17,&12,&0E,&0A,&07,&04,&02,&01,&00
    EQUB &00,&00,&01,&02,&04,&07,&0A,&0E,&12,&17,&1C,&21,&27,&2D,&33,&39
.nb_vdu
    EQUB 22, 2, 20                          \ (20: the default palette back)
    EQUB 23, 1, 0, 0, 0, 0, 0, 0, 0, 0
    EQUB 23, 224, &38, &7C, &D6, &FF, &FF, &7E, &24, &66
    EQUB 17, 3, 31, 4, 3
    EQUS "BONUS 10000"
.nb_vdu_end

\ The planets' colours: C64 $D022 (logical 1), $D023 (2) and the surface
\ colour (3) as BBC palette entries (backgroundColor1/2ForPlanets and
\ surfaceColorsForPlanets, C64 lines 8167-8171)
.planet_pal1 EQUB &16, &10, &14, &13, &15
.planet_pal2 EQUB &23, &27, &20, &24, &27
.planet_pal3 EQUB &35, &36, &32, &32, &32
.warp_new EQUB 0
.warp_to EQUB 0
.warp_n EQUB 0
.warp_i EQUB 0
.txtWarping EQUS "WARPING TO PLANET "
INCLUDE "build/warp_cmds.asm"
INCLUDE "bbc/src/hs_data.asm"
INCLUDE "bbc/src/entry.asm"
INCLUDE "build/sound_data2.asm"
.warp_end
PRINT "waves end at", ~warp_end
ASSERT warp_end <= &C000
\ASSERT
