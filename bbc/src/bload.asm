\ BLOAD: the boot's file loader (run by !BOOT after the loading screen).
\
\ *SRLOAD ... Q took about 45 s for the boot's seven files in jsbeeb. This
\ *LOADs each file to &3000 and copies it into its sideways RAM bank. The
\ loading screen is first copied to shadow RAM and shown from there, so the
\ files can pass through main RAM's screen area unseen.
\
\ Lives in pages &09-&0B (RS423 and cassette buffers, unused); &0C00 is the
\ page buffer for the shadow copy.
ORG &0900
GUARD &0C00
.bl_start
{
OSFILE = &FFDD
ACCCON = &FE34
ROMSEL = &FE30
ROMSHAD = &F4
BUF = &0C00
ent = &70                       \ 2: the table entry being read

    \ the loading screen: main RAM -> shadow RAM, a page at a time
    LDX #&30
.b_page
    STX b_rd + 2 : STX b_wr + 2
    LDA ACCCON : AND #&FB : STA ACCCON          \ CPU sees main RAM
    LDY #0
.b_rd LDA &3000,Y : STA BUF,Y : INY : BNE b_rd
    LDA ACCCON : ORA #4 : STA ACCCON            \ CPU sees shadow RAM
.b_cp LDA BUF,Y
.b_wr STA &3000,Y : INY : BNE b_cp
    INX : CPX #&80 : BNE b_page
    LDA ACCCON : AND #&FB : ORA #1 : STA ACCCON \ show shadow, CPU on main RAM
    LDA ROMSHAD : STA b_home
    \ the files
    LDA #LO(bl_tab) : STA ent : LDA #HI(bl_tab) : STA ent + 1
.b_next
    JSR b_get : BNE b_more : RTS
.b_more STA b_bank
    JSR b_get : STA b_dest
    JSR b_get : STA b_dest + 1
    LDA ent : STA b_blk : LDA ent + 1 : STA b_blk + 1                \ the name
.b_skip JSR b_get : CMP #13 : BNE b_skip
    LDA #5 : LDX #LO(b_blk) : LDY #HI(b_blk) : JSR OSFILE          \ its length
    LDA b_blk + 10 : STA b_lo : LDA b_blk + 11 : STA b_hi
    LDA #0 : STA b_blk + 2 : STA b_blk + 6
    LDA #&30 : STA b_blk + 3 : STA b_src + 2
    LDA #&FF : STA b_blk + 4 : STA b_blk + 5
    LDA #&FF : LDX #LO(b_blk) : LDY #HI(b_blk) : JSR OSFILE        \ *LOAD it to &3000
    LDA b_dest : STA b_dst + 1 : LDA b_dest + 1 : STA b_dst + 2
    LDA b_bank : STA ROMSHAD : STA ROMSEL
    \ exactly the file's length: whole pages would run past its end, and
    \ GAME's last page would overwrite the start of SPRITES
    LDX b_hi
    LDY #0
.b_cpy
    CPX #0 : BNE b_src
    CPY b_lo : BEQ b_done
.b_src LDA &3000,Y
.b_dst STA &8000,Y
    INY : BNE b_cpy
    INC b_src + 2 : INC b_dst + 2
    DEX : JMP b_cpy
.b_done
    LDA b_home : STA ROMSHAD : STA ROMSEL
    JMP b_next
.b_get
{
    LDY #0 : LDA (ent),Y
    INC ent : BNE b_nc : INC ent + 1
.b_nc CMP #0
    RTS
}
.b_home EQUB 0
.b_bank EQUB 0
.b_dest EQUW 0
.b_lo EQUB 0
.b_hi EQUB 0
.b_blk SKIP 18
}
INCLUDE "build/bload_tab.asm"
.bl_end
SAVE "BLOAD", bl_start, bl_end, bl_start
