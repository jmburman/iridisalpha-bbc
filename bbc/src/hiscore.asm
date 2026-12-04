\ The high score screen: the table, and a name for a new entry. An overlay
\ in main RAM at &0400 (HISCORE), loaded by hs_load (hs_data.asm) and called
\ at HS_OVER (after a game) or HS_SHOW (just the table). The table itself is
\ in bank 4 (hs_table). The C64 picks letters with the joystick; here you
\ type them (C64 lines 9120-9490).

CLEAR &0400, &0800
ORG HS_OVER
GUARD &07F4

.hs_over JMP over
.hs_show JMP show

.show
{
    LDA #&FF : STA hs_hot
    JSR draw_all
    JMP wait
}

.over
{
    LDA #&FF : STA hs_hot
    JSR find_slot
    LDA hs_pos : CMP #20 : BCC new
    JSR draw_all                \ not good enough
    JMP wait
.new
    JSR insert
    LDA hs_pos : STA hs_hot     \ the new entry is drawn in red
    JSR draw_all
    LDX #18 : LDY #3 : JSR txt_pos
    LDA #LO(hs_l2) : LDX #HI(hs_l2) : LDY #hs_l2_end - hs_l2 : JSR txt_white
    LDA #0 : STA hs_n
.key
    JSR show_name
    JSR getkey
    CMP #13 : BEQ done
    CMP #27 : BEQ done
    CMP #127 : BNE notdel
    LDX hs_n : BEQ key
    DEX : STX hs_n
    LDA #&20 : STA hs_name,X
    JMP key
.notdel
    CMP #&61 : BCC nolc
    CMP #&7B : BCS nolc
    AND #&DF
.nolc
    CMP #&20 : BCC key
    CMP #&5F : BCS key
    LDX hs_n : CPX #4 : BCS key
    STA hs_name,X
    INC hs_n
    JMP key
.done
    LDX hs_pos                  \ the name goes into the table
    LDA addr_lo,X : CLC : ADC #7 : STA nm + 1
    LDA addr_hi,X : ADC #0 : STA nm + 2
    LDY #3
.lp2
    LDA hs_name,Y
.nm STA &FFFF,Y
    DEY : BPL lp2
    LDA #&FF : STA hs_hot
    JSR draw_all
    JMP wait
}

\ Wait for a key, or about 15 seconds
.wait
{
    JSR released
    LDA #LO(30000) : STA hs_t : LDA #HI(30000) : STA hs_t + 1
.lp
    JSR scan : BNE out
    LDA hs_t : BNE d1 : DEC hs_t + 1
.d1 DEC hs_t
    LDA hs_t : ORA hs_t + 1 : BNE lp
.out
    RTS
}

\ The keyboard is read straight from the matrix, never through the MOS
\ buffer (that did not work from here in BeebEm). Letters, space, RETURN,
\ DELETE and ESCAPE only. Returns the ASCII code in A, or 0 for no key.
.scan
{
    SEI
    LDA #3 : STA SYSVIA_ORB         \ keyboard auto-scan off
    LDA #&7F : STA SYSVIA_DDRA
    LDY #nkeys - 1
.l
    LDA keycodes,Y : EOR #&FF : STA SYSVIA_ORA_NH
    LDA SYSVIA_ORA_NH : BMI hit
    DEY : BPL l
    LDA #0 : BEQ out
.hit
    LDA keyascii,Y
.out
    LDX #&0B : STX SYSVIA_ORB       \ auto-scan back on
    CLI
    CMP #0
    RTS
}

.released
    JSR scan : BNE released
    RTS

\ Wait for a fresh key press
.getkey
    JSR released
.pr JSR scan : BEQ pr
    RTS

.keycodes
    EQUB &BE,&9B,&AD,&CD,&DD,&BC,&AC,&AB,&DA,&BA,&B9,&A9,&9A
    EQUB &AA,&C9,&C8,&EF,&CC,&AE,&DC,&CA,&9C,&DE,&BD,&BB,&9E
    EQUB &9D,&B6,&A6,&8F
.keyascii
    EQUS "ABCDEFGHIJKLM"
    EQUS "NOPQRSTUVWXYZ"
    EQUB 32,13,127,27
nkeys = P% - keyascii

\ hs_pos = the first entry the score beats, or 20 (ties go below)
.find_slot
{
    LDX #0
.next
    LDA addr_lo,X : STA cmp + 1
    LDA addr_hi,X : STA cmp + 2
    LDY #0
.dig
.cmp
    LDA &FFFF,Y
    CMP txtFinalScoreValue + 2,Y
    BNE diff
    INY : CPY #7 : BNE dig
    BEQ cont
.diff
    BCS cont
    STX hs_pos
    RTS
.cont
    INX : CPX #20 : BNE next
    STX hs_pos
    RTS
}

