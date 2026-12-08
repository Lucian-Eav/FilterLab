#pragma once
#include "jpeg_dialog_ids.h"
#include "share_io.hpp"
#include "ui_helpers.hpp"
#include <memory>
#include <thread>
namespace ui {
struct JpegDialog {
    const Image &source;
    SizedJpeg result;
    Bitmap bitmap;
    size_t generation = 0;
    bool active = false, closing = false;
    fs::path saved;
    std::wstring initialLimit;
    int initialUnit;
};
struct JpegJob {
    SizedJpeg jpeg;
    size_t generation = 0;
    std::wstring error;
};
constexpr UINT jpegReady = WM_APP + 51;
inline fs::path chooseJpeg(HWND owner) {
    wchar_t name[32768] = L"FilterLab.jpg";
    OPENFILENAMEW of{sizeof of};
    of.hwndOwner = owner;
    of.lpstrFile = name;
    of.nMaxFile = (DWORD)std::size(name);
    of.lpstrFilter = L"JPEG\0*.jpg;*.jpeg\0\0";
    of.lpstrDefExt = L"jpg";
    of.Flags = OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR | OFN_PATHMUSTEXIST;
    return GetSaveFileNameW(&of) ? fs::path(name) : fs::path();
}
inline INT_PTR CALLBACK jpegDialogProc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    auto d = reinterpret_cast<JpegDialog *>(GetWindowLongPtrW(h, DWLP_USER));
    if (msg == WM_INITDIALOG) {
        d = reinterpret_cast<JpegDialog *>(lp);
        SetWindowLongPtrW(h, DWLP_USER, lp);
        SendDlgItemMessageW(h, IDC_JPEG_UNIT, CB_ADDSTRING, 0, (LPARAM)L"KB");
        SendDlgItemMessageW(h, IDC_JPEG_UNIT, CB_ADDSTRING, 0, (LPARAM)L"MB");
        SendDlgItemMessageW(h, IDC_JPEG_UNIT, CB_SETCURSEL, d->initialUnit, 0);
        SetDlgItemTextW(h, IDC_JPEG_LIMIT, d->initialLimit.c_str());
        return TRUE;
    }
    if (!d) return FALSE;
    try {
        if (msg == WM_CLOSE || (msg == WM_COMMAND && LOWORD(wp) == IDCANCEL)) {
            d->closing = true;
            KillTimer(h, 1);
            if (!d->active) EndDialog(h, IDCANCEL);
            else ShowWindow(h, SW_HIDE);
            return TRUE;
        }
        if (msg == WM_COMMAND) {
            if ((LOWORD(wp) == IDC_JPEG_UNIT && HIWORD(wp) == CBN_SELCHANGE) ||
                (LOWORD(wp) == IDC_JPEG_LIMIT && HIWORD(wp) == EN_CHANGE)) {
                d->generation++;
                d->result = {};
                d->bitmap = {};
                EnableWindow(GetDlgItem(h, IDOK), FALSE);
                InvalidateRect(GetDlgItem(h, IDC_JPEG_VIEW), nullptr, FALSE);
                SetDlgItemTextW(h, IDC_JPEG_STATS, L"正在准备压缩预览…");
                SetTimer(h, 1, 250, nullptr);
                return TRUE;
            }
            if (LOWORD(wp) == IDOK && !d->result.bytes.empty()) {
                auto p = chooseJpeg(h);
                if (!p.empty()) {
                    writeJpeg(d->result, p);
                    d->saved = p;
                    d->initialLimit = getText(GetDlgItem(h, IDC_JPEG_LIMIT));
                    d->initialUnit = (int)SendDlgItemMessage(h, IDC_JPEG_UNIT, CB_GETCURSEL, 0, 0);
                    EndDialog(h, IDOK);
                }
                return TRUE;
            }
        }
        if (msg == WM_TIMER && wp == 1) {
            KillTimer(h, 1);
            if (d->active || d->closing) return TRUE;
            const auto limit = getText(GetDlgItem(h, IDC_JPEG_LIMIT));
            wchar_t *end{};
            double n = wcstod(limit.c_str(), &end);
            const bool mb = SendDlgItemMessageW(h, IDC_JPEG_UNIT, CB_GETCURSEL, 0, 0) == 1;
            const double bytes = std::floor(n * (mb ? 1048576. : 1024.));
            if (end == limit.c_str() || *end || !std::isfinite(bytes) || bytes < 1 || bytes > 4294967295.)
                throw std::runtime_error("请输入有效的大小上限（1 KB = 1024 字节）");
            const auto version = d->generation;
            const auto *source = &d->source;
            std::thread([source, version, h, bytes] {
                auto job = std::make_unique<JpegJob>();
                job->generation = version;
                CoInitializeEx(nullptr, COINIT_MULTITHREADED);
                try { job->jpeg = fitJpeg(*source, (size_t)bytes); }
                catch (const std::exception &e) { job->error = wide(e.what()); }
                CoUninitialize();
                if (PostMessageW(h, jpegReady, 0, (LPARAM)job.get())) job.release();
            }).detach();
            d->active = true;
            return TRUE;
        }
        if (msg == jpegReady) {
            std::unique_ptr<JpegJob> job(reinterpret_cast<JpegJob *>(lp));
            d->active = false;
            if (d->closing) { EndDialog(h, IDCANCEL); return TRUE; }
            if (d->generation != job->generation) { SetTimer(h, 1, 50, nullptr); return TRUE; }
            if (!job->error.empty()) {
                SetDlgItemTextW(h, IDC_JPEG_STATS, job->error.c_str());
            } else {
                d->result = std::move(job->jpeg);
                d->bitmap.set(d->result.preview);
                const auto &r = d->result;
                auto label = L"实际 " + std::to_wstring(r.bytes.size()) + L" 字节  ·  " +
                             std::to_wstring(r.preview.w) + L" × " + std::to_wstring(r.preview.h) +
                             L"  ·  JPEG 质量 " + std::to_wstring(r.quality) + L"/100";
                SetDlgItemTextW(h, IDC_JPEG_STATS, label.c_str());
                InvalidateRect(GetDlgItem(h, IDC_JPEG_VIEW), nullptr, FALSE);
                EnableWindow(GetDlgItem(h, IDOK), TRUE);
            }
            return TRUE;
        }
        if (msg == WM_DRAWITEM && wp == IDC_JPEG_VIEW) {
            auto &item = *reinterpret_cast<DRAWITEMSTRUCT *>(lp);
            fill(item.hDC, item.rcItem, RGB(20, 20, 20));
            d->bitmap.draw(item.hDC, item.rcItem);
            return TRUE;
        }
    } catch (const std::exception &e) {
        SetDlgItemTextW(h, IDC_JPEG_STATS, wide(e.what()).c_str());
        return TRUE;
    }
    return FALSE;
}
}
