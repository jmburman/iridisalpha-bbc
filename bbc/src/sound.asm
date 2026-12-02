\ Sound (included by waves.asm, bank 4).
\
\ The C64's sound player (iridisalpha.asm lines 8310-8520) runs as it is,
\ once a frame, on its records (build/sound_data.asm, copied from the C64
\ source by tools/make_sound.py). Where the C64 writes a SID register,
\ this writes soundEffectBuffer, which the C64 also keeps, so the buffer
\ holds the SID's registers. sn_update then plays them on the BBC's
\ SN76489: each SID voice on a tone channel at the same pitch (from the
\ frequency's high byte), at the master volume while its gate is on.
\ SID envelopes are ignored: the game's effects mostly use slow decays
\ and instant releases, so a gate is close to an on/off switch. A noise
\ voice uses the noise channel.

PLAY_SOUND = &00
INC_AND_PLAY_FROM_BUFFER = &01
DEC_AND_PLAY_FROM_BUFFER = &02
PLAY_LOOP = &05
LINK = &80
REPEAT_PREVIOUS = &81
VOICE1_HI = &01 : VOICE1_PLS_LO = &02 : VOICE1_CTRL = &04
VOICE1_ATK_DEC = &05 : VOICE1_SUS_REL = &06
VOICE2_LO = &07 : VOICE2_HI = &08 : VOICE2_CTRL = &0B
VOICE2_ATK_DEC = &0C : VOICE2_SUS_REL = &0D
VOICE3_LO = &0E : VOICE3_HI = &0F : VOICE3_CTRL = &12
VOICE3_ATK_DEC = &13 : VOICE3_SUS_REL = &14
VOLUME = &18

\ ---- C64 iridisalpha.asm lines 8285-8296
.soundEffectBuffer
    EQUB &00, &94, &00, &00, &10, &0F, &00, &00
    EQUB &03, &00, &00, &20, &0F, &00, &08, &03
    EQUB &00, &00, &20, &0F, &00, &00, &00, &00
    EQUB &0F, &00, &00, &00, &00, &00, &00, &00
.storedPrimarySoundEffectLoPtr   EQUB LO(setVolumeToMax)
.storedPrimarySoundEffectHiPtr   EQUB HI(setVolumeToMax)
.storedSecondarySoundEffectLoPtr EQUB LO(setVolumeToMax)
.storedSecondarySoundEffectHiPtr EQUB HI(setVolumeToMax)
.repetitionsForPrimarySoundEffect   EQUB 0, 0
.repetitionsForSecondarySoundEffect EQUB 0, 0
.indexToPrimaryOrSecondarySoundEffectPtr EQUB 0
.soundEffectDataStructure
.soundEffectDataStructure_Byte1 EQUB 0
.soundEffectDataStructure_Byte2 EQUB 0
.soundEffectDataStructure_Byte3 EQUB 0
.soundEffectDataStructure_Byte4 EQUB 0
.soundEffectDataStructure_Byte5 EQUB 0

\ ---- C64 iridisalpha.asm lines 8310-8520
.PlaySoundEffects
    LDA #&00
    STA indexToPrimaryOrSecondarySoundEffectPtr
    LDA soundEffectInProgress
    BEQ DontDecrementSoundEffectProgressCounter
    DEC soundEffectInProgress
.DontDecrementSoundEffectProgressCounter
    LDA primarySoundEffectLoPtr
    STA currentSoundEffectLoPtr
    LDA primarySoundEffectHiPtr
    STA currentSoundEffectHiPtr
    JSR PlayCurrentSoundEffect

    LDA #&02
    STA indexToPrimaryOrSecondarySoundEffectPtr
    LDA secondarySoundEffectLoPtr
    STA currentSoundEffectLoPtr
    LDA secondarySoundEffectHiPtr
    STA currentSoundEffectHiPtr
    \ falls through and plays the secondary sound effect

.PlayCurrentSoundEffect
    LDY #&00
.FillSoundEffectDataStructureLoop
currentSoundEffectLoPtr = P% + 1    \ the C64's (zero page) pointer, as
currentSoundEffectHiPtr = P% + 2    \ the operand here
    LDA &FFFF,Y
    STA soundEffectDataStructure,Y
    INY
    CPY #&05
    BNE FillSoundEffectDataStructureLoop

    LDA soundEffectDataStructure_Byte2
    BNE PlayNextSoundBasedOnSequenceByte

    LDA soundEffectDataStructure_Byte3
    LDX soundEffectDataStructure_Byte4
    STA soundEffectBuffer,X

.GetNextRecordAndMaybePlayIt
    JSR GetNextRecordInSoundEffect
    LDA soundEffectDataStructure_Byte5
    BEQ PlayCurrentSoundEffect
    CMP #&01
    BNE StorePointersAndReturn
    RTS

.StorePointersAndReturn
    LDX indexToPrimaryOrSecondarySoundEffectPtr
    LDA currentSoundEffectLoPtr
    STA storedPrimarySoundEffectLoPtr,X
    LDA currentSoundEffectHiPtr
    STA storedPrimarySoundEffectHiPtr,X
    RTS

.GetNextRecordInSoundEffect
    LDA currentSoundEffectLoPtr
    CLC
    ADC #&05
    STA currentSoundEffectLoPtr
    LDX indexToPrimaryOrSecondarySoundEffectPtr
    STA primarySoundEffectLoPtr,X
    LDA currentSoundEffectHiPtr
    ADC #&00
    STA currentSoundEffectHiPtr
    STA primarySoundEffectHiPtr,X
    RTS

.PlayNextSoundBasedOnSequenceByte
    AND #&80
    BEQ MaybeIncrementAndPlaySoundFromBuffer
    JMP MaybeSkipToLinkedRecord

.MaybeIncrementAndPlaySoundFromBuffer
    LDA soundEffectDataStructure_Byte2
    CMP #INC_AND_PLAY_FROM_BUFFER
    BNE MaybeDecrementAndPlaySoundFromBuffer
    LDX soundEffectDataStructure_Byte1
    LDA soundEffectBuffer,X
    CLC
    ADC soundEffectDataStructure_Byte3
    LDX soundEffectDataStructure_Byte4
    STA soundEffectBuffer,X
    JMP GetNextRecordAndMaybePlayIt

.MaybeDecrementAndPlaySoundFromBuffer
    CMP #DEC_AND_PLAY_FROM_BUFFER
    BNE TrySequenceByteValueOf3
    LDX soundEffectDataStructure_Byte1
    LDA soundEffectBuffer,X
    SEC
    SBC soundEffectDataStructure_Byte3

.GetNextRecordInSoundEffectLoop
    LDX soundEffectDataStructure_Byte4
    STA soundEffectBuffer,X
    JMP GetNextRecordAndMaybePlayIt

.TrySequenceByteValueOf3
    CMP #&03
    BNE TrySequenceByteValueOf4
    LDX soundEffectDataStructure_Byte1
    LDY soundEffectDataStructure_Byte3
    LDA soundEffectBuffer,X
    CLC
    ADC soundEffectBuffer,Y
    JMP GetNextRecordInSoundEffectLoop

.TrySequenceByteValueOf4
    CMP #&04
    BNE MaybeIsFadeOutLoop
    LDX soundEffectDataStructure_Byte1
    LDY soundEffectDataStructure_Byte3
    LDA soundEffectBuffer,X
    SEC
    SBC soundEffectBuffer,Y
    JMP GetNextRecordInSoundEffectLoop

.MaybeIsFadeOutLoop
    CMP #PLAY_LOOP
    BNE TrySequenceByteValueOf6
    LDX soundEffectDataStructure_Byte1
    LDA soundEffectBuffer,X
    SEC
    SBC soundEffectDataStructure_Byte3

.StorePointersAndReturnIfZero
    STA soundEffectBuffer,X
    BEQ JumpToGetNextRecordInSoundEffect
    LDA soundEffectDataStructure_Byte4
    LDX indexToPrimaryOrSecondarySoundEffectPtr
    STA primarySoundEffectLoPtr,X
    LDA soundEffectDataStructure_Byte5
    STA primarySoundEffectHiPtr,X
    RTS

.JumpToGetNextRecordInSoundEffect
    JMP GetNextRecordInSoundEffect

.TrySequenceByteValueOf6
    CMP #&06
    BNE MaybeSkipToLinkedRecord
    LDX soundEffectDataStructure_Byte1
    LDA soundEffectBuffer,X
    CLC
    ADC soundEffectDataStructure_Byte3
    JMP StorePointersAndReturnIfZero

.MaybeSkipToLinkedRecord
    LDA soundEffectDataStructure_Byte2
    CMP #&80
    BNE MaybePlayStoredSoundEffect
    LDX indexToPrimaryOrSecondarySoundEffectPtr
    LDA soundEffectDataStructure_Byte3
    STA primarySoundEffectLoPtr,X
    LDA soundEffectDataStructure_Byte4
    STA primarySoundEffectHiPtr,X
    RTS

.MaybePlayStoredSoundEffect
    CMP #REPEAT_PREVIOUS
    BNE ReturnFromGetNextRecordInSoundEffect
    LDX indexToPrimaryOrSecondarySoundEffectPtr
    LDA repetitionsForPrimarySoundEffect,X
    BNE SoundEffectPresent
    LDA soundEffectDataStructure_Byte3
    STA repetitionsForPrimarySoundEffect,X
.SoundEffectPresent
    DEC repetitionsForPrimarySoundEffect,X
    BEQ JumpToGetNextRecordInSoundEffect_
    LDA storedPrimarySoundEffectLoPtr,X
    STA currentSoundEffectLoPtr
    LDA storedPrimarySoundEffectHiPtr,X
    STA currentSoundEffectHiPtr
    JMP PlayCurrentSoundEffect
.JumpToGetNextRecordInSoundEffect_
    JMP GetNextRecordInSoundEffect
.ReturnFromGetNextRecordInSoundEffect
    RTS

\ sn_update and the triggers are in sn.asm (bank 4, GAME)

INCLUDE "build/sound_data.asm"
