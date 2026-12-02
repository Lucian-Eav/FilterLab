# 示例与参考数据

本目录中的项目原创示例、验收数据及复现脚本随 FilterLab 按 MIT 许可分发。许可证全文见发行包的 `LICENSE`。

| 文件 | 来源与用途 |
| --- | --- |
| `ridge-original.png` | v4.1 由轮廓、倒影和固定种子绘制的山湖示意图。可观察锐化、平滑与色调调整对不同空间频率的影响。 |
| `scan-demo.jpg` | v4.1 原创透视纸面。建议按左上、右上、右下、左下选择 `(166,75)`、`(659,35)`、`(720,633)`、`(95,678)`，坐标以 840 × 720 图像左上角为原点。 |
| `FilterLab.ico` | v4.1 用圆弧及衰减正弦曲线绘制的多尺寸程序图标。 |
| `plus.mat`、`course-reference.tsv` | v4.1 默认课程输入和独立的 SciPy 数值参考。变量 `x` 是高 64、宽 80 的十字图，`xn` 是在同一干净图上叠加固定种子均匀噪声的结果。 |
| `course-original.mat`、`course-original-reference.tsv` | 作者拥有并授权分发的历史原题和 MATLAB 参考值。要复现以前的报告，请在课程六问中载入 `course-original.mat`。两个文件分别对应 v4.0 的 `assets/plus.mat` 和 `tests/course-reference.tsv`。 |
| `replay_course.m` | 项目自编 MATLAB 复现脚本。程序会将脚本与 `results.mat` 放入导出的课程报告目录。 |
| `extension-reference/` | v3.4.1 四项扩展实验的历史 MATLAB 对照数据。原始输入为项目内置合成图，可在 `sources.tsv` 及 `inputs.mat` 内核对，详见该目录的 `差异说明.md`。 |

源码包中的 `tools/generate_assets.py` 可重新生成 v4.1 的山湖图、扫描样张、图标、默认 MAT，以及与之配套的 TSV。生成环境使用 Python 和 NumPy 2.4.6、SciPy 1.18.0、Pillow 12.2.0。运行程序和原生验收无需 Python。生成新默认课程参考时，脚本读取 `src/course_design.inc` 中的三组滤波器系数，使用 SciPy 分别对矩阵的行和列进行因果滤波，并在公共裁剪域计算误差。
