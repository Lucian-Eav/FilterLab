"""Rebuild the v4.1 original assets from geometry, signals and fixed seeds.

Run from any directory with Python, NumPy, SciPy and Pillow installed.
The archived historical course and extension files are separate inputs.
"""
import csv
import math
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import io, signal

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"


def mountain_scene():
    """Twilight on a fjord. All silhouettes are analytic or seeded geometry."""
    w, h, shore = 720, 480, 302
    y, x = np.mgrid[:h, :w]
    t = np.minimum(y / shore, 1)[..., None]
    sky = (1-t)*np.array([58, 84, 119]) + t*np.array([249, 189, 131])
    glow = np.exp(-((x-515)**2+(y-158)**2)/(2*91**2))[..., None]
    sky += glow * [24, 17, 3]
    scene = Image.fromarray(np.uint8(np.clip(sky, 0, 255)))
    pen = ImageDraw.Draw(scene)
    pen.ellipse((492, 135, 538, 181), fill=(255, 226, 163))
    # Control points, plus smaller undulations within the outlines.
    anchors = [
        ([191, 161, 185, 131, 196, 150, 180, 134, 165], (155, 143, 151), 3),
        ([188, 137, 196, 168, 221, 203, 226, 183, 169], (105, 112, 138), 6),
        ([182, 211, 236, 208, 256, 245, 259, 206, 190], (74, 92, 112), 5),
        ([231, 223, 259, 264, 284, 270, 263, 245, 219], (45, 69, 81), 4),
    ]
    for layer, (heights, color, amplitude) in enumerate(anchors):
        u = np.arange(w)
        outline = np.interp(u, np.linspace(0, w-1, len(heights)), heights)
        outline += amplitude*(np.sin(.055*u+layer)+.47*np.cos(.12*u+layer))
        points = [(int(i), int(v)) for i, v in enumerate(outline)]
        pen.polygon(points+[(w-1, shore), (0, shore)], fill=color)

    rng = np.random.default_rng(401)
    for px in range(0, w, 3):
        height = int(rng.integers(3, 14))
        base = 287+round(3*math.sin(px/65))
        pen.polygon([(px-3, base), (px, base-height), (px+3, base)], fill=(38, 61, 70))
        pen.line((px, base, px, shore), fill=(38, 61, 70))
    # A reflection with short ripples gives frequency and edge filters some fine detail.
    a = np.array(scene)
    line = y[shore:]-shore
    mirror_y = np.clip(shore-1-(line*1.40).astype(int), 0, shore-1)
    drift = np.round(3*np.sin(.29*line+np.sin(x[shore:]/47))).astype(int)
    reflected = a[mirror_y, np.clip(x[shore:]+drift, 0, w-1)].astype(float)
    water = .58*reflected+.42*np.array([55, 89, 104])
    water += (3*np.sin(line*1.01+x[shore:]*.009))[..., None]
    a[shore:] = np.uint8(np.clip(water, 0, 255))
    scene = Image.fromarray(a)
    pen = ImageDraw.Draw(scene)
    for _ in range(240):
        px, py = int(rng.integers(w)), int(rng.integers(shore+2, h))
        color = np.clip(a[py, px].astype(int)+rng.integers(2, 14), 0, 255)
        pen.line((px, py, px+int(rng.integers(3, 25)), py), fill=tuple(map(int, color)))
    # A cabin and reflected windows near the far shoreline.
    pen.rectangle((162, 278, 186, 291), fill=(108, 71, 58))
    pen.polygon([(158, 279), (174, 268), (190, 279)], fill=(43, 51, 59))
    for px in (165, 177):
        pen.rectangle((px, 281, px+4, 286), fill=(247, 190, 109))
    return scene


