\ Iridis Alpha for the BBC Master 128
\ Step 1: build pipeline test screen.
\
\ Assemble with BeebAsm (see Makefile). Produces a bootable .ssd:
\ SHIFT+BREAK in BeebEm (Master 128 model) runs it.

OSWRCH  = &FFEE
OSNEWL  = &FFE7
OSBYTE  = &FFF4
OSRDCH  = &FFE0

END_OF_TEXT = &FF   \ strings can't end in 0: VDU parameters like 31,0,9 contain zeros

ZP_PTR    = &70     \ 2 bytes: screen write pointer
ZP_ROWS   = &72     \ character rows left to fill
ZP_COL    = &73     \ current character column

SCREEN    = &3000   \ MODE 2 screen start
ROW_BYTES = 640     \ 80 columns x 8 bytes per character row

ORG &1900
GUARD &3000         \ code must stay below MODE 2 screen memory

.start
{
    \ Which OS are we on? OSBYTE 0 with X<>0 returns the OS version in X.
    \ 3 = Master 128 (MOS 3.20/3.50).
    LDA #0
    LDX #1
    JSR OSBYTE
    STX os_version

    \ MODE 2: 160x256, 16 colours (the obvious candidate for a C64 port)
    LDA #22 : JSR OSWRCH
    LDA #2  : JSR OSWRCH

    \ Cursor off: VDU 23,1,0;0;0;0;
    LDX #0
.cursor_loop
    LDA vdu_cursor_off,X
    JSR OSWRCH
    INX
    CPX #10
    BNE cursor_loop

    \ Print the title text
    LDX #0
.text_loop
    LDA title_text,X
    CMP #END_OF_TEXT
    BEQ text_done
    JSR OSWRCH
    INX
    BNE text_loop
.text_done

    \ Report the machine
    LDA os_version
    CMP #3
    BCC not_master
    LDX #0
.ok_loop
    LDA master_text,X
    CMP #END_OF_TEXT
    BEQ machine_done
    JSR OSWRCH
    INX
    BNE ok_loop
.not_master
    LDX #0
.warn_loop
    LDA warn_text,X
    CMP #END_OF_TEXT
    BEQ machine_done
    JSR OSWRCH
    INX
    BNE warn_loop
.machine_done

    \ Fill the bottom half of the screen with 8 colour bars by writing
    \ straight to screen memory, to prove direct screen writes work.
    LDA #LO(SCREEN + 16 * ROW_BYTES)
    STA ZP_PTR
    LDA #HI(SCREEN + 16 * ROW_BYTES)
    STA ZP_PTR+1
    LDA #16
    STA ZP_ROWS
.row_loop
    LDA #0
    STA ZP_COL
.col_loop
    LDX ZP_COL
    LDA bar_for_column,X
    TAX
    LDA colour_byte,X
    LDY #7
.byte_loop
    STA (ZP_PTR),Y
    DEY
    BPL byte_loop
    \ advance pointer one character cell (8 bytes)
    CLC
    LDA ZP_PTR
    ADC #8
    STA ZP_PTR
    BCC no_carry
    INC ZP_PTR+1
.no_carry
    INC ZP_COL
    LDA ZP_COL
    CMP #80
    BNE col_loop
    DEC ZP_ROWS
    BNE row_loop

    \ Wait for a key, then back to MODE 7 and return to the OS
    JSR OSRDCH
    LDA #22 : JSR OSWRCH
    LDA #7  : JSR OSWRCH
    RTS
}

.os_version     EQUB 0

.vdu_cursor_off EQUB 23,1,0,0,0,0,0,0,0,0

\ VDU 31,x,y moves the cursor; VDU 17,c sets text colour
.title_text
    EQUB 31,4,2,  17,3 : EQUS "IRIDIS ALPHA"
    EQUB 31,1,4,  17,6 : EQUS "BBC Master port"
    EQUB 31,2,6,  17,7 : EQUS "Build test #2"
    EQUB 31,0,9
    EQUB END_OF_TEXT

.master_text
    EQUB 17,2 : EQUS "Master 128: OK" : EQUB END_OF_TEXT

.warn_text
    EQUB 17,1 : EQUS "Not a Master!" : EQUB 13,10
    EQUS "Needs MOS 3.x" : EQUB END_OF_TEXT

\ MODE 2 byte with both pixels in colour c.
\ Left pixel bits 7,5,3,1; right pixel bits 6,4,2,0.
.colour_byte
FOR c, 0, 7
    left = (c AND 8) * 16 + (c AND 4) * 8 + (c AND 2) * 4 + (c AND 1) * 2
    EQUB left + left DIV 2
NEXT

\ 80 character columns -> 8 bars of 10 columns each
.bar_for_column
FOR col, 0, 79
    EQUB col DIV 10
NEXT

.end

SAVE "IRIDIS", start, end
PUTTEXT "bbc/boot.txt", "!BOOT", 0
