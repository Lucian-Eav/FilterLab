#pragma once
#include "editor_pixels.hpp"

namespace fl::edit {
inline Image extrema(const Image &a, int radius, int boundary, bool largest) {
    Image tmp = blank(a.w, a.h), out = blank(a.w, a.h);
    // Flat square dilation and erosion are separable.
    for (int axis = 0; axis < 2; ++axis) {
        const Image &src = axis ? tmp : a;
        Image &dst = axis ? out : tmp;
        for (int y = 0; y < a.h; ++y)
            for (int x = 0; x < a.w; ++x)
                for (int c = 0; c < 3; ++c) {
                    unsigned char v = largest ? 0 : 255;
                    for (int k = -radius; k <= radius; ++k) {
                        const int xx = border(x + (axis ? 0 : k), a.w, boundary);
                        const int yy = border(y + (axis ? k : 0), a.h, boundary);
                        const unsigned char n =
                            xx < 0 || yy < 0 ? 0 : src.rgb[3 * index(xx, yy, a.w) + c];
                        v = largest ? std::max(v, n) : std::min(v, n);
                    }
                    dst.rgb[3 * index(x, y, a.w) + c] = v;
                }
    }
    return out;
}
inline Result spatial(const Request &req, const Image &a) {
    const auto id = req.id.substr(8);
    const int boundary = int(std::lround(parameter(req, L"boundary", 0, 0, 2)));
    const int side = 2 * int(std::lround((parameter(req, L"size", 3, 3, 7) - 1) / 2)) + 1;
    const int r = side / 2;
    Image out = blank(a.w, a.h);
    if (id == L"erode" || id == L"dilate" || id == L"open" || id == L"close") {
        const bool high = id == L"dilate" || id == L"close";
        out = extrema(a, r, boundary, high);
        if (id == L"open" || id == L"close")
            out = extrema(out, r, boundary, !high);
    } else if (id == L"median") {
        std::array<unsigned char, 49> window{};
        for (int y = 0; y < a.h; ++y)
            for (int x = 0; x < a.w; ++x)
                for (int c = 0; c < 3; ++c) {
                    size_t used = 0;
                    for (int j = -r; j <= r; ++j)
                        for (int i = -r; i <= r; ++i) {
                            const int xx = border(x + i, a.w, boundary),
                                      yy = border(y + j, a.h, boundary);
                            window[used++] = xx < 0 || yy < 0 ? 0 : a.rgb[3 * index(xx, yy, a.w) + c];
                        }
                    auto mid = window.begin() + used / 2;
                    std::nth_element(window.begin(), mid, window.begin() + used);
                    out.rgb[3 * index(x, y, a.w) + c] = *mid;
                }
    } else if (id == L"sobel" || id == L"prewitt" || id == L"directional" || id == L"edge" ||
               id == L"laplacian") {
        Plane lumin = luminance(a);
        auto get = [&](int x, int y) {
            x = border(x, a.w, boundary);
            y = border(y, a.h, boundary);
            return x < 0 || y < 0 ? 0.f : lumin[index(x, y, a.w)];
        };
        const double angle = parameter(req, L"angle", 0, -180, 180) * pi / 180.;
        const double threshold = parameter(req, L"threshold", .2, 0, 1);
        const int center = id == L"prewitt" ? 1 : 2;
        for (int y = 0; y < a.h; ++y)
            for (int x = 0; x < a.w; ++x) {
                double magnitude = 0;
                if (id == L"laplacian") {
                    magnitude = .25 * std::abs(get(x + 1, y) + get(x - 1, y) + get(x, y + 1) +
                                               get(x, y - 1) - 4 * get(x, y));
                } else {
                    double gx = 0, gy = 0;
                    for (int k = -1; k <= 1; ++k) {
                        const double weight = double(k == 0 ? center : 1) / (2 + center);
                        gx += weight * (get(x + 1, y + k) - get(x - 1, y + k));
                        gy += weight * (get(x + k, y + 1) - get(x + k, y - 1));
                    }
                    magnitude = id == L"directional"
                                    ? std::abs(gx * std::cos(angle) + gy * std::sin(angle))
                                    : std::hypot(gx, gy);
                    if (id == L"edge")
                        magnitude = std::min(1., magnitude) > threshold ? 1 : 0;
                }
                gray(out, index(x, y, a.w), magnitude);
            }
    } else {
        std::vector<double> weights;
        int kw = side, kh = side;
        if (id == L"gaussian" || id == L"mean") {
            const double sigma = parameter(req, L"sigma", 1, .05, 12);
            for (int y = -r; y <= r; ++y)
                for (int x = -r; x <= r; ++x)
                    weights.push_back(id == L"mean" ? 1
                                                    : std::exp(-.5 * (x * x + y * y) / (sigma * sigma)));
            const double sum = std::accumulate(weights.begin(), weights.end(), 0.);
            for (double &w : weights)
                w /= sum;
        } else if (id == L"sharpen") {
            const double m = parameter(req, L"amount", 1, 0, 12);
            weights = {0, -m, 0, -m, 1 + 4 * m, -m, 0, -m, 0};
            kw = kh = 3;
        } else if (id == L"custom") {
            weights = req.kernel;
            if (weights.empty())
                weights = {0, 0, 0, 0, 1, 0, 0, 0, 0};
            kw = int(std::lround(value(req, L"kernelWidth", std::sqrt(double(weights.size())))));
            if (kw < 1 || kw > 127 || !(kw & 1) || weights.size() % kw || weights.size() / kw > 127)
                throw std::invalid_argument("Custom kernel must have odd dimensions, up to 127");
            kh = int(weights.size() / kw);
            if (kh < 1 || !(kh & 1) ||
                !std::all_of(weights.begin(), weights.end(), [](double d) { return std::isfinite(d); }))
                throw std::invalid_argument(
                    "Custom kernel needs finite coefficients and odd dimensions");
        } else
            throw std::invalid_argument("Unknown spatial filter");
        for (int y = 0; y < a.h; ++y)
            for (int x = 0; x < a.w; ++x) {
                Color sum{};
                for (int j = 0; j < kh; ++j)
                    for (int i = 0; i < kw; ++i) {
                        const int xx = border(x + kw / 2 - i, a.w, boundary),
                                  yy = border(y + kh / 2 - j, a.h, boundary);
                        if (xx < 0 || yy < 0)
                            continue;
                        const auto pixel = read(a, index(xx, yy, a.w));
                        for (int k = 0; k < 3; ++k)
                            sum[k] += pixel[k] * weights[size_t(j) * kw + i];
                    }
                put(out, index(x, y, a.w), sum);
            }
    }
    return {std::move(out), L"已应用空间域算子。边界与核尺寸取自当前参数。", {}};
}
} // namespace fl::edit
