# 参与 FilterLab

遇到滤波结果异常或无法启动时，请在 [Issues](https://github.com/Lucian-Eav/FilterLab/issues) 写下 Windows 版本、FilterLab 版本、操作步骤、预期和实际结果。如果可以，请附一张允许公开的输入图和关键参数。你也可以用仓库中的合成示例代替私人照片。

MATLAB 和 C++ 是并列的实现。更新两端共用的功能时，请在两种实现中核对入口、参数含义和同一组样图的处理结果。验证自动调节时，MATLAB 端可在 `图片处理器v3.4.1` 中运行 `addpath('tests'); test_auto_adjust`，C++ 端可在 `图片处理器v4.1` 中运行 `.\构建.ps1 -Verify`。提交算法改动时，请提供一组能看出差别的输入及前后结果。中文和英文反馈都欢迎。
