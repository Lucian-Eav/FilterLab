"""Prepare offline HyperFrames scenes and an original synthesized soundtrack."""
import argparse
import csv
import json
from pathlib import Path
import shutil
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[1]
PAPER = "#F4EFE5"
INK = "#172E36"
TEAL = "#365F61"
LINE = "#A8B9AE"
ACCENT = "#B14D37"
MINT = "#B9E4C5"
SIZE = (1280, 720)
FONT = Path("C:/Windows/Fonts")
TIMING = {"moire": [0, 5, 11, 17, 23, 30], "beads": [0, 4, 9, 14, 19]}


def text(draw, pos, string, size, color=INK, bold=False, mono=False):
    font = FONT / ("consola.ttf" if mono else ("msyhbd.ttc" if bold else "msyh.ttc"))
    draw.text(pos, string, font=ImageFont.truetype(str(font),size), fill=color, anchor="lt")


def frame(index, total, topic, dark=False):
    bg, fg = (INK,PAPER) if dark else (PAPER,INK)
    im = Image.new("RGB", SIZE, bg)
    d = ImageDraw.Draw(im)
    text(d,(52,32),"FilterLab",32,fg,True)
    d.line((224,35,224,63), fill=LINE,width=1)
    text(d,(246,40),topic,19,fg)
    text(d,(990,41),"FIELD NOTES  /  4.1",20,fg,mono=True)
    d.line((52,84,1228,84),fill=LINE)
    d.line((52,658,1228,658),fill=LINE)
    text(d,(52,674),"FILTERLAB   /   COASTAL SERIES",16,fg,mono=True)
    text(d,(1128,670),f"{index:02d} / {total:02d}",19,fg,mono=True)
    return im,d


def image(path):
    return Image.open(path).convert("RGB")


