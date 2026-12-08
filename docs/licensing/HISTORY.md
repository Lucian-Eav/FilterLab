# 历史发行附件核验

2026 年 12 月 2 日核验了 `Lucian-Eav/FilterLab` 的五个历史发行版和七个手动上传的旧附件。通过经过身份验证的 GitHub REST API 读取了发布前的文件名、附件 ID、字节数和 SHA-256。本地七个原始 ZIP 都与对应远端附件的大小、摘要一致，分别再与 `v4.0` 标签中的 `docs/SHA256SUMS.txt` 核对，通过全部七项。

原 ZIP 保存在各自的 `图片处理器v*` 目录。逐文件大小、哈希和备份路径见[本地备份清单](historical-backups.tsv)。GitHub 的替换前记录见[发行附件快照](historical-assets-before.json)。这两份清单记录替换前的状态，用于辨认旧下载或核对备份。

| 发行标签 | 原附件内容 | 对应的替代下载 |
| --- | --- | --- |
| `v3.2` | Windows 在线安装器 | `FilterLab-3.2-MATLAB-Source.zip` |
| `v3.3` | Windows 在线安装器 | `FilterLab-3.3-MATLAB-Source.zip` |
| `v3.4` | Windows 在线安装器 | `FilterLab-3.4-MATLAB-Source.zip` |
| `v3.4.1` | Windows 在线安装器及仅应用包 | `FilterLab-3.4.1-MATLAB-Source.zip` |
| `v4.0` | Windows 程序及含学术用途生成代码的 C++ 源码 | [`FilterLab-4.0-Migration.md`](FilterLab-4.0-Migration.md) |

四个历史源码包通过 Git 直接读取下表提交的 blob。收录范围是 `app` 及 `app/core` 中的 MATLAB 源码、对应版本 `app/assets` 的项目图像、`app/samples/plus.mat` 以及界面引用的 `app/docs/调参指南.md`。其中原课程 MAT 由教师提供，不适用项目的 MIT 授权；v4.2 已改用项目自行生成的样本。每个历史包附项目许可证、中文启动说明和逐文件 SHA-256。四个 ZIP 与迁移说明的整文件摘要见[替代附件校验清单](history-replacements.sha256)。

| 版本 | 提交 | MATLAB 文件数 | 图像数 | ZIP 字节数 |
| --- | --- | ---: | ---: | ---: |
| v3.2 | `e44e81143d6eb726aed9227269ee40ff7f34299e` | 107 | 5 | 975320 |
| v3.3 | `cb9dbd29f2f07b36a9423cc5b20a7fef212bee5a` | 121 | 6 | 1287586 |
| v3.4 | `8b1ddb42c07efa458e283be426d11b1f25c013b5` | 124 | 7 | 1742017 |
| v3.4.1 | `d876ecf33b5a672751a96800c75a7a6ea80ea28e` | 125 | 7 | 1458361 |

在仓库根目录运行 `python docs/licensing/package_history.py` 即可重建，输出在 `图片处理器v4.1/dist/history/`。脚本核验标签对应的提交，并固定 ZIP 条目的顺序、属性与时间戳。已在两个独立目录重建，五份输出逐字节相同，四份 ZIP 的每条文件摘要均通过校验。

在 MATLAB R2025b 中直接解压这四份 ZIP，逐版通过 `FL_main('gui','Visible','off')` 启动并检查工作区、解码所有样本图像，运行 `FL_assignment('Export',false)` 复算课程。每版三组滤波器的原始 MSE 都与历史 MATLAB 参考值一致，实测最大绝对差为 0。可在 MATLAB 中从仓库根目录再次运行验收。

```matlab
addpath(fullfile(pwd,'docs','licensing'));
verify_history(fullfile(pwd,'图片处理器v4.1','dist','history'));
```
