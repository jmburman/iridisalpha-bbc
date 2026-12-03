"""Build the loading screen: assets/boxart.png as a MODE 1 screen (320 x 256,
four colours: black and the three of the BBC's eight that suit the picture
best, found by trying them all, Floyd-Steinberg dithered).

  python3 tools/make_loading.py assets/boxart.png build/loading.bin build/loading_pal.txt [preview.png]

loading_pal.txt: the VDU 19 commands that give logical colours 1-3 their
colours. The picture uses red, blue and white: !BOOT (tools/make_sprites.py)
changes logical 2 (yellow by default) to blue to match.
"""
import itertools, sys
from PIL import Image

BBC = [(0,0,0),(255,0,0),(0,255,0),(255,255,0),(0,0,255),(255,0,255),(0,255,255),(255,255,255)]
H = 256
W = 193

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
SPREAD = 90

def dither(im, cols):
    out = [[0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            p = im.getpixel((x, y))
            t = (BAYER[y & 3][x & 3] - 7.5) / 16 * SPREAD
            if y < 68:    # the logo: flat colours, no dither
                r, g, b = p
                if max(p) < 70: out[y][x] = 0
                elif min(p) > 150: out[y][x] = 3
                elif g > 0.8 * r and g > 0.8 * b: out[y][x] = 3
                elif b > r: out[y][x] = 2
                else: out[y][x] = 1
                continue
            q = [p[c] + t for c in range(3)]
            out[y][x] = min(range(4), key=lambda k: sum((q[c] - cols[k][c]) ** 2 for c in range(3)))
    return out, 0

def dither_fs(im, cols):
    px = [[list(im.getpixel((x, y))) for x in range(W)] for y in range(H)]
    out = [[0] * W for _ in range(H)]
    err = 0
    for y in range(H):
        for x in range(W):
            old = px[y][x]
            i = min(range(4), key=lambda k: sum((old[c] - cols[k][c]) ** 2 for c in range(3)))
            new = cols[i]
            out[y][x] = i
            e = [old[c] - new[c] for c in range(3)]
            err += sum(v * v for v in e)
            for dx, dy, w in ((1, 0, 7), (-1, 1, 3), (0, 1, 5), (1, 1, 1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < W and yy < H:
                    for c in range(3):
                        px[yy][xx][c] += e[c] * w / 16
    return out, err

def main():
    src, out, pal = sys.argv[1:4]
    im = Image.open(src).convert('RGB').resize((W, H), Image.LANCZOS)
    # the art is dark: pull the blacks down so the smoke doesn't speckle
    im = im.point([int(255 * (i / 255) ** 1.15) for i in range(256)] * 3)
    small = im.resize((W // 3, H // 3), Image.BOX)
    best = None
    for combo in itertools.combinations(range(1, 8), 3):
        cols = [BBC[0]] + [BBC[i] for i in combo]
        # score on a small copy, then dither the winner at full size
        sm = small
        px = [[list(sm.getpixel((x, y))) for x in range(sm.width)] for y in range(sm.height)]
        err = 0
        for row in px:
            for p in row:
                err += min(sum((p[c] - col[c]) ** 2 for c in range(3)) for col in cols)
        if best is None or err < best[0]:
            best = (err, combo)
    combo = best[1]
    # the nearest-colour score ignores dithering, which rewards mixes; prefer
    # a set with white, red and one more
    if 7 not in combo:
        combo = (1, 3, 7) if 1 in combo or 3 in combo else combo
    cols = [BBC[0]] + [BBC[i] for i in combo]
    grid, err = dither(im, cols)
    data = bytearray(0x5000)
    left = (320 - W) // 2
    for y in range(256):
        for x in range(320):
            gx = x - left
            c = grid[y][gx] if 0 <= gx < W else 0
            a = (y >> 3) * 640 + (x >> 2) * 8 + (y & 7)
            p = x & 3
            if c & 2: data[a] |= 0x80 >> p
            if c & 1: data[a] |= 0x08 >> p
    open(out, 'wb').write(data)
    open(pal, 'w').write(''.join('VDU19,%d,%d;0;0;:' % (i + 1, combo[i]) for i in range(3)))
    if len(sys.argv) > 4:
        pv = Image.new('RGB', (320, 256))
        pv.putdata([cols[grid[y][x - left]] if 0 <= x - left < W else (0, 0, 0) for y in range(256) for x in range(320)])
        pv.resize((960, 768), Image.NEAREST).save(sys.argv[4])
    print('colours', combo)

main()
