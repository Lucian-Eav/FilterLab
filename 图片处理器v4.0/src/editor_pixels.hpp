#pragma once
#include "engine.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <numeric>
#include <stdexcept>
#include <vector>

namespace fl::edit {
using Plane = std::vector<float>;
using Color = std::array<double, 3>;
constexpr double pi = 3.14159265358979323846;
inline double clip(double v) { return std::clamp(v, 0., 1.); }
inline unsigned char byte(double v) { return static_cast<unsigned char>(std::lround(clip(v) * 255)); }
inline size_t index(int x, int y, int w) { return size_t(y) * w + x; }
inline size_t area(const Image &a) { return size_t(a.w) * a.h; }
inline Image blank(int w, int h) { return {w, h, std::vector<unsigned char>(size_t(w) * h * 3)}; }
inline double luma(const Color &c) { return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]; }
inline Color read(const Image &a, size_t i) {
    return {a.rgb[3 * i] / 255., a.rgb[3 * i + 1] / 255., a.rgb[3 * i + 2] / 255.};
}
inline void put(Image &a, size_t i, const Color &c) {
    for (int k = 0; k < 3; ++k)
        a.rgb[3 * i + k] = byte(c[k]);
}
inline void gray(Image &a, size_t i, double v) { std::fill_n(a.rgb.begin() + 3 * i, 3, byte(v)); }
inline Plane luminance(const Image &a) {
    Plane p(area(a));
    for (size_t i = 0; i < p.size(); ++i)
        p[i] = float(luma(read(a, i)));
    return p;
}
inline Color compose(double lum, const Color &delta) {
    auto extremes = std::minmax_element(delta.begin(), delta.end());
    const double gain = std::clamp(
        std::min((1 - lum) / std::max(*extremes.second, 1e-7), lum / std::max(-*extremes.first, 1e-7)),
        0., 1.);
    return {lum + gain * delta[0], lum + gain * delta[1], lum + gain * delta[2]};
}
inline int border(int p, int n, int mode) {
    if (p >= 0 && p < n)
        return p;
    if (mode == 2)
        return -1;
    if (mode == 0)
        return std::clamp(p, 0, n - 1);
    p %= 2 * n;
    if (p < 0)
        p += 2 * n;
    return std::min(p, 2 * n - 1 - p);
}
inline double parameter(const Request &r, const wchar_t *id, double init, double low, double high) {
    const double v = value(r, id, init);
    if (!std::isfinite(v))
        throw std::invalid_argument("Invalid editor parameter");
    return std::clamp(v, low, high);
}
inline Plane gauss(const Plane &p, int w, int h, double sigma) {
    if (sigma <= 0)
        return p;
    const int radius = std::max(1, int(std::ceil(3 * sigma)));
    std::vector<double> weights(2 * radius + 1);
    for (int k = -radius; k <= radius; ++k)
        weights[k + radius] = std::exp(-.5 * k * k / (sigma * sigma));
    const double sum = std::accumulate(weights.begin(), weights.end(), 0.);
    for (double &k : weights)
        k /= sum;
    Plane tmp(p.size()), out(p.size());
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            double s = 0;
            for (int k = -radius; k <= radius; ++k)
                s += weights[k + radius] * p[index(std::clamp(x + k, 0, w - 1), y, w)];
            tmp[index(x, y, w)] = float(s);
        }
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            double s = 0;
            for (int k = -radius; k <= radius; ++k)
                s += weights[k + radius] * tmp[index(x, std::clamp(y + k, 0, h - 1), w)];
            out[index(x, y, w)] = float(s);
        }
    return out;
}
// Sliding sums preserve the repeated-edge neighbourhood used by the MATLAB pipeline.
inline Plane box(const Plane &p, int w, int h, int r) {
    Plane tmp(p.size()), out(p.size());
    const int len = 2 * r + 1;
    for (int y = 0; y < h; ++y) {
        auto row = &p[size_t(y) * w];
        double sum = 0;
        for (int k = -r; k <= r; ++k)
            sum += row[std::clamp(k, 0, w - 1)];
        for (int x = 0; x < w; ++x) {
            tmp[index(x, y, w)] = float(sum / len);
            sum += row[std::min(x + r + 1, w - 1)] - row[std::max(0, x - r)];
        }
    }
    for (int x = 0; x < w; ++x) {
        double sum = 0;
        for (int k = -r; k <= r; ++k)
            sum += tmp[index(x, std::clamp(k, 0, h - 1), w)];
        for (int y = 0; y < h; ++y) {
            out[index(x, y, w)] = float(sum / len);
            sum += tmp[index(x, std::min(y + r + 1, h - 1), w)] - tmp[index(x, std::max(0, y - r), w)];
        }
    }
    return out;
}
inline Color sample(const Image &a, double x, double y) {
    x = std::clamp(x, 0., double(a.w - 1));
    y = std::clamp(y, 0., double(a.h - 1));
    const int x0 = int(x), y0 = int(y), x1 = std::min(x0 + 1, a.w - 1), y1 = std::min(y0 + 1, a.h - 1);
    const auto top0 = read(a, index(x0, y0, a.w)), top1 = read(a, index(x1, y0, a.w));
    const auto bot0 = read(a, index(x0, y1, a.w)), bot1 = read(a, index(x1, y1, a.w));
    Color c{};
    const double dx = x - x0, dy = y - y0;
    for (int k = 0; k < 3; ++k)
        c[k] = (1 - dy) * ((1 - dx) * top0[k] + dx * top1[k]) + dy * ((1 - dx) * bot0[k] + dx * bot1[k]);
    return c;
}
} // namespace fl::edit
