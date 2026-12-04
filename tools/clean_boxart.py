"""Make assets/boxart_clean.png from assets/boxart.png: remove the sticker,
the Commodore banner, the Llamasoft/Hewson logos and the byline, and put the
original game's IRIDIS ALPHA logo (assets/logo.png, 128x46) in the title area.

  python3 tools/clean_boxart.py assets/boxart.png assets/logo.png assets/boxart_clean.png
"""
import sys, random
from PIL import Image, ImageDraw, ImageFilter

src, logo, out = sys.argv[1:4]
random.seed(3)
im = Image.open(src).convert('RGB')
W, H = im.size
d = ImageDraw.Draw(im)

# title and byline: black, then the original logo scaled 5x with hard pixels
d.rectangle((0, 0, W, 258), fill=(0, 0, 0))
lg = Image.open(logo).convert('RGBA')
bg = Image.new('RGBA', lg.size, (0, 0, 0, 255))
lg = Image.alpha_composite(bg, lg).convert('RGB')
lg = lg.point([0 if i < 40 else i for i in range(256)] * 3)
# the supplied logo is cropped below IRIDIS: use the letters, draw ALPHA
word = lg.crop((8, 14, 126, 38)).resize((660, 134), Image.NEAREST)
im.paste(word, ((W - word.width) // 2, 6))
from PIL import ImageFont
f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 74)
txt = 'ALPHA'
gap = 26
ws = [d.textlength(c, font=f) for c in txt]
x = (W - (sum(ws) + gap * 4)) / 2
for c, w in zip(txt, ws):
    d.text((x, 150), c, font=f, fill=(255, 255, 255))
    x += w + gap

# stickers and logos: fill each row from the blurred picture just outside the
# patch (left edge to right edge), add a little noise, feather the join
blur = im.filter(ImageFilter.GaussianBlur(7))
def patch(shape):
    m = Image.new('L', im.size, 0)
    shape(ImageDraw.Draw(m))
    bb = m.getbbox()
    bl = blur.load()
    fill = im.copy()
    fp = fill.load()
    for y in range(bb[1], bb[3]):
        xs = [x for x in range(W) if m.getpixel((x, y))]
        if not xs:
            continue
        x0, x1 = min(xs), max(xs)
        l = bl[max(0, x0 - 10), y]
        r = bl[min(W - 1, x1 + 10), y]
        if x0 < 12:
            l = r
        if x1 > W - 12:
            r = l
        for x in xs:
            t = (x - x0) / max(1, x1 - x0)
            j = random.randint(-10, 10)
            fp[x, y] = tuple(max(0, min(255, int(l[c] * (1 - t) + r[c] * t) + j)) for c in range(3))
    im.paste(fill, (0, 0), m.filter(ImageFilter.GaussianBlur(4)))

patch(lambda g: g.ellipse((535, 440, 730, 640), fill=255))                  # sticker
m = Image.new('L', im.size, 0)
ImageDraw.Draw(m).polygon([(0, 785), (0, H), (200, H), (200, 900)], fill=255)
im.paste(Image.new('RGB', im.size, (50, 22, 20)), (0, 0), m.filter(ImageFilter.GaussianBlur(4)))  # Commodore
patch(lambda g: g.rectangle((160, 840, 610, H), fill=255))                  # logos, signature
im.save(out)
