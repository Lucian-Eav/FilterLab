#pragma once
#include "editor_pixels.hpp"

namespace fl::edit {
struct ToneControls {
    double contrast, shadows, highlights, saturation, vibrance;
};

// Input is display-encoded sRGB after exposure and white balance, normalized to [0, 1].
inline Color adjustTone(const Color &rgb, const ToneControls &controls) {
    const double y = luma(rgb);
    const double headroom = 1.0 - y;
    const double lifted = y + 0.6 * controls.shadows * y * (headroom * headroom)
                            + 0.6 * controls.highlights * (y * y) * headroom;
    const double target = clip(lifted + 3.2 * controls.contrast * (lifted - 0.5) * lifted * (1.0 - lifted));

    const auto [low, high] = std::minmax_element(rgb.begin(), rgb.end());
    const double saturation = (*high - *low) / std::max(*high, 1e-5);
    const double brightnessRatio = target / std::max(y, 1e-5);
    const double vibranceGain = 1.0 + controls.vibrance * (1.0 - saturation);
    Color chroma{};
    for (size_t c = 0; c < chroma.size(); ++c)
        chroma[c] = (rgb[c] - y) * brightnessRatio * (1.0 + controls.saturation) * vibranceGain;
    // Scale the three deviations together to fit the available RGB gamut at the new luma.
    return compose(target, chroma);
}
} // namespace fl::edit