def scan_sheet():
    """Perspective photograph simulation with known clockwise paper corners."""
    pw, ph = 520, 660
    paper = Image.new("RGB", (pw, ph), (246, 239, 216))
    draw = ImageDraw.Draw(paper)
    ink, muted = (44, 69, 80), (143, 100, 66)
    draw.rectangle((36, 34, 45, 78), fill=muted)
    draw.text((60, 30), "SIGNAL STUDIES", fill=ink, font_size=31)
    draw.text((61, 68), "FIELD NOTEBOOK   /   04", fill=muted, font_size=15)
    for top, title, f in [(118, "01    Damped oscillation", .103),
                           (294, "02    Two nearby frequencies", .137)]:
        draw.text((37, top), title, fill=ink, font_size=18)
        for i in range(38, 485, 17):
            draw.line((i, top+34, i, top+139), fill=(182, 193, 178))
        for j in range(top+34, top+140, 15):
            draw.line((38, j, 483, j), fill=(182, 193, 178))
        trace = []
        for i in range(446):
            amp = 39*math.exp(-i/239) if top==118 else 34*math.cos(i*.014)
            trace.append((i+38, round(top+85-amp*math.sin(f*i))))
        draw.line(trace, fill=(130, 65, 57), width=3)
    draw.text((38, 480), "03    Sample marks", fill=ink, font_size=18)
    for i in range(25):
        xx = 44+18*i
        draw.line((xx, 568, xx, 568-round(15+23*(1+math.sin(i*.63)))), fill=ink, width=3)
    draw.line((38, 569, 482, 569), fill=muted, width=2)
    draw.text((38, 608), "FilterLab   /   signal and image experiments", fill=ink, font_size=15)

    width, height = 840, 720
    corners = [(166, 75), (659, 35), (720, 633), (95, 678)]
    source = [(0, 0), (pw-1, 0), (pw-1, ph-1), (0, ph-1)]
    matrix, target = [], []
    for (x, y), (u, v) in zip(corners, source):
        matrix += [[x,y,1,0,0,0,-u*x,-u*y], [0,0,0,x,y,1,-v*x,-v*y]]
        target += [u,v]
    warp = np.linalg.solve(matrix, target)
    shadow = Image.new("L", (width, height))
    ImageDraw.Draw(shadow).polygon([(x+12,y+14) for x,y in corners], fill=145)
    shadow = np.asarray(shadow.filter(ImageFilter.GaussianBlur(10)))/255
    yy, xx = np.mgrid[:height, :width]
    grain = (3*np.sin(yy*.13+np.sin(xx*.015))+2*np.cos(yy*.32+xx*.014))
    desk = (np.array([92, 75, 64])+grain[...,None])*(1-.48*shadow[...,None])
    desk = Image.fromarray(np.uint8(desk))
    page = paper.convert("RGBA").transform(desk.size, Image.Transform.PERSPECTIVE, warp,
                                           Image.Resampling.BICUBIC)
    raw = np.array(page)
    falloff = .80+.16*xx/width+.05*np.cos(yy/height*math.pi)
    raw[..., :3] = np.uint8(raw[..., :3].astype(float)*falloff[...,None])
    desk.paste(Image.fromarray(raw), mask=page.getchannel("A"))
    return desk


def app_icon():
    icon = Image.new("RGBA", (256, 256))
    d = ImageDraw.Draw(icon)
    d.rounded_rectangle((5, 5, 250, 250), radius=53, fill=(28, 49, 70))
    d.arc((43, 43, 213, 213), 23, 335, fill=(110, 180, 186), width=12)
    wave = [(x, round(131-39*math.sin((x-74)/19)*math.exp(-((x-136)/59)**2)))
            for x in range(37, 219)]
    d.line(wave, fill=(255, 202, 130), width=15, joint="curve")
    return icon


