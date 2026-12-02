"""Build and verify four immutable MATLAB source releases; requires Python 3 and Git."""
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path, PurePosixPath
import io
import subprocess
from zipfile import ZipFile, ZipInfo, ZIP_STORED

ROOT = Path(__file__).resolve().parents[2]
TAGS = {
    "3.2": "e44e81143d6eb726aed9227269ee40ff7f34299e",
    "3.3": "cb9dbd29f2f07b36a9423cc5b20a7fef212bee5a",
    "3.4": "8b1ddb42c07efa458e283be426d11b1f25c013b5",
    "3.4.1": "d876ecf33b5a672751a96800c75a7a6ea80ea28e",
}
ASSETS = {"ridge-original.png", "ridge-overview.jpg", "ridge-lowpass.png", "ridge-spectrum.png",
          "welcome-mountain.jpg", "scan-demo.jpg", "signal-atlas.png"}


def git(*args, input=None):
    return subprocess.check_output(["git", *args], cwd=ROOT, input=input)


def source_entries(version, commit):
    if git("rev-parse", f"v{version}^{{commit}}").decode().strip() != commit:
        raise ValueError(f"Tag v{version} points to an unexpected commit")
    prefix = f"图片处理器v{version}/"
    objects = {}
    for row in git("ls-tree", "-rz", commit, "--", prefix+"app/").split(b"\0"):
        if not row:
            continue
        meta, path = row.decode().split("\t", maxsplit=1)
        parts = PurePosixPath(path.removeprefix(prefix)).parts
        is_code = (len(parts) == 2 or len(parts) == 3 and parts[1] == "core") and parts[-1].endswith(".m")
        is_asset = len(parts) == 3 and parts[1] == "assets" and parts[2] in ASSETS
        if is_code or is_asset or parts in (("app", "samples", "plus.mat"), ("app", "docs", "调参指南.md")):
            mode, kind, oid = meta.split()
            if mode != "100644" or kind != "blob":
                raise ValueError(f"Unexpected Git entry for {path}")
            objects["/".join(parts)] = oid
    required = {"app/FL_main.m", "app/FL_assignment.m", "app/core/fl_app_paths.m", "app/samples/plus.mat",
                "app/docs/调参指南.md", "app/assets/ridge-original.png", "app/assets/welcome-mountain.jpg"}
    if version != "3.2":
        required.add("app/assets/scan-demo.jpg")
    if version in ("3.4", "3.4.1"):
        required.add("app/assets/signal-atlas.png")
    if not required.issubset(objects):
        raise ValueError(f"Missing {sorted(required-objects.keys())} in {version}")
    raw = io.BytesIO(git("cat-file", "--batch", input=("\n".join(objects.values())+"\n").encode()))
    result = {}
    for path, oid in objects.items():
        fields = raw.readline().decode().split()
        if fields[:2] != [oid, "blob"]:
            raise ValueError(f"Cannot read {path} from Git")
        content = raw.read(int(fields[2]))
        if len(content) != int(fields[2]) or raw.read(1) != b"\n":
            raise ValueError(f"Truncated Git blob for {path}")
        result[path] = content
    return result


def build(version, commit, dest):
    entries = source_entries(version, commit)
    license_text = (ROOT/"LICENSE").read_text(encoding="utf-8-sig")
    if not license_text.startswith("MIT License\n") or "Copyright (c) 2026 Lucian-Eav" not in license_text:
        raise ValueError("Expected the FilterLab MIT license at the repository root")
    entries["LICENSE"] = license_text.encode()
    entries["README.md"] = f"""# FilterLab v{version} · MATLAB 源码

完整解压 ZIP，把 MATLAB 当前文件夹切换到 `app`。运行 `FL_main` 打开本版本的工作室。
需要复算课程六问时，在同一目录运行 `R = FL_assignment('Export',false);`。
`app/docs/调参指南.md` 说明了三组滤波器的参数及指标。

本版源自标签 `v{version}` 的提交 `{commit}`。运行 `.m` 文件需要 MATLAB。
源码的兼容目标为 R2020b 及以上。请保留 `app/core`、`app/assets`、`app/samples` 的相对路径。
作者的 MATLAB 源码、说明和随附的原创示例图像及课程数据采用根目录 `LICENSE` 中的 MIT 许可。
MATLAB 及其工具箱由 MathWorks 提供，适用其各自的许可条款。
""".encode()
    manifest = "".join(f"{sha256(entries[name]).hexdigest()}  {name}\n" for name in sorted(entries))
    entries["SHA256SUMS.txt"] = manifest.encode()
    target = dest/f"FilterLab-{version}-MATLAB-Source.zip"
    with ZipFile(target, "w", compression=ZIP_STORED) as archive:
        for name, data in sorted(entries.items()):
            info = ZipInfo(name, date_time=(2000, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, data)
    with ZipFile(target) as archive:
        if archive.testzip() or set(archive.namelist()) != set(entries):
            raise ValueError(f"Invalid contents in {target.name}")
        for name, data in entries.items():
            if archive.read(name) != data:
                raise ValueError(f"Content mismatch in {target.name}: {name}")
    return target


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT/"图片处理器v4.1"/"dist"/"history")
    dest = parser.parse_args().output
    dest.mkdir(parents=True, exist_ok=True)
    files = [build(version, commit, dest) for version, commit in TAGS.items()]
    note = Path(__file__).with_name("FilterLab-4.0-Migration.md")
    migration = dest/note.name
    migration.write_bytes(note.read_text(encoding="utf-8").encode())
    for path in files+[migration]:
        print(f"{sha256(path.read_bytes()).hexdigest()}  {path.name}")


if __name__ == "__main__":
    main()
