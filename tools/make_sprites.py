"""Turn C64 Iridis Alpha sprites into compiled MODE 2 sprite routines.

Usage: python3 -I tools/make_sprites.py <out.asm> <defs.asm> <boot.txt> [wave_data.asm]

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

Enemies and bullets: wave_data.asm (tools/extract_waves.py) lists the
(C64 sprite value, colour index) pairs the attack waves can show; each pair
gets its own image, in its own colour (logical colours 8-15 are set to the
steady physical colours 0-7, so colour 8 + p is physical p). After the
table, ENEMY_SLOT (32 bytes) maps a C64 colour index to a colour slot, and
ENEMY_LUT + slot * 256 maps a C64 sprite value to an image number (&FF if
there is none).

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
# Gilby stays at an even x, so he needs no odd-pixel copies.
IMAGES = []
for name, ptr in GILBY:
    IMAGES.append(('GILBY_' + name, ptr, 6, False))

# colorsForAttackShips (backgroundColorsForPlanets and the bytes after it)
C64_ATTACK_COLOURS = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 4, 5, 0]
# C64 colour -> BBC physical colour
C64_TO_BBC = [0, 7, 1, 6, 5, 2, 4, 3, 1, 1, 5, 7, 7, 2, 6, 7]
# Gilby's bullets (C64 sprites $E7 on the ground, $EC in the air), colour index 2
BULLETS = [(0xE7, 2), (0xEC, 2)]

def wave_pairs(path):
    for line in open(path):
        if line.startswith('\\ ') and '/' in line and line[3:5].strip():
            try:
                return [tuple(int(x, 16) for x in t.split('/')) for t in line[3:].split()]
            except ValueError:
                pass
    return []

# Bank 4 holds the planet, then this table from &9800 and the wave code
# (bbc/src/waves.asm, from WAVES_ORG); routines fill banks 5-7 first, then
# the top of bank 4 from SPRITE4_ORG.
WAVES_ORG = 0xA100
SPRITE4_ORG = 0xB800
BANKS = [(5, 0x8000, 0xC000, 'SPRITE5'), (6, 0x8000, 0xC000, 'SPRITE6'),
         (7, 0x8000, 0xC000, 'SPRITE7'), (4, SPRITE4_ORG, 0xC000, 'SPRITE4')]
ENTRIES = 128
TABLE_BYTES = 9 * ENTRIES
ENEMY_SLOTS = 4
# Save areas, interleaved: byte n of area X is at base + stride * n + X.
# Gilbies: 2 buffers x 2 slots at &0E00 (up to 64 bytes each, to &0EFF).
# Everything else: 2 buffers x 12 slots at &0400 (up to 42 bytes, to &07FF).
SAVE_GILBY = (0x0E00, 4, 64)
SAVE_OTHER = (0x0400, 24, 42)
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

def routine(label, lines, save):
    """The draw routine (saving what it covers) and its restore routine."""
    SAVE_BASE, SAVE_AREAS, MAX_SAVED = save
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
    pairs = wave_pairs(sys.argv[4]) if len(sys.argv) > 4 else []
    mem, _ = c64mem.load([os.path.join(SRC, 'charset.asm'), os.path.join(SRC, 'sprites.asm')])
    images = []
    all_images = [(n, p, o, f, SAVE_GILBY) for n, p, o, f in IMAGES]
    slots = []
    lut = {}
    for ptr, cidx in sorted(set(pairs + BULLETS)):
        if cidx not in slots:
            slots.append(cidx)
        lut[(slots.index(cidx), ptr)] = len(all_images)
        all_images.append(('E%02X_C%02X' % (ptr, cidx), ptr, 8 + C64_TO_BBC[C64_ATTACK_COLOURS[cidx]], False, SAVE_OTHER))
    assert len(slots) <= ENEMY_SLOTS, slots
    saves = []
    for name, ptr, own, flip, save in all_images:
        rows = pixels(mem, ptr, own, flip)
        used = [i for i, r in enumerate(rows) if any(p is not None for p in r)] or [0]
        images.append((name, used[0], used[-1], rows[used[0]:used[-1] + 1]))
        saves.append(save)
    bank_i, pc = 0, BANKS[0][1]
    bodies = [[] for _ in BANKS]
    entries = []
    for (name, first, last, rows), save in zip(images, saves):
        for shift in (0, 1):
            if shift and save is SAVE_GILBY:
                entries.append(entries[-1])
                continue
            lines = bytes_for(rows, shift)
            size = code_size(lines)
            if pc + size > BANKS[bank_i][2]:
                bank_i += 1
                pc = BANKS[bank_i][1]
            pc += size
            label = 'spr_%s_%d' % (name.lower(), shift)
            bodies[bank_i] += routine(label, lines, save)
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
    slot_of = [0xFF] * 32
    for i, c in enumerate(slots):
        slot_of[c] = i
    out += ['.enemy_slot', '    EQUB ' + ', '.join('&%02X' % v for v in slot_of)]
    out += ['.enemy_lut']
    for sl in range(ENEMY_SLOTS):
        row = [lut.get((sl, v), 0xFF) for v in range(256)]
        out += ['    EQUB ' + ', '.join('%d' % x for x in row[i:i + 32]) for i in range(0, 256, 32)]
    out += ['.spr_end', 'SAVE "SPRITES", spr_start, spr_end', 'ASSERT spr_end <= &%04X' % WAVES_ORG, '']
    boot = ['*SRLOAD PLANET1 8000 4 Q', '*SRLOAD SPRITES 9800 4 Q', '*SRLOAD WAVES %04X 4 Q' % WAVES_ORG]
    for i in range(len(BANKS)):
        if not bodies[i]:
            continue
        bank, org, _, fname = BANKS[i]
        out += ['CLEAR &%04X, &C000' % org, 'ORG &%04X' % org, 'GUARD &C000', '.%s_start' % fname.lower()]
        out += bodies[i]
        out += ['.%s_end' % fname.lower(), 'SAVE "%s", %s_start, %s_end' % (fname, fname.lower(), fname.lower()), '']
        boot.append('*SRLOAD %s %04X %d Q' % (fname, org, bank))
    boot.append('*RUN SLICE')
    open(out_asm, 'w').write('\n'.join(out))
    defs = ['\\ Generated by tools/make_sprites.py - do not edit.', '']
    defs += ['IMG_%s = %d' % (img[0], i) for i, img in enumerate(images)]
    defs += ['BOX_OFFSET = %d' % BOX_OFFSET, 'WAVES_ORG = &%04X' % WAVES_ORG, 'SPRITE4_ORG = &%04X' % SPRITE4_ORG, '']
    open(out_defs, 'w').write('\n'.join(defs))
    open(out_boot, 'w').write('\n'.join(boot) + '\n')

if __name__ == '__main__':
    main()