def course_matrices():
    """An off-centre cross and additive uniform white noise, in double precision."""
    yy, xx = np.mgrid[:64, :80]
    cross = (((xx >= 32) & (xx < 43) & (yy >= 9) & (yy < 53)) |
             ((yy >= 25) & (yy < 36) & (xx >= 14) & (xx < 65))).astype(float)
    # Integer recurrence keeps the exact samples reproducible across RNG libraries.
    state, samples = 410036, []
    for _ in range(cross.size):
        state = (1664525*state+1013904223) % 2**32
        samples.append((state/2**32-.5)*.7)
    return cross, cross+np.array(samples).reshape(cross.shape)


def course_metrics(x, xn):
    # The numeric filter coefficients are shared model inputs. SciPy implements the
    # recurrence and frequency response independently of the production C++ code.
    model = (ROOT/"src"/"course_design.inc").read_text(encoding="utf-8")
    pairs = re.findall(r"\{\{([^{}]+)\},\{([^{}]+)\}\}", model)
    assert len(pairs) == 3
    fields = []
    for idx, (num, den) in enumerate(pairs):
        b, a = (np.array([float(t) for t in seq.split(",") if t.strip()])
                for seq in (num, den))
        gain = float(b.sum()/a.sum())
        step = signal.lfilter(b, a, np.ones(320))
        omega = np.linspace(0, np.pi, 4097)
        _, response = signal.freqz(b, a, worN=omega)
        delay = -np.gradient(np.unwrap(np.angle(response)), omega)
        delay = delay[:int(.36*4096)+1]
        clean, noisy = [signal.lfilter(b, a, signal.lfilter(b, a, data, axis=1), axis=0)
                        for data in (x, xn)]
        if idx == 0:
            limit = min(8, min(x.shape)//4)
            hh, ww = x.shape[0]-limit, x.shape[1]-limit
            def distortion(d):
                dy, dx = d
                return np.mean((x[:hh, :ww]-clean[dy:dy+hh, dx:dx+ww]/gain**2)**2)
            shift = min(((i,j) for i in range(limit+1) for j in range(limit+1)), key=distortion)
        else:
            shift = ((len(b)-1)//2,)*2
        fields.append((gain, max(0., step.max()-gain), shift, clean, noisy, delay))
    hh = x.shape[0]-max(f[2][0] for f in fields)
    ww = x.shape[1]-max(f[2][1] for f in fields)
    rows = []
    for i, (gain, overshoot, (dy,dx), clean, noisy, delay) in enumerate(fields, start=1):
        ref = x[:hh, :ww]
        nc, cc = [img[dy:dy+hh, dx:dx+ww] for img in (noisy,clean)]
        rows.append((i, gain, overshoot, dy, dx, np.mean((x-noisy)**2), np.mean((ref-nc)**2),
                     np.mean((ref-nc/gain**2)**2), np.mean((ref-cc/gain**2)**2),
                     np.mean(delay), np.std(delay, ddof=1)))
    return rows


def main():
    ASSETS.mkdir(exist_ok=True)
    mountain_scene().save(ASSETS/"ridge-original.png")
    scan_sheet().save(ASSETS/"scan-demo.jpg", quality=94, subsampling=0)
    app_icon().save(ASSETS/"FilterLab.ico", sizes=[(n,n) for n in (16,24,32,48,64,128,256)])
    clean, noisy = course_matrices()
    # MAT Level 4 has no creation timestamp; byte-for-byte regenerations are possible.
    io.savemat(ASSETS/"plus.mat", {"x": clean, "xn": noisy}, format="4")
    rows = course_metrics(clean, noisy)
    columns = "filter dc overshoot dy dx raw_mse aligned_mse gain_mse shape_mse gd_mean gd_std".split()
    for path in (ASSETS/"course-reference.tsv", ROOT/"tests"/"course-reference.tsv"):
        with path.open("w", encoding="utf-8", newline="") as f:
            writer = csv.writer(f, delimiter="\t", lineterminator="\n")
            writer.writerow(columns)
            writer.writerows([[format(v, ".17g") for v in row] for row in rows])


if __name__ == "__main__":
    main()
