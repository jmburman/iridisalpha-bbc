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
(C64 sprite value, colour index) pairs the attack waves can show. Each
sprite value gets one image, whatever its colour: the pixels in the
sprite's own colour are ORed in at draw time from own_l, own_r and own_lr
(zero page: that colour's MODE 2 bits for a left pixel, a right pixel and
both), as the C64 does with its sprite colour registers. After the table,
ENEMY_LUT (256 bytes) maps a C64 sprite value to an image number (&FF if
there is none), and ENEMY_OWN (32 bytes) gives own_l for each C64 colour
index (logical colours 8-15 are set to the steady physical colours 0-7,
so colour 8 + p is physical p).

<defs.asm> gives IMG_<name> numbers for the program. <boot.txt> is the
!BOOT that loads the planet and every sprite file.

Each draw routine is straight-line code for one image at one pixel shift
(MODE 2 has two pixels per byte, so odd x positions need their own copy).
Fully transparent bytes cost nothing; solid bytes are a plain store;
the rest read, mask and write the screen. Every byte the routine changes
is saved first, to a save area picked by X (see SAVE_GILBY, SAVE_OTHER). The matching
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

OWN = -1                # pixel in the sprite's own colour, set at draw time
# (name, C64 sprite pointer, own logical colour, flipped vertically)
# Gilby stays at an even x, so he needs no odd-pixel copies.
IMAGES = []
for name, ptr in GILBY:
    IMAGES.append(('GILBY_' + name, ptr, OWN, False))   # coloured by energy (hazel.asm)

# Gilby's landing and take-off frames (only seen on or near the ground,
# where the scroll is slow) use the shorter, slower line setup, to make
# room for the attack ships' odd-pixel copies.
COMPACT = {'GILBY_' + n for n, _ in GILBY if n.startswith(('LAND', 'TAKEOFF'))}

# colorsForAttackShips (backgroundColorsForPlanets and the bytes after it)
C64_ATTACK_COLOURS = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 4, 5, 0]
# C64 colour -> BBC physical colour
C64_TO_BBC = [0, 7, 1, 6, 5, 2, 4, 3, 1, 1, 5, 7, 7, 2, 6, 7]
# Gilby's bullets (C64 sprites $E7 on the ground, $EC in the air), colour index 2
# and Gilby's explosion (TEARDROP_EXPLOSION1 $FC-$FE, in the bullet slots)
BULLETS = [(0xE7, 2), (0xEC, 2), (0xFC, 1), (0xFD, 1), (0xFE, 1)]

def wave_pairs(path):
    for line in open(path):
        if line.startswith('\\ (sprite value'):          # wavedata_N.asm
            return [tuple(int(x, 16) for x in t.split('/')) for t in line.split(':', 1)[1].split()]
        if line.startswith('\\ ') and '/' in line and line[2:4].strip():
            try:
                return [tuple(int(x, 16) for x in t.split('/')) for t in line[2:].split()]
            except ValueError:
                pass
    return []

def wave_groups(path):
    """The animations the wave records use (bytes 1-2 and 4-5: first sprite
    value, last + 1), as sets of sprite values, level by level: each
    level's records (planet1Level<n>Data and the records it leads to)
    before the next level's."""
    import re
    recs, roots = {}, []
    lines = open(path).read().split('\n')
    for i, line in enumerate(lines):
        if line.startswith('.wave_'):
            recs[line.split()[0][1:]] = [x.strip() for x in lines[i + 1].split('EQUB', 1)[1].split(',')]
        m = re.match(r'^planet1Level(\d+)Data = (wave_\w+)', line)
        if m:
            roots.append((int(m.group(1)), m.group(2)))
        m = re.match(r'^\s+EQUB HI\((wave_\w+)\), LO\(', line)    # wavedata_N.asm
        if m:
            roots.append((len(roots) + 1, m.group(1)))
    groups, seen = [], set()
    for _, root in sorted(roots):
        todo = [root]
        while todo:
            r = todo.pop(0)
            if r in seen:
                continue
            seen.add(r)
            t = recs[r]
            for lo, hi in ((1, 2), (4, 5)):
                a, b = int(t[lo][1:], 16), int(t[hi][1:], 16)
                g, v = set(), a
                while v != b and len(g) < 16:
                    g.add(v)
                    v = (v + 1) & 0xFF
                groups.append(g)
            todo += re.findall(r'LO\((wave_\w+)\)', ', '.join(t))
    return groups

