"""Turn C64 Iridis Alpha sprites into compiled MODE 2 sprite routines.

Usage: python3 -I tools/make_sprites.py <out.asm>

Writes BeebAsm source, assembled at &9800 into sideways RAM bank 4 (after
the planet data). It starts with a table of routine addresses:

  SPR_TABLE + 0       draw routine low bytes,  index = image * 2 + shift
  SPR_TABLE + 32      draw routine high bytes
  SPR_TABLE + 64      height in lines (from the first drawn line)
  SPR_TABLE + 96      width in bytes for erasing (6, or 7 when shifted)
  SPR_TABLE + 128     first drawn line, relative to the highest first line
                      in the image's family, so frames of one animation
                      stay lined up although blank lines are trimmed
  SPR_TABLE + 160     sideways RAM bank the routine lives in

Routines fill bank 4 from &9800 (SPRITES) and overflow into bank 5 from
&8000 (SPRITE2).

Each draw routine is straight-line code for one image at one pixel shift
(MODE 2 has two pixels per byte, so odd x positions need their own copy).
Fully transparent bytes cost nothing; solid bytes are a plain store;
the rest read, mask and write the screen. On entry:

  C = 0, sp_lines (zp, 2 bytes) -> line_lo table + y, sp_lineh -> line_hi
  table + y, sp_x = x byte column * 8 (2 bytes). Uses A, Y, ptr.

C64 multicolour sprite bit pairs map to MODE 2 logical colours:
  00 transparent, 01 -> 4 ($D025), 11 -> 5 ($D026), 10 -> the sprite's own.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import c64mem

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'c64', 'src', 'graphics')

# (name, C64 sprite pointer, own logical colour, flipped vertically, family)
# The lower planet's images are the upper ones upside down.
IMAGES = [
    ('GILBY_RIGHT', 0xD3, 6, False, 'gilby'),
    ('GILBY_LEFT', 0xD1, 6, False, 'gilby'),
    ('GILBY_RIGHT_LOW', 0xD3, 6, True, 'gilby_low'),
    ('GILBY_LEFT_LOW', 0xD1, 6, True, 'gilby_low'),
    ('SAUCER', 0xA0, 7, False, 'saucer'),
    ('SAUCER_LOW', 0xA0, 7, True, 'saucer_low'),
    # turning round: right, $D2, $CF (facing us), $D0, left
    ('GILBY_TURN1', 0xD2, 6, False, 'gilby'),
    ('GILBY_FRONT', 0xCF, 6, False, 'gilby'),
    ('GILBY_TURN2', 0xD0, 6, False, 'gilby'),
    ('GILBY_TURN1_LOW', 0xD2, 6, True, 'gilby_low'),
    ('GILBY_FRONT_LOW', 0xCF, 6, True, 'gilby_low'),
    ('GILBY_TURN2_LOW', 0xD0, 6, True, 'gilby_low'),
]

BANKS = [(4, 0x9800, 0xC000, 'SPRITES'), (5, 0x8000, 0xC000, 'SPRITE2')]
TABLE_BYTES = 6 * 32

def code_size(lines):
    n = 1
    for line in lines:
        if all(m == 0xFF for m, _ in line):
            continue
        n += 14
        n += sum(6 if m == 0 else 10 for m, _ in line if m != 0xFF)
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
    code = ['.%s' % label]
    for i, line in enumerate(lines):
        if all(m == 0xFF for m, _ in line):
            continue
        code.append('    LDY #%d : LDA (sp_lines),Y : ADC sp_x : STA ptr' % i)
        code.append('    LDA (sp_lineh),Y : ADC sp_x+1 : STA ptr+1')
        for c, (mask, data) in enumerate(line):
            if mask == 0xFF:
                continue
            if mask == 0:
                code.append('    LDY #%d : LDA #&%02X : STA (ptr),Y' % (c * 8, data))
            else:
                code.append('    LDY #%d : LDA (ptr),Y : AND #&%02X : ORA #&%02X : STA (ptr),Y'
                            % (c * 8, mask, data))
    code.append('    RTS')
    return code

def main():
    mem, _ = c64mem.load([os.path.join(SRC, 'charset.asm'), os.path.join(SRC, 'sprites.asm')])
    images = []
    for name, ptr, own, flip, family in IMAGES:
        rows = pixels(mem, ptr, own, flip)
        used = [i for i, r in enumerate(rows) if any(p is not None for p in r)]
        images.append((name, family, used[0], rows[used[0]:used[-1] + 1]))
    top = {}
    for name, family, first, rows in images:
        top[family] = min(top.get(family, 99), first)
    # place routines: bank 4 after the table, then bank 5
    bank_i, pc = 0, BANKS[0][1] + TABLE_BYTES
    bodies = [[] for _ in BANKS]
    entries = []
    for name, family, first, rows in images:
        for shift in (0, 1):
            lines = bytes_for(rows, shift)
            size = code_size(lines)
            if pc + size > BANKS[bank_i][2]:
                bank_i += 1
                pc = BANKS[bank_i][1]
            pc += size
            label = 'spr_%s_%d' % (name.lower(), shift)
            bodies[bank_i] += routine(label, lines)
            entries.append((label, len(rows), 6 + shift, first - top[family], BANKS[bank_i][0]))
    out = ['\\ Generated by tools/make_sprites.py - do not edit.', '']
    for idx, image in enumerate(images):
        out.append('\\ image %d: %s' % (idx, image[0]))
    pad = ''.join([', 0'] * (32 - len(entries)))
    out += ['', 'ORG &9800', 'GUARD &C000', '.spr_start', '.spr_table']
    for col in ('LO(%s)', 'HI(%s)'):
        out.append('    EQUB ' + ', '.join(col % e[0] for e in entries) + pad)
    for k in (1, 2, 3, 4):
        out.append('    EQUB ' + ', '.join(str(e[k]) for e in entries) + pad)
    out += bodies[0]
    out += ['.spr_end', 'SAVE "SPRITES", spr_start, spr_end', '']
    if bodies[1]:
        out += ['ORG &8000', 'GUARD &C000', '.spr2_start'] + bodies[1]
        out += ['.spr2_end', 'SAVE "SPRITE2", spr2_start, spr2_end', '']
    open(sys.argv[1], 'w').write('\n'.join(out))

if __name__ == '__main__':
    main()
