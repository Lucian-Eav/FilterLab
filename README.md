# FilterLab · 图片处理器

在一张带条纹的图上找到频谱中的一对亮点，点掉它们，再看看原图中哪些纹理消失了。FilterLab 是一款 Windows 图像工作室，也能把照片做成可打印的拼豆图纸、校正扫描件、去雾，并导出可复算的滤波报告。

FilterLab 并行维护 **MATLAB** 和 **C++** 两种实现。目录名沿用各自的历史版本号。

**[下载 Windows x64 便携版](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.2/FilterLab-4.2-Windows-x64.zip)**（无需 MATLAB） · **[下载 MATLAB 源码版](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.2/FilterLab-4.2-MATLAB-Source.zip)**（需要完整 MATLAB）。两种下载均为 **v4.2**。

| 实现 | 从当前源码运行 |
| --- | --- |
| MATLAB | 在 MATLAB 中进入 [`图片处理器v3.4.1/app`](图片处理器v3.4.1/app)，运行 `FL_main`。[MATLAB 使用说明](图片处理器v3.4.1/使用说明.md) |
| C++ | 在 [`图片处理器v4.1`](图片处理器v4.1) 运行 `.\构建.ps1 -Verify`，然后打开 `build/Release/FilterLab.exe`。[C++ 使用说明](图片处理器v4.1/使用说明.md) |

两个工作室都可以从「修图与修复 → 自动调节」进入，选择自然调光、提亮暗部、淡化纸面阴影或减轻屏摄条纹，比较预览后再应用。此功能包含在工作区源码中。

打开照片后，可以用自己的照片预览 20 款滤镜，包括醇棕暖调、海岸蓝调、柔灰人像、双色蓝晒和彩绘海报。安装本地看图模型后，推荐面板还能区分咖啡和甜点、猫和狗，并根据画面亮度和色彩计算强度与曝光。多选照片后可以把喜欢的风格带到下一张，也可以用 `Ctrl+V` 粘贴截图，用 `Ctrl+C` 复制结果，或按指定文件大小导出 JPEG。

打开照片，点「看图助手」（MATLAB）或「本地看图对话…」（C++），可以讨论构图和光线，也可以描述想保留或减弱的纹理。例如说“减轻照片里重复的细条纹，尽量保留其他细节”，助手会建议对周期干扰使用频域陷波。也可以要求柔化细纹或增强细节，再对照照片决定是否应用。两版共用可选的本地 Qwen3-VL-2B-Instruct 模型，只需在同一台 Windows 电脑上安装一次。首次下载约 1.59 GB，随后可离线使用。

[v4.2 发行说明](https://github.com/Lucian-Eav/FilterLab/releases/tag/v4.2) · [独立 C++ 源码包](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.2/FilterLab-4.2-Cpp-Source.zip) · [演示与样图](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.2/FilterLab-4.2-Examples.zip) · [SHA-256](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.2/SHA256SUMS.txt)

将便携包完整解压到可写文件夹，保留 `assets` 与 `FilterLab.exe` 在同一目录，双击程序即可使用。运行和构建 C++ 版都无需安装 MATLAB 或 MATLAB Runtime。按 `Ctrl+S` 保存草稿，下次可从首页继续。

![频谱画笔演示：定位合成屏摄图的周期条纹，比较处理前后](图片处理器v4.1/examples/moire/preview.gif)

## 用同一张图试一次

| 示例 | 你可以观察或获得什么 |
| --- | --- |
| [屏摄条纹与频谱画笔](图片处理器v4.1/examples/moire/) | 打开 `examples/moire/input.png`，在频谱上点中干扰峰。本例已知条纹频率的亮度幅值从 33.85 降至 0.00593。附无条纹参考图、频谱及参数，方便核对细节是否保留。 |
| [照片变拼豆图纸](图片处理器v4.1/examples/beads/) | 打开示例图，把宽度设为 24 格、颜色数设为 8，导出可打印的图纸和材料清单。清单中各色数量合计为 576 颗。 |

[跟做步骤和复现脚本](图片处理器v4.1/examples/README.md) · [完整中文操作说明](图片处理器v4.1/使用说明.md)

## 从应用到信号处理

| 想做的事 | 对应工具 |
| --- | --- |
| 修整照片，观察局部变化 | 曝光、白平衡、锐化、裁剪、频域画笔和局部蒙版，支持原图对比与撤销。 |
| 修复及比较拍摄结果 | 去雾、周期纹理抑制、纸面底纹、运动模糊、连拍配准与堆栈、清晰度排序。 |
| 把图像变成可制作的成品 | 拼豆网格与用量表、纸张透视校正、批量缩图、双图变画卡。 |
| 观察信号与系统原理 | 比较空间卷积及自定义核，改变采样相位，观察混叠与重建，导出课程六问和数值参考。 |

## English quick start

Download the **Windows x64 portable ZIP** above, extract it into a writable folder and launch `FilterLab.exe`. Keep `assets` beside the executable. In the photo editor, open `examples/moire/input.png` and use the frequency brush to suppress the paired stripe peaks. For a printable design, run the bead tool on `examples/beads/input.png`. Both examples include reference outputs. [Walkthroughs](图片处理器v4.1/examples/README.md) · [Native source and build instructions](图片处理器v4.1/README.md)

## 构建、研究与历史版本

在装有 Visual Studio 2022 C++ 桌面开发工具、Windows SDK 和 CMake 的 Windows 电脑上，从 `图片处理器v4.1` 运行 `./构建.ps1 -Verify`。源码 ZIP 已将该目录的内容放在包的顶层。C++ 工程、示例和课程数据的原创部分采用 MIT，miniz 保留上游许可。[许可范围](LICENSE-SCOPE.md) · [参与贡献](CONTRIBUTING.md) · [Windows 构建记录](https://github.com/Lucian-Eav/FilterLab/actions/workflows/windows.yml)

| 版本 | 用途及入口 |
| --- | --- |
| v4.1 | [开源 C++ 发行版](https://github.com/Lucian-Eav/FilterLab/releases/tag/v4.1)，可直接打开 v4.0 的 `.fl40` 草稿。 |
| v4.0 | [迁移说明](docs/licensing/FilterLab-4.0-Migration.md) · [历史算法与物理原理讲解](<FilterLab v4.0 MATLAB 算法与功能模块说明.md>)。历史生成代码适用原条款。 |
| v3.4.1 | [MATLAB 工作室的历史发行包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.4.1/FilterLab-3.4.1-MATLAB-Source.zip) · [算法与物理原理讲解](<FilterLab v3.4.1 MATLAB 算法与功能模块说明.md>)。在 MATLAB 中进入包内 `app` 目录，运行 `FL_main`。 |
| v3.2 – v3.4 | [v3.2](https://github.com/Lucian-Eav/FilterLab/releases/tag/v3.2) 加入去雾，[v3.3](https://github.com/Lucian-Eav/FilterLab/releases/tag/v3.3) 加入四项采样应用，[v3.4](https://github.com/Lucian-Eav/FilterLab/releases/tag/v3.4) 加入任务首页和草稿恢复。各发行页均提供对应 MATLAB 源码。 |

[完整版本沿革](图片处理器版本更新记录.md) · [历史附件来源与校验](docs/licensing/HISTORY.md) · [反馈问题](https://github.com/Lucian-Eav/FilterLab/issues)
