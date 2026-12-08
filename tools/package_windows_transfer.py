"""Package the two local Windows workspaces after building the C++ Release target.

Run: py -3 tools/package_windows_transfer.py
"""

from datetime import datetime
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
CPP = ROOT / "图片处理器v4.1"
MATLAB = ROOT / "图片处理器v3.4.1"
GUIDE = ROOT / "docs/FilterLab-Windows-换机说明.md"
SHARED_ASSETS = (
    "chat/analyze-photo.ps1", "chat/chat.ps1", "chat/model-request.ps1",
    "chat/Ensure-LocalVision.ps1", "chat/setup.ps1", "chat/test-vision.ps1",
    "chat/安装本地看图模型.cmd", "chat/MODEL-NOTICES.md", "chat/vision-manifest.json",
    "chat/photo-chat.txt", "chat/turn-labels.txt",
    "looks/presets.tsv", "looks/subjects.tsv", "looks/subject-terms.tsv",
    "vision/squeezenet1.1-7.onnx", "vision/LICENSE-Apache-2.0.txt", "vision/README.md",
)


def collect(base, files=(), patterns=()):
    selected = {name: base / name for name in files}
    for pattern in patterns:
        for path in base.glob(pattern):
            if path.is_file():
                selected[path.relative_to(base).as_posix()] = path
    return selected


def native_files():
    paths = collect(CPP, (
        "LICENSE", "THIRD-PARTY.md", "使用说明.md", "vendor/miniz/LICENSE",
        "assets/README.md", "assets/FilterLab.ico", "assets/plus.mat",
        "assets/course-reference.tsv", "assets/ridge-original.png", "assets/scan-demo.jpg",
        "assets/replay_course.m", *("assets/" + name for name in SHARED_ASSETS),
    ), ("assets/extension-reference/*.png", "assets/extension-reference/*.mat",
        "assets/extension-reference/*.tsv", "assets/extension-reference/*.md"))
    paths["FilterLab.exe"] = CPP / "build/Release/FilterLab.exe"
    paths["换机说明.md"] = GUIDE
    return paths


def matlab_files():
    paths = collect(MATLAB, (
        "启动 MATLAB 工作室.cmd", "使用说明.md", "app/README.md", "app/samples/plus.mat",
        "app/core/fl_clipboard.ps1", "app/assets/vision/FilterLabScene.exe",
        *("app/assets/" + name for name in SHARED_ASSETS),
    ), ("app/*.m", "app/core/*.m", "app/assets/*.png", "app/assets/*.jpg", "app/docs/*.md"))
    paths["LICENSE"] = ROOT / "LICENSE"
    paths["vendor/miniz/LICENSE"] = CPP / "vendor/miniz/LICENSE"
    paths["换机说明.md"] = GUIDE
    return paths


def package(dest, files):
    dest.parent.mkdir(parents=True, exist_ok=True)
    checksum_path = dest.with_suffix(".zip.sha256")
    if dest.exists() or checksum_path.exists():
        raise FileExistsError(dest)
    with TemporaryDirectory(dir=dest.parent) as folder:
        staged = Path(folder) / dest.name
        with ZipFile(staged, "x", ZIP_DEFLATED) as archive:
            for name, source in sorted(files.items()):
                archive.write(source, name)
        with ZipFile(staged) as archive:
            for name, source in files.items():
                if archive.read(name) != source.read_bytes():
                    raise ValueError(f"Archive differs from source: {name}")
        digest = sha256(staged.read_bytes()).hexdigest()
        receipt = Path(folder) / checksum_path.name
        receipt.write_text(f"{digest}  {dest.name}\n", encoding="ascii")
        # Windows rename refuses to replace an existing file.
        staged.rename(dest)
        receipt.rename(checksum_path)
    print(f"{dest} ({len(files)} files, {dest.stat().st_size:,} bytes)\nSHA-256 {digest}")


if __name__ == "__main__":
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    package(CPP / "dist" / f"FilterLab-4.2-Windows-x64-Portable-{stamp}.zip", native_files())
    package(MATLAB / "dist" / f"FilterLab-4.2-Windows-x64-MATLAB-Source-{stamp}.zip", matlab_files())
