\ Split-screen engine constants: five CRTC sections, each with its own start address.
\ Include inside a program's scope. Proven by scroll.asm (see
\ docs/feasibility-notes.md for the timing rules).
\
\   section  rows (char)  what                 scrolls
\   TOP      0-5   (6)    sky                  no
\   UPPER    6-9   (4)    upper planet         yes
\   MID      10-11 (2)    gap                  no
\   LOWER    12-15 (4)    lower planet         yes
\   BOTTOM   16-38 (23)   panel rows 16-24,    no
\                         then blank + vsync
\
\ The program sets split_upper / split_lower (CRTC start address / 8)
\ through set_split_upper / set_split_lower.

CRTC_REG   = &FE00
CRTC_DATA  = &FE01
SYSVIA_IFR = &FE4D
UVIA_T1CL  = &FE64
UVIA_T1CH  = &FE65
UVIA_T1LL  = &FE66
UVIA_T1LH  = &FE67
UVIA_ACR   = &FE6B
UVIA_IFR   = &FE6D
UVIA_IER   = &FE6E
IRQ1V      = &0204
IRQ_A      = &FC        \ MOS saves A here on IRQ entry

ROW_BYTES = 640
ROW_US    = 512         \ 8 scanlines x 64us

TOP_ADDR    = &3000                     \ 6 rows
MID_ADDR    = TOP_ADDR + 6 * ROW_BYTES  \ 2 rows (&3F00)
BOTTOM_ADDR = MID_ADDR + 2 * ROW_BYTES  \ 9 rows (&4400)
BAND_BYTES  = 4 * ROW_BYTES             \ 2560
SLACK_STEPS = 280                       \ scroll steps of spare memory per band
SLACK       = SLACK_STEPS * 8           \ 2240 bytes
UPPER_BASE  = BOTTOM_ADDR + 9 * ROW_BYTES   \ &5A80
LOWER_BASE  = UPPER_BASE + BAND_BYTES + SLACK \ &6D40, ends at &8000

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

