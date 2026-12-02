#pragma once
#include "editor_pixels.hpp"
#include "generated_tone/fl_tone_pixel.h"
#include <tuple>

namespace fl::edit {
inline double decode(double s) { return s <= .04045 ? s / 12.92 : std::pow((s + .055) / 1.055, 2.4); }
inline double encode(double s) {
    return s <= .0031308 ? 12.92 * s : 1.055 * std::pow(s, 1 / 2.4) - .055;
}
inline Color automaticWhiteBalance(const Image &src) {
    const int step = std::max(1, int(std::ceil(std::sqrt(area(src) / 160000.))));
    Color sums{};
    int selected = 0, sampled = 0;
    for (int y = 0; y < src.h; y += step)
        for (int x = 0; x < src.w; x += step) {
            auto p = read(src, index(x, y, src.w));
            double lum = luma(p);
            auto bounds = std::minmax_element(p.begin(), p.end());
            ++sampled;
            if (lum <= .08 || lum >= .9 ||
                (*bounds.second - *bounds.first) / std::max(1e-5, *bounds.second) >= .22)
                continue;
            for (int k = 0; k < 3; ++k)
                sums[k] += decode(p[k]);
            ++selected;
        }
    if (selected < std::max(16., sampled * .005) ||
        *std::min_element(sums.begin(), sums.end()) < selected * 1e-6)
        return {1, 1, 1};
    const double avg = (sums[0] + sums[1] + sums[2]) / 3.;
    for (double &s : sums)
        s = std::clamp(avg / s, .75, 1.35);
    return sums;
}
inline Result color(const Request &req, const Image &a) {
    const double temp = value(req, L"temperature", 0), tint = value(req, L"tint", 0),
                 ev = value(req, L"exposure", 0);
    Color gains = {std::exp(temp * .003 + tint * .001) * value(req, L"red", 1),
                   std::exp(-tint * .002) * value(req, L"green", 1),
                   std::exp(-temp * .003 + tint * .001) * value(req, L"blue", 1)};
    if (value(req, L"autoWB", 0) >= .5) {
        const auto wb = automaticWhiteBalance(a);
        for (int c = 0; c < 3; ++c)
            gains[c] *= wb[c];
    }
    double curve[3][256];
    for (int k = 0; k < 3; ++k)
        for (int i = 0; i < 256; ++i)
            curve[k][i] = encode(clip(decode(i / 255.) * gains[k] * std::exp2(ev)));
    double args[8] = {0,
                      0,
                      0,
                      value(req, L"contrast", 0),
                      value(req, L"shadows", 0),
                      value(req, L"highlights", 0),
                      value(req, L"saturation", 0),
                      value(req, L"vibrance", 0)};
    Image out = blank(a.w, a.h);
    for (size_t i = 0; i < area(a); ++i) {
        for (int k = 0; k < 3; ++k)
            args[k] = curve[k][a.rgb[3 * i + k]];
        double rgb[3];
        fl_tone_pixel(args, rgb);
        for (int k = 0; k < 3; ++k)
            out.rgb[3 * i + k] = byte(rgb[k]);
    }
    return {std::move(out), L"线性 sRGB 曝光和白平衡，Rec.709 色调与保色相色域压缩。", {}};
}
inline double median(Plane data) {
    if (data.empty())
        return 0;
    auto mid = data.begin() + data.size() / 2;
    std::nth_element(data.begin(), mid, data.end());
    if (data.size() % 2)
        return *mid;
    return .5 * (double(*mid) + *std::max_element(data.begin(), mid));
}
struct Noise {
    double luma = 0, chroma = 0;
};
inline Noise noise(const Image &image, const Plane &l) {
    int tile = std::min({image.w, image.h, 32});
    if (tile < 8)
        return {};
    const int nx = std::clamp(image.w / tile, 1, 8), ny = std::clamp(image.h / tile, 1, 8);
    std::vector<std::tuple<double, double, double>> sorted;
    for (int row = 0; row < ny; ++row)
        for (int col = 0; col < nx; ++col) {
            const int x0 =
                nx == 1 ? image.w - tile : int(std::lround(double(image.w - tile) * col / (nx - 1)));
            const int y0 =
                ny == 1 ? image.h - tile : int(std::lround(double(image.h - tile) * row / (ny - 1)));
            Plane smooth(size_t(tile - 2) * (tile - 2)), gx, gy;
            std::array<Plane, 3> diag;
            for (int y = 0; y < tile - 1; ++y)
                for (int x = 0; x < tile - 1; ++x) {
                    if (y < tile - 2 && x < tile - 2) {
                        double sum = 0;
                        for (int j = 0; j < 3; ++j)
                            for (int i = 0; i < 3; ++i)
                                sum += (i == 1 ? 2 : 1) * (j == 1 ? 2 : 1) *
                                       l[index(x0 + x + i, y0 + y + j, image.w)];
                        smooth[index(x, y, tile - 2)] = float(sum / 16);
                    }
                    const size_t i = index(x0 + x, y0 + y, image.w);
                    const double dy = .5 * (l[i] - l[i + 1] - l[i + image.w] + l[i + image.w + 1]);
                    diag[0].push_back(float(dy));
                    for (int c = 0; c < 2; ++c) {
                        const auto sample = [&](size_t p) { return image.rgb[3 * p + 2 * c] / 255.; };
                        diag[c + 1].push_back(
                            float(.5 * (sample(i) - sample(i + 1) - sample(i + image.w) +
                                        sample(i + image.w + 1)) -
                                  dy));
                    }
                }
            for (int y = 0; y < tile - 2; ++y)
                for (int x = 0; x < tile - 2; ++x) {
                    auto i = index(x, y, tile - 2);
                    if (x < tile - 3)
                        gx.push_back(std::abs(smooth[i + 1] - smooth[i]));
                    if (y < tile - 3)
                        gy.push_back(std::abs(smooth[i + tile - 2] - smooth[i]));
                }
            Color sigma{};
            for (int c = 0; c < 3; ++c) {
                double m = median(diag[c]);
                for (float &v : diag[c])
                    v = float(std::abs(v - m));
                sigma[c] = median(diag[c]) / .67448975;
            }
            sorted.emplace_back(median(gx) + median(gy), sigma[0], (sigma[1] + sigma[2]) * .5);
        }
    std::stable_sort(sorted.begin(), sorted.end(),
                     [](const auto &x, const auto &y) { return std::get<0>(x) < std::get<0>(y); });
    size_t take = size_t(std::ceil(.3 * sorted.size()));
    Plane ls, cs;
    for (size_t i = 0; i < take; ++i) {
        ls.push_back(float(std::get<1>(sorted[i])));
        cs.push_back(float(std::get<2>(sorted[i])));
    }
    return {median(ls), median(cs)};
}
inline Plane guided(const Plane &guide, const Plane &plane, int w, int h, int radius, double eps) {
    const auto mg = box(guide, w, h, radius), mp = box(plane, w, h, radius);
    Plane product(guide.size()), square(guide.size());
    for (size_t i = 0; i < guide.size(); ++i) {
        product[i] = guide[i] * plane[i];
        square[i] = guide[i] * guide[i];
    }
    auto cv = box(product, w, h, radius), vv = box(square, w, h, radius);
    for (size_t i = 0; i < guide.size(); ++i) {
        cv[i] = float((cv[i] - mg[i] * mp[i]) / (std::max(0.f, vv[i] - mg[i] * mg[i]) + eps));
        vv[i] = mp[i] - cv[i] * mg[i];
    }
    auto slope = box(cv, w, h, radius), intercept = box(vv, w, h, radius);
    for (size_t i = 0; i < guide.size(); ++i)
        intercept[i] += slope[i] * guide[i];
    return intercept;
}
inline Result denoise(const Request &req, const Image &a) {
    const auto l = luminance(a);
    const auto estimate = noise(a, l);
    double ls = parameter(req, L"luma", .25, 0, 1), cs = parameter(req, L"chroma", .35, 0, 1);
    const double protect = parameter(req, L"detail", .65, 0, 1);
    if (value(req, L"autoNoise", 0) >= .5) {
        ls = std::clamp((estimate.luma - .002) / .055, 0., .85);
        cs = std::clamp((estimate.chroma - .003) / .09, 0., .95);
    }
    const int r = 2 + int(std::lround(4 * std::max(ls, cs)));
    Plane target = l;
    if (ls) {
        auto filter = guided(l, l, a.w, a.h, r, std::pow(.008 + .07 * ls, 2) * (1 - .6 * protect));
        for (size_t i = 0; i < l.size(); ++i)
            target[i] = float(l[i] + ls * (filter[i] - l[i]));
    }
    std::array<Plane, 2> chroma;
    for (int channel = 0; channel < 2; ++channel) {
        Plane p(l.size());
        for (size_t i = 0; i < l.size(); ++i)
            p[i] = float(a.rgb[i * 3 + 2 * channel] / 255. - l[i]);
        if (cs) {
            auto smoothed = guided(l, p, a.w, a.h, r, std::pow(.025 + .12 * cs, 2));
            for (size_t i = 0; i < l.size(); ++i)
                p[i] = float(p[i] + cs * (smoothed[i] - p[i]));
        }
        chroma[channel] = std::move(p);
    }
    Image out = blank(a.w, a.h), residual = blank(a.w, a.h);
    for (size_t i = 0; i < l.size(); ++i) {
        double cr = chroma[0][i], cb = chroma[1][i];
        auto rgb = compose(target[i], {cr, -(.2126 * cr + .0722 * cb) / .7152, cb});
        put(out, i, rgb);
        gray(residual, i, .5 + 4 * (l[i] - luma(rgb)));
    }
    return {std::move(out),
            L"以亮度引导亮度和彩色噪声抑制。估计的亮度噪声 σ = " + std::to_wstring(estimate.luma),
            {{L"去噪残差 ×4（灰色为零）", std::move(residual)}}};
}
inline Result sharpen(const Request &req, const Image &a) {
    auto l = luminance(a);
    Plane target = l;
    const double amount = value(req, L"amount", .35), fine = value(req, L"fine", 0),
                 clarity = value(req, L"clarity", 0), local = value(req, L"local", 0),
                 halo = value(req, L"halo", .75);
    const auto est = noise(a, l);
    double threshold = value(req, L"threshold", .012);
    if (value(req, L"autoNoise", 0) >= .5)
        threshold = std::max(threshold, std::min(.08, 1.4 * est.luma));
    auto band = [&](const Plane &high, const Plane &low, double strength, double cutoff) {
        for (size_t i = 0; i < l.size(); ++i) {
            double diff = high[i] - low[i];
            target[i] += float(strength * std::copysign(std::max(0., std::abs(diff) - cutoff), diff));
        }
    };
    if (amount)
        band(l, gauss(l, a.w, a.h, parameter(req, L"radius", 1, .3, 5)), amount, threshold);
    Plane fineBase, middleBase;
    if (fine || clarity)
        fineBase = guided(l, l, a.w, a.h, 2, .0004);
    if (fine)
        band(l, fineBase, fine, threshold);
    if (clarity || local)
        middleBase = guided(l, l, a.w, a.h, 6, .0016);
    if (clarity)
        band(fineBase, middleBase, clarity, threshold * .5);
    if (local)
        band(middleBase, guided(l, l, a.w, a.h, 18, .004), local, threshold * .25);
    Image out = blank(a.w, a.h), residual = blank(a.w, a.h);
    for (int y = 0; y < a.h; ++y)
        for (int x = 0; x < a.w; ++x) {
            size_t i = index(x, y, a.w);
            double lo = l[i], hi = l[i];
            for (int dy = -1; dy <= 1; ++dy)
                for (int dx = -1; dx <= 1; ++dx) {
                    double v =
                        l[index(std::clamp(x + dx, 0, a.w - 1), std::clamp(y + dy, 0, a.h - 1), a.w)];
                    lo = std::min(lo, v);
                    hi = std::max(hi, v);
                }
            double limit = (.003 + .08 * (hi - lo)) *
                           std::min(1., std::min(double(l[i]), 1. - l[i]) / .08) * (1 - .9 * halo) /
                           (1 + 8 * est.luma);
            double t = clip(std::clamp(double(target[i]), lo - limit, hi + limit));
            auto c = read(a, i);
            for (double &s : c)
                s -= l[i];
            put(out, i, compose(t, c));
            gray(residual, i, .5 + 4 * (t - l[i]));
        }
    return {std::move(out),
            L"多尺度亮度细节已按局部对比度、余量和噪声限制光晕。",
            {{L"细节残差 ×4（灰色为零）", std::move(residual)}}};
}
} // namespace fl::edit
