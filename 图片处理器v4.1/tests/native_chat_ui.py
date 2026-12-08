"""Windows UI integration: python tests/native_chat_ui.py build/Release/FilterLab.exe"""
import ctypes
from ctypes import wintypes as w
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import time


BRIDGE = r"""
param($Image, $Request, $Response)
$ErrorActionPreference = 'Stop'
$req = ConvertFrom-Json ([IO.File]::ReadAllText($Request))
Add-Type -AssemblyName System.Drawing
$pic = [Drawing.Bitmap]::new($Image)
$pixel = $pic.GetPixel(50, 50)
$record = @{ request=$req; w=$pic.Width; h=$pic.Height; red=$pixel.R;
             image=$Image; response=$Response; pid=$PID }
$pic.Dispose()
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'observed.json'), ($record | ConvertTo-Json -Depth 8))
if ($req.prompt -in @('stop','close','switch')) { Start-Sleep -Seconds 60 }
$answer = @{ok=$true;reply=('reply:' + $req.prompt);action='discuss';preset=4;strength=64;ev=0.25}
if ($req.prompt -like 'suggest*') { $answer.action = 'preview' }
if ($req.prompt -eq 'invalid') { $answer.action='preview'; $answer.preset=404 }
if ($req.prompt -eq 'error') { $answer = @{ok=$false;reply='fixture setup required'} }
[IO.File]::WriteAllText($Response, ($answer | ConvertTo-Json))
if (!$answer.ok) { exit 5 }
"""

u = ctypes.WinDLL("user32", use_last_error=True)
callback = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)


def api(name, result, *args):
    function = getattr(u, name)
    function.argtypes = args
    function.restype = result
    return function


