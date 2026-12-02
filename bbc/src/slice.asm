\ Iridis Alpha for the BBC Master 128
\ Step 3: playable slice - the real planet 1 surface, scrolling by
\ hardware in both bands, under keyboard control, double-buffered in
\ shadow RAM.
\
\ Double-buffering: main RAM and shadow RAM each hold a full screen, and
\ each keeps its own scroll position (wx, up_ofs, lo_ofs). Every frame the
\ hidden buffer is brought up to the game's world position gwx, then shown
\ at the next vsync together with its band start addresses. A band reset
\ (full redraw) therefore happens out of sight. Normally there are none:
\ see the twin rings in split_defs.asm.
\
\ Keys: Z = left, X = right, @ (or : or ,) = up, / = down, RETURN = fire
\ (stop over land and hold fire to land). See gilby.asm.
\
\ Needs PLANET1 (tools/make_planet.py) at &8000 and SPRITES
\ (tools/make_sprites.py) at &9800 in sideways RAM bank 4, and SPRITE2
\ at &8000 in bank 5; !BOOT loads them with *SRLOAD.

OSWRCH  = &FFEE
OSBYTE  = &FFF4
ROMSEL  = &FE30
ROMSEL_COPY = &F4

INCLUDE "bbc/src/split_defs.asm"
INCLUDE "build/sprite_defs.asm"

DATA_BANK = 4
TILES_UP  = &8000       \ 64 tiles x 16 bytes
TILES_LO  = &8400       \ same, flipped vertically
MAP       = &8800       \ 4 layers x &400 char codes (0-63)
PLANET_BYTES = 984 * 2  \ surface length in byte columns




\ zero page
ptr     = &70           \ screen pointer
src     = &72           \ tile pointer
mp      = &74           \ map pointer
wx      = &76           \ 2: world byte column at the upper band's left edge
yc      = &78           \ 2: byte column being drawn
up_ofs  = &7A           \ 2: upper band offset in steps (0..280)
lo_ofs  = &7C           \ 2: lower band offset in steps (0..280)
speed   = &7E           \ signed, 1/16 byte per frame
frac    = &7F           \ signed sub-byte position
rowc    = &80
col     = &81
tmp     = &82           \ 2
decay   = &84
gwx     = &86           \ 2: the game's world position
back    = &88           \ hidden buffer: 0 = main RAM, 1 = shadow RAM
dist    = &89           \ 2: steps the hidden buffer is behind
ptr2    = &8B           \ 2: twin of ptr
twin_hi = &8D           \ page where the current ring's second half starts
sp_lines = &90          \ 2: line_lo + y, for the sprite routines
sp_lineh = &92          \ 2: line_hi + y
sp_x    = &94           \ 2: sprite x byte column * 8
sp_vec  = &96           \ 2: sprite routine address
moved   = &98           \ signed: byte columns the world moved this frame
slot    = &99
ebase   = &9A
tlo     = &9E           \ 2: hidden buffer's line table, low bytes
thi     = &A0           \ 2: and high bytes
eline   = &A2           \ line being erased or saved
trlo    = &A3           \ 2: hidden buffer's reversed line table, low bytes
trhi    = &A5           \ 2: and high bytes
twin_on = &A7           \ bit 7 set: also draw columns into their twin
lo_dorm = &AB           \ bit 7 set: the lower planet is dormant (waves.asm)

ACCCON  = &FE34         \ bit 2 X: CPU sees shadow; bit 0 D: show shadow

ORG &1A00               \ &0E00-&19FF: sprite save areas and line tables
GUARD &3000

INCLUDE "bbc/src/line_tables.asm"

.start
    LDA #22 : JSR OSWRCH
    LDA #2  : JSR OSWRCH
    LDX #0
.vdu
    LDA vdu_init,X
    JSR OSWRCH
    INX
    CPX #vdu_init_end - vdu_init
    BNE vdu

    \ Page in the planet data
    SEI
    LDA #DATA_BANK : STA ROMSEL_COPY : STA ROMSEL
    CLI

    LDA #0 : STA speed : STA frac : STA decay : STA gwx : STA gwx+1
    JSR init_tables
    JSR waves_init

    \ Build both buffers: shadow first (MODE 2 only cleared main RAM)
    LDA #1 : STA back
    JSR select_back
    JSR clear_screen
    JSR init_buffer
    LDA #0 : STA back
    JSR select_back
    JSR init_buffer

    \ Show main RAM, draw into shadow
    JSR set_upper
    JSR set_lower
    LDA #1 : STA back
    JSR select_back
    JSR split_start

