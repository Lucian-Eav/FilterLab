# 重新制作宣传视频

`compose.py` 读取两个 `examples` 子目录中的插画、原生截图、频谱、CSV、HTML 和测量值，生成每幕画面、原声 WAV 和 HyperFrames 时间轴。`DESIGN.md` 记录版式与配色，画面里的单位和灯塔图案都能追溯到原始文件。

下面的 PowerShell 命令在 v4.1 源码顶层运行。需要 Windows、Python（Pillow 和 NumPy）、Node.js、npm 和 FFmpeg。在独立临时目录装 GSAP 3.14.2，只用于视频构建。源码包不分发该库。

```powershell
$work = Join-Path $env:TEMP "filterlab-video-rebuild"
npm install --prefix $work --no-save gsap@3.14.2
$gsap = Join-Path $work "node_modules/gsap/dist/gsap.min.js"
python examples/video/compose.py moire "$work/moire" $gsap
python examples/video/compose.py beads "$work/beads" $gsap
```

主片由 HyperFrames 0.10.8 渲染。如系统上已有 Edge，可用 `PUPPETEER_EXECUTABLE_PATH` 指定其 `msedge.exe`。拼豆短片使用 FFmpeg 编码相同分镜、时间线和原创声音，免去浏览器启动步骤。

```powershell
npx --yes hyperframes@0.10.8 lint "$work/moire"
npx --yes hyperframes@0.10.8 render "$work/moire" --fps 24 --workers 2 --quality high --output "$work/moire.mp4"
python examples/video/encode.py beads "$work/beads" "$work/beads.mp4"
python examples/video/preview.py
```

主片为 1280 × 720、24 fps、30 秒，拼豆片为同分辨率和帧率、19 秒。`preview.py` 直接读取带纹输入与原生结果，在 `examples/moire/preview.gif` 生成可嵌入 README 的对照动图。视频内有中文说明和合成提示音，无需旁白。

若需更新原生窗口截图，先依照[示例说明](../README.md)构建处理助手，再运行下列命令。这里的 `$sampleBuild` 沿用该文档中的值。`$nativeExe` 是源码顶层运行 `.\构建.ps1` 后得到的 GUI 程序。

```powershell
$drafts = Join-Path $work "drafts"
$nativeExe = Join-Path (Get-Location) "build/Release/FilterLab.exe"
& "$sampleBuild/Release/filterlab_examples.exe" (Resolve-Path examples) $drafts
python -m pip install pywin32
python examples/tools/capture_window.py $nativeExe $drafts
```

`print-a4.pdf` 来自 `beads/拼豆图纸.html`，浏览器打开后按 `Ctrl+P`，纸张设为 A4 纵向、开启背景图形并关闭页眉页脚，即可重新导出带色号的单页图纸。
