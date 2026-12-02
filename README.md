# FilterLab · 图片处理器

FilterLab 可以编辑照片、修复图像、制作拼豆图纸和扫描件，也能用同一张图演示卷积、频谱和空间采样。Windows 桌面版提供 C++ 原生实现，MATLAB 版附完整算法源码和课程实验。

**[下载 v4.0 Windows x64 便携版](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.0/FilterLab-4.0-Windows-x64.zip)** · [全部发行版](https://github.com/Lucian-Eav/FilterLab/releases) · [下载包 SHA-256](docs/SHA256SUMS.txt) · [版本更新记录](图片处理器版本更新记录.md)

完整解压 v4.0 ZIP，保留 `assets` 与 `FilterLab.exe` 在同一目录，双击程序即可使用。v4.0 无需安装 MATLAB 或 MATLAB Runtime。

![v4.0 去雾工作区：原图、处理后预览与大气光读数](docs/media/filterlab-v4-dehaze.png)

## 下载与版本选择

| 版本 | 主要变化 | 下载 |
| --- | --- | --- |
| v4.0 | C++ 原生工作室，支持显示缩放、双图预览和旧草稿迁移 | [Windows 便携包](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.0/FilterLab-4.0-Windows-x64.zip) · [独立 C++ 源码包](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.0/FilterLab-4.0-Cpp-Source.zip) |
| v3.4.1 | 完整 MATLAB 版，黑底白字与深紫按钮，优化首页、解码和去雾预览 | [在线安装包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.4.1/FilterLab-3.4.1-Windows-x64.zip) · [仅应用包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.4.1/FilterLab-3.4.1-AppOnly-Windows-x64.zip) |
| v3.4 | 按任务组织首页，支持临时保存和恢复工作区 | [在线安装包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.4/FilterLab-3.4-Windows-x64.zip) |
| v3.3 | 新增拼豆图纸、纸张透视扫描、批量封面与可打印双图变画卡 | [在线安装包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.3/FilterLab-3.3-Windows-x64.zip) |
| v3.2 | 整合扩展实验与空间采样工作区，加入图像去雾 | [在线安装包](https://github.com/Lucian-Eav/FilterLab/releases/download/v3.2/FilterLab-3.2-Windows-x64.zip) |

v3.x 在线安装包会按需下载 MATLAB Runtime。请解压到纯英文路径，再运行包内的安装程序。已安装匹配的 **MATLAB Runtime R2025b Update 1 或同发行版更高更新级别**，可直接使用 v3.4.1 仅应用包。

## 读源码与复现实验

| 实现 | 使用说明与源码 | 算法、物理原理及课程六问 |
| --- | --- | --- |
| MATLAB v3.4.1 | [使用说明](图片处理器v3.4.1/使用说明.md) · [MATLAB 源码](图片处理器v3.4.1/app/) | [纯 MATLAB 版讲解](<FilterLab v3.4.1 MATLAB 算法与功能模块说明.md>) |
| C++ v4.0 | [使用说明](图片处理器v4.0/使用说明.md) · [C++ 源码](图片处理器v4.0/src/) · [MATLAB 生成与验证脚本](图片处理器v4.0/matlab/) | [v4.0 算法与模块讲解](<FilterLab v4.0 MATLAB 算法与功能模块说明.md>) |

在 MATLAB 中进入 `图片处理器v3.4.1/app`，运行 `FL_main` 打开工作室。运行 `FL_assignment('Export',false)` 可直接复算课程六问。要重建 v4.0，在配有 Visual Studio 2022 C++ 工具链、Windows SDK 和 CMake 的 Windows 电脑上，进入 `图片处理器v4.0`，用 PowerShell 运行 `.\构建.ps1 -Verify`。

## 这是什么

FilterLab 把「修照片」和「讲清滤波」放进同一个软件。左边是自然 RGB 照片的曝光、白平衡、去噪、锐化与裁剪，右边是能看到频谱、能在频谱上落笔的滤波器实验台。切换工作区时，当前照片的参数和历史都会保留。

四个工作区覆盖了从日常修图到课程作业的全部场景：

| 工作区 | 能做什么 |
|---|---|
| 🖼 **照片与创意编辑** | 曝光、白平衡、去噪、锐化、裁剪旋转；频域画笔抑制指定频率，局部蒙版限制作用范围；前后对比、撤销重做、保存参数、导出照片 |
| 📐 **空间域滤波实验室** | 14 种空间滤波算子、自定义卷积核、同图预览和全尺寸导出。内含一维滤波六问与报告 |
| 🧪 **扩展图像处理功能** | 九项工具包括去雾、摩尔纹处理、文档修复、运动去模糊、全通相位实验、连拍堆栈、清晰度排序、水印和光学星芒与散景 |
| 🔍 **空间采样** | 拼豆图纸、纸张透视扫描、批量缩图与封面、可打印的双图变画卡，以及三项基础采样实验 |

v4.0 使用 C++17 和 Windows 原生界面，运行时无需 MATLAB 或 MATLAB Runtime。v3.x 的 MATLAB 算法和原始草稿可用于对照和迁移。

## 几个实测数字

| 版本 | 指标 | 变化 |
|---|---|---|
| v2.1 | 12 项代表任务的中位耗时之和 | **3.100 s → 2.071 s**（−33.2%） |
| v2.1 | 启动器新建进程到空载窗口就绪 | **17.598 s → 12.693 s** |
| v2.6 | 频谱单笔刷新 | **792 ms → 35 ms** |
| v2.6 | 连画四笔 + 擦一笔 + 切回照片 | **4.11 s → 0.90 s** |

提速来自三处改动：只计算启用的频带、局部画笔只重算覆盖区域、实验页首次进入时才加载控件。v2.6 起把笔迹计算推迟到「切回照片」这一步，换来绘制过程近乎即时。

## 历史版本与许可

v1 至 v3.1 的历史源码保留在各版本目录中。较早 MATLAB 启动器的使用与构建方式可在对应目录的说明中查阅。[完整版本沿革](图片处理器版本更新记录.md)

本项目按课程作业与个人作品保留版权。v4.0 的 MATLAB Coder 生成代码包含学术用途许可，miniz 组件附独立许可。详见[第三方说明](图片处理器v4.0/第三方说明.txt)。
