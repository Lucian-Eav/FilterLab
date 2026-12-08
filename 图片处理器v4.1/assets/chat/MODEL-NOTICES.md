# 本地看图模型

FilterLab 的 C++ 和 MATLAB 版本共用 Windows x64 的本地推理引擎和权重。首次安装时，在本目录执行下列命令。命令会从上游下载约 1.59 GB 的文件，建议预留 4 GB 空间用于下载和解压。中断后可以重新运行，安装程序会复用已完成的分段，并核对固定的 SHA-256。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
```

安装目录是 `%LOCALAPPDATA%\FilterLab\vision`。启动时默认使用 Vulkan，若启动失败会尝试 CPU。需要强制使用 CPU 时，在安装命令末尾加 `-Backend cpu`。安装完成后可离线看图聊天。运行 `.\setup.ps1 -Stop` 可以停止该服务并清除本次访问密钥。下一次本地提问会重新启动它。引擎闲置五分钟后卸载模型，之后的首次回答可能稍慢。

服务使用 `127.0.0.1:18765`，要求随机生成的本机访问密钥。FilterLab 会核对监听进程及模型名称。服务不写入消息日志或磁盘提示词缓存，安装程序不会创建系统服务或开机启动项。

| 组件 | 上游及许可 |
| --- | --- |
| Qwen3-VL-2B-Instruct-GGUF 语言模型 Q4_K_M、视觉编码器 Q8_0 | [Qwen 官方模型卡](https://huggingface.co/Qwen/Qwen3-VL-2B-Instruct-GGUF/tree/52d6c8ffea26cc873ac5ad116f8631268d7eb503)，Apache License 2.0。安装程序优先访问[通义千问的 ModelScope 仓库](https://modelscope.cn/models/Qwen/Qwen3-VL-2B-Instruct-GGUF)，两处文件的 SHA-256 一致。 |
| llama.cpp b13026 Windows x64 Vulkan 版 | [ggml-org 官方发布](https://github.com/ggml-org/llama.cpp/releases/tag/b13026)，[MIT 许可](https://github.com/ggml-org/llama.cpp/blob/b13026/LICENSE)。发布包中的其他组件保留各自的许可。 |

具体文件名、修订版本、大小和散列值在 `vision-manifest.json` 中。FilterLab 的分发包只附带安装脚本，不内嵌模型权重。可用以下命令对指定的照片进行真实图像推理，并检查匿名访问会被拒绝。

```powershell
.\test-vision.ps1 -Photo 'C:\Pictures\cat.jpg' -ExpectedPattern '猫'
```