.main_loop
    \ Run the game once for every frame since the last pass, so it keeps
    \ the C64's speed when a busy frame takes longer than 20ms to draw
    LDA split_frames : TAX
    SEC : SBC last_frames
    STX last_frames
    BEQ one
    CMP #3 : BCC ticks
    LDA #2                      \ at most one frame of catching up
    BNE ticks
.one
    LDA #1
.ticks
    STA catch_up
    STA pass_ticks
.tick
    JSR move_world
    JSR update_objects
    JSR waves_frame             \ the attack waves (waves.asm, bank 4)
    DEC catch_up
    BNE tick
    JSR map_wave_sprites
    JSR select_tables
    JSR erase_objects           \ before scrolling: Gilby restores band bytes
    JSR sync_back
    JSR wake_lower              \ waves.asm: the lower planet woke up
    JSR update_band_lines
    JSR draw_objects
    LDA #19 : JSR OSBYTE        \ wait for vsync
    JSR flip
    JMP main_loop

INCLUDE "bbc/src/split.asm"
INCLUDE "bbc/src/objects.asm"
INCLUDE "bbc/src/gilby.asm"

\ ---------------------------------------------------------------
\ Double-buffering

\ Point the CPU at the hidden buffer and show the other one
.select_back
{
    SEI
    LDA ACCCON
    AND #&FA
    LDX back
    ORA acccon_bits,X
    STA ACCCON
    CLI
    RTS
.acccon_bits
    EQUB 1, 4       \ back=0: show shadow, CPU main; back=1: show main, CPU shadow
}

\ Called just after vsync: show the buffer just drawn, with its band
\ start addresses, and hide the other one.
.flip
{
    JSR set_upper
    JSR set_lower
    LDA back : EOR #1 : STA back
    JMP select_back
}

\ Zero the hidden buffer's &3000-&7FFF
.clear_screen
{
    LDA #&30 : STA ptr+1
    LDY #0 : STY ptr
    TYA
.lp
    STA (ptr),Y
    INY
    BNE lp
    INC ptr+1
    LDX ptr+1
    CPX #&80
    BNE lp
    RTS
}

\ Draw the whole hidden buffer at world position 0
.init_buffer
{
    JSR draw_static
    JSR plot_stars
    LDA #0 : STA wx : STA wx+1
    JSR full_redraw
    JMP save_state
}

\ Bring the hidden buffer up to gwx: a few column steps normally, a full
\ redraw if it is far behind.
.sync_back
{
    LDX back
    LDA buf_wx_lo,X : STA wx
    LDA buf_wx_hi,X : STA wx+1
    LDA buf_up_lo,X : STA up_ofs
    LDA buf_up_hi,X : STA up_ofs+1
    LDA buf_lo_lo,X : STA lo_ofs
    LDA buf_lo_hi,X : STA lo_ofs+1
    \ dist = (gwx - wx) mod PLANET_BYTES
    SEC
    LDA gwx : SBC wx : STA dist
    LDA gwx+1 : SBC wx+1 : STA dist+1
    BCS pos
    CLC
    LDA dist : ADC #LO(PLANET_BYTES) : STA dist
    LDA dist+1 : ADC #HI(PLANET_BYTES) : STA dist+1
.pos
    LDA dist+1 : BNE not_right
    LDA dist : BEQ done
    CMP #41 : BCS not_right
    JSR cap_steps
.right
    JSR step_right
    DEC dist
    BNE right
    BEQ done
.not_right
    \ behind by PLANET_BYTES - n with n <= 40: step left n times
    SEC
    LDA #LO(PLANET_BYTES) : SBC dist : STA dist
    LDA #HI(PLANET_BYTES) : SBC dist+1
    BNE far
    LDA dist : CMP #41 : BCS far
    JSR cap_steps
.left
    JSR step_left
    DEC dist
    BNE left
    BEQ done
.far
    LDA gwx : STA wx
    LDA gwx+1 : STA wx+1
    JSR full_redraw
.done
}
\ fall through
.save_state
{
    LDX back
    LDA wx : STA buf_wx_lo,X
    LDA wx+1 : STA buf_wx_hi,X
    LDA up_ofs : STA buf_up_lo,X
    LDA up_ofs+1 : STA buf_up_hi,X
    LDA lo_ofs : STA buf_lo_lo,X
    LDA lo_ofs+1 : STA buf_lo_hi,X
    RTS
}