# Bank 4 holds the planet, then this table from &9800 and the wave code
# (bbc/src/waves.asm, from WAVES_ORG); routines fill banks 5-7 first, then
# the top of bank 4 from SPRITE4_ORG.
WAVES_ORG = 0x9E00
SPRITE4_ORG = 0xC000     # end of the wave code; no sprites in bank 4 now
BANKS = [(5, 0x8000, 0xC000, 'SPRITE5'), (6, 0x8000, 0xC000, 'SPRITE6'),
         (7, 0x9800, 0xC000, 'SPRITE7')]   # PLANET1 is at &8000 in bank 7
ENTRIES = 128
TABLE_BYTES = 9 * ENTRIES
ZP_OWN = 0xA8           # own_l, own_r, own_lr
# Save areas, interleaved: byte n of area X is at base + stride * n + X.
# Gilbies: 2 buffers x 2 slots at &0E00 (up to 64 bytes each, to &0EFF).
# Everything else: 2 buffers x 12 slots at &0400 (up to 42 bytes, to &07FF).
# Each is (stride, [(region base, bytes per area there), ...]).
# Everything else spills from &0400-&07FF into &0C00-&0DFF, &0F00-&0FFF and
# &1000-&11FF (soft keys, character definitions and filing system
# workspace: all unused once the game has loaded).
SAVE_GILBY = (1, [(0x0E00, 64)])
SAVE_OTHER = (24, [(0x0400, 42), (0x0C00, 21), (0x0F00, 10), (0x1000, 21)])

def save_addr(save, n):
    stride, regions = save
    for base, count in regions:
        if n < count:
            return base + stride * n
        n -= count
    return None
BOX_OFFSET = 16

def code_size(lines, compact=False):
    n = 2
    for line in lines:
        if all(m == 0xFF for m, _, _ in line):
            continue
        n += 10 if compact else 28
        n += sum(12 if m == 0 else 13 for m, _, _ in line if m != 0xFF)
        n += sum(2 for m, _, o in line if m != 0xFF and o)
        n += sum(7 for m, _, _ in line if m != 0xFF)
    return n

def mode2_bits(colour, right):
    """MODE 2 bits for one pixel of logical colour 0-15."""
    b = ((colour & 8) << 4) | ((colour & 4) << 3) | ((colour & 2) << 2) | ((colour & 1) << 1)
    return b >> 1 if right else b

# Sprite values below $80 are the later waves' ships, which the C64 swaps
# into $0840 onwards from enemy_sprites.asm (SwapTitleScreenDataAndSpriteLevelData).
ENEMY_SPRITES_FIRST = 0x21
ENEMY_MEM = None

def pixels(mem, ptr, own, flip):
    if ptr < 0x80:
        mem = ENEMY_MEM
        base = (ptr - ENEMY_SPRITES_FIRST) * 64
        assert base >= 0, hex(ptr)
    else:
        base = ptr * 64 - 0x2000      # charset.asm + sprites.asm start at $2000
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
    """Per line: list of (mask, data, own) per byte column; own has bit 0
    set for a left pixel in the sprite's own colour, bit 1 for a right one."""
    width = 6 + shift
    out = []
    for row in rows:
        px = [None] * shift + row + [None] * (width * 2 - 12 - shift)
        line = []
        for c in range(width):
            mask, data, own = 0, 0, 0
            for side in (0, 1):
                colour = px[c * 2 + side]
                if colour is None:
                    mask |= 0xAA >> side
                elif colour == OWN:
                    own |= 1 << side
                else:
                    data |= mode2_bits(colour, side == 1)
            line.append((mask, data, own))
        out.append(line)
    return out

