#include "../src/tone.hpp"
#include <cstdint>
#include <iostream>
#include <stdexcept>

namespace {
using fl::edit::Color;
using fl::edit::ToneControls;

void checkTone() {
    const ToneControls controls{.64, -.45, .72, .9, .85};
    // Input and reference output in normalized RGB, including both gamut boundaries.
    struct Sample { Color in, expected; };
    const Sample samples[] = {
        {{.8, .12, .25}, {.72304901649127773, 0, .13822995903509722}},
        {{.86, .8, .77}, {1, .93471498486957760, .90207247730436624}},
        {{.1, .8, .45}, {0, .98635531849633895, .49317765924816948}},
        {{.9, .55, .01}, {1, .64105389055493300, .087251321696829698}},
        {{1e-6, 3e-6, 1e-5}, {0, 0, 0}},
    };
    for (const auto &sample : samples) {
        auto actual = fl::edit::adjustTone(sample.in, controls);
        for (size_t k = 0; k < actual.size(); ++k)
            if (!(std::abs(actual[k] - sample.expected[k]) <= 1e-13))
                throw std::runtime_error("Unexpected floating point tone value");
    }
}

fl::Image colorChart() {
    fl::Image chart{8, 4};
    for (int i = 0; i < 32; ++i) {
        const int v = 25 + (i * 19) % 178;
        // Twenty near-neutral patches allow the automatic white balance estimator to run.
        std::array<int, 3> patch = i < 20 ? std::array<int, 3>{v + 8, v, v - 6}
                                          : std::array<int, 3>{(i * 11) % 256, (i * 67) % 256, (i * 41) % 256};
        for (int channel : patch)
            chart.rgb.push_back(static_cast<unsigned char>(channel));
    }
    return chart;
}

std::uint64_t pixelHash(const fl::Image &image) {
    std::uint64_t hash = 14695981039346656037ULL;
    for (auto value : image.rgb)
        hash = (hash ^ value) * 1099511628211ULL;
    return hash;
}

void checkEditor() {
    struct Case {
        const char *name;
        const wchar_t *tool;
        std::map<std::wstring, double> settings;
        std::uint64_t expectedHash;
    };
    const Case cases[] = {
        {"neutral", L"photo_color", {}, 8436017673683654875ULL},
        {"mixed", L"photo_color",
         {{L"contrast", .32}, {L"shadows", .16}, {L"highlights", -.21}, {L"saturation", .25},
          {L"vibrance", -.11}, {L"exposure", .4}, {L"temperature", 14}, {L"tint", -8}},
         16963487864518882829ULL},
        {"bright", L"photo_color",
         {{L"contrast", 1}, {L"shadows", -1}, {L"highlights", 1}, {L"saturation", 1},
          {L"vibrance", 1}, {L"exposure", 3}, {L"temperature", 100}, {L"tint", -100}},
         5695889387266095965ULL},
        {"dark monochrome", L"photo_color",
         {{L"contrast", -1}, {L"shadows", 1}, {L"highlights", -1}, {L"saturation", -1},
          {L"vibrance", -1}, {L"exposure", -3}, {L"temperature", -100}, {L"tint", 100}},
         17374624930711884592ULL},
        {"automatic white balance", L"photo_wb", {{L"autoWB", 1}}, 16856114967084257632ULL},
        {"white balance and channel gains", L"photo_wb",
         {{L"temperature", -100}, {L"tint", 100}, {L"autoWB", 1}, {L"red", .1}, {L"green", 10},
          {L"blue", .7}}, 14140508038781017202ULL},
    };
    const auto chart = colorChart();
    for (const auto &test : cases) {
        fl::Request request{test.tool, {chart}, test.settings};
        auto result = fl::runEditor(request).image;
        if (result.w != chart.w || result.h != chart.h || pixelHash(result) != test.expectedHash)
            throw std::runtime_error(std::string("RGB8 regression: ") + test.name);
    }
}
} // namespace

int main() {
    try {
        checkTone();
        checkEditor();
        std::cout << "Passed 5 floating point vectors and 6 RGB8 editor presets\n";
    } catch (const std::exception &e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
