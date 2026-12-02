"""Generate a small, lossless-color GIF comparison directly from the native result."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parents[1]
folder=ROOT/"moire"
before=Image.open(folder/"input.png").convert("RGB").resize((648,432),Image.Resampling.LANCZOS)
after=Image.open(folder/"result.png").convert("RGB").resize((648,432),Image.Resampling.LANCZOS)
font=ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc",24)
small=ImageFont.truetype("C:/Windows/Fonts/msyh.ttc",15)
frames=[]
times=[]
for pos,ms in [(0,1500)]+[(v,70) for v in range(27,648,27)]+[(648,1900)]:
    page=Image.new("RGB",(688,536),"#F4EFE5")
    d=ImageDraw.Draw(page)
    d.text((20,10),"FilterLab  /  频域画笔",font=font,fill="#172E36")
    d.text((485,23),"合成屏摄条纹示例",font=small,fill="#365F61")
    page.paste(before,(20,61))
    if pos:
        page.paste(after.crop((0,0,pos,432)),(20,61))
    if 0<pos<648:
        d.line((20+pos,61,20+pos,492),fill="#ffffff",width=3)
    d.text((20,503),"处理前" if not pos else ("处理后" if pos==648 else "左：处理后   /   右：处理前"),
           font=small,fill="#172E36")
    frames.append(page)
    times.append(ms)
palette=frames[0].quantize(240)
frames=[im.quantize(palette=palette,dither=Image.Dither.NONE) for im in frames]
frames[0].save(folder/"preview.gif",save_all=True,append_images=frames[1:],duration=times,loop=0,optimize=True)
