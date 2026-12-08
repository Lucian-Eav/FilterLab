#pragma once
#include "engine.hpp"

namespace fl::scene {
// The subject describes the dominant content of a photograph. "unknown" lets
// the caller fall back to its own exposure/palette measurements.
std::string classify(const fl::Image &image);
// False denotes an unavailable model/runtime so a host can use another backend.
bool tryClassify(const fl::Image &image, std::string &subject);
}
