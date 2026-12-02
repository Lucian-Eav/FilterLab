# FilterLab 4.1

一套 Windows 图像工作室。你可以在频谱上点掉照片中的周期条纹，制作可打印的拼豆图纸，或者在同一张图上比较不同滤波器的结果。

**[下载 Windows x64 便携版](https://github.com/Lucian-Eav/FilterLab/releases/download/v4.1/FilterLab-4.1-Windows-x64.zip)** · [两组可复现示例](examples/README.md) · [中文操作说明](使用说明.md)

解压便携包，保留 `assets` 与 `FilterLab.exe` 在同一目录，双击程序即可运行。用 `Ctrl+S` 存草稿。v4.0 的 `.fl40` 草稿可直接打开。

## English quick start

On Windows x64, extract the portable ZIP into a writable folder and launch `FilterLab.exe`. Keep the `assets` folder beside the executable. MATLAB and MATLAB Runtime are optional for replaying old experiments, and the desktop application runs independently.

For a first experiment, open `examples/moire/input.png` in the photo editor. The [walkthrough](examples/README.md) includes the two interference peaks, a filtered image and a clean reference. The bead example includes a printable pattern and a materials list.

## Build and verify

Install Visual Studio 2022 with **Desktop development with C++**, CMake and the Windows SDK. From this directory in PowerShell:

```powershell
.\构建.ps1 -Verify
```

See the [tone regression results](docs/tone-regression.md) for the pixel comparisons with v4.0. The program is `build/Release/FilterLab.exe`. CTest runs the tone regression and the production `--verify` suite. To create the portable, source and example ZIP files, run `.\打包.ps1`.

`src/studio.cpp` implements the Windows interface. `src/editor.cpp`, `src/sampling.cpp`, `src/extended.cpp` and `src/course.cpp` implement photo editing, spatial sampling, image restoration and course reports. `src/tone.hpp` implements the native tone curve and color adjustments. Data provenance and regeneration instructions are in [assets/README.md](assets/README.md).

FilterLab is licensed under [MIT](LICENSE). The source and binary distributions include the [miniz notice](THIRD-PARTY.md).
