"""Capture just our own offscreen native window. Requires Windows and pywin32."""
import argparse
import ctypes
from pathlib import Path
import subprocess
import time

from PIL import Image, ImageChops
import win32con
import win32gui
import win32process
import win32ui


def capture(exe, draft, output):
    ctypes.windll.user32.SetProcessDPIAware()
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = win32con.SW_HIDE
    proc = subprocess.Popen([str(exe), str(draft)], startupinfo=startup)
    win = None
    try:
        for _ in range(60):
            wins = []
            win32gui.EnumWindows(lambda h, _: wins.append(h) if
                                 win32process.GetWindowThreadProcessId(h)[1] == proc.pid
                                 and win32gui.GetWindowText(h) == "图像工作室" else None, None)
            if wins:
                win = wins[0]
                break
            time.sleep(.1)
        if not win:
            raise RuntimeError("Native studio window did not open.")
        width, height = 1330, 800
        win32gui.SetWindowPos(win, 0, -16000, -16000, width, height,
                              win32con.SWP_NOACTIVATE | win32con.SWP_NOZORDER | win32con.SWP_SHOWWINDOW)
        previous = None
        for _ in range(18):
            time.sleep(.35)
            hdc = win32gui.GetWindowDC(win)
            src = win32ui.CreateDCFromHandle(hdc)
            dst = src.CreateCompatibleDC()
            bmp = win32ui.CreateBitmap()
            bmp.CreateCompatibleBitmap(src, width, height)
            dst.SelectObject(bmp)
            try:
                if not ctypes.windll.user32.PrintWindow(win, dst.GetSafeHdc(), 2):
                    raise RuntimeError("PrintWindow failed.")
                image = Image.frombytes("RGB", (width,height), bmp.GetBitmapBits(True), "raw", "BGRX")
            finally:
                dst.DeleteDC()
                src.DeleteDC()
                win32gui.ReleaseDC(win, hdc)
                win32gui.DeleteObject(bmp.GetHandle())
            if previous and not ImageChops.difference(previous,image).getbbox() and image.getextrema()[0][1]>100:
                image.save(output)
                return
            previous = image
        raise RuntimeError("Window failed to settle.")
    finally:
        if win:
            win32gui.PostMessage(win, win32con.WM_CLOSE, 0, 0)
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.terminate()


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("exe", type=Path)
    p.add_argument("drafts", type=Path)
    args = p.parse_args()
    root = Path(__file__).resolve().parents[1]
    for tool, folder in [("photo_frequency","moire"), ("beads","beads")]:
        capture(args.exe, args.drafts / f"{tool}.fl40", root / folder / "workspace.png")