enum_windows = api("EnumWindows", w.BOOL, callback, w.LPARAM)
enum_children = api("EnumChildWindows", w.BOOL, w.HWND, callback, w.LPARAM)
window_pid = api("GetWindowThreadProcessId", w.DWORD, w.HWND, ctypes.POINTER(w.DWORD))
send = api("SendMessageW", w.LPARAM, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
post = api("PostMessageW", w.BOOL, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
enabled = api("IsWindowEnabled", w.BOOL, w.HWND)
visible = api("IsWindowVisible", w.BOOL, w.HWND)
child = api("GetDlgItem", w.HWND, w.HWND, ctypes.c_int)


def text(hwnd):
    if not hwnd:
        return ""
    buffer = ctypes.create_unicode_buffer(send(hwnd, 0x000E, 0, 0) + 1)  # WM_GETTEXTLENGTH
    send(hwnd, 0x000D, len(buffer), ctypes.addressof(buffer))  # WM_GETTEXT
    return buffer.value


def set_text(hwnd, value):
    buf = ctypes.create_unicode_buffer(value)
    send(hwnd, 0x000C, 0, ctypes.addressof(buf))  # WM_SETTEXT


def find_window(pid, caption, parent=None):
    found = []

    @callback
    def visit(hwnd, _):
        owner = w.DWORD()
        window_pid(hwnd, ctypes.byref(owner))
        if owner.value == pid and text(hwnd) == caption:
            found.append(hwnd)
            return False
        return True

    if parent:
        enum_children(parent, visit, 0)
    else:
        enum_windows(visit, 0)
    return found[0] if found else None


def wait(check, label, seconds=30):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        result = check()
        if result:
            return result
        time.sleep(.06)
    raise AssertionError(f"Timed out: {label}")


def click(hwnd):
    assert hwnd and enabled(hwnd), f"Button unavailable: {text(hwnd)}"
    send(hwnd, 0x00F5, 0, 0)  # BM_CLICK


def create_test_bitmap(path):
    width, height = 1200, 720
    pixels = bytes([40, 70, 235]) * width * height
    path.write_bytes(struct.pack("<2sIHHI", b"BM", 54 + len(pixels), 0, 0, 54) +
                     struct.pack("<IiiHHIIiiII", 40, width, height, 1, 24, 0, len(pixels), 0, 0, 0, 0) +
                     pixels)


def check_application(binary, folder):
    executable = folder / "FilterLab.exe"
    shutil.copy2(binary, executable)
    bridge = folder / "assets" / "chat"
    bridge.mkdir(parents=True)
    shutil.copytree(binary.parent / "assets" / "looks", folder / "assets" / "looks")
    (bridge / "chat.ps1").write_text(BRIDGE, encoding="ascii")
    photo = folder / "合成 photo.bmp"
    create_test_bitmap(photo)
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = 0
    app = subprocess.Popen([executable, photo], startupinfo=startup)
    main = None
    try:
        main = wait(lambda: find_window(app.pid, "图像工作室"), "studio window")
        get = lambda label: find_window(app.pid, label, main)
        wait(lambda: enabled(get("应用到照片")), "automatic preview")
        click(get("照片风格与推荐"))
        wait(lambda: enabled(get("应用到照片")), "style preview")
        click(get("本地看图对话…"))
        dialog = wait(lambda: find_window(app.pid, "本地看图对话"), "chat window")
        keep = get("应用到照片")
        prompt, log, apply = child(dialog, 622), child(dialog, 621), child(dialog, 624)
        submit, stop = child(dialog, 1), child(dialog, 625)
        observed = bridge / "observed.json"
        click(child(dialog, 627))
        click(child(dialog, 628))
        assert text(prompt) == "柔化细碎纹理，保留大轮廓。" and not observed.exists()
        set_text(prompt, "自己的问题")
        click(child(dialog, 629))
        assert text(prompt).splitlines() == ["自己的问题", "减轻照片里重复的细条纹，尽量保留其他细节。"]
        click(child(dialog, 632))
        assert text(prompt) == ""

        def ask(message):
            wait(lambda: enabled(submit), "send available")
            observed.unlink(missing_ok=True)
            set_text(prompt, message)
            click(submit)

        def received():
            # The UI enables Send before updating the suggestion button and phase.
            wait(lambda: enabled(submit) and text(child(dialog, 630)) in
                 {"本机对话", "建议已就绪", "需要重试"}, "reply controls ready")
            return json.loads(observed.read_text("utf-8-sig"))

        q = '第一问："照片"中有什么？$() & \r\n第二行'
        ask(q)
        record = received()
        assert record["request"]["prompt"] == q and record["request"]["history"] == []
        assert (record["w"], record["h"], record["red"]) == (896, 538, 235)
        assert not Path(record["image"]).parent.exists() and not enabled(apply)
        ask("suggest warmth")
        record = received()
        assert record["request"]["history"] == [{"role": "user", "content": q},
                                                {"role": "assistant", "content": "reply:" + q}]
        assert enabled(apply)
        assert "64%" in text(apply) and text(child(dialog, 630)) == "建议已就绪"
        assert text(child(main, 110)) == "80"   # strength edit remains untouched
        click(apply)
        wait(lambda: enabled(keep), "suggested preview rendered")
        assert text(child(main, 110)) == "64" and not visible(dialog)
        click(get("本地看图对话…"))
        ask("after preview")
        next_record = received()
        assert next_record["red"] != record["red"]  # the rendered image was sent
        assert {k: next_record["request"][k] for k in ("preset", "strength", "ev")} == {
            "preset": 4, "strength": 64, "ev": .25}

        ask("suggest again")
        received()
        assert enabled(apply)
        set_text(child(main, 110), "65")
        click(get("更新预览"))
        wait(lambda: enabled(keep), "manual preview rendered")
        assert not enabled(apply) and text(child(main, 110)) == "65"

        for msg in ["turn 5", "turn 6"]:
            ask(msg)
            record = received()
            assert len(record["request"]["history"]) == 8
        assert record["request"]["history"][0]["content"] == "suggest warmth"
        ask("error")
        received()
        assert "fixture setup required" in text(log) and text(prompt) == "error" and not enabled(apply)
        ask("invalid")
        received()
        assert "超出范围" in text(log) and not enabled(apply)

        ask("stop")
        wait(observed.is_file, "long request reached bridge")
        click(stop)
        wait(lambda: enabled(submit), "request cancelled", 5)
        assert text(prompt) == "stop" and "reply:stop" not in text(log)
        ask("switch")
        wait(observed.is_file, "stale request reached bridge")
        click(keep)   # The main window must remain responsive during inference.
        click(get("更新预览"))
        wait(lambda: enabled(submit), "new photo ready", 10)
        assert text(prompt) == "" and "reply:" not in text(log)
        ask("new photo")
        assert received()["request"]["history"] == []
        ask("close")
        wait(observed.is_file, "outstanding request at exit")
        temp_exchange = Path(json.loads(observed.read_text("utf-8-sig"))["image"]).parent
        post(main, 0x10, 0, 0)
        assert app.wait(timeout=6) == 0 and not temp_exchange.exists()
    finally:
        if app.poll() is None:
            if main:
                post(main, 0x10, 0, 0)
            try:
                app.wait(timeout=4)
            except subprocess.TimeoutExpired:
                app.kill()
                app.wait()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="FilterLab 聊天 ") as temp:
        check_application(Path(sys.argv[1]).resolve(), Path(temp))
    print("PASS: native preview pixels, history, explicit apply, manual edits, errors, cancellation, photo reset, exit")
