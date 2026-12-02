#pragma once
#include "editor_fft.hpp"
#include "editor_pixels.hpp"

namespace fl::edit {
inline void rasterStroke(const Request &req, const Image &a, bool frequency, size_t begin, size_t end,
                         double radius, double softness, Plane &mask, std::vector<size_t> &dirty) {
    const int w = a.w, h = a.h;
    const double spacing = std::max(.5, std::min(w, h) * radius * .22);
    const double rx = frequency ? radius * w : std::max(.5, radius * std::min(w, h));
    const double ry = frequency ? radius * h : rx;
    auto stamp = [&](double px, double py) {
        int wrap = frequency ? 1 : 0;
        for (int sy = -wrap; sy <= wrap; ++sy)
            for (int sx = -wrap; sx <= wrap; ++sx) {
                const double cx = px + sx * w, cy = py + sy * h;
                const int x0 = std::max(0, int(std::ceil(cx - rx))),
                          x1 = std::min(w - 1, int(std::floor(cx + rx)));
                const int y0 = std::max(0, int(std::ceil(cy - ry))),
                          y1 = std::min(h - 1, int(std::floor(cy + ry)));
                for (int y = y0; y <= y1; ++y)
                    for (int x = x0; x <= x1; ++x) {
                        double d = std::hypot((x - cx) / rx, (y - cy) / ry);
                        double f = softness ? clip((1 - d) / softness) : double(d <= 1);
                        const auto i = index(x, y, w);
                        auto &pixel = mask[i];
                        if (f > 0 && pixel == 0)
                            dirty.push_back(i);
                        pixel = std::max(pixel, float(f * f * (3 - 2 * f)));
                    }
            }
    };
    bool prev = false;
    double oldX = 0, oldY = 0;
    for (size_t i = begin; i + 1 < end; i += 2) {
        double x = req.points[i], y = req.points[i + 1];
        if (!std::isfinite(x) || !std::isfinite(y) || x < 0 || y < 0) {
            prev = false;
            continue;
        }
        x = frequency ? (clip(x) - .5) * w + w / 2 : clip(x) * w - .5;
        y = frequency ? (clip(y) - .5) * h + h / 2 : clip(y) * h - .5;
        const double steps = frequency ? std::hypot((x - oldX) / w, (y - oldY) / h) /
                                             std::max(radius * .25, 1. / std::max(w, h))
                                       : std::hypot(x - oldX, y - oldY) / spacing;
        const int n = prev ? std::max(1, int(std::ceil(steps))) : 1;
        if (!prev) {
            oldX = x;
            oldY = y;
        }
        for (int k = 1; k <= n; ++k)
            stamp(oldX + (x - oldX) * k / n, oldY + (y - oldY) * k / n);
        prev = true;
        oldX = x;
        oldY = y;
    }
}
inline size_t conjugateBin(size_t i, int w, int h) {
    int x = static_cast<int>(i % w), y = static_cast<int>(i / w);
    return index((2 * (w / 2) - x + w) % w, (2 * (h / 2) - y + h) % h, w);
}
// Each stroke retains its radius, feather, opacity and mode. Older requests
// without per-stroke metadata inherit their tool settings.
inline Plane paintedMask(const Request &req, const Image &image, bool frequency,
                         const Image *prior = nullptr) {
    Plane result(area(image), frequency ? 1.f : float(parameter(req, L"base", 0, 0, 1)));
    if (prior)
        for (size_t i = 0; i < result.size(); ++i)
            result[i] = float(
                .5 * (luma(read(*prior, i)) + luma(read(*prior, conjugateBin(i, image.w, image.h)))));
    if (req.points.empty())
        return result;
    Plane coverage(result.size(), 0);
    std::vector<size_t> dirty;
    size_t begin = 0;
    for (size_t end = 0; end <= req.points.size(); end += 2) {
        const bool boundary =
            end + 1 >= req.points.size() || req.points[end] < 0 || req.points[end + 1] < 0;
        if (!boundary)
            continue;
        if (end > begin) {
            const std::wstring prefix = L"笔_" + std::to_wstring(begin / 2) + L"_";
            auto setting = [&](const wchar_t *key, double fallback, double lo, double hi) {
                return std::clamp(value(req, prefix + key, value(req, key, fallback)), lo, hi);
            };
            const double radius = setting(L"radius", frequency ? .045 : .12, .001, 1);
            const double softness = setting(L"softness", .65, 0, 1);
            const double opacity = setting(L"opacity", 1, 0, 1);
            const bool erase = setting(L"erase", 0, 0, 1) >= .5;
            const double destination = frequency ? double(erase) : double(!erase);
            rasterStroke(req, image, frequency, begin, end, radius, softness, coverage, dirty);
            for (auto i : dirty) {
                size_t pair = frequency ? conjugateBin(i, image.w, image.h) : i;
                // A stroke which covers both conjugate bins must only be applied once.
                if (pair < i && coverage[pair] > 0)
                    continue;
                const double alpha = std::max(coverage[i], coverage[pair]) * opacity;
                result[i] = float(result[i] + (destination - result[i]) * alpha);
                result[pair] = result[i];
            }
            for (auto i : dirty)
                coverage[i] = 0;
            dirty.clear();
        }
        begin = end + 2;
    }
    return result;
}
inline Result frequencyBrush(const Request &req, const Image &a) {
    const int w = a.w, h = a.h;
    std::vector<std::complex<double>> transformed(area(a));
    auto lum = luminance(a);
    for (size_t i = 0; i < lum.size(); ++i)
        transformed[i] = lum[i];
    fft2(transformed, w, h);
    double maxPower = 0;
    for (const auto &z : transformed)
        maxPower = std::max(maxPower, std::log1p(std::abs(z)));
    const bool keepDC = value(req, L"keepDC", 1) >= .5;
    const Image *prior = req.inputs.size() > 1 ? &req.inputs[1] : nullptr;
    if (prior && (prior->w != w || prior->h != h))
        throw std::invalid_argument("Previous frequency mask dimensions do not match");
    const auto attenuation = paintedMask(req, a, true, prior);
    Image mask = blank(w, h), spectrum = blank(w, h), out = blank(w, h);
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            const int xx = (x + w / 2) % w, yy = (y + h / 2) % h;
            const size_t i = index(x, y, w), j = index(xx, yy, w);
            double t = attenuation[j];
            if (keepDC && !x && !y)
                t = 1.;
            gray(mask, j, t);
            gray(spectrum, j, maxPower ? std::log1p(std::abs(transformed[i])) / maxPower : 0.);
            transformed[i] *= t;
        }
    fft2(transformed, w, h, true);
    for (size_t i = 0; i < area(a); ++i) {
        auto c = read(a, i);
        for (double &v : c)
            v += transformed[i].real() - lum[i];
        put(out, i, c);
    }
    return {std::move(out),
            L"在移到中心的频谱上画笔；共轭对称位置会同步处理。第二张图可载入上次的频域蒙版。",
            {{L"频谱（点击绘制）", std::move(spectrum)}, {L"频域蒙版", std::move(mask)}}};
}
inline Result maskBrush(const Request &req, const Image &a) {
    const auto mask = paintedMask(req, a, false);
    const bool invert = value(req, L"invert", 0) >= .5;
    const Image *effect = req.inputs.size() > 1 ? &req.inputs[1] : nullptr;
    if (effect && (effect->w != a.w || effect->h != a.h))
        throw std::invalid_argument("Masked images must have equal dimensions");
    Image preview = blank(a.w, a.h), out = blank(a.w, a.h);
    for (size_t i = 0; i < area(a); ++i) {
        double alpha = mask[i];
        if (invert)
            alpha = 1 - alpha;
        gray(preview, i, alpha);
        auto original = read(a, i);
        double l = luma(original);
        const auto fx = effect ? read(*effect, i) : Color{l, l, l};
        for (int c = 0; c < 3; ++c)
            original[c] += (fx[c] - original[c]) * alpha;
        put(out, i, original);
    }
    return {std::move(out),
            L"画笔选区内混合第二张图。仅载入一张图时，选区内转为黑白。",
            {{L"空间蒙版", std::move(preview)}}};
}
} // namespace fl::edit