\ At most MAX_STEPS column steps a frame (each is about 1ms): a buffer
\ further behind than that is shown up to a column behind and catches up
\ next time, which it does because the most Gilby can move in two frames
\ is less than MAX_STEPS on average.
\ A pass that ran the game twice (catching up) may take twice as many.
MAX_STEPS = 3
.cap_steps
{
    LDA pass_ticks : LSR A      \ C = 1 for a normal pass
    LDA #MAX_STEPS
    BCS cap
    ASL A
.cap
    CMP dist : BCS ok           \ dist <= cap
    STA dist
.ok
    RTS
}

.buf_wx_lo EQUB 0, 0
.buf_wx_hi EQUB 0, 0
.buf_up_lo EQUB 0, 0
.buf_up_hi EQUB 0, 0
.buf_lo_lo EQUB 0, 0
.buf_lo_hi EQUB 0, 0

\ ---------------------------------------------------------------
\ The game's world position: frac += speed, then gwx moves one byte
\ column per 16 units
.move_world
{
    LDA #0 : STA moved
    CLC
    LDA frac
    ADC speed
    STA frac
.again
    LDA frac
    BMI negative
    CMP #16
    BCC done
    SEC : SBC #16 : STA frac
    INC moved
    INC gwx : BNE nc : INC gwx+1
.nc
    LDA gwx+1 : CMP #HI(PLANET_BYTES) : BNE again
    LDA gwx : CMP #LO(PLANET_BYTES) : BNE again
    LDA #0 : STA gwx : STA gwx+1
    JMP again
.negative
    CMP #LO(-15)
    BCS done                    \ -15..-1: not a full step yet
    CLC : ADC #16 : STA frac
    DEC moved
    LDA gwx : ORA gwx+1 : BNE dec_ok
    LDA #LO(PLANET_BYTES) : STA gwx
    LDA #HI(PLANET_BYTES) : STA gwx+1
.dec_ok
    LDA gwx : BNE nb : DEC gwx+1
.nb
    DEC gwx
    JMP again
.done
    RTS
}

\ ---------------------------------------------------------------
\ Scrolling the hidden buffer (its wx, up_ofs, lo_ofs). Flying right
\ moves the world right: the upper band scrolls left (new column on its
\ right) and the mirrored lower band scrolls right (new column on its
\ left). Both new columns show world column wx + 79.
\
\ Every column is drawn into the band and into its twin 2560 bytes away,
\ so an offset of 320 looks the same as 0 and the bands never redraw.

.step_right
{
    \ wx = wx + 1 (wrap)
    INC wx : BNE nc : INC wx+1
.nc
    LDA wx+1 : CMP #HI(PLANET_BYTES) : BNE w_ok
    LDA wx : CMP #LO(PLANET_BYTES) : BNE w_ok
    LDA #0 : STA wx : STA wx+1
.w_ok
    \ upper band: offset + 1, 320 -> 0
    INC up_ofs : BNE nc2 : INC up_ofs+1
.nc2
    LDA up_ofs+1 : CMP #HI(RING_STEPS) : BNE up_ok
    LDA up_ofs : CMP #LO(RING_STEPS) : BNE up_ok
    LDA #0 : STA up_ofs : STA up_ofs+1
.up_ok
    LDA up_ofs : STA tmp : LDA up_ofs+1 : STA tmp+1
    LDA #79 : JSR need_twin
    LDA #79 : JSR world_col     \ yc = wx + 79
    JSR upper_ptr
    LDA #79 : JSR ptr_add_col
    JSR draw_upper_col
    BIT lo_dorm : BPL lower_on  \ a dormant lower band stays put
    RTS
.lower_on
    \ lower band: offset - 1, 0 -> 320 first
    LDA lo_ofs : ORA lo_ofs+1 : BNE lo_ok
    LDA #LO(RING_STEPS) : STA lo_ofs
    LDA #HI(RING_STEPS) : STA lo_ofs+1
.lo_ok
    LDA lo_ofs : BNE nb : DEC lo_ofs+1
.nb
    DEC lo_ofs
    LDA lo_ofs : STA tmp : LDA lo_ofs+1 : STA tmp+1
    LDA #0 : JSR need_twin
    LDA #79 : JSR world_col
    JSR lower_ptr
    JMP draw_lower_col
}