def picture(im, art, box, mode="fit", nearest=False):
    x,y,w,h=box
    interp = Image.Resampling.NEAREST if nearest else Image.Resampling.LANCZOS
    if mode=="fit":
        art = ImageOps.contain(art,(w,h),method=interp)
        im.paste(art,(x+(w-art.width)//2,y+(h-art.height)//2))
    else:
        art = ImageOps.fit(art,(w,h),method=interp)
        im.paste(art,(x,y))


def title(d, tag, lines, hint, dark=False):
    text(d,(54,156),tag,20, MINT if dark else ACCENT,mono=True)
    for k,line in enumerate(lines):
        text(d,(50,221+78*k),line,65,PAPER if dark else INK,True)
    for k,line in enumerate(hint):
        text(d,(54,432+43*k),line,25,PAPER if dark else TEAL)


def corner(d,x,y,rad, color):
    d.ellipse((x-rad,y-rad,x+rad,y+rad),outline=color,width=3)
    for dx,dy in [(0,-1),(1,0),(0,1),(-1,0)]:
        d.line((x+dx*(rad+1),y+dy*(rad+1),x+dx*(rad+7),y+dy*(rad+7)),fill=color,width=2)


def moire(staging):
    folder=ROOT/"moire"
    original, result = image(folder/"input.png"), image(folder/"result.png")
    spec = image(folder/"spectrum.png")
    metrics=json.loads((folder/"metrics.json").read_text("utf-8"))
    amp=lambda name:metrics[name]["target_sinusoid_amplitude_DN"]
    def page(n,dark=False):
        return frame(n,5,"图像实验  /  去条纹",dark)
    im,d=page(1)
    title(d,"01   /   SCREEN STUDY",["斜纹藏在","哪两个点？"],["一张合成屏摄图，","一对频谱亮点。"])
    picture(im,original,(540,128,688,459))
    text(d,(540,611),"输入  /  原创灯塔海报叠加周期条纹",21,TEAL)
    im.save(staging/"s0.png")
    im,d=page(2,True)
    title(d,"02   /   FOURIER PLANE",["看频谱，","找对称点"],["中央是直流。右上与左下","这两个亮点来自斜条纹。"],True)
    # Crop 384 by 256 source bins; exactly 1.75 screen pixels per source bin.
    crop=(192,128,576,384)
    picture(im,spec.crop(crop),(548,138,672,448),mode="cover")
    for bx,by in [(456,224),(312,288)]:
        corner(d,round(548+(bx-crop[0])*1.75),round(138+(by-crop[1])*1.75),18,MINT)
    text(d,(548,608),"(+0.09375, -0.0625) 周期/像素；纵轴向下",21,PAPER)
    im.save(staging/"s1.png")
    im,d=page(3)
    text(d,(53,108),"点一下右上亮点",42,INK,True)
    text(d,(53,175),"照片编辑器 → 频域画笔",25,TEAL)
    # Crop only the unused bottom portion; leave toolbar, controls, spectrum and result intact.
    ui=image(folder/"workspace.png").crop((15,47,1310,636))
    picture(im,ui,(52,217,954,413),mode="fit")
    text(d,(1021,245),"半径",22,TEAL)
    text(d,(1018,285),"0.012",46,INK,True)
    text(d,(1021,349),"周期 / 像素",19,TEAL)
    d.line((1022,404,1212,404),fill=LINE,width=2)
    text(d,(1021,437),"对称位置",23,INK)
    text(d,(1021,478),"自动同步",23,INK)
    im.save(staging/"s2.png")
    im,d=page(4)
    text(d,(51,111),"同一片海岸，处理前后",43,INK,True)
    text(d,(54,191),"输入  /  周期干扰",23,ACCENT,True)
    text(d,(651,191),"输出  /  原生画笔结果",23,TEAL,True)
    picture(im,original,(52,236,574,382))
    picture(im,result,(649,236,574,382))
    im.save(staging/"s3.png")
    im,d=page(5,True)
    text(d,(54,132),"05   /   MEASUREMENT",20,MINT,mono=True)
    text(d,(50,187),"这一对峰，弱了多少？",52,PAPER,True)
    text(d,(51,295),f"{metrics['attenuation_dB']:.1f}",126,MINT,True)
    text(d,(366,364),"dB",54,MINT,True)
    text(d,(56,480),"目标条纹幅值",28,PAPER)
    text(d,(55,536),f"{amp('input'):.2f} → {amp('result'):.4f} DN",35,PAPER,True)
    picture(im,result.crop((221,81,551,320)),(714,161,509,371),mode="cover")
    text(d,(715,555),"本次合成样例  /  灯塔局部",21,PAPER)
    text(d,(54,613),"下载原图、频谱和参数，亲自点一次。",23,PAPER)
    im.save(staging/"s4.png")


def beads(staging):
    folder=ROOT/"beads"
    original, pattern=image(folder/"input.png"), image(folder/"result.png")
    def page(n,dark=False):
        return frame(n,4,"手作实验  /  拼豆",dark)
    im,d=page(1)
    title(d,"01   /   BEAD STUDY",["把灯塔","拼出来"],["一张原创插画，变成","有色号的 24 × 24 图纸。"])
    picture(im,original,(665,117,502,502))
    im.save(staging/"s0.png")
    im,d=page(2)
    text(d,(52,111),"图纸宽度设为 24 格",43,INK,True)
    text(d,(53,181),"制作与输出 → 照片转拼豆图纸",25,TEAL)
    ui=image(folder/"workspace.png").crop((15,47,1310,701))
    picture(im,ui,(52,218,904,412))
    text(d,(970,268),"最多用色",23,TEAL)
    text(d,(970,307),"8 色",48,INK,True)
    text(d,(970,421),"裁剪选 0",24,INK)
    text(d,(970,464),"保留全图",24,TEAL)
    im.save(staging/"s1.png")
    im,d=page(3,True)
    title(d,"03   /   PALETTE",["576 颗豆","组成灯塔"],["材料清单会逐色计数。","其中天蓝色用了 268 颗。"],True)
    picture(im,pattern,(686,132,465,465),nearest=True)
    text(d,(685,608),"原生拼豆预览",21,PAPER)
    im.save(staging/"s2.png")
    im,d=page(4)
    title(d,"04   /   PRINT SHEET",["按格取豆，","照色号摆"],["点「导出整组」，打开图纸。","浏览器按 Ctrl+P 打印 A4。"])
    # The table is read from the native sheet, including its cell IDs and colors.
    import re
    cells = re.findall(r'<td style="background:(#[0-9A-F]+);color:([^"]+)">(\d+)</td>',
                       (folder/"拼豆图纸.html").read_text("utf-8"))
    assert len(cells)==576
    x0,y0,side=654,208,47
    text(d,(648,135),"编号图纸局部",29,INK,True)
    for i in range(10):
        text(d,(x0+i*side+10,y0-29),str(i+8),16,TEAL,mono=True)
    for j in range(8):
        text(d,(x0-32,y0+j*side+13),str(j+5),16,TEAL,mono=True)
        for i in range(10):
            color,fg,code=cells[(j+4)*24+i+7]
            x,y=x0+i*side,y0+j*side
            d.rectangle((x,y,x+side,y+side),fill=color,outline="#76807c")
            text(d,(x+11,y+13),code,21,fg,mono=True)
    text(d,(650,605),"第 5–12 行  /  第 8–17 列",21,TEAL)
    im.save(staging/"s3.png")


def sound(staging, cuts):
    sr=44100
    data=np.zeros(int(cuts[-1]*sr),dtype=np.float64)
    # Original sparse four-note motif. Every note is a sum of sine waves.
    for num,start in enumerate(cuts[:-1]):
        for k,freq in enumerate([261.626,329.628,391.995,523.251]):
            begin=int((start+.13+.32*k)*sr)
            t=np.arange(int(1.45*sr))/sr
            envelope=(1-np.exp(-t*53))*np.exp(-t*3.65)
            tone=(np.sin(2*np.pi*freq*t)+.22*np.sin(2*np.pi*freq*2*t))*envelope
            data[begin:begin+len(t)]+=tone*(.102 if (k+num)%4==0 else .051)
    with wave.open(str(staging/"sound.wav"),"wb") as out:
        out.setparams((1,2,sr,0,"NONE","not compressed"))
        out.writeframes((np.clip(data,-1,1)*32767).astype("<i2").tobytes())


def build(name, staging, gsap):
    staging.mkdir(parents=True,exist_ok=True)
    cuts=TIMING[name]
    (moire if name=="moire" else beads)(staging)
    sound(staging,cuts)
    shutil.copyfile(gsap,staging/"gsap.min.js")
    sections = []
    animation = []
    for i,t in enumerate(cuts[:-1]):
        sections.append(f'<div class="scene" id="s{i}"><img src="s{i}.png" alt="第 {i+1} 幕"></div>')
        if i:
            animation.append(f'tl.fromTo("#s{i}",{{opacity:0}},{{opacity:1,duration:.42,ease:"sine.inOut",immediateRender:false}},{t-.21});')
        animation.append(f'tl.fromTo("#s{i} img",{{scale:1.013}},{{scale:1,duration:2.4,ease:"power2.out",immediateRender:false}},{t});')
    html = f'''<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>FilterLab</title>
<style>*{{box-sizing:border-box}}body{{margin:0;background:#172e36}}#film{{width:1280px;height:720px;overflow:hidden;position:relative}}.scene{{position:absolute;inset:0;overflow:hidden}}.scene:not(:first-child){{opacity:0}}img{{width:100%;height:100%;display:block}}</style></head>
<body><div id="film" data-composition-id="{name}" data-width="1280" data-height="720" data-duration="{cuts[-1]}" data-start="0">{''.join(sections)}
<audio id="sound" src="sound.wav" data-track-index="2" data-start="0" data-duration="{cuts[-1]}"></audio>
</div><script src="gsap.min.js"></script><script>window.__timelines=window.__timelines||{{}};const tl=gsap.timeline({{paused:true}});{''.join(animation)}window.__timelines["{name}"]=tl;</script></body></html>'''
    (staging/"index.html").write_text(html,encoding="utf-8")
    (staging/"hyperframes.json").write_text('{"media":{"autoProxy":false}}\n',encoding="utf-8")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("name", choices=TIMING)
    p.add_argument("staging", type=Path)
    p.add_argument("gsap", type=Path)
    opts=p.parse_args()
    build(opts.name,opts.staging,opts.gsap)