\ Make room at hs_pos and put the score there with a blank name
.insert
{
    LDX #18
.sh
    CPX hs_pos : BCC put
    LDA addr_lo,X : STA from + 1
    LDA addr_hi,X : STA from + 2
    LDA addr_lo + 1,X : STA to + 1
    LDA addr_hi + 1,X : STA to + 2
    LDY #10
.cp
.from LDA &FFFF,Y
.to   STA &FFFF,Y
    DEY : BPL cp
    DEX : BPL sh
.put
    LDX hs_pos
    LDA addr_lo,X : STA dst + 1 : STA bk + 1
    LDA addr_hi,X : STA dst + 2 : STA bk + 2
    LDY #6
.sc
    LDA txtFinalScoreValue + 2,Y
.dst STA &FFFF,Y
    DEY : BPL sc
    LDA bk + 1 : CLC : ADC #7 : STA bk + 1
    LDA bk + 2 : ADC #0 : STA bk + 2
    LDY #3
    LDA #&20
.bk STA &FFFF,Y
    STA hs_name,Y
    DEY : BPL bk
    RTS
}

\ row and col for entry A (two columns of ten)
.entry_pos
{
    LDX #0
    CMP #10 : BCC l
    SBC #10 : LDX #20
.l
    CLC : ADC #4 : STA hs_row
    TXA : CLC : ADC #1 : STA hs_col
    RTS
}

.draw_entry
{
    STA hs_e
    JSR entry_pos
    LDX hs_e : LDA hs_e : AND #1 : TAY : LDA hs_cols,Y
    CPX hs_hot : BNE c
    LDA #&FF                    \ the new entry stands out in white
.c  STA pmask
    LDX hs_row : LDY hs_col : JSR txt_pos
    LDX hs_e : LDA addr_hi,X : PHA : LDA addr_lo,X : TAX : PLA
    \ txt_str wants A = low, X = high
    STA hs_t : TXA : LDX hs_t
    LDY #7 : JSR txt_str
    LDX hs_row : LDA hs_col : CLC : ADC #10 : TAY : JSR txt_pos
    LDX hs_e : LDA addr_lo,X : CLC : ADC #7 : PHA
    LDA addr_hi,X : ADC #0 : TAX : PLA
    LDY #4 : JMP txt_str
}

\ the name being typed, over the new entry's blank name
.show_name
{
    LDA #&0F : STA pmask
    LDA hs_pos : JSR entry_pos
    LDX hs_row : LDA hs_col : CLC : ADC #10 : TAY : JSR txt_pos
    LDA #LO(hs_name) : LDX #HI(hs_name) : LDY #4 : JMP txt_str
}

.hs_cols EQUB &F0, &0F        \ yellow, red (logical 2, 1)
.hs_pal  EQUB 19, 1, 1, 0, 0, 0, 19, 2, 3, 0, 0, 0, 19, 3, 7, 0, 0, 0
.draw_all
{
    LDX #0
.pl LDA hs_pal,X : JSR OSWRCH
    INX : CPX #18 : BNE pl
    LDA #12 : JSR OSWRCH
    LDX #1 : LDY #0 : JSR txt_pos
    LDA #LO(hs_l1) : LDX #HI(hs_l1) : LDY #40 : JSR txt_white
    LDA #0 : STA hs_i
.ent
    LDA hs_i : JSR draw_entry
    INC hs_i : LDA hs_i : CMP #20 : BNE ent
    LDX #15 : LDY #0 : JSR txt_pos
    LDA #LO(hs_l4) : LDX #HI(hs_l4) : LDY #hs_l4_end - hs_l4 : JSR txt_white
    LDA #LO(txtFinalScoreValue + 2) : LDX #HI(txtFinalScoreValue + 2)
    LDY #7 : JMP txt_str
}

.addr_lo FOR n, 0, 19 : EQUB LO(hs_table + 11 * n) : NEXT
.addr_hi FOR n, 0, 19 : EQUB HI(hs_table + 11 * n) : NEXT
.hs_pos  EQUB 0
.hs_hot  EQUB &FF
.hs_n    EQUB 0
.hs_e    EQUB 0
.hs_i    EQUB 0
.hs_t    EQUW 0
.hs_row  EQUB 0
.hs_col  EQUB 0
.hs_name EQUS "    "
.hs_l1   EQUS "YAK'S GREAT GILBIES OF OUR TIME..... % %"
.hs_l2   EQUS "TYPE YOUR NAME, THEN PRESS RETURN"
.hs_l2_end
.hs_l4   EQUS "THE SCORE FOR THE LAST BLAST WAS "
.hs_l4_end
.hs_end
ASSERT hs_end <= &07F4
SAVE "HISCORE", HS_OVER, hs_end