.step_left
{
    \ wx = wx - 1 (wrap)
    LDA wx : ORA wx+1 : BNE dec_ok
    LDA #LO(PLANET_BYTES) : STA wx
    LDA #HI(PLANET_BYTES) : STA wx+1
.dec_ok
    LDA wx : BNE nb : DEC wx+1
.nb
    DEC wx
    \ upper band: offset - 1, 0 -> 320 first
    LDA up_ofs : ORA up_ofs+1 : BNE up_ok
    LDA #LO(RING_STEPS) : STA up_ofs
    LDA #HI(RING_STEPS) : STA up_ofs+1
.up_ok
    LDA up_ofs : BNE nb2 : DEC up_ofs+1
.nb2
    DEC up_ofs
    LDA up_ofs : STA tmp : LDA up_ofs+1 : STA tmp+1
    LDA #0 : JSR need_twin
    LDA #0 : JSR world_col      \ yc = wx
    JSR upper_ptr
    JSR draw_upper_col
    BIT lo_dorm : BPL lower_on
    RTS
.lower_on
    \ lower band: offset + 1, 320 -> 0
    INC lo_ofs : BNE nc : INC lo_ofs+1
.nc
    LDA lo_ofs+1 : CMP #HI(RING_STEPS) : BNE lo_ok
    LDA lo_ofs : CMP #LO(RING_STEPS) : BNE lo_ok
    LDA #0 : STA lo_ofs : STA lo_ofs+1
.lo_ok
    LDA lo_ofs : STA tmp : LDA lo_ofs+1 : STA tmp+1
    LDA #79 : JSR need_twin
    LDA #0 : JSR world_col
    JSR lower_ptr
    LDA #79 : JSR ptr_add_col
    JMP draw_lower_col
}

\ Tell the split engine where the bands start (call in the vertical blank)
.set_upper
{
    CLC
    LDA up_ofs   : ADC #LO(UPPER_BASE DIV 8) : TAY
    LDA up_ofs+1 : ADC #HI(UPPER_BASE DIV 8)
    SEI
    STA split_upper_hi
    STY split_upper_lo
    CLI
    RTS
}

.set_lower
{
    CLC
    LDA lo_ofs   : ADC #LO(LOWER_BASE DIV 8) : TAY
    LDA lo_ofs+1 : ADC #HI(LOWER_BASE DIV 8)
    SEI
    STA split_lower_hi
    STY split_lower_lo
    CLI
    RTS
}

\ ptr = band start address (CRTC value x 8)
.upper_ptr
{
    LDA up_ofs : STA ptr
    LDA up_ofs+1 : STA ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    CLC
    LDA ptr : ADC #LO(UPPER_BASE) : STA ptr
    LDA ptr+1 : ADC #HI(UPPER_BASE) : STA ptr+1
    RTS
}

.lower_ptr
{
    LDA lo_ofs : STA ptr
    LDA lo_ofs+1 : STA ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    ASL ptr : ROL ptr+1
    CLC
    LDA ptr : ADC #LO(LOWER_BASE) : STA ptr
    LDA ptr+1 : ADC #HI(LOWER_BASE) : STA ptr+1
    RTS
}

\ ptr += A * 8 (A = byte column 0..79)
.ptr_add_col
{
    STA tmp
    LDA #0 : STA tmp+1
    ASL tmp : ROL tmp+1
    ASL tmp : ROL tmp+1
    ASL tmp : ROL tmp+1
    CLC
    LDA ptr : ADC tmp : STA ptr
    LDA ptr+1 : ADC tmp+1 : STA ptr+1
    RTS
}

\ yc = (wx + A) MOD PLANET_BYTES
.world_col
{
    CLC
    ADC wx : STA yc
    LDA wx+1 : ADC #0 : STA yc+1
    LDA yc+1 : CMP #HI(PLANET_BYTES) : BCC ok
    BNE sub
    LDA yc : CMP #LO(PLANET_BYTES) : BCC ok
.sub
    SEC
    LDA yc : SBC #LO(PLANET_BYTES) : STA yc
    LDA yc+1 : SBC #HI(PLANET_BYTES) : STA yc+1
.ok
    RTS
}

