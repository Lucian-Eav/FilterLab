#include "../src/engine.hpp"
#include "../src/editor_fft.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
using namespace fl;

std::vector<unsigned char> contents(const std::filesystem::path &path) {
    std::ifstream file(path, std::ios::binary);
    if (!file)
        throw std::runtime_error("Missing oracle");
    return {std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>()};
}
void require(bool okay, const char *why) {
    if (!okay)
        throw std::runtime_error(why);
}
void checkFFT() {
    for (auto shape : {std::pair{1, 1}, std::pair{7, 4}, std::pair{6, 5}, std::pair{11, 13}}) {
        auto [w, h] = shape;
        std::vector<std::complex<double>> a(w * h);
        for (int i = 0; i < w * h; ++i)
            a[i] = {std::cos(double(i)), std::sin(i * .371)};
        auto transformed = a;
        fft2(transformed, w, h);
        for (int u = 0; u < w; ++u)
            for (int v = 0; v < h; ++v) {
                std::complex<double> direct{};
                for (int x = 0; x < w; ++x)
                    for (int y = 0; y < h; ++y)
                        direct +=
                            a[y * w + x] * std::polar(1., -2 * fft_detail::pi *
                                                              (double(x * u) / w + double(y * v) / h));
                require(std::abs(transformed[v * w + u] - direct) < 1e-9, "FFT differs from direct DFT");
            }
        fft2(transformed, w, h, true);
        for (size_t i = 0; i < a.size(); ++i)
            require(std::abs(transformed[i] - a[i]) < 1e-11, "FFT inverse error");
    }
}
int main(int argc, char **argv) {
    try {
        checkFFT();
        auto dir = std::filesystem::path(argc > 1 ? argv[1] : "tests/editor_reference");
        Image image{19, 17, contents(dir / "input.rgb")};
        int cases = 0, globalMax = 0, failures = 0;
        for (auto &file : std::filesystem::directory_iterator(dir)) {
            auto id = file.path().stem().wstring();
            if (id == L"input" || file.path().extension() != L".rgb")
                continue;
            Request r{id, {image}};
            if (id.rfind(L"spatial_", 0) == 0) {
                r.values = {{L"boundary", 1}, {L"size", 5},    {L"sigma", 1.3},
                            {L"angle", 34},   {L"amount", .8}, {L"threshold", .19}};
                r.kernel = {0, 1. / 3, 2. / 3, 0, 0, 0, 0, 0, 0};
            } else if (id == L"photo_color") {
                r.values = {{L"exposure", .4},    {L"temperature", 14},  {L"tint", -8},
                            {L"shadows", .16},    {L"highlights", -.21}, {L"contrast", .32},
                            {L"saturation", .25}, {L"vibrance", -.11}};
            } else if (id == L"photo_detail") {
                r.values = {{L"fine", .15}, {L"clarity", .2}, {L"local", .1}};
            } else if (id == L"photo_frequency") {
                r.points = {.76, .41};
                r.values[L"radius"] = .1;
            } else if (id == L"brush_mask_layers" || id == L"brush_frequency_layers") {
                r.id = id == L"brush_mask_layers" ? L"photo_mask" : L"photo_frequency";
                r.points = {.72, .38, .79, .52, -1, -1, .75, .44, .77, .45};
                r.values = {{L"笔_0_radius", .16}, {L"笔_0_opacity", .85}, {L"笔_0_erase", 0},
                            {L"笔_3_radius", .10}, {L"笔_3_opacity", .64}, {L"笔_3_erase", 1}};
            }
            auto out = runEditor(r);
            if (id == L"brush_mask_layers")
                out.image = out.extras[0].second;
            auto oracle = contents(file.path());
            require(oracle.size() == out.image.rgb.size(), "Wrong reference dimensions");
            int worst = 0, different = 0;
            for (size_t i = 0; i < oracle.size(); ++i) {
                int delta = std::abs(int(oracle[i]) - int(out.image.rgb[i]));
                worst = std::max(worst, delta);
                if (delta)
                    ++different;
            }
            std::wcout << id << L" max=" << worst << L" different=" << different << L"\n";
            if (worst > 1)
                ++failures;
            globalMax = std::max(globalMax, worst);
            ++cases;
        }
        Request brush{L"photo_mask", {image}};
        brush.points = {.5, .5};
        brush.values = {{L"radius", .3}, {L"softness", 0}};
        auto masked = runEditor(brush);
        size_t center = 3 * (image.w * (image.h / 2) + image.w / 2);
        require(masked.image.rgb[center] == masked.image.rgb[center + 1] &&
                    masked.image.rgb[center] == masked.image.rgb[center + 2],
                "Mask should desaturate the stroke");
        require(masked.image.rgb[0] == image.rgb[0] && masked.extras[0].second.rgb[0] == 0,
                "Mask should retain original corners");
        auto rotated = runEditor(Request{L"photo_rotate_left", {image}}).image;
        auto restored = runEditor(Request{L"photo_rotate_right", {rotated}}).image;
        require(restored.rgb == image.rgb && restored.w == image.w && restored.h == image.h,
                "Lossless rotation roundtrip failed");
        for (const auto &t : editorTools()) {
            Request r{t.id, {image}};
            for (const auto &p : t.options)
                r.values[p.id] = p.initial;
            require(!runEditor(r).image.rgb.empty(), "Registered tool returned no pixels");
        }
        std::cout << "reference_cases=" << cases << " max_abs_error=" << globalMax
                  << " fft_cases=4 tools=" << editorTools().size() << "\n";
        require(cases >= 27, "Missing MATLAB cases");
        require(!failures, "MATLAB regression exceeded one RGB8 level");
        return 0;
    } catch (const std::exception &e) {
        std::cerr << e.what() << "\n";
        return 1;
    }
}
