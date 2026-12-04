\ The SN76489 side of the sound (sound.asm has the C64's player).
\ Included by panel.asm, in bank 4.


SND_ORB = &FE40         \ System VIA port B: bit 0 of the latch is the
SND_DDRA = &FE43        \ sound chip's write enable
SND_ORA = &FE4F

\ Write A to the sound chip
.sn_write
{
    PHP
    SEI
    LDY #&FF : STY SND_DDRA
    STA SND_ORA
    LDA #0 : STA SND_ORB
    NOP : NOP : NOP : NOP : NOP : NOP : NOP : NOP   \ 8us for the chip
    LDA #8 : STA SND_ORB
    PLP
    RTS
}

\ Once a frame (and once a frame on the screens between lives)
.sn_update
{
    LDA #&FF : STA noise_att    \ no voice uses noise yet
    LDX #0                      \ voice
.voice
    LDA voice_reg,X : STA sreg
    TAY
    \ attenuation: 15 (off) unless the gate is on with a waveform
    LDA #15 : STA att
    LDA soundEffectBuffer + 4,Y
    LSR A : BCC gate_off
    AND #&78 : BEQ gate_off     \ (shifted: bits 7-4 are now 6-3)
    LDA soundEffectBuffer + VOLUME
    AND #15 : EOR #15 : STA att
.gate_off
    \ pitch, worked out again only when the high byte changes
    LDA soundEffectBuffer + 1,Y
    CMP last_hi,X : BEQ same
    STA last_hi,X
    JSR period
    LDA plo : STA per_lo,X
    LDA phi : STA per_hi,X
.same
    \ a noise voice: silent tone, its volume on the noise channel
    LDY sreg
    LDA soundEffectBuffer + 4,Y
    BPL tone
    LDA att : ORA mutes + 1 : STA noise_att
    LDA soundEffectBuffer + 1,Y
    LDY #0                      \ NN: 0 for a high pitch, then 1, 2
    CMP #&60 : BCS rate
    INY
    CMP #&20 : BCS rate
    INY
.rate
    STY noise_rate
    LDA #15 : STA att
.tone
    \ SN tone channel (2 - voice: voice 1 on channel 2, as BBC sound
    \ channel 3; it doesn't matter which)
    TXA : ASL A : ASL A : ASL A : ASL A : ASL A : STA chan
    LDA per_lo,X : AND #15 : ORA chan : ORA #&80
    JSR sn_write
    LDA per_hi,X : JSR sn_write
    LDA att : ORA mutes + 1 : ORA chan : ORA #&90   \ (mutes + 1: S key)
    JSR sn_write
    INX
    CPX #3
    BEQ voices_done
    JMP voice
.voices_done
    \ noise channel
    LDA noise_att : BMI quiet
    LDA noise_rate : ORA #&E4   \ white noise
    JSR sn_write
    LDA noise_att : ORA #&F0
    JMP sn_write
.quiet
    LDA #&FF
    JMP sn_write

\ plo/phi (as the two bytes the chip wants) = 8316 / A, the SN76489
\ period for a SID frequency of A x 256 (SID: 0.0587 Hz a step; SN:
\ 4 MHz / 32 / period)
.period
    CMP #9 : BCS divide
    LDA #&0F : STA plo          \ too low: the longest period, 1023
    LDA #&3F : STA phi
    RTS
.divide
    STA dv
    LDA #LO(8316) : STA plo
    LDA #HI(8316) : STA phi
    LDA #0
    LDY #16
.dl
    ASL plo : ROL phi : ROL A
    BCS sub
    CMP dv : BCC skip
.sub
    SBC dv
    INC plo
.skip
    DEY
    BNE dl
    \ 10 bits: low 4 in plo, high 6 in phi
    LDA plo : STA dv
    LSR phi : ROR A : LSR phi : ROR A : LSR phi : ROR A : LSR phi : ROR A
    STA phi
    LDA dv : AND #15 : STA plo
    RTS
.voice_reg EQUB 0, 7, 14
}
.sreg EQUB 0
.att EQUB 0
.chan EQUB 0
.dv EQUB 0
.plo EQUB 0
.phi EQUB 0
.noise_att EQUB 0
.noise_rate EQUB 0
.last_hi EQUB 0, 0, 0
.per_lo EQUB 15, 15, 15
.per_hi EQUB 63, 63, 63

\ 15 silences: music (M key), sound effects (S key); toggled in titlex.asm and hazel.asm
.mutes EQUB 0, 0

\ All quiet: every gate off, and the player on its idle record
.sound_reset
{
    LDA #&80
    STA soundEffectBuffer + VOICE1_CTRL
    STA soundEffectBuffer + VOICE2_CTRL
    STA soundEffectBuffer + VOICE3_CTRL
    LDA #LO(setVolumeToMax)
    STA primarySoundEffectLoPtr : STA secondarySoundEffectLoPtr
    LDA #HI(setVolumeToMax)
    STA primarySoundEffectHiPtr : STA secondarySoundEffectHiPtr
    LDA #0
    STA repetitionsForPrimarySoundEffect
    STA repetitionsForSecondarySoundEffect
    JMP sn_update
}

\ Gilby dies (GilbyDied)
.snd_died
    LDA #LO(gilbyDiedSoundEffect) : STA secondarySoundEffectLoPtr
    LDA #HI(gilbyDiedSoundEffect) : STA secondarySoundEffectHiPtr
    JMP ResetRepetitionForSecondarySoundEffect

\ The level restarts (SetUpLevelRestart)
.snd_restart
    LDA #LO(levelRestartSoundEffect1) : STA primarySoundEffectLoPtr
    LDA #HI(levelRestartSoundEffect1) : STA primarySoundEffectHiPtr
    LDA #LO(levelRestartSoundEffect2) : STA secondarySoundEffectLoPtr
    LDA #HI(levelRestartSoundEffect2) : STA secondarySoundEffectHiPtr
    JSR ResetRepetitionForPrimarySoundEffect
    JMP ResetRepetitionForSecondarySoundEffect