\ ptr2 = the twin of ptr: 2560 bytes on, or back if ptr is in the second
\ half of the ring. twin_hi is the page where the second half starts.
.set_twin
{
    LDA ptr : STA ptr2
    LDA ptr+1
    CMP twin_hi
    BCS back_half
    ADC #HI(BAND_BYTES)         \ C = 0
    STA ptr2+1
    RTS
.back_half
    SBC #HI(BAND_BYTES)         \ C = 1
    STA ptr2+1
    RTS
}

.full_redraw
    LDA #&FF : STA twin_on
    LDA #0
    STA up_ofs : STA up_ofs+1 : STA lo_ofs : STA lo_ofs+1
    JSR redraw_upper
    BIT lo_dorm : BPL redraw_lower
    JMP draw_dormant            \ waves.asm

\ Full band redraws (start-up, or after a big jump). These copy whole 16-byte characters
\ where they can, which is about twice as fast as column by column.
.redraw_upper
{
    LDA #0 : STA col
    JSR world_col
    LDA yc : AND #1
    BEQ pairs
    JSR upper_ptr               \ odd start: single right half first
    JSR draw_upper_col
    INC col
.pairs
    LDA col : JSR world_col
    JSR upper_ptr
    LDA col : JSR ptr_add_col
    JSR draw_upper_char
    INC col : INC col
    LDA col : CMP #79
    BCC pairs
    BNE done
    JSR world_col               \ one column left over (A = 79)
    JSR upper_ptr
    LDA #79 : JSR ptr_add_col
    JMP draw_upper_col
.done
    RTS
}

\ Lower column j shows world column wx+79-j. A character fills screen
\ columns j, j+1 when wx+79-j is odd.
.redraw_lower
{
    LDA #0 : STA col
    LDA #79 : JSR world_col
    LDA yc : AND #1
    BNE pairs
    JSR lower_ptr               \ even: single column first
    JSR draw_lower_col
    INC col
.pairs
    LDA #79 : SEC : SBC col
    JSR world_col               \ odd: char yc DIV 2 covers j, j+1
    JSR lower_ptr
    LDA col : JSR ptr_add_col
    JSR draw_lower_char
    INC col : INC col
    LDA col : CMP #79
    BCC pairs
    BNE done
    LDA #0 : JSR world_col
    JSR lower_ptr
    LDA #79 : JSR ptr_add_col
    JMP draw_lower_col
.done
    RTS
}

\ Copy a 16-byte character from src to ptr and its twin, then down a row
MACRO COPY16
    JSR set_twin
    LDY #0
    FOR l, 0, 15
        LDA (src),Y
        STA (ptr),Y
        STA (ptr2),Y
        INY
    NEXT
    CLC
    LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
ENDMACRO

\ Copy one 8-byte half-tile the same way. Only columns 0-79 of the ring
\ (and their twins at 320-399) are ever on screen twice, so other columns
\ skip the twin (twin_on bit 7 clear).
MACRO COPY8
    BIT twin_on
    BPL single
    JSR set_twin
    FOR l, 0, 7
        LDY #l
        LDA (src),Y
        STA (ptr),Y
        STA (ptr2),Y
    NEXT
    JMP next_row
.single
    FOR l, 0, 7
        LDY #l
        LDA (src),Y
        STA (ptr),Y
    NEXT
.next_row
    CLC
    LDA ptr : ADC #LO(ROW_BYTES) : STA ptr
    LDA ptr+1 : ADC #HI(ROW_BYTES) : STA ptr+1
ENDMACRO

\ twin_on = &FF if ring column A + (tmp) (offset 0-319, A 0 or 79) is
\ below 80 or at 320 or more, else 0
.need_twin
{
    CLC
    ADC tmp : STA tmp
    LDA tmp+1 : ADC #0 : STA tmp+1
    BNE high                    \ 256 or more
    LDA tmp : CMP #80 : BCC yes
.no
    LDA #0 : STA twin_on
    RTS
.high
    LDA tmp : CMP #LO(320) : BCC no
.yes
    LDA #&FF : STA twin_on
    RTS
}

\ src = tile base + A * 16
MACRO TILE_SRC base
    STA tmp
    LSR A : LSR A : LSR A : LSR A
    CLC : ADC #HI(base)
    STA src+1
    LDA tmp
    ASL A : ASL A : ASL A : ASL A
    STA src
ENDMACRO

\ mp = map entry for char yc DIV 2 in layer 0
.map_ptr
{
    LDA yc+1 : LSR A : STA mp+1
    LDA yc : ROR A : STA mp
    LDA mp+1 : CLC : ADC #HI(MAP) : STA mp+1
    RTS
}

