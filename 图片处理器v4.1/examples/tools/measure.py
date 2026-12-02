"""Measure both PNGs on a shared FFT amplitude scale, then check the bead export."""
import csv
import json
import re
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Circle

ROOT = Path(__file__).resolve().parents[1]


def luma(path):
    return np.asarray(Image.open(path).convert("RGB"), dtype=float) @ [.2126, .7152, .0722]


def measure():
    folder = ROOT / "moire"
    clean = luma(folder / "clean.png")
    rows = {}
    pair = []
    for name in ["input", "result"]:
        lum = luma(folder / f"{name}.png")
        h, w = lum.shape
        fft = np.fft.fft2(lum - lum.mean())
        normalized = np.abs(fft) / (w * h)
        # Each member of the conjugate pair carries half of the sinusoid's amplitude.
        amplitude = 2 * normalized[-32, 72]
        rows[name] = {"target_sinusoid_amplitude_DN": float(amplitude),
                      "luma_RMSE_to_clean_DN": float(np.sqrt(np.mean((lum-clean)**2)))}
        pair.append(20 * np.log10(np.maximum(np.fft.fftshift(normalized), 1.e-12)))
    attenuation = 20 * np.log10(rows["input"]["target_sinusoid_amplitude_DN"] /
                                rows["result"]["target_sinusoid_amplitude_DN"])
    data = {"dimensions_px": [w,h], "fx_cycles_per_px": 72/w, "fy_down_cycles_per_px": -32/h,
            "target_bin": [72,-32], "attenuation_dB": float(attenuation), **rows}
    (folder / "metrics.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    assert rows["result"]["luma_RMSE_to_clean_DN"] < rows["input"]["luma_RMSE_to_clean_DN"]
    assert attenuation > 35
    plt.rcParams.update({"font.family":"DejaVu Sans","font.size":10,"axes.labelcolor":"#293d48",
                         "axes.edgecolor":"#5f747e", "xtick.color":"#344851","ytick.color":"#344851"})
    fig, axes = plt.subplots(1, 2, figsize=(10.5, 4.3), constrained_layout=True)
    for ax, panel, title in zip(axes, pair, ["Input", "Native brush result"]):
        # imshow extent denotes edges, not pixel centers. Image-space y increases down.
        im = ax.imshow(panel, extent=(-.5-.5/w,.5-.5/w,.5-.5/h,-.5-.5/h),
                       vmin=-65, vmax=25, cmap="magma", interpolation="nearest", aspect="equal")
        ax.set(xlim=(-.18,.18), ylim=(.14,-.14), xlabel="$f_x$  [cycles / pixel]",
               title=title, xticks=[-.15,-.075,0,.075,.15], yticks=[-.1,0,.1])
        for sign in (-1,1):
            ax.add_patch(Circle((sign*72/w, -sign*32/h), .012, color="#7df6d8", fill=False, lw=1.35))
    axes[0].set_ylabel("$f_y$  [cycles / pixel, positive down]")
    fig.colorbar(im, ax=axes, shrink=.88, label=r"$20\log_{10}(|F|/(WH))$  [dB re 1 DN]")
    fig.savefig(folder / "spectrum-comparison.png", dpi=150, facecolor="white")
    plt.close(fig)
    return data


def beads():
    folder = ROOT / "beads"
    with (folder / "材料清单.csv").open(encoding="utf-8-sig", newline="") as f:
        counts = {r["色号"]: int(r["数量"]) for r in csv.DictReader(f)}
    cells = re.findall(r"<td\b[^>]*>(\d\d)</td>", (folder / "拼豆图纸.html").read_text("utf-8"))
    assert Counter(cells) == counts and len(cells) == 24 * 24 and len(counts) == 8
    return len(cells)


if __name__ == "__main__":
    print(json.dumps(measure(), indent=2))
    print(f"{beads()} bead cells match CSV.")
