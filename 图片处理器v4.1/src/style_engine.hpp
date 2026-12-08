#pragma once
#include "engine.hpp"

namespace fl::looks {
struct Advice {
    std::wstring subject;
    int preset;
    double strength, ev;
    double highlight = 0;
};
struct Subject {
    std::wstring name;
    std::string profile;
};
const std::vector<std::wstring>& names();
Advice recommend(const Image& image);
Advice refine(Advice metered, const Subject& subject);
Image apply(const Image& image, int preset, double strength, double ev);
}
