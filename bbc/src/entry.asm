\ The level-start sequence (levelEntrySequenceActive on the C64). Every life
\ starts with about five seconds (256 frames) in which the attack waves,
\ bullets and collisions are off (the C64 code ported in waves.asm checks
\ levelEntrySequenceActive) and the planets draw themselves in. On the C64
\ the planet's charset is cleared and refilled one byte a frame in a random
\ order. Here the planet's three colours (logical 1-3 of the game palette)
\ come back one at a time (a random fade just looked like flashing). Not ported: the six rainbow Gilbies (DrawLevelEntryAndWarpGilbyAnimation),
\ which need Gilby's images drawn as six more sprites.

\ called from life_reset instead of its last JMP sound_reset
.entry_begin
{
    JSR sound_reset
    LDA #1 : STA levelEntrySequenceActive
    LDA #0 : STA entryLevelSequenceCounter
    LDA #LO(levelEntrySoundEffect) : STA secondarySoundEffectLoPtr
    LDA #HI(levelEntrySoundEffect) : STA secondarySoundEffectHiPtr
    JSR ResetRepetitionForSecondarySoundEffect
    LDA #1 : STA gilbyExploding         \ the flash at the start (SetUpPlanets)
    LDA #3 : STA starFieldInitialStateArray - 1
    JMP entry_dim
}

\ once a game frame, from waves_frame
.entry_frame
{
    LDA levelEntrySequenceActive : BEQ done
    INC entryLevelSequenceCounter : BEQ finish
    LDX #2
.lp
    LDA entryLevelSequenceCounter : CMP entry_when,X : BCC dark
    LDY entry_slot,X : STX entry_x : JSR entry_true : LDX entry_x
    JMP nxt
.dark
    LDY entry_slot,X : JSR entry_black
.nxt
    DEX : BPL lp
.done
    RTS
.finish
    LDA #0 : STA levelEntrySequenceActive
    LDX #2
.fl STX entry_x
    LDY entry_slot,X : JSR entry_true
    LDX entry_x : DEX : BPL fl
    RTS
}

\ the game palette entry at offset Y: the planet's colour, or black
.entry_true
{
    LDX warp_n
    CPY #15 : BEQ p1
    CPY #1 : BEQ p2
    LDA planet_pal3,X : JMP set
.p1 LDA planet_pal1,X : JMP set
.p2 LDA planet_pal2,X
.set
    STA pal_sets + PAL_GAME,Y
    RTS
}
.entry_black
{
    LDA pal_sets + PAL_GAME,Y : AND #&F0 : ORA #7
    STA pal_sets + PAL_GAME,Y
    RTS
}
.entry_dim
{
    LDX #2
.lp LDY entry_slot,X : JSR entry_black
    DEX : BPL lp
    RTS
}
.entry_when EQUB 120, 40, 190      \ frame each colour (slots 15, 1, 12) comes back, in turn
.entry_slot EQUB 15, 1, 12
.entry_x EQUB 0
.entryLevelSequenceCounter EQUB 0