def routine(label, lines, save, compact=False):
    """The draw routine (saving what it covers) and its restore routine.
    compact: set each line's pointer by calling sp_line (in main RAM)
    rather than inline, which is 9 bytes shorter and 12 cycles slower."""
    code = ['.%s' % label]
    rest = ['.%s_r' % label]
    n = 0
    for i, line in enumerate(lines):
        if all(m == 0xFF for m, _, _ in line):
            continue
        for out in (code, rest):
            if compact:
                out.append('    LDY #%d : JSR sp_line' % i)
            else:
                out.append('    LDY #%d : LDA (sp_lines),Y : ADC sp_x : STA ptr' % i)
                out.append('    LDA (sp_lineh),Y : ADC sp_x+1 : STA ptr+1')
        for c, (mask, data, own) in enumerate(line):
            if mask == 0xFF:
                continue
            addr = save_addr(save, n)
            assert addr is not None, (label, 'saves too many bytes')
            sta = 'STA &%04X,X' % addr
            ora = ' : ORA %s' % ('own_l', 'own_r', 'own_lr')[own - 1] if own else ''
            if mask == 0:
                code.append('    LDY #%d : LDA (ptr),Y : %s : LDA #&%02X%s : STA (ptr),Y' % (c * 8, sta, data, ora))
            else:
                code.append('    LDY #%d : LDA (ptr),Y : %s : AND #&%02X : ORA #&%02X%s : STA (ptr),Y'
                            % (c * 8, sta, mask, data, ora))
            rest.append('    LDY #%d : LDA &%04X,X : STA (ptr),Y' % (c * 8, addr))
            n += 1
    code.append('    RTS')
    rest.append('    RTS')
    return code + rest

# Generic (data-driven) images: drawn by gdraw / grest in main RAM
# (objects.asm) from per-byte tables, about 2.3 times slower than compiled
# code but a quarter of the size, so every ship can stay in memory. Data:
#   N (bytes), L (lines), L x (line, index after its last byte),
#   then N screen offsets, N masks, N data bytes, N own-colour masks.
# Save areas: the ships' are blocks of 92 bytes, numbered 0-23 (X on
# entry; objects.asm: gsave_lo/hi). Gilby's are &0E00 + X, X = 64 * area,
# for his compiled and generic frames alike.
GEN_BLOCK = 92

def generic(label, lines, gilby=False):
    offs, msks, dats, owns, ends = [], [], [], [], []
    for i, line in enumerate(lines):
        if all(m == 0xFF for m, _, _ in line):
            continue
        for c, (mask, data, own) in enumerate(line):
            if mask == 0xFF:
                continue
            offs.append(c * 8)
            msks.append(mask)
            dats.append(data)
            owns.append((0xAA if own & 1 else 0) | (0x55 if own & 2 else 0))
        ends.append((i, len(offs)))
    n = len(offs)
    assert n <= (64 if gilby else GEN_BLOCK), (label, n)
    entry = 'gdraw_g' if gilby else 'gdraw'
    out = ['.%s LDA #LO(%s_d) : LDY #HI(%s_d) : JMP %s' % (label, label, label, entry),
           '.%s_r LDA #LO(%s_d) : LDY #HI(%s_d) : JMP %s' % (label, label, label, entry.replace('draw', 'rest')),
           '.%s_d' % label,
           '    EQUB %d, %d' % (n, len(ends) | (0 if any(owns) else 0x80)),
           '    EQUB ' + ', '.join('%d, %d' % e for e in ends)]
    for arr in (offs, msks, dats, owns) if any(owns) else (offs, msks, dats):
        for i in range(0, n, 16):
            out.append('    EQUB ' + ', '.join('&%02X' % v for v in arr[i:i + 16]))
    return out

def generic_size(lines):
    nl = sum(1 for l in lines if not all(m == 0xFF for m, _, _ in l))
    nb = sum(1 for l in lines for m, _, _ in l if m != 0xFF)
    return 20 + 2 + 2 * nl + 4 * nb

# Gilby's flying frames stay compiled (he is on screen all the time);
# his landing and take-off frames are generic.
GILBY_COMPILED = {'GILBY_LEFT', 'GILBY_RIGHT', 'GILBY_TURNING'}

