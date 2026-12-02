"""Turn C64 Iridis Alpha sprites into compiled MODE 2 sprite routines.

Usage: python3 -I tools/make_sprites.py <out.asm> <defs.asm> <boot.txt>

<out.asm> is BeebAsm source for the routines, in sideways RAM: bank 4 from
&9800 (SPRITES, after the planet data), then banks 5, 6 and 7 from &8000
(SPRITE5, SPRITE6, SPRITE7) as needed. Bank 4 starts with a table, indexed
by image * 2 + shift, of 128 entries per row:

  SPR_TABLE + &000    draw routine low bytes
  SPR_TABLE + &080    draw routine high bytes
  SPR_TABLE + &100    height in lines (from the first drawn line)
  SPR_TABLE + &180    width in bytes for erasing (6, or 7 when shifted)
  SPR_TABLE + &200    first drawn row of the C64 sprite minus 16, so that
                      line = y + this, where y is the top of the 21-line
                      sprite box plus 16 (keeps y positive)
  SPR_TABLE + &300    last drawn row minus 16, for drawing upside down
  SPR_TABLE + &280    sideways RAM bank the routine lives in
  SPR_TABLE + &380    restore routine low bytes
  SPR_TABLE + &400    restore routine high bytes

<defs.asm> gives IMG_<name> numbers for the program. <boot.txt> is the
!BOOT that loads the planet and every sprite file.

Each draw routine is straight-line code for one image at one pixel shift
(MODE 2 has two pixels per byte, so odd x positions need their own copy).
Fully transparent bytes cost nothing; solid bytes are a plain store;
the rest read, mask and write the screen. Every byte the routine changes
is saved first, to SAVE_BASE + 16 * n + X for the routine's n-th byte, so
X picks one of 16 interleaved save areas (buffer * 8 + slot). The matching
restore routine, called with the same registers and pointers, puts those
bytes back. On entry to either:

  C = 0, sp_lines (zp, 2 bytes) -> line_lo table + y, sp_lineh -> line_hi
  table + y, sp_x = x byte column * 8 (2 bytes), X = save area.
  Uses A, Y, ptr; keeps X.

C64 multicolour sprite bit pairs map to MODE 2 logical colours:
  00 transparent, 01 -> 4 ($D025), 11 -> 5 ($D026), 10 -> the sprite's own.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import c64mem

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'c64', 'src', 'graphics')

# Gilby frames (C64 sprite pointers), in the order of constants.asm.
# The lower planet draws the same routines upside down, by reading the
# screen line table backwards (see draw_one in objects.asm).
GILBY = [
    ('LAND1', 0xC1), ('LAND2', 0xC2), ('LAND3', 0xC3), ('LAND4', 0xC4),
    ('LAND5', 0xC5), ('LAND6', 0xC6), ('LAND7', 0xC7), ('LAND8', 0xC8),
    ('LAND9', 0xC9), ('LAND10', 0xCA), ('LAND11', 0xCB),
    ('TAKEOFF1', 0xCC), ('TAKEOFF2', 0xCD), ('TAKEOFF3', 0xCE),
    ('TAKEOFF4', 0xCF), ('TAKEOFF5', 0xD0),
    ('LEFT', 0xD1), ('TURNING', 0xD2), ('RIGHT', 0xD3),
]

# (name, C64 sprite pointer, own logical colour, flipped vertically)
IMAGES = []
for name, ptr in GILBY:
    IMAGES.append(('GILBY_' + name, ptr, 6, False))
IMAGES += [('SAUCER', 0xA0, 7, False)]

BANKS = [(4, 0x9800, 0xC000, 'SPRITES'), (5, 0x8000, 0xC000, 'SPRITE5'),
         (6, 0x8000, 0xC000, 'SPRITE6'), (7, 0x8000, 0xC000, 'SPRITE7')]
ENTRIES = 128
TABLE_BYTES = 9 * ENTRIES
SAVE_BASE = 0x0E00
SAVE_AREAS = 16
MAX_SAVED = 64          # bytes one routine may change: 16 areas x 64 = &0E00-&11FF
BOX_OFFSET = 16

def code_size(lines):
    n = 2
    for line in lines:
        if all(m == 0xFF for m, _ in line):
            continue
        n += 28
        n += sum(12 if m == 0 else 13 for m, _ in line if m != 0xFF)
        n += sum(7 for m, _ in line if m != 0xFF)
    return n

def mode2_bits(colour, right):
    """MODE 2 bits for one pixel of logical colour 0-15."""
    b = ((colour & 8) << 4) | ((colour & 4) << 3) | ((colour & 2) << 2) | ((colour & 1) << 1)
    return b >> 1 if right else b

def pixels(mem, ptr, own, flip):
    base = ptr * 64 - 0x2000          # charset.asm + sprites.asm start at $2000
    rows = []
    for line in range(21):
        bits = (mem[base + line * 3] << 16) | (mem[base + line * 3 + 1] << 8) | mem[base + line * 3 + 2]
        row = []
        for p in range(12):
            pair = (bits >> (22 - 2 * p)) & 3
            row.append({0: None, 1: 4, 2: own, 3: 5}[pair])
        rows.append(row)
    if flip:
        rows.reverse()
    return rows

def bytes_for(rows, shift):
    """Per line: list of (mask, data) per byte column."""
    width = 6 + shift
    out = []
    for row in rows:
        px = [None] * shift + row + [None] * (width * 2 - 12 - shift)
        line = []
        for c in range(width):
            mask, data = 0, 0
            for side in (0, 1):
                colour = px[c * 2 + side]
                if colour is None:
                    mask |= 0xAA >> side
                else:
                    data |= mode2_bits(colour, side == 1)
            line.append((mask, data))
        out.append(line)
    return out

def routine(label, lines):
    """The draw routine (saving what it covers) and its restore routine."""
    code = ['.%s' % label]
    rest = ['.%s_r' % label]
    n = 0
    for i, line in enumerate(lines):
        if all(m == 0xFF for m, _ in line):
            continue
        for out in (code, rest):
            out.append('    LDY #%d : LDA (sp_lines),Y : ADC sp_x : STA ptr' % i)
            out.append('    LDA (sp_lineh),Y : ADC sp_x+1 : STA ptr+1')
        for c, (mask, data) in enumerate(line):
            if mask == 0xFF:
                continue
            save = 'STA &%04X,X' % (SAVE_BASE + SAVE_AREAS * n)
            if mask == 0:
                code.append('    LDY #%d : LDA (ptr),Y : %s : LDA #&%02X : STA (ptr),Y' % (c * 8, save, data))
            else:
                code.append('    LDY #%d : LDA (ptr),Y : %s : AND #&%02X : ORA #&%02X : STA (ptr),Y'
                            % (c * 8, save, mask, data))
            rest.append('    LDY #%d : LDA &%04X,X : STA (ptr),Y' % (c * 8, SAVE_BASE + SAVE_AREAS * n))
            n += 1
    assert n <= MAX_SAVED, (label, n)
    code.append('    RTS')
    rest.append('    RTS')
    return code + rest

def main():
    out_asm, out_defs, out_boot = sys.argv[1:4]
    mem, _ = c64mem.load([os.path.join(SRC, 'charset.asm'), os.path.join(SRC, 'sprites.asm')])
    images = []
    for name, ptr, own, flip in IMAGES:
        rows = pixels(mem, ptr, own, flip)
        used = [i for i, r in enumerate(rows) if any(p is not None for p in r)]
        images.append((name, used[0], used[-1], rows[used[0]:used[-1] + 1]))
    bank_i, pc = 0, BANKS[0][1] + TABLE_BYTES
    bodies = [[] for _ in BANKS]
    entries = []
    for name, first, last, rows in images:
        for shift in (0, 1):
            lines = bytes_for(rows, shift)
            size = code_size(lines)
            if pc + size > BANKS[bank_i][2]:
                bank_i += 1
                pc = BANKS[bank_i][1]
            pc += size
            label = 'spr_%s_%d' % (name.lower(), shift)
            bodies[bank_i] += routine(label, lines)
            entries.append((label, len(rows), 6 + shift, (first - BOX_OFFSET) & 0xFF,
                            BANKS[bank_i][0], (last - BOX_OFFSET) & 0xFF))
    assert len(entries) <= ENTRIES
    pad = ''.join([', 0'] * (ENTRIES - len(entries)))
    out = ['\\ Generated by tools/make_sprites.py - do not edit.', '',
           'ORG &9800', 'GUARD &C000', '.spr_start', '.spr_table']
    def rows_of(vals):
        vals = list(vals) + ['0'] * (ENTRIES - len(entries))
        return ['    EQUB ' + ', '.join(vals[i:i + 16]) for i in range(0, ENTRIES, 16)]
    out += rows_of('LO(%s)' % e[0] for e in entries)
    out += rows_of('HI(%s)' % e[0] for e in entries)
    for k in (1, 2, 3, 4, 5):
        out += rows_of(str(e[k]) for e in entries)
    out += rows_of('LO(%s_r)' % e[0] for e in entries)
    out += rows_of('HI(%s_r)' % e[0] for e in entries)
    out += bodies[0]
    out += ['.spr_end', 'SAVE "SPRITES", spr_start, spr_end', '']
    boot = ['*SRLOAD PLANET1 8000 4', '*SRLOAD SPRITES 9800 4']
    for i in range(1, len(BANKS)):
        if not bodies[i]:
            continue
        bank, org, _, fname = BANKS[i]
        out += ['CLEAR &8000, &C000', 'ORG &%04X' % org, 'GUARD &C000', '.%s_start' % fname.lower()]
        out += bodies[i]
        out += ['.%s_end' % fname.lower(), 'SAVE "%s", %s_start, %s_end' % (fname, fname.lower(), fname.lower()), '']
        boot.append('*SRLOAD %s %04X %d' % (fname, org, bank))
    boot.append('*RUN SLICE')
    open(out_asm, 'w').write('\n'.join(out))
    defs = ['\\ Generated by tools/make_sprites.py - do not edit.', '']
    defs += ['IMG_%s = %d' % (img[0], i) for i, img in enumerate(images)]
    defs += ['BOX_OFFSET = %d' % BOX_OFFSET, '']
    open(out_defs, 'w').write('\n'.join(defs))
    open(out_boot, 'w').write('\n'.join(boot) + '\n')

if __name__ == '__main__':
    main()
