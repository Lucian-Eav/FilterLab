# FilterLab 的开源范围

| 内容 | 许可与来源 |
| --- | --- |
| `图片处理器v4.1/` 中作者创作的 C++、脚本、文档、图像、数据、演示视频及程序 | [MIT](LICENSE)。改编或再分发时附上版权与许可声明。 |
| `图片处理器v4.1/vendor/miniz/` | 上游版权与宽松许可见[原文](图片处理器v4.1/vendor/miniz/LICENSE)。请一并保留源码内逐文件的声明。 |
| 两种实现 `assets/vision/` 中的 SqueezeNet 1.1 ONNX 权重 | 上游采用 Apache License 2.0。两种实现使用同一份权重，出处、校验值及许可随文件提供。见[模型说明](图片处理器v4.1/assets/vision/README.md)及[许可原文](图片处理器v4.1/assets/vision/LICENSE-Apache-2.0.txt)。 |
| 两种实现选装的本地看图对话模型及引擎 | Qwen3-VL-2B-Instruct 和 llama.cpp 由安装程序单独下载。权重、引擎的来源与授权见[看图模型说明](图片处理器v4.1/assets/chat/MODEL-NOTICES.md)。 |
| `图片处理器v4.1/tests/scene/` 的五张识图测试照片 | 每张照片的作者、来源、改动和授权见[测试样本说明](图片处理器v4.1/tests/scene/README.md)，其中珠峰照片使用 CC BY-SA 2.0。 |
| MATLAB 工作室的原创 `.m` 文件、配图和文档 | 作者原创内容按 MIT 分发。v4.2 的 MATLAB 和 C++ 包使用项目生成的同一份合成 `plus.mat`。历史版本中的教师课程原件不在项目 MIT 授权范围内。 |
| 旧版 v4.0、早期历史目录及 Git 标签 | 查阅各版本的原始声明。v4.0 调色生成代码有学术用途限制，`tmwtypes.h` 来自 MathWorks SDK。旧标签中的程序、头文件和历史安装包不包含在本次 MIT 授权中。 |
| MATLAB、MATLAB Runtime、工具箱及 Windows 开发工具 | 由对应供应商按各自条款提供。编译 v4.1 C++ 不需要 MATLAB。 |

独立 C++ 源码包与 `v4.2` 标签提供同一版工程。构建期间使用的 Windows SDK 和 MSVC 不随源码包分发。想复现数值的读者可使用包内的固定样本及对照表。

在 GitHub Releases 中选择 `FilterLab-4.2-Cpp-Source.zip` 或 `FilterLab-4.2-MATLAB-Source.zip` 可直接得到当前实现。GitHub 自动生成的 `Source code` 是仓库快照，还含仓库首页、版本沿革和核验材料。当前版本的 Git 归档排除了旧版实现目录。历史标签保持不变。
