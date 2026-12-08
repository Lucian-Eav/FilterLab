"""Use the Windows Styles panel on real photographs. Pass --live for installed Qwen."""
import argparse
import json
import re
from pathlib import Path
import shutil
import subprocess
import tempfile

from native_chat_ui import BRIDGE, child, click, enabled, find_window, post, set_text, text, wait


# This fixture replaces only the optional subject model. Read the actual exchange
# PNG and make sure the original photograph was delivered before replaying a result.
SUBJECT_BRIDGE = r"""
param($Image, $Response)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$input = [Drawing.Bitmap]::new($Image)
$reference = [Drawing.Bitmap]::new((Join-Path $PSScriptRoot 'reference.jpg'))
try {
    if ($input.Size -ne $reference.Size) { throw 'Wrong photograph dimensions' }
    foreach ($point in @(@(31,29),@(111,91),@(200,150))) {
        $a = $input.GetPixel($point[0],$point[1])
        $b = $reference.GetPixel($point[0],$point[1])
        if ([Math]::Abs([int]$a.R-$b.R) -gt 3 -or [Math]::Abs([int]$a.G-$b.G) -gt 3 -or
            [Math]::Abs([int]$a.B-$b.B) -gt 3) { throw 'Expected original pixels' }
    }
} finally { $input.Dispose(); $reference.Dispose() }
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'waiting'), 'ready')
while (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'release'))) { Start-Sleep -Milliseconds 40 }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'subject.json') -Destination $Response
"""


def exercise(executable, folder, filename, subject, profile, expected_name, preset, live):
    bridge = executable.parent / "assets" / "chat"
    # Identical import names ensure that the bridge and application cannot
    # distinguish these photographs by their filename.
    source = Path(__file__).parent / "scene" / filename
    imported = folder / "input.jpg"
    shutil.copyfile(source, imported)
    if not live:
        for marker in ("waiting", "release"):
            (bridge / marker).unlink(missing_ok=True)
        shutil.copyfile(source, bridge / "reference.jpg")
        (bridge / "subject.json").write_text(
            json.dumps({"ok": True, "subject": subject, "profile": profile}), "utf-8")
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = 0
    app = subprocess.Popen([executable, imported], startupinfo=startup)
    main = None
    try:
        main = wait(lambda: find_window(app.pid, "图像工作室"), "studio")
        get = lambda label: find_window(app.pid, label, main)
        wait(lambda: enabled(get("应用到照片")), "original ready")
        click(get("照片风格与推荐"))
        advice = child(main, 143)
        if not live:
            wait((bridge / "waiting").is_file, "fine model waiting on original pixels")
            assert text(child(main, 110)) == "80" and text(child(main, 135)) == "0"
            click(get("使用推荐参数"))
            wait(lambda: enabled(get("应用到照片")), "basic recommendation available during analysis")
            if profile == "cat":
                set_text(child(main, 110), "41")
                set_text(child(main, 135), "0.12")
                click(get("更新预览"))
                wait(lambda: enabled(get("应用到照片")), "manual preview while recognition runs")
            (bridge / "release").touch()
        wait(lambda: subject in text(advice) and expected_name in text(advice),
             f"automatic {subject} advice; last text is available on the panel", 180 if live else 15)
        initial = text(advice)
        if live:
            assert text(child(main, 110)) == "80" and text(child(main, 135)) == "0", initial
        elif profile == "cat":
            assert text(child(main, 110)) == "41" and text(child(main, 135)) == "0.12", initial
        values = re.search(r"强度 ([\d.]+)%\s+EV ([-\d.]+)", initial)
        assert values, initial
        expected_strength, expected_ev = map(float, values.groups())
        if not live and profile == "coffee":
            wait(lambda: enabled(get("应用到照片")) and float(text(child(main, 110))) == expected_strength,
                 "requested recommendation updated after fine recognition")
        click(get("使用推荐参数"))
        wait(lambda: enabled(get("应用到照片")), "applied recommendation")
        assert float(text(child(main, 110))) == expected_strength
        assert abs(float(text(child(main, 135))) - expected_ev) < 1e-6
        # Inspect the applied selection AND rendered pixels using the normal chat
        # preview contract, without sending another request to the real model.
        click(get("本地看图对话…"))
        dialog = wait(lambda: find_window(app.pid, "本地看图对话"), "chat inspector")
        set_text(child(dialog, 622), "check selected settings")
        observed = bridge / "observed.json"
        observed.unlink(missing_ok=True)
        click(child(dialog, 1))
        wait(lambda: enabled(child(dialog, 1)), "inspected preview")
        record = json.loads(observed.read_text("utf-8-sig"))
        assert {k: record["request"][k] for k in ("preset", "strength", "ev")} == {
            "preset": preset, "strength": expected_strength, "ev": expected_ev}
        assert record["w"] > 100 and record["h"] > 100
        # The subject recipe may select a thumbnail on page two.
        assert (not enabled(get("上一页"))) == (preset < 12)
        if preset < 12:
            click(get("下一页"))
        assert not enabled(get("下一页")) and enabled(get("上一页"))
        assert get("雪境冷白")
        print(f"{filename}: {initial.replace(chr(13) + chr(10), ' | ')}", flush=True)
    finally:
        if main:
            post(main, 0x10, 0, 0)
        try:
            app.wait(timeout=8)
        except subprocess.TimeoutExpired:
            app.kill()
            app.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("--live", action="store_true")
    args = parser.parse_args()
    binary = args.binary.resolve()
    with tempfile.TemporaryDirectory(prefix="FilterLab 主体 ") as temp:
        root = Path(temp)
        exe = root / "FilterLab.exe"
        shutil.copy2(binary, exe)
        for dirname in ("looks", "vision", "chat"):
            shutil.copytree(binary.parent / "assets" / dirname, root / "assets" / dirname)
        bridge = root / "assets" / "chat"
        (bridge / "chat.ps1").write_text(BRIDGE, encoding="ascii")
        if not args.live:
            (bridge / "analyze-photo.ps1").write_text(SUBJECT_BRIDGE, encoding="ascii")
        exercise(exe, root, "coffee.jpg", "咖啡", "coffee", "醇棕暖调", 11, args.live)
        exercise(exe, root, "chelsea.jpg", "猫", "cat", "质感清晰", 18, args.live)
