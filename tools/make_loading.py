"""Build the loading screen: assets/loading.png as a MODE 2 screen (160 x 256,
the 8 steady colours, dithered).

  python3 tools/make_loading.py assets/loading.png build/loading.bin [preview.png]
"""
import sys
from PIL import Image

# C64 colours (Pepto) -> BBC colours: one, or a pair drawn as a checker
# (a, b, share of b in sixteenths)
C64 = [(0,0,0),(255,255,255),(136,0,0),(170,255,238),(204,68,204),(0,204,85),(0,0,170),(238,238,119),
       (221,136,85),(102,68,0),(255,119,119),(51,51,51),(119,119,119),(170,255,102),(0,136,255),(187,187,187)]
TO_BBC = [(0,0,0),(7,7,0),(1,1,0),(6,6,0),(5,5,0),(2,2,0),(4,4,0),(3,3,0),
          (1,3,8),(1,1,0),(1,7,8),(0,7,4),(0,7,8),(2,3,8),(4,6,8),(7,0,4)]
W, H, TOP = 160, 200, 28

BBC = [(0,0,0),(255,0,0),(0,255,0),(255,255,0),(0,0,255),(255,0,255),(0,255,255),(255,255,255)]

def main():
    src, out = sys.argv[1:3]
    im = Image.open(src).convert('RGB').resize((W, H), Image.BOX)
    sp = im.load()
    def nearest(rgb):
        return min(range(16), key=lambda i: sum((rgb[k] - C64[i][k]) ** 2 for k in range(3)))
    BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    grid = [[0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            a, bb, share = TO_BBC[nearest(sp[x, y])]
            grid[y][x] = bb if BAYER[y & 3][x & 3] < share else a
    px = {}
    class P:
        def __getitem__(self, k): return grid[k[1]][k[0]]
    px = P()
    q = None
    data = bytearray(0x5000)
    for y in range(256):
        for col in range(80):
            b = 0
            for k in range(2):
                x = col * 2 + k
                yy = y - TOP
                c = px[x, yy] if 0 <= yy < H else 0
                # logical colour c (0-7), bit 3 clear: the pixel's bits 3..0 sit at bits 7-k, 5-k, 3-k, 1-k
                for bit in range(3):
                    if c & (1 << bit):
                        b |= 0x80 >> (k + 2 * (3 - bit))
            data[(y >> 3) * 640 + col * 8 + (y & 7)] = b
    open(out, 'wb').write(data)
    if len(sys.argv) > 3:
        pv = Image.new('RGB', (W, H))
        pv.putdata([BBC[grid[y][x]] for y in range(H) for x in range(W)])
        pv.resize((W * 4, H * 2), Image.NEAREST).save(sys.argv[3])

main()
