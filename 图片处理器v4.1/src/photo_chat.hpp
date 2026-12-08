#pragma once
#include "ui_helpers.hpp"
#include "style_engine.hpp"
#include <shlobj.h>
#include <atomic>
#include <memory>
#include <thread>
#include <winrt/Windows.Data.Json.h>
#include <winrt/Windows.Foundation.Collections.h>

namespace ui::photochat {
namespace json = winrt::Windows::Data::Json;
inline constexpr const wchar_t *repairIds[] = {L"natural", L"shadows", L"paper", L"stripes", L"freqsoft", L"freqdetail"};
struct Turn {
    std::wstring user, assistant;
};
struct Settings {
    int preset = 0, strength = 80;
    double ev = 0;
    int repair = -1;
};
struct Reply {
    bool ok = false, preview = false;
    std::wstring text;
    Settings settings;
};
inline constexpr size_t maxTurns = 4;
inline constexpr int maxPrompt = 2000;
inline constexpr size_t maxReply = 5000;

// Limit work on the UI thread to the transmitted pixel count, even for large originals.
inline Image snapshot(const Image &src) {
    double ratio = std::min(1.0, 896.0 / std::max(src.w, src.h));
    if (ratio == 1) return src;
    int w = std::max(1, int(std::lround(src.w * ratio)));
    int h = std::max(1, int(std::lround(src.h * ratio)));
    Image out{w, h, std::vector<BYTE>(size_t(w) * h * 3)};
    for (int y = 0; y < h; ++y) {
        const double sy = (y + .5) * src.h / h - .5;
        int y0 = int(sy), y1 = std::min(y0 + 1, src.h - 1);
        for (int x = 0; x < w; ++x) {
            const double sx = (x + .5) * src.w / w - .5;
            int x0 = int(sx), x1 = std::min(x0 + 1, src.w - 1);
            auto channel = [&](int row, int col, int c) { return src.rgb[(size_t(row) * src.w + col) * 3 + c]; };
            for (int c = 0; c < 3; ++c) {
                double a = channel(y0, x0, c) + (sx - x0) * (channel(y0, x1, c) - channel(y0, x0, c));
                double b = channel(y1, x0, c) + (sx - x0) * (channel(y1, x1, c) - channel(y1, x0, c));
                out.rgb[(size_t(y) * w + x) * 3 + c] = BYTE(a + (sy - y0) * (b - a) + .5);
            }
        }
    }
    return out;
}

struct ExchangeFiles {
    fs::path dir, image, request, response;
    ExchangeFiles() {
        GUID id{};
        wchar_t name[40]{};
        winrt::check_hresult(CoCreateGuid(&id));
        StringFromGUID2(id, name, int(std::size(name)));
        const auto leaf = std::wstring(L"FilterLab-chat-") + name;
        std::error_code ec;
        auto parent = fs::temp_directory_path(ec);
        dir = parent / leaf;
        if (ec || !fs::create_directory(dir, ec)) {
            PWSTR local = nullptr;
            if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local)))
                throw std::runtime_error("无法访问本地对话临时目录。");
            parent = fs::path(local) / L"FilterLab" / L"chat-temp";
            CoTaskMemFree(local);
            fs::create_directories(parent, ec);
            dir = parent / leaf;
            if (ec || !fs::create_directory(dir, ec)) {
                // A portable installation can have a writable directory even when
                // the current user profile does not allow the editor to write there.
                dir = exeFolder() / leaf;
                if (!fs::create_directory(dir)) throw std::runtime_error("无法创建本地对话临时目录。");
            }
        }
        image = dir / L"preview.png";
        request = dir / L"request.json";
        response = dir / L"response.json";
    }
    ~ExchangeFiles() {
        std::error_code ec;
        for (const auto *p : {&image, &request, &response, &dir}) fs::remove(*p, ec);
    }
};

inline void writeRequest(const fs::path &path, const std::wstring &prompt, const std::vector<Turn> &turns,
                         const Settings &settings) {
    json::JsonArray history;
    auto add = [&](const wchar_t *role, const std::wstring &text) {
        json::JsonObject message;
        message.SetNamedValue(L"role", json::JsonValue::CreateStringValue(role));
        message.SetNamedValue(L"content", json::JsonValue::CreateStringValue(text));
        history.Append(message);
    };
    for (const auto &turn : turns) {
        add(L"user", turn.user);
        add(L"assistant", turn.assistant);
    }
    json::JsonObject doc;
    doc.SetNamedValue(L"prompt", json::JsonValue::CreateStringValue(prompt));
    doc.SetNamedValue(L"history", history);
    doc.SetNamedValue(L"preset", json::JsonValue::CreateNumberValue(settings.preset));
    doc.SetNamedValue(L"strength", json::JsonValue::CreateNumberValue(settings.strength));
    doc.SetNamedValue(L"ev", json::JsonValue::CreateNumberValue(settings.ev));
    if (settings.repair >= 0 && settings.repair < int(std::size(repairIds))) {
        json::JsonObject repair;
        repair.SetNamedValue(L"strength", json::JsonValue::CreateNumberValue(settings.strength));
        doc.SetNamedValue(L"repairSettings", repair);
        doc.SetNamedValue(L"repairGoal", json::JsonValue::CreateStringValue(repairIds[settings.repair]));
    }
    std::ofstream stream(path, std::ios::binary);
    stream << winrt::to_string(doc.Stringify());
    stream.close();
    if (!stream) throw std::runtime_error("无法写入本地对话请求。");
}

