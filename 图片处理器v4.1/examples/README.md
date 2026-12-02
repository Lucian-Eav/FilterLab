# 两个可以亲手复现的 FilterLab 实验

第一组用一张带斜纹的合成屏摄样图学习频域画笔。第二组把同一主题的原创灯塔插画做成一张 A4 拼豆图纸。下载 Release 中的 Windows 便携包，完整解压后运行 `FilterLab.exe`。两组输入都在 `examples` 里。

| 实验 | 视频 | 拿来就能用 |
| --- | --- | --- |
| 点掉屏幕上的斜纹 | [30 秒 MP4](moire/demo.mp4) · [动图](moire/preview.gif) | [带纹输入](moire/input.png) · [处理结果](moire/result.png) · [无纹参照](moire/clean.png) |
| 把灯塔做成拼豆 | [19 秒 MP4](beads/demo.mp4) | [原图](beads/input.png) · [图纸 PDF](beads/print-a4.pdf) · [材料 CSV](beads/材料清单.csv) |

## 给灯塔海报去条纹

![原图与原生频域画笔处理结果的移动分界线，左侧为处理后](moire/preview.gif)

1. 在首页「修图与修复」进入「照片编辑器」，用工具栏「打开照片」选择 `moire/input.png`。在左侧工具列表选择「频域画笔」。
2. 左侧参数下拉框选择「频率半径（周期/像素）」，输入 `0.012`，点「更新预览」。不透明度 `1`、边缘柔和度 `0.65`、保留直流 `1`、擦除模式 `0`。
3. 左侧频谱中的十字交点是直流。按**频谱图本身**的边缘量，点击距左边 **59.375%**、距上边 **43.75%** 的亮点。松开鼠标后，画笔也会抑制中心对称位置。截图里的白色小方块指示落笔位置。[原生窗口截图](moire/workspace.png)
4. 在顶部预览下拉框选择「处理结果」，点「另存当前图」，保存为 PNG。也可以选择频域蒙版观察两个对称的小孔。[原始频谱](moire/spectrum.png) · [画笔蒙版](moire/mask.png)

![处理前后的局部幅度谱，周期每像素，青色圆圈标出受抑制的两个频点](moire/spectrum-comparison.png)

图宽 768、高 512 像素，横轴向右，纵轴向下。合成时给每个 RGB 通道叠加 `34 cos(2π(72x/768 − 32y/512))` 个灰度级，再取整为 8 位图像。右上频点为 `(+0.09375, −0.0625)` 周期/像素，另一点为其相反数。上图给两个面板使用了相同色标，单位为相对 1 DN 的 dB。DN 表示 8 位像素数值的一个灰度级。

| 全幅 8 位亮度测量 | 输入 | 画笔输出 |
| --- | ---: | ---: |
| 目标频率的正弦幅值（DN） | 33.8476 | 0.00593 |
| 相对无纹参照的均方根误差（DN） | 23.8923 | 0.69772 |

用 `Y = 0.2126R + 0.7152G + 0.0722B` 构成亮度图，移除均值后计算二维 DFT。表中的幅值按 `2 × |F[−32, 72]| / (768 × 512)` 计算，输入输出的幅值比换算为 **75.13 dB 衰减**。该数值来自这张已知频率的合成样图。照片中不同位置的条纹方向或间距可能变化，手动落笔和保存为 JPEG 也会改变读数。[完整精度测量](moire/metrics.json)

## 把灯塔拼成 24 × 24 格

1. 在「制作与输出」选择「照片转拼豆图纸」，打开 `beads/input.png`。[原创输入](beads/input.png)
2. 把「图纸宽度（格）」设为 `24`，「最多用色」设为 `8`，「裁剪」设为 `0`（全图），无需手工补色。点「更新预览」。[原生窗口截图](beads/workspace.png) · [拼豆预览](beads/result.png)
3. 点右上角「导出整组」，选好输出位置。生成的 `拼豆图纸.html` 可直接用浏览器打开，按 `Ctrl+P` 选择 A4 纵向打印。每格都有色号，沿着标有行列号的边缘读图。PDF 是从同一份原生 HTML 图纸打印得到的一页样张。[图纸 HTML](beads/拼豆图纸.html) · [一页 A4 PDF](beads/print-a4.pdf)
4. 导出目录中的 `材料清单.csv` 给出固定色板的色号、名称、十六进制颜色和数量。本图共 **8 色、576 颗**，其中 19 号天蓝色用量最多，共 268 颗。可按本地豆料的实际颜色选最接近的颜色。[完整材料表](beads/材料清单.csv)

## 从源码复算

Windows x64 上安装 Visual Studio 2022 的桌面 C++ 工作负载、CMake、Windows SDK 和 Python 3。以下命令在 **v4.1 源码顶层**的 Developer PowerShell 中运行。`filterlab_examples` 直接链接桌面软件使用的 `engine`，分别调用 `runEditor` 和 `runSampling`。Python 只生成输入、测量导出的 PNG、核验图纸和制作媒体。

```powershell
python -m pip install "Pillow==12.2.0" "numpy==2.4.6" matplotlib
python examples/tools/inputs.py
$sampleBuild = Join-Path $env:TEMP "filterlab-example-build"
cmake -S examples/tools -B $sampleBuild -G "Visual Studio 17 2022" -A x64
cmake --build $sampleBuild --config Release --target filterlab_examples
& "$sampleBuild\Release\filterlab_examples.exe" (Resolve-Path examples)
python examples/tools/measure.py
```

最后一条命令同时检查 HTML 表里的 576 个格子与 CSV 各色数量是否逐一相符，并重新输出测量 JSON 和频谱对照图。若只需复核随附的 PNG、HTML 和 CSV，可直接运行 `measure.py`。已有输入 PNG 也可跳过输入绘制步骤。

插画由 `tools/inputs.py` 绘制，模拟条纹由显式公式叠加。截图来自项目自己的桌面应用。两段配乐由正弦波合成，脚本和素材随源码使用同一 MIT 许可。海报英文来自 Pillow 内置字体，图纸 PDF 由浏览器使用系统字体打印。视频编排与预览生成步骤见[媒体复现](video/README.md)，投稿草稿见[B 站文案](BILIBILI.md)。