def main():
    # optional: --planet N (file names for planets 2-5), --entries K (pad
    # the table to K routines so every planet's table has the same layout)
    args = sys.argv[1:]
    planet, fixed_n = 1, 0
    while '--planet' in args:
        i = args.index('--planet'); planet = int(args[i + 1]); del args[i:i + 2]
    while '--entries' in args:
        i = args.index('--entries'); fixed_n = int(args[i + 1]); del args[i:i + 2]
    sys.argv[1:] = args
    global BANKS
    if planet > 1:
        BANKS = [(b, o, e, 'SP%d%s' % (planet, 'ABC'[k])) for k, (b, o, e, _) in enumerate(BANKS)]
    out_asm, out_defs, out_boot = sys.argv[1:4]
    pairs = wave_pairs(sys.argv[4]) if len(sys.argv) > 4 else []
    global ENEMY_MEM
    mem, _ = c64mem.load([os.path.join(SRC, 'charset.asm'), os.path.join(SRC, 'sprites.asm')])
    ENEMY_MEM, _ = c64mem.load([os.path.join(SRC, 'enemy_sprites.asm')])
    # (name, C64 pointer, own colour, kind) with kind 'c' compiled Gilby,
    # 'g' generic Gilby, 's' ship
    imgs = []
    for name, ptr, own, flip in IMAGES:
        imgs.append((name, ptr, own, 'c' if name in GILBY_COMPILED else 'g'))
    ship_ptrs = sorted(set(p for p, _ in pairs + BULLETS))
    for ptr in ship_ptrs:
        imgs.append(('E%02X' % ptr, ptr, OWN, 's'))
    info = []
    for name, ptr, own, kind in imgs:
        rows = pixels(mem, ptr, own, False)
        used = [i for i, r in enumerate(rows) if any(p is not None for p in r)] or [0]
        info.append((used[0], used[-1], rows[used[0]:used[-1] + 1]))
    pcs = [b[1] for b in BANKS]
    bodies = [[] for _ in BANKS]
    def alloc(size):
        for i, b in enumerate(BANKS):
            if pcs[i] + size <= b[2]:
                pcs[i] += size
                return i
        return None
    def place(k, shift):
        name, ptr, own, kind = imgs[k]
        first, last, rows = info[k]
        lines = bytes_for(rows, shift)
        label = 'spr_%s_%d' % (name.lower(), shift)
        if kind == 'c':
            size = code_size(lines)
        else:
            size = generic_size(lines)
        bank_i = alloc(size)
        if bank_i is None:
            return None
        if kind == 'c':
            bodies[bank_i] += routine(label, lines, SAVE_GILBY)
        else:
            bodies[bank_i] += generic(label, lines, kind == 'g')
        return (label, (first - BOX_OFFSET) & 0xFF, BANKS[bank_i][0])
    # Every image's even-x version first; routine numbers: Gilby's frames
    # are 0-18 (IMG_GILBY_...), then each ship's even version, followed by
    # its odd version when there is room (SPR_ODD says so).
    even = {}
    for k in range(len(imgs)):
        even[k] = place(k, 0)
        assert even[k], 'no room for ' + imgs[k][0]
    # odd copies for ships, by animation and level (as wave_groups)
    by_ptr = {imgs[k][1]: k for k in range(len(imgs)) if imgs[k][3] == 's'}
    groups = [{p} for p, _ in BULLETS] + (wave_groups(sys.argv[4]) if len(sys.argv) > 4 else [])
    merged = []
    for g in groups:
        g = {p for p in g if p in by_ptr and not any(p in m for m in merged)}
        if g:
            merged.append(g)
    odd = {}
    dropped = []
    for g in merged:
        ks = [by_ptr[p] for p in sorted(g)]
        need = [generic_size(bytes_for(info[k][2], 1)) for k in ks]
        trial = list(pcs)
        ok = True
        for n in sorted(need, reverse=True):
            for i, b in enumerate(BANKS):
                if trial[i] + n <= b[2]:
                    trial[i] += n
                    break
            else:
                ok = False
        if ok:
            for k in sorted(ks, key=lambda k: -generic_size(bytes_for(info[k][2], 1))):
                odd[k] = place(k, 1)
                assert odd[k]
        else:
            dropped += [imgs[k][0] for k in ks]
    entries = []      # (label, first, bank, odd)
    number = {}
    for k in range(len(imgs)):
        number[k] = len(entries)
        entries.append(even[k] + (1 if k in odd else 0,))
        if k in odd:
            entries.append(odd[k] + (0,))
    lut = {imgs[k][1]: number[k] for k in by_ptr.values()}
    if dropped:
        print('even x only (no room):', ' '.join(dropped))
    print('%d routines; free:' % len(entries), ' '.join('%s &%04X' % (b[3], b[2] - pcs[i]) for i, b in enumerate(BANKS)))
    N = len(entries)
    assert N <= 255
    if fixed_n:
        assert N <= fixed_n, 'table needs %d entries' % N
        pad_n = fixed_n - N
        N = fixed_n
    else:
        pad_n = 0
    out = ['\\ Generated by tools/make_sprites.py - do not edit.', '',
           'ORG &9800', 'GUARD &C000', '.spr_start']
    def arr(label, vals):
        res = ['.%s' % label]
        vals = list(vals) + ['0'] * pad_n
        for i in range(0, len(vals), 16):
            res.append('    EQUB ' + ', '.join(vals[i:i + 16]))
        return res
    out += arr('spr_lo', ('LO(%s)' % e[0] for e in entries))
    out += arr('spr_hi', ('HI(%s)' % e[0] for e in entries))
    out += arr('spr_first', (str(e[1]) for e in entries))
    out += arr('spr_bank', (str(e[2]) for e in entries))
    out += arr('spr_rlo', ('LO(%s_r)' % e[0] for e in entries))
    out += arr('spr_rhi', ('HI(%s_r)' % e[0] for e in entries))
    out += arr('spr_odd', (str(e[3]) for e in entries))
    out += ['.enemy_lut']
    row = [lut.get(v, 0xFF) for v in range(256)]
    out += ['    EQUB ' + ', '.join('%d' % x for x in row[i:i + 32]) for i in range(0, 256, 32)]
    own = [mode2_bits(8 + C64_TO_BBC[C64_ATTACK_COLOURS[c]], False) if c < len(C64_ATTACK_COLOURS) else 0
           for c in range(32)]
    out += ['.enemy_own', '    EQUB ' + ', '.join('&%02X' % v for v in own)]
    out += ['.spr_end', 'SAVE "%s", spr_start, spr_end' % ('SPRITES' if planet == 1 else 'SP%dT' % planet), 'ASSERT spr_end <= &%04X' % WAVES_ORG, '']
    # the title picture is the loading screen; VDU 21 stops BASIC echoing
    # the rest of this file over it (flow.asm turns VDU output back on)
    pal = open('build/loading_pal.txt').read()   # written by make_loading.py
    tname = 'SPRITES' if planet == 1 else 'SP%dT' % planet
    boot = ['*RUN INSTR', 'MODE1:' + pal + 'VDU23,1,0;0;0;0;:OSCLI"LOAD LOADING":VDU21', '*SRLOAD PLANET1 8000 7 Q', '*SRLOAD SPRITES 9800 4 Q', '*SRLOAD WAVES %04X 4 Q' % WAVES_ORG,
            '*SRLOAD GAME 8340 4 Q']
    for i in range(len(BANKS)):
        if not bodies[i]:
            continue
        bank, org, _, fname = BANKS[i]
        out += ['CLEAR &%04X, &C000' % org, 'ORG &%04X' % org, 'GUARD &C000', '.%s_start' % fname.lower()]
        out += bodies[i]
        out += ['.%s_end' % fname.lower(), 'SAVE "%s", %s_start, %s_end' % (fname, fname.lower(), fname.lower()), '']
        boot.append('*SRLOAD %s%s %04X %d Q' % (':2.' if planet > 1 else '', fname, org, bank))
    if planet > 1:
        # the files a warp loads for this planet (side 2; see bbc/src/warp.asm)
        boot = ['*SRLOAD :2.%s 9800 4 Q' % tname] + boot[boot.index('*SRLOAD :2.%s %04X %d Q' % (BANKS[0][3], BANKS[0][1], BANKS[0][0])):]
    else:
        boot.append('*RUN HAZEL')
        boot.append('*RUN SLICE')
    open(out_asm, 'w').write('\n'.join(out))
    defs = ['\\ Generated by tools/make_sprites.py - do not edit.', '']
    defs += ['IMG_%s = %d' % (imgs[k][0], number[k]) for k in range(len(imgs)) if imgs[k][3] != 's']
    base = 0x9800
    for i, name in enumerate(('SPR_LO', 'SPR_HI', 'SPR_FIRST', 'SPR_BANK', 'SPR_RLO', 'SPR_RHI', 'SPR_ODD')):
        defs.append('%s = &%04X' % (name, base + i * N))
    defs.append('ENEMY_LUT = &%04X' % (base + 7 * N))
    defs.append('ENEMY_OWN = &%04X' % (base + 7 * N + 256))
    defs.append('GEN_BLOCK = %d' % GEN_BLOCK)
    defs += ['own_l = &%02X' % ZP_OWN, 'own_r = &%02X' % (ZP_OWN + 1), 'own_lr = &%02X' % (ZP_OWN + 2)]
    defs += ['BOX_OFFSET = %d' % BOX_OFFSET, 'WAVES_ORG = &%04X' % WAVES_ORG, 'SPRITE4_ORG = &%04X' % SPRITE4_ORG, '']
    open(out_defs, 'w').write('\n'.join(defs))
    open(out_boot, 'w').write('\n'.join(boot) + '\n')

if __name__ == '__main__':
    main()