inline json::JsonObject readResponse(const fs::path &path) {
    std::error_code ec;
    auto size = fs::file_size(path, ec);
    if (ec || !size || size > 128 * 1024)
        throw std::runtime_error("本地模型没有返回有效答复。请检查模型安装状态后重试。");
    std::ifstream stream(path, std::ios::binary);
    std::string bytes(size_t(size), '\0');
    if (!stream.read(bytes.data(), static_cast<std::streamsize>(size)))
        throw std::runtime_error("无法读取本地模型的答复。");
    if (bytes.compare(0, 3, "\xEF\xBB\xBF") == 0) bytes.erase(0, 3);
    return json::JsonObject::Parse(winrt::to_hstring(bytes));
}

inline Reply readReply(const fs::path &path) {
    try {
        auto doc = readResponse(path);
        Reply reply;
        reply.ok = doc.GetNamedBoolean(L"ok");
        reply.text = doc.GetNamedString(L"reply");
        if (reply.text.empty() || reply.text.size() > maxReply) throw std::runtime_error("本地答复为空或过长。");
        if (!reply.ok) return reply;
        auto action = doc.GetNamedString(L"action");
        if (action == L"discuss") return reply;
        for (int i = 0; i < int(std::size(repairIds)); ++i) {
            if (action != repairIds[i]) continue;
            const auto strength = doc.GetNamedNumber(L"strength");
            if (!(strength >= 0 && strength <= 100 && strength == std::floor(strength)))
                throw std::runtime_error("修复强度超出范围。");
            reply.settings.repair = i;
            reply.settings.strength = static_cast<int>(strength);
            reply.preview = true;
            return reply;
        }
        if (action != L"preview") throw std::runtime_error("本地模型返回了无法识别的操作。");
        const double preset = doc.GetNamedNumber(L"preset"), strength = doc.GetNamedNumber(L"strength"),
                     ev = doc.GetNamedNumber(L"ev");
        if (!(preset >= 0 && preset < double(fl::looks::names().size()) && preset == std::floor(preset) &&
              strength >= 0 && strength <= 100 && strength == std::floor(strength) && ev >= -1 && ev <= 1))
            throw std::runtime_error("本地模型建议的参数超出范围。");
        reply.preview = true;
        reply.settings = {int(preset), int(strength), ev};
        return reply;
    } catch (const winrt::hresult_error &) {
        throw std::runtime_error("本地模型的答复格式不正确，请重试。");
    }
}

inline bool runBridge(const fs::path &bridge, const ExchangeFiles &files, bool withRequest, HANDLE cancel) {
    if (WaitForSingleObject(cancel, 0) == WAIT_OBJECT_0) return false;
    wchar_t sys[MAX_PATH + 1]{};
    if (!GetSystemDirectoryW(sys, MAX_PATH)) throw std::runtime_error("无法找到 Windows 系统目录。");
    const auto shell = fs::path(sys) / L"WindowsPowerShell/v1.0/powershell.exe";
    auto quote = [](const fs::path &p) { return L"\"" + p.wstring() + L"\""; };
    auto args = quote(shell) + L" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " +
                quote(bridge) + L" -Image " + quote(files.image) +
                (withRequest ? L" -Request " + quote(files.request) : L"") +
                L" -Response " + quote(files.response);
    STARTUPINFOW si{sizeof(si)};
    si.dwFlags = STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    PROCESS_INFORMATION pi{};
    if (!CreateProcessW(shell.c_str(), args.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW,
                        nullptr, bridge.parent_path().c_str(), &si, &pi))
        throw std::runtime_error("无法启动本地看图组件。");
    winrt::handle process{pi.hProcess};
    CloseHandle(pi.hThread);
    HANDLE events[] = {cancel, process.get()};
    auto state = WaitForMultipleObjects(2, events, FALSE, 10 * 60 * 1000);
    if (state != WAIT_OBJECT_0 + 1) {
        // The shared inference server belongs to the user. Only stop this request's PowerShell.
        TerminateProcess(process.get(), ERROR_CANCELLED);
        WaitForSingleObject(process.get(), INFINITE);
        if (state == WAIT_OBJECT_0) return false;
        throw std::runtime_error("等待本地模型超时，请重试。");
    }
    return true; // A nonzero exit may still contain an actionable message.
}

inline Reply exchange(const Image &image, const std::wstring &prompt, const std::vector<Turn> &turns,
                      const Settings &settings, HANDLE cancel) {
    winrt::init_apartment();
    struct Apartment { ~Apartment() { winrt::uninit_apartment(); } } apartment;
    const auto bridge = exeFolder() / L"assets/chat/chat.ps1";
    if (!fs::is_regular_file(bridge)) throw std::runtime_error("找不到看图组件 assets/chat/chat.ps1。请检查安装目录。");
    ExchangeFiles files;
    savePng(image, files.image);
    writeRequest(files.request, prompt, turns, settings);
    if (!runBridge(bridge, files, true, cancel)) return {};
    return readReply(files.response);
}

struct Task {
    winrt::handle cancel{CreateEventW(nullptr, TRUE, FALSE, nullptr)};
    std::atomic_bool done{false};
    std::thread worker;
    Reply reply;
    bool discarded = false;
    Task(Image image, std::wstring prompt, std::vector<Turn> turns, Settings settings) {
        if (!cancel) throw std::runtime_error("无法创建本地对话任务。");
        worker = std::thread([this, image = std::move(image), prompt = std::move(prompt),
                              turns = std::move(turns), settings] {
            try {
                reply = exchange(image, prompt, turns, settings, cancel.get());
            } catch (const std::exception &e) {
                reply.text = wide(e.what());
            } catch (...) {
                reply.text = L"本地看图组件未能完成请求。";
            }
            done.store(true);
        });
    }
    void stop() { discarded = true; SetEvent(cancel.get()); }
    ~Task() {
        stop();
        if (worker.joinable()) worker.join();
    }
};
} // namespace ui::photochat
