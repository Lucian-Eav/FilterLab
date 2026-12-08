# 在另一台 Windows x64 电脑上运行 FilterLab

先把所需的 ZIP 复制到新电脑，在资源管理器中右键选择「全部解压」。保留解压后的目录结构。

| 你要使用的版本 | 启动方法 |
| --- | --- |
| `FilterLab-4.2-Windows-x64.zip`，C++ 便携版 | 双击解压目录中的 `FilterLab.exe`。此版本独立运行，旁边的 `assets` 存放模型、风格参数和程序资源。 |
| `FilterLab-4.2-MATLAB-Source.zip`，MATLAB 源码版 | 在装有完整 MATLAB 的电脑上双击 `启动 MATLAB 工作室.cmd`。如果系统找不到 `matlab`，可在 MATLAB 中把当前文件夹切换到解压后的 `app`，再运行 `FL_main`。项目使用 MATLAB R2025b 验证。 |

打开工作室后，载入自己的照片，在「摄影与特效 → 照片风格与智能推荐」中试用。两个包都附有离线分类模型、风格参数和 `使用说明.md`。如果还要使用看图对话，可在下面两种安装方法中选一种。装在同一 Windows 用户账户下的两个版本共用一份对话模型。

## 新电脑可以联网

在任一版本的看图对话面板点击「安装本地看图模型…」，或双击包内的安装程序。C++ 版在 `assets\chat\安装本地看图模型.cmd`，MATLAB 版在 `app\assets\chat\安装本地看图模型.cmd`。首次安装约需下载 1.59 GB，建议留出 4 GB 空间。看到「本地视觉模型已就绪」后，即可断网使用。

## 用 U 盘带走已安装的对话模型

1. 在**旧电脑**的资源管理器地址栏输入 `%LOCALAPPDATA%\FilterLab\vision\cache`，把下列三个完整文件复制到 U 盘。推理引擎 ZIP 保持压缩状态。

   ```text
   Qwen3VL-2B-Instruct-Q4_K_M.gguf
   mmproj-Qwen3VL-2B-Instruct-Q8_0.gguf
   llama-b13026-bin-win-vulkan-x64.zip
   ```

2. 在**新电脑**的资源管理器打开 `%LOCALAPPDATA%`，在里面建好 `FilterLab\vision\cache`，将这三个文件放入 `cache`。最终路径与旧电脑一致。
3. 双击上面列出的包内安装程序。它先按 `vision-manifest.json` 核对文件大小及 SHA-256，三份文件都匹配时可直接离线解包并启动。访问密钥和服务状态会在新电脑生成，只需带走上面的三个文件。
4. 载入一张你熟悉的照片，点击「与这张照片对话…」，问「照片里有什么？」确认可以收到回复。若安装程序尝试下载，核对目标目录、文件名以及文件是否完整，再重新运行。

照片、草稿和导出结果由使用者另行备份。程序包旁的 `.sha256` 文件记录该 ZIP 的校验值。要检查拷贝结果，在 PowerShell 中运行 `Get-FileHash -Algorithm SHA256 -LiteralPath '复制后的 ZIP 完整路径'`，与 `.sha256` 中的值比较。

项目原创程序和随包的原创资源使用 MIT 许可，见 `LICENSE`。程序使用的 miniz 许可位于 `vendor/miniz/LICENSE`。分类模型的来源与 Apache 2.0 全文在 `assets/vision`，对话模型和推理引擎的来源、版本与许可见 `assets/chat/MODEL-NOTICES.md`。MATLAB 版的这两个资源目录位于 `app` 下。
