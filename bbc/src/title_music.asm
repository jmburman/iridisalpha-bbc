\ The title music (bank 4, included by waves.asm); title.asm has the
\ title screen.

\ ---- C64 iridisalpha.asm lines 862-1092: the title music, made up as it
\ goes from four-note patterns. Each voice plays straight onto an SN76489
\ channel, at the pitch tools/make_title.py worked out for the note.
.PlayTitleScreenMusic
    DEC baseNoteDuration
    BEQ MaybeStartNewTune
    RTS

.MaybeStartNewTune
    LDA previousBaseNoteDuration
    STA baseNoteDuration

    DEC numberOfNotesToPlayInTune
    BNE MaybePlayVoice1

    LDA #&C0
    STA numberOfNotesToPlayInTune
    INC f7PressedOrTimedOutToAttractMode

    LDX notesPlayedSinceLastKeyChange
    LDA titleMusicNoteArray,X
    STA offsetForNextVoice1Note
    INX
    TXA
    AND #&03
    STA notesPlayedSinceLastKeyChange
    BNE MaybePlayVoice1
    JSR SelectNewNotesToPlay

.MaybePlayVoice1
    DEC voice1NoteDuration
    BNE MaybePlayVoice2
    LDA #&30
    STA voice1NoteDuration
    LDX voice1IndexToMusicNoteArray
    LDA titleMusicNoteArray,X
    CLC
    ADC offsetForNextVoice1Note
    TAY
    STY offsetForNextVoice2Note
    LDA #&00 : JSR play_note
    INX
    TXA
    AND #&03
    STA voice1IndexToMusicNoteArray

.MaybePlayVoice2
    DEC voice2NoteDuration
    BNE MaybePlayVoice3
    LDA #&0C
    STA voice2NoteDuration
    LDX voice2IndexToMusicNoteArray
    LDA titleMusicNoteArray,X
    CLC
    ADC offsetForNextVoice2Note
    STA offsetForNextVoice3Note
    TAY
    LDA #&20 : JSR play_note
    INX
    TXA
    AND #&03
    STA voice2IndexToMusicNoteArray

.MaybePlayVoice3
    DEC voice3NoteDuration
    BNE ReturnFromTitleScreenMusic
    LDA #&03
    STA voice3NoteDuration
    LDX voice3IndexToMusicNoteArray
    LDA titleMusicNoteArray,X
    CLC
    ADC offsetForNextVoice3Note
    TAY
    LDA #&40 : JSR play_note
    INX
    TXA
    AND #&03
    STA voice3IndexToMusicNoteArray
.ReturnFromTitleScreenMusic
    RTS

\ Note Y on SN channel A (&00, &20, &40), keeping X
.play_note
{
    STA chan
    LDA title_per_lo,Y : ORA chan : ORA #&80 : STA tone
    LDA title_per_hi,Y : PHA
    LDA tone : JSR sn_write
    PLA : JSR sn_write
    LDA chan : ORA #&92 : ORA mutes : JMP sn_write      \ a little below full volume
.tone EQUB 0
}

.titleMusicSeedArray
    EQUB &00, &03, &06, &08, &00, &0C, &04, &08
    EQUB &00, &07, &00, &05, &05, &00, &00, &05
    EQUB &00, &06, &09, &05, &02, &04, &03, &04
    EQUB &03, &07, &03, &00, &04, &08, &0C, &09
    EQUB &07, &08, &04, &07, &00, &04, &07, &0E
    EQUB &00, &00, &00, &07, &07, &04, &00, &0C
    EQUB &04, &07, &00, &0C, &07, &08, &0A, &08
    EQUB &0C, &00, &0C, &03, &0C, &03, &07, &00

.SelectNewNotesToPlay
    JSR PutProceduralByteInAccumulatorRegister
    AND #&0F
    ASL A : ASL A
    TAY
    LDX #&00
.MusicSeedArrayLoop
    LDA titleMusicSeedArray,Y
    STA titleMusicNoteArray,X
    INY
    INX
    CPX #&04
    BNE MusicSeedArrayLoop
    JSR PutProceduralByteInAccumulatorRegister
    AND #&03
    CLC
    ADC #&01
    STA baseNoteDuration
    STA previousBaseNoteDuration
    RTS

.baseNoteDuration              EQUB &01
.previousBaseNoteDuration      EQUB &01
.titleMusicNoteArray           EQUB &00, &07, &0C, &07
.voice3NoteDuration            EQUB &01
.voice2NoteDuration            EQUB &01
.voice1NoteDuration            EQUB &25
.numberOfNotesToPlayInTune     EQUB &85
.voice3IndexToMusicNoteArray   EQUB &00
.voice2IndexToMusicNoteArray   EQUB &01
.voice1IndexToMusicNoteArray   EQUB &02
.notesPlayedSinceLastKeyChange EQUB &02
.offsetForNextVoice2Note       EQUB &0E
.offsetForNextVoice1Note       EQUB &07
.offsetForNextVoice3Note       EQUB &0E
.f7PressedOrTimedOutToAttractMode EQUB 0
.attractModeSelected EQUB 0

INCLUDE "build/title_data.asm"

