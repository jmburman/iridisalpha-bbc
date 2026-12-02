\ Included first in slice.asm so the tables sit on page boundaries
\ (&1A00, &1B00) without wasting space on ALIGN padding.

\ Template for the screen address of each display line. Band lines are
\ filled in per buffer by update_band_lines; lines past the bottom sky
\ point at a spare page so a stray sprite can't hurt the panel.
SPARE = &0900           \ RS423 and cassette buffers, unused here
UPPER_LINE = 48         \ first display line of each band
LOWER_LINE = 96
LINES  = &1200          \ line tables, 4 pages per buffer (&1200-&19FF):
                        \ lo, hi, reversed lo, reversed hi
.line_lo
    FOR l, 0, 255
        r = l DIV 8
        a = ((r < 6) AND (TOP_ADDR + r * ROW_BYTES + (l MOD 8))) OR ((r >= 6) AND (r < 10) AND SPARE) OR ((r >= 10) AND (r < 12) AND (MID_ADDR + (r - 10) * ROW_BYTES + (l MOD 8))) OR ((r >= 12) AND (r < 16) AND SPARE) OR ((r >= 16) AND (r < 22) AND (BOTTOM_ADDR + (r - 16) * ROW_BYTES + (l MOD 8))) OR ((r >= 22) AND SPARE)
        EQUB LO(a)
    NEXT
.line_hi
    FOR l, 0, 255
        r = l DIV 8
        a = ((r < 6) AND (TOP_ADDR + r * ROW_BYTES + (l MOD 8))) OR ((r >= 6) AND (r < 10) AND SPARE) OR ((r >= 10) AND (r < 12) AND (MID_ADDR + (r - 10) * ROW_BYTES + (l MOD 8))) OR ((r >= 12) AND (r < 16) AND SPARE) OR ((r >= 16) AND (r < 22) AND (BOTTOM_ADDR + (r - 16) * ROW_BYTES + (l MOD 8))) OR ((r >= 22) AND SPARE)
        EQUB HI(a)
    NEXT