\ Upper band character: rows 0-3 = layers 0-3
.draw_upper_char
{
    LDA #HI(UPPER_TWIN) : STA twin_hi
    JSR map_ptr
    LDX #4
.lp
    LDY #0
    LDA (mp),Y
    TILE_SRC TILES_UP
    COPY16
    LDA mp+1 : CLC : ADC #4 : STA mp+1
    DEX
    BEQ done
    JMP lp
.done
    RTS
}

\ Lower band character: rows 0-3 = layers 3-0, flipped tiles
.draw_lower_char
{
    LDA #HI(LOWER_TWIN) : STA twin_hi
    JSR map_ptr
    LDA mp+1 : CLC : ADC #12 : STA mp+1
    LDX #4
.lp
    LDY #0
    LDA (mp),Y
    TILE_SRC TILES_LO
    COPY16
    LDA mp+1 : SEC : SBC #4 : STA mp+1
    DEX
    BEQ done
    JMP lp
.done
    RTS
}

\ Upper band column: rows 0-3 = layers 0-3, normal tiles, half = yc AND 1
.draw_upper_col
{
    LDA #HI(UPPER_TWIN) : STA twin_hi
    JSR map_ptr
    LDX #4
.lp
    LDY #0
    LDA (mp),Y                  \ char 0..63
    TILE_SRC TILES_UP
    LDA yc : AND #1
    BEQ left_half
    LDA src : ORA #8 : STA src
.left_half
    COPY8
    LDA mp+1 : CLC : ADC #4 : STA mp+1
    DEX
    BEQ done
    JMP lp
.done
    RTS
}

\ Lower band column: rows 0-3 = layers 3-0, flipped tiles, and the half
\ is swapped because the columns run right to left.
.draw_lower_col
{
    LDA #HI(LOWER_TWIN) : STA twin_hi
    JSR map_ptr
    LDA mp+1 : CLC : ADC #12 : STA mp+1
    LDX #4
.lp
    LDY #0
    LDA (mp),Y
    TILE_SRC TILES_LO
    LDA yc : AND #1
    BNE left_half
    LDA src : ORA #8 : STA src
.left_half
    COPY8
    LDA mp+1 : SEC : SBC #4 : STA mp+1
    DEX
    BEQ done
    JMP lp
.done
    RTS
}

\ ---------------------------------------------------------------
\ Static parts: placeholder panel stripes

.draw_static
{
    \ placeholder panel: the last two rows of BOTTOM (rows 22-23)
    LDA #LO(BOTTOM_ADDR + 6 * ROW_BYTES) : STA ptr
    LDA #HI(BOTTOM_ADDR + 6 * ROW_BYTES) : STA ptr+1
    LDA #2 : STA rowc
.prow
    LDA #80 : STA col
.pcell
    LDX rowc
    LDA panel_colours-1,X
    LDY #7
.pbyte
    STA (ptr),Y
    DEY
    BNE pbyte                   \ line 0 left black: the MODE 1 switch
                                \ can land a line late
    CLC
    LDA ptr : ADC #8 : STA ptr
    BCC nc2
    INC ptr+1
.nc2
    DEC col
    BNE pcell
    DEC rowc
    BNE prow
    RTS
}

.last_frames EQUB 0
.catch_up EQUB 0
.pass_ticks EQUB 1

.panel_colours                  \ MODE 1 (split.asm): white, red
    EQUB &FF, &0F

\ Cursor off; planet 1 palette: C64 brown -> red, light blue -> blue,
\ light green char colour (green in multicolour mode) -> green.
\ Sprites: 4 = red ($D025), 5 = white ($D026), 6 = Gilby (yellow for
\ now), 7 = saucers (cyan for now).
.vdu_init
    EQUB 23,1,0,0,0,0,0,0,0,0
    EQUB 19,1,1,0,0,0
    EQUB 19,2,4,0,0,0
    EQUB 19,3,2,0,0,0
    EQUB 19,4,1,0,0,0
    EQUB 19,5,7,0,0,0
    EQUB 19,6,3,0,0,0
    EQUB 19,7,6,0,0,0
    FOR p, 0, 7                 \ 8-15: steady colours 0-7 for the attack
        EQUB 19, 8 + p, p, 0, 0, 0  \ ships (see tools/make_sprites.py)
    NEXT
.vdu_init_end

.end
SAVE "SLICE", &1A00, end, start
