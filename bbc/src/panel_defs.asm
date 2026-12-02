\ The control panel's character and colour cells (C64 screen rows 21-24,
\ 40 cells a row), kept in bank 4 like the C64 keeps them in screen and
\ colour RAM. The ported C64 code (panel.asm, waves.asm) writes them;
\ panel_refresh draws the cells that changed.
PANEL_CH  = &8000       \ 160 character codes
PANEL_COL = &8100       \ 160 C64 colours
levelDigitsTop    = PANEL_CH + 24       \ C64 LINE21_COL24
levelDigitsBottom = PANEL_CH + 120 + 24 \ C64 LINE24_COL24
pp = &BC                \ 2: screen address of a panel or text cell (panel.asm)
pg = &BE                \ 2: glyph address
