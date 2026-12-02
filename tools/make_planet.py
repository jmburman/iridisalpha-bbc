"""Convert a C64 Iridis Alpha planet into BBC MODE 2 data for sideways RAM.

Usage: python3 -I tools/make_planet.py <planet number 1-5> <out.bin>

Output layout (loaded at &8000 in a sideways RAM bank):
  &8000  upper tiles: 64 chars ($40-$7F) x 16 bytes. Each C64 multicolour
         char is 4 fat pixels x 8 lines = 2 MODE 2 bytes x 8 lines, stored as
         the left byte column (8 bytes, top to bottom) then the right one.
  &8400  lower tiles: the same chars flipped vertically (the C64 draws the
         lower planet with an inverted copy of the charset).
  &8800  surface map: 4 layers (top first) x 1024 char codes, minus $40.
The surface wraps after 984 chars; the C64 data repeats the first 40 after.

C64 multicolour bit pairs become MODE 2 logical colours:
  00 -> 0 (background), 01 -> 1 ($D022), 10 -> 2 ($D023), 11 -> 3 (char colour).
The palette for logical colours 1-3 is set per planet at run time.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import c64mem

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'c64', 'src', 'graphics')

def mode2_byte(left, right):
    lb = ((left & 8) << 4) | ((left & 4) << 3) | ((left & 2) << 2) | ((left & 1) << 1)
    rb = ((right & 8) << 3) | ((right & 4) << 2) | ((right & 2) << 1) | (right & 1)
    return lb | rb

def tile(rows):
    """rows: 8 C64 bytes -> 16 MODE 2 bytes (left column then right column)."""
    left, right = [], []
    for b in rows:
        px = [(b >> (6 - 2 * i)) & 3 for i in range(4)]
        left.append(mode2_byte(px[0], px[1]))
        right.append(mode2_byte(px[2], px[3]))
    return left + right

def main():
    planet = int(sys.argv[1])
    out = sys.argv[2]
    mem, labels = c64mem.load([os.path.join(SRC, 'planet_surface.asm'),
                               os.path.join(SRC, 'planet_textures.asm')])
    charset = labels['planet%dCharset' % planet]
    data = bytearray()
    for flip in (False, True):
        for ch in range(64):
            rows = list(mem[charset + ch * 8: charset + ch * 8 + 8])
            if flip:
                rows.reverse()
            data += bytes(tile(rows))
    # The surface layout comes from GenPlan at run time on the C64; the
    # source carries the planet the original binary had generated.
    for layer in range(4):
        base = labels['planetSurfaceData'] + layer * 0x400
        for i in range(1024):
            ch = mem[base + i]
            if not 0x40 <= ch < 0x80:
                ch = 0x60          # sky
            data.append(ch - 0x40)
    open(out, 'wb').write(data)

if __name__ == '__main__':
    main()
