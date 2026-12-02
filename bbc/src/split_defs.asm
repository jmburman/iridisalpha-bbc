\ Split-screen engine constants: five CRTC sections, each with its own start address.
\ Include inside a program's scope. Proven by scroll.asm (see
\ docs/feasibility-notes.md for the timing rules).
\
\   section  rows (char)  what                 scrolls
\   TOP      0-5   (6)    sky                  no
\   UPPER    6-9   (4)    upper planet         yes
\   MID      10-11 (2)    gap: blank           no
\                         (R6 = 1: row 0 shows
\                         BLANK_ADDR, row 1 is
\                         off)
\   LOWER    12-15 (4)    lower planet         yes
\   BOTTOM   16-38 (23)   rows 16-24 shown     no
\                         (lower sky 16-20,
\                         panel 21-24), then
\                         blank + vsync
\
\ Each band is a ring of 640 byte columns (two band-lengths, 5120 bytes):
\ every column is drawn twice, 2560 bytes apart, so when the scroll offset
\ reaches 320 it can jump back to 0 with nothing to redraw. The gap
\ between the planets is blank on the C64, so MID shows nothing and needs
\ no memory; that leaves room for all 25 of the C64's rows.
\
\ The program sets split_upper / split_lower (CRTC start address / 8)
\ through set_split_upper / set_split_lower.

CRTC_REG   = &FE00
CRTC_DATA  = &FE01
SYSVIA_IFR = &FE4D
SYSVIA_IER = &FE4E
UVIA_T1CL  = &FE64
UVIA_T1CH  = &FE65
UVIA_T1LL  = &FE66
UVIA_T1LH  = &FE67
UVIA_T2CL  = &FE68
UVIA_T2CH  = &FE69
UVIA_ACR   = &FE6B
ULA_CTRL   = &FE20
ULA_PAL    = &FE21
ULA_MODE1  = &D8
ULA_MODE2  = &F4
UVIA_IFR   = &FE6D
UVIA_IER   = &FE6E
IRQ1V      = &0204
IRQ_A      = &FC        \ MOS saves A here on IRQ entry

ROW_BYTES = 640
ROW_US    = 512         \ 8 scanlines x 64us

TOP_ADDR    = &3000                     \ 6 rows
BOTTOM_ADDR = TOP_ADDR + 6 * ROW_BYTES  \ &3F00
BOTTOM_ROWS = 9                         \ rows of BOTTOM shown
PANEL_ADDR  = BOTTOM_ADDR + 5 * ROW_BYTES   \ rows 21-24: the control panel
BAND_BYTES  = 4 * ROW_BYTES             \ 2560
RING_STEPS  = BAND_BYTES DIV 8          \ 320 scroll steps round a ring
BLANK_ADDR  = BOTTOM_ADDR + BOTTOM_ROWS * ROW_BYTES   \ &5580: a row kept zero
UPPER_BASE  = &5800
ASSERT BLANK_ADDR + ROW_BYTES <= UPPER_BASE
UPPER_TWIN  = UPPER_BASE + BAND_BYTES                 \ &6200
LOWER_BASE  = UPPER_TWIN + BAND_BYTES                 \ &6C00
LOWER_TWIN  = LOWER_BASE + BAND_BYTES                 \ &7600, ends at &8000

LEAD = 64
T_TOP    = (8 + 0) * ROW_US + LEAD
T_UPPER  = (8 + 6) * ROW_US + LEAD
T_MID    = (8 + 10) * ROW_US + LEAD
T_LOWER  = (8 + 12) * ROW_US + LEAD
T_BOTTOM = (8 + 16) * ROW_US + LEAD
FRAME_US = 312 * 64
D_TOP_UPPER    = T_UPPER - T_TOP
D_UPPER_MID    = T_MID - T_UPPER
D_MID_LOWER    = T_LOWER - T_MID
D_LOWER_BOTTOM = T_BOTTOM - T_LOWER
D_BOTTOM_TOP   = FRAME_US - (T_BOTTOM - T_TOP)

