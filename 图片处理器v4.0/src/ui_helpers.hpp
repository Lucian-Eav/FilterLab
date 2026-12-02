#pragma once
#include <windows.h>
#include "workspace.hpp"
#include <cmath>
#include <commctrl.h>
#include <commdlg.h>
#include <iomanip>
#include <shobjidl.h>
#include <sstream>

#include <windowsx.h>
#include <wrl/client.h>
namespace ui {
using namespace fl;
namespace fs = std::filesystem;
using Microsoft::WRL::ComPtr;
inline const wchar_t *photoFilter =
    L"照片 (*.png, *.jpg, *.tif, *.bmp)\0*.png;*.jpg;*.jpeg;*.tif;*.tiff;*.bmp\0所有文件\0*.*\0\0";
inline std::vector<fs::path> chooseFiles(HWND owner, const wchar_t *filter, bool multi,
                                         const fs::path &dir = {}) {
    std::vector<wchar_t> buf(65536);
    OPENFILENAMEW of{sizeof(of)};
    of.hwndOwner = owner;
    of.lpstrFilter = filter;
    of.lpstrFile = buf.data();
    of.nMaxFile = (DWORD)buf.size();
    of.lpstrInitialDir = dir.empty() ? nullptr : dir.c_str();
    of.Flags = OFN_EXPLORER | OFN_NOCHANGEDIR | OFN_FILEMUSTEXIST | (multi ? OFN_ALLOWMULTISELECT : 0);
    if (!GetOpenFileNameW(&of))
        return {};
    fs::path first = buf.data();
    auto p = buf.data() + wcslen(buf.data()) + 1;
    if (!*p)
        return {first};
    std::vector<fs::path> paths;
    while (*p) {
        paths.push_back(first / p);
        p += wcslen(p) + 1;
    }
    return paths;
}
inline fs::path pickFolder(HWND owner) {
    ComPtr<IFileOpenDialog> dlg;
    if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dlg))))
        return {};
    DWORD opts;
    dlg->GetOptions(&opts);
    dlg->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM);
    dlg->SetTitle(L"选择导出位置，将新建独立结果文件夹");
    if (FAILED(dlg->Show(owner)))
        return {};
    ComPtr<IShellItem> item;
    PWSTR p = nullptr;
    if (FAILED(dlg->GetResult(&item)) || FAILED(item->GetDisplayName(SIGDN_FILESYSPATH, &p)))
        return {};
    fs::path path(p);
    CoTaskMemFree(p);
    return path;
}
inline fs::path photoDest(HWND owner) {
    wchar_t name[32768] = L"FilterLab";
    OPENFILENAMEW of{sizeof(of)};
    of.hwndOwner = owner;
    of.lpstrFile = name;
    of.nMaxFile = 32768;
    of.lpstrFilter = L"PNG\0*.png\0JPEG\0*.jpg\0TIFF\0*.tif\0BMP\0*.bmp\0\0";
    of.lpstrDefExt = L"png";
    of.Flags = OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR | OFN_PATHMUSTEXIST;
    return GetSaveFileNameW(&of) ? fs::path(name) : fs::path();
}
inline HFONT font(int n, int weight) {
    return CreateFontW(-n, 0, 0, 0, weight, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                       CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Microsoft YaHei UI");
}
inline void fill(HDC dc, RECT r, COLORREF c) {
    SetDCBrushColor(dc, c);
    FillRect(dc, &r, (HBRUSH)GetStockObject(DC_BRUSH));
}
inline void text(HDC dc, RECT r, const std::wstring &s, HFONT f,
                 UINT align = DT_LEFT | DT_VCENTER | DT_SINGLELINE) {
    SelectObject(dc, f);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    DrawTextW(dc, s.c_str(), (int)s.size(), &r, align | DT_NOPREFIX);
}
inline std::wstring getText(HWND h) {
    int n = GetWindowTextLengthW(h);
    std::wstring v(n + 1, 0);
    GetWindowTextW(h, v.data(), n + 1);
    v.resize(n);
    return v;
}
inline std::wstring numeric(double v) {
    std::wostringstream os;
    os << std::setprecision(8) << v;
    return os.str();
}
struct Bitmap {
    int w = 0, h = 0;
    std::vector<BYTE> bgr;
    void set(const Image &im) {
        w = im.w;
        h = im.h;
        bgr.resize(size_t(w) * h * 4);
        for (size_t i = 0; i < size_t(w) * h; i++) {
            bgr[i * 4] = im.rgb[i * 3 + 2];
            bgr[i * 4 + 1] = im.rgb[i * 3 + 1];
            bgr[i * 4 + 2] = im.rgb[i * 3];
        }
    }
    RECT draw(HDC dc, RECT box) const {
        if (w < 1 || h < 1)
            return {};
        double scale = std::min(double(box.right - box.left) / w, double(box.bottom - box.top) / h);
        int dw = std::max(1, int(w * scale)), dh = std::max(1, int(h * scale));
        int x = (box.left + box.right - dw) / 2, y = (box.top + box.bottom - dh) / 2;
        BITMAPINFO info{};
        info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth = w;
        info.bmiHeader.biHeight = -h;
        info.bmiHeader.biPlanes = 1;
        info.bmiHeader.biBitCount = 32;
        info.bmiHeader.biCompression = BI_RGB;
        SetStretchBltMode(dc, HALFTONE);
        SetBrushOrgEx(dc, 0, 0, nullptr);
        StretchDIBits(dc, x, y, dw, dh, 0, 0, w, h, bgr.data(), &info, DIB_RGB_COLORS, SRCCOPY);
        return {x, y, x + dw, y + dh};
    }
};
inline bool inside(RECT r, int x, int y) {
    return x >= r.left && x < r.right && y >= r.top && y < r.bottom;
}
inline Image screenshot(HWND window) {
    RECT rc;
    GetClientRect(window, &rc);
    int w = rc.right, h = rc.bottom;
    HDC screen = GetDC(window), dc = CreateCompatibleDC(screen);
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth = w;
    info.bmiHeader.biHeight = -h;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    void *bits = nullptr;
    auto bitmap = CreateDIBSection(screen, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
    auto old = SelectObject(dc, bitmap);
    PrintWindow(window, dc, PW_CLIENTONLY);
    Image out{w, h, std::vector<BYTE>(size_t(w) * h * 3)};
    auto p = (BYTE *)bits;
    for (size_t i = 0; i < size_t(w) * h; i++) {
        out.rgb[i * 3] = p[i * 4 + 2];
        out.rgb[i * 3 + 1] = p[i * 4 + 1];
        out.rgb[i * 3 + 2] = p[i * 4];
    }
    SelectObject(dc, old);
    DeleteObject(bitmap);
    DeleteDC(dc);
    ReleaseDC(window, screen);
    return out;
}
} // namespace ui
