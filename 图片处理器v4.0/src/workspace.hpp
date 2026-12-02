#pragma once
#include "engine.hpp"
#include <chrono>
#include <cmath>
#include <fstream>
#include <stdexcept>
namespace fl {
using Images = std::vector<Image>;
struct Settings {
    std::map<std::wstring, double> values;
    std::vector<double> points, kernel;
    std::wstring text;
};
struct MediaState {
    Images inputs;
    std::vector<Images> undo, redo;
};
struct Workspace {
    std::wstring tool;
    Images inputs;
    std::map<std::wstring, Settings> settings;
    std::filesystem::path course;
    std::vector<Images> undo, redo;
    std::map<std::wstring, MediaState> sessions;
};
namespace draft {
inline void expect(bool valid) {
    if (!valid)
        throw std::runtime_error("草稿无效、不完整，或尺寸超出支持范围");
}
struct Writer {
    std::ofstream f;
    template <class T> void put(T x) {
        f.write(reinterpret_cast<char *>(&x), sizeof x);
    }
    void text(const std::wstring &s) {
        auto u = utf8(s);
        put<uint32_t>((uint32_t)u.size());
        f.write(u.data(), u.size());
    }
    void numbers(const std::vector<double> &v) {
        put<uint32_t>((uint32_t)v.size());
        for (auto x : v)
            put(x);
    }
    void images(const Images &a) {
        put<uint32_t>((uint32_t)a.size());
        for (const auto &i : a) {
            put<int>(i.w);
            put<int>(i.h);
            f.write((const char *)i.rgb.data(), i.rgb.size());
        }
    }
};
struct Reader {
    std::ifstream f;
    uint64_t left;
    void bytes(char *p, size_t n) {
        expect(n <= left);
        f.read(p, n);
        expect(bool(f));
        left -= n;
    }
    template <class T> T get() {
        T v{};
        bytes(reinterpret_cast<char *>(&v), sizeof v);
        return v;
    }
    uint32_t count(uint32_t max) {
        auto n = get<uint32_t>();
        expect(n <= max);
        return n;
    }
    std::wstring text() {
        auto n = count(1 << 20);
        std::string s(n, 0);
        bytes(s.data(), n);
        return wide(s);
    }
    std::vector<double> numbers() {
        auto n = count(200000);
        std::vector<double> v(n);
        for (auto &x : v) {
            x = get<double>();
            expect(std::isfinite(x));
        }
        return v;
    }
    Images images() {
        Images a;
        auto n = count(512);
        for (unsigned k = 0; k < n; k++) {
            Image i;
            i.w = get<int>();
            i.h = get<int>();
            expect(i.w > 0 && i.h > 0 && uint64_t(i.w) * i.h <= 160000000);
            size_t size = size_t(i.w) * i.h * 3;
            expect(size <= left);
            i.rgb.resize(size);
            bytes((char *)i.rgb.data(), size);
            a.push_back(std::move(i));
        }
        return a;
    }
};
inline void save(const Workspace &w, const std::filesystem::path &dest) {
    auto tmp = dest;
    tmp += L".partial";
    try {
        Writer z{std::ofstream(tmp, std::ios::binary | std::ios::trunc)};
        z.f.write("FL40WS04", 8);
        z.text(w.tool);
        z.text(w.course.wstring());
        z.images(w.inputs);
        z.put<uint32_t>((uint32_t)w.settings.size());
        for (auto &[id, s] : w.settings) {
            z.text(id);
            z.put<uint32_t>((uint32_t)s.values.size());
            for (auto &[key, v] : s.values) {
                z.text(key);
                z.put(v);
            }
            z.numbers(s.points);
            z.numbers(s.kernel);
            z.text(s.text);
        }
        for (const auto *stack : {&w.undo, &w.redo}) {
            z.put<uint32_t>((uint32_t)stack->size());
            for (const auto &h : *stack)
                z.images(h);
        }
        if (!w.sessions.empty()) {
            z.f.write("MED1", 4);
            z.put<uint32_t>((uint32_t)w.sessions.size());
            for (const auto &[id, media] : w.sessions) {
                z.text(id);
                z.images(media.inputs);
                for (const auto *stack : {&media.undo, &media.redo}) {
                    z.put<uint32_t>((uint32_t)stack->size());
                    for (const auto &h : *stack)
                        z.images(h);
                }
            }
        }
        z.f.close();
        if (!z.f)
            throw std::runtime_error("写入草稿失败");
        std::filesystem::rename(tmp, dest);
    } catch (...) {
        std::error_code ec;
        std::filesystem::remove(tmp, ec);
        throw;
    }
}
inline Workspace load(const std::filesystem::path &p) {
    Reader z{std::ifstream(p, std::ios::binary), std::filesystem::file_size(p)};
    char header[8];
    z.bytes(header, 8);
    expect(std::string(header, 8) == "FL40WS04");
    Workspace w;
    w.tool = z.text();
    w.course = z.text();
    w.inputs = z.images();
    auto n = z.count(1024);
    while (n--) {
        auto id = z.text();
        auto &s = w.settings[id];
        auto m = z.count(1024);
        while (m--) {
            auto key = z.text();
            double d = z.get<double>();
            expect(std::isfinite(d));
            s.values[key] = d;
        }
        s.points = z.numbers();
        s.kernel = z.numbers();
        s.text = z.text();
    }
    for (auto *stack : {&w.undo, &w.redo}) {
        auto count = z.count(16);
        while (count--)
            stack->push_back(z.images());
    }
    if (z.left) {
        char marker[4];
        z.bytes(marker, 4);
        expect(std::string(marker, 4) == "MED1");
        auto mediaCount = z.count(128);
        while (mediaCount--) {
            auto key = z.text();
            auto &media = w.sessions[key];
            media.inputs = z.images();
            for (auto *stack : {&media.undo, &media.redo}) {
                auto depth = z.count(16);
                while (depth--)
                    stack->push_back(z.images());
            }
        }
    }
    expect(z.left == 0);
    return w;
}
} // namespace draft
struct Library {
    std::vector<Tool> tools;
    std::map<std::wstring, Result (*)(const Request &)> run;
    Library() {
        auto add = [&](std::vector<Tool> ts, Result (*f)(const Request &)) {
            for (auto &t : ts) {
                if (!run.emplace(t.id, f).second)
                    throw std::runtime_error("工具 ID 重复");
                tools.push_back(std::move(t));
            }
        };
        add(samplingTools(), runSampling);
        add(editorTools(), runEditor);
        add(extendedTools(), runExtended);
        add(courseTools(), runCourse);
    }
    const Tool &find(const std::wstring &id) const {
        for (auto &t : tools)
            if (t.id == id)
                return t;
        throw std::runtime_error("无法识别的工具");
    }
    Request prepare(const Workspace &w) const {
        Request r;
        r.id = w.tool;
        r.inputs = w.inputs;
        r.dataFile = w.course;
        auto &t = find(r.id);
        for (auto &o : t.options)
            r.values[o.id] = o.initial;
        auto it = w.settings.find(r.id);
        if (it != w.settings.end()) {
            auto &s = it->second;
            for (auto &[id, v] : s.values)
                r.values[id] = v;
            r.points = s.points;
            r.kernel = s.kernel;
            r.text = s.text;
        }
        return r;
    }
};
inline std::filesystem::path uniqueFolder(const std::filesystem::path &p, const std::wstring &prefix) {
    std::filesystem::create_directories(p);
    for (int n = 0;; n++) {
        auto now = std::chrono::system_clock::now();
        auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()).count();
        auto tt = std::chrono::system_clock::to_time_t(now);
        struct tm t{};
        localtime_s(&t, &tt);
        wchar_t stamp[48];
        swprintf_s(stamp, L"%04d%02d%02d-%02d%02d%02d-%03d", t.tm_year + 1900, t.tm_mon + 1, t.tm_mday,
                   t.tm_hour, t.tm_min, t.tm_sec, int(ms % 1000));
        auto dir = p / (prefix + stamp + (n ? L"-" + std::to_wstring(n) : L""));
        if (std::filesystem::create_directory(dir))
            return dir;
    }
}
inline std::wstring pngName(std::wstring name) {
    for (auto &c : name)
        if (c < 32 || wcschr(L"<>:\"/\\|?*", c))
            c = L'_';
    if (name.empty())
        name = L"image";
    if (name.size() < 4 || name.substr(name.size() - 4) != L".png")
        name += L".png";
    return name;
}
inline void exportImages(const Result &res, const std::filesystem::path &dest) {
    if (res.image.w)
        savePng(res.image, dest / L"result.png");
    for (auto &[name, image] : res.extras)
        if (image.w)
            savePng(image, dest / pngName(name));
}
} // namespace fl
