"""Check the installed vision model through the native Windows editor."""
from pathlib import Path
import subprocess
import sys

import native_chat_ui as ui


def verify(screenshot=None):
    project = Path(__file__).resolve().parents[1]
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = 0
    editor = subprocess.Popen([project / "build/Release/FilterLab.exe",
                               project / "tests/scene/coffee.jpg"], startupinfo=startup)
    main = None
    try:
        main = ui.wait(lambda: ui.find_window(editor.pid, "图像工作室"), "editor")
        button = lambda label: ui.find_window(editor.pid, label, main)
        rendered = lambda: ui.enabled(button("应用到照片"))
        ui.wait(rendered, "initial preview")
        # The test hides the top-level window. Inspect the button's own WS_VISIBLE.
        assert ui.u.GetWindowLongW(button("本地看图对话…"), -16) & 0x10000000
        ui.click(button("本地看图对话…"))
        dialog = ui.wait(lambda: ui.find_window(editor.pid, "本地看图对话"), "chat")

        def ask(question):
            submit = ui.child(dialog, 1)
            ui.set_text(ui.child(dialog, 622), question)
            ui.click(submit)
            ui.wait(lambda: ui.enabled(submit), "local reply", 180)
            return ui.text(ui.child(dialog, 621))

        reply = ask("描述照片中央的饮品和容器。")
        assert any(word in reply for word in ["咖啡", "杯"]), reply
        reply = ask("试试银盐黑白，强度 75%，曝光不变。")
        preview = ui.child(dialog, 624)
        assert ui.enabled(preview), reply
        ui.click(preview)
        ui.wait(rendered, "applying proposed preview")
        assert ui.text(ui.child(main, 110)) == "75"
        ui.click(button("本地看图对话…"))
        ask("为什么会有条纹？")
        assert not ui.enabled(preview)
        ui.click(ui.child(dialog, 632))
        ask("提亮暗部，强度 60%")
        status = ui.text(ui.child(dialog, 623))
        assert "提亮暗部" in status and "60%" in status, status
        ui.click(preview)
        ui.wait(rendered, "shadow preview")
        assert ui.text(ui.child(main, 110)) == "60"
        ui.click(button("本地看图对话…"))
        ask("减轻这张屏摄照片的条纹")
        assert "减轻屏摄条纹" in ui.text(ui.child(dialog, 623))
        ui.click(preview)
        ui.wait(rendered, "stripe preview")
        ui.click(button("本地看图对话…"))
        for question, effect in [("柔化细碎纹理，保留大轮廓。", "频域柔化细纹"),
                                 ("让细节更清楚，整体明暗保持不变。", "频域细节增强")]:
            ask(question)
            assert effect in ui.text(ui.child(dialog, 623)), ui.text(ui.child(dialog, 621))
            if screenshot and effect == "频域柔化细纹":
                from PIL import ImageGrab
                ImageGrab.grab(window=dialog).save(screenshot)
            ui.click(preview)
            ui.wait(rendered, effect)
            ui.click(button("本地看图对话…"))
        ask("帮我做频域滤波")
        assert not ui.enabled(preview)
        assert "导出选项" in ask("导出成不超过 50 KB 的 JPEG") and not ui.enabled(preview)
        print("PASS native local model: discussion, style, shadows, notches, spectral smoothing/enhancement and manual export guidance")
    finally:
        if main:
            ui.post(main, 0x0010, 0, 0)
        try:
            editor.wait(timeout=6)
        except subprocess.TimeoutExpired:
            editor.kill()
            editor.wait()


if __name__ == "__main__":
    verify(sys.argv[1] if len(sys.argv)>1 else None)
