"""Draw the two original FilterLab field-study illustrations and a known interference."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
W, H = 768, 512
SCALE = 3
SKY, SEA, FOAM, SUN = "#9abbb6", "#547b83", "#c9c5a0", "#d39976"
LAND, ROCK, INK, LIGHT = "#58837e", "#42616b", "#364f61", "#d9caa9"


def landscape():
    canvas = Image.new("RGB", (W * SCALE, H * SCALE), SKY)
    draw = ImageDraw.Draw(canvas)

    def points(coords):
        return [(round(x * SCALE), round(y * SCALE)) for x, y in coords]

    def polygon(coords, color):
        draw.polygon(points(coords), fill=color)

    def line(coords, color, width=2):
        draw.line(points(coords), fill=color, width=round(width * SCALE), joint="curve")

    def circle(box, color):
        draw.ellipse(tuple(round(v * SCALE) for v in box), fill=color)

    def text(x, y, content, size, color):
        draw.text((x * SCALE, y * SCALE), content, font=ImageFont.load_default(size=size * SCALE),
                  fill=color, stroke_width=0)

    circle((424, 61, 640, 277), SUN)
    for y, width in [(214, 19), (236, 7), (250, 10)]:
        polygon([(400, y), (656, y), (656, y + width), (400, y + width)], SKY)
    polygon([(0, 252), (84, 241), (120, 245), (160, 231), (193, 234), (243, 222), (312, 241),
             (348, 235), (378, 248), (429, 244), (478, 252), (539, 249), (625, 255),
             (768, 242), (768, 310), (0, 310)], LAND)
    polygon([(0, 261), (768, 261), (768, 512), (0, 512)], SEA)
    for i in range(35):
        x = (i * 139 + 41) % 792 - 22
        y = 272 + ((i * 31) % 112)
        line([(x, y), (x + 6 + i % 18, y), (x + 18 + i % 28, y - 1)], "#89a79b", 1.3)
    polygon([(0, 336), (66, 314), (133, 305), (174, 310), (200, 296), (275, 284),
             (321, 291), (366, 273), (448, 286), (491, 304), (535, 319), (562, 326),
             (516, 340), (444, 342), (363, 365), (289, 386), (173, 413), (0, 418)], ROCK)
    polygon([(0, 330), (66, 312), (133, 302), (174, 308), (207, 292), (275, 279),
             (323, 286), (364, 269), (416, 274), (449, 283), (480, 297), (407, 297),
             (373, 306), (315, 310), (272, 335), (209, 341), (130, 362), (0, 386)], LAND)
    for x,y in [(94,340),(150,326),(235,323),(281,309),(368,294)]:
        line([(x,y),(x+11,y-3),(x+20,y-3)], "#8ca390", 2)
    # Lighthouse at the point, with a thin railing and three distinct windows.
    polygon([(334, 279), (346, 177), (373, 177), (384, 279)], LIGHT)
    polygon([(341, 221), (377, 221), (380, 244), (338, 244)], SUN)
    polygon([(346, 180), (372, 180), (371, 163), (347, 163)], INK)
    polygon([(351, 165), (356, 165), (356, 177), (351, 177)], FOAM)
    polygon([(359, 165), (366, 165), (366, 177), (359, 177)], FOAM)
    polygon([(340, 163), (359, 149), (379, 163)], INK)
    line([(359, 148), (359, 142)], INK)
    for x in [338, 345, 374, 380]:
        line([(x, 174), (x, 183)], INK, 1.4)
    for y in [175, 184]:
        line([(337, y), (382, y)], INK, 1.6)
    for x, y in [(358, 197), (357, 230), (355, 260)]:
        polygon([(x,y),(x+6,y),(x+6,y+11),(x,y+11)], INK)
    for x, y, sz in [(208,129,18),(242,113,10),(619,175,13)]:
        line([(x-sz,y-4),(x-3,y-2),(x,y+2),(x+5,y-2),(x+sz,y-6)], ROCK, 1.5)
    # Original coastal poster lettering. All type is drawn by Pillow's bundled face.
    polygon([(0, 405), (768, 405), (768, 512), (0, 512)], INK)
    text(31, 419, "NORTH POINT", 48, LIGHT)
    text(35, 480, "LIGHTHOUSE FIELD NOTES", 12, "#a5b6ab")
    text(604, 465, "FL / COAST 01", 13, LIGHT)
    line([(571, 422), (732, 422)], "#82978d", 1)
    return canvas.resize((W, H), Image.Resampling.LANCZOS)


def craft():
    # An original lighthouse icon with a large silhouette so its features survive 24-grid sampling.
    size = 480
    im = Image.new("RGB", (size, size), "#8dc1de")
    d = ImageDraw.Draw(im)
    d.ellipse((263, 62, 390, 189), fill="#f5c95d")
    d.rectangle((0, 290, 480, 480), fill="#5891bc")
    d.polygon([(0,388),(61,353),(106,352),(159,322),(250,309),(315,337),(392,365),
               (420,389),(480,405),(480,480),(0,480)], fill="#2a6051")
    d.polygon([(161,326),(185,143),(252,143),(279,326)],fill="#f6f4ec")
    d.polygon([(177,201),(260,201),(267,247),(171,247)],fill="#bc4149")
    d.rectangle((182,102,254,147),fill="#20202a")
    d.rectangle((196,111,210,139),fill="#f5c95d")
    d.rectangle((222,111,239,139),fill="#f5c95d")
    d.polygon([(164,106),(218,60),(273,106)],fill="#bc4149")
    d.rectangle((168,145,268,156),fill="#20202a")
    d.rectangle((205,273,230,324),fill="#20202a")
    for x,y,w in [(25,316,48),(332,308,61),(371,335,40),(65,338,30)]:
        d.rectangle((x,y,x+w,y+5),fill="#f6f4ec")
    return im


if __name__ == "__main__":
    clean = landscape()
    clean.save(ROOT / "moire" / "clean.png")
    x, y = np.meshgrid(np.arange(W), np.arange(H))
    wave = 34 * np.cos(2 * np.pi * (72 * x / W - 32 * y / H))
    noisy = np.clip(np.rint(np.asarray(clean) + wave[:, :, None]), 0, 255).astype("uint8")
    Image.fromarray(noisy).save(ROOT / "moire" / "input.png")
    craft().save(ROOT / "beads" / "input.png")
