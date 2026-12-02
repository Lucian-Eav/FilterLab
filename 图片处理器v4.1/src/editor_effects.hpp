#pragma once
#include "editor_coefficients.hpp"
#include "editor_pixels.hpp"

namespace fl::edit {
inline Result geometry(const Request &req, const Image &a) {
    int left = 0, top = 0, w = a.w, h = a.h;
    const auto &id = req.id;
    if (id == L"photo_crop") {
        double x0 = value(req, L"left", .1), x1 = value(req, L"right", .9);
        double y0 = value(req, L"top", .1), y1 = value(req, L"bottom", .9);
        if (req.points.size() >= 4) {
            x0 = req.points[0];
            y0 = req.points[1];
            x1 = req.points[req.points.size() - 2];
            y1 = req.points.back();
        }
        if (x1 < x0)
            std::swap(x0, x1);
        if (y1 < y0)
            std::swap(y0, y1);
        left = std::clamp(int(std::floor(clip(x0) * a.w)), 0, a.w - 1);
        top = std::clamp(int(std::floor(clip(y0) * a.h)), 0, a.h - 1);
        w = std::clamp(int(std::ceil(clip(x1) * a.w)) - left, 1, a.w - left);
        h = std::clamp(int(std::ceil(clip(y1) * a.h)) - top, 1, a.h - top);
    }
    if (id == L"photo_rotate_left" || id == L"photo_rotate_right")
        std::swap(w, h);
    Image out = blank(w, h);
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
            int xx = x + left, yy = y + top;
            if (id == L"photo_rotate_left") {
                xx = a.w - 1 - y;
                yy = x;
            } else if (id == L"photo_rotate_right") {
                xx = y;
                yy = a.h - 1 - x;
            } else if (id == L"photo_flip_h")
                xx = a.w - 1 - x;
            else if (id == L"photo_flip_v")
                yy = a.h - 1 - y;
            std::copy_n(a.rgb.data() + 3 * index(xx, yy, a.w), 3, out.rgb.data() + 3 * index(x, y, w));
        }
    return {std::move(out), L"像素几何变换已完成。", {}};
}
inline Result motion(const Request &req, const Image &a) {
    const bool spin = req.id == L"photo_motion_spin", zoom = req.id == L"photo_motion_zoom";
    const double length = value(req, L"length", 24), angle = value(req, L"angle", 0) * pi / 180.;
    const double spinRad = value(req, L"spin", 12) * pi / 180., zoomRate = value(req, L"zoom", .12);
    const double travel = spin   ? spinRad * std::max(a.w, a.h) / 2
                          : zoom ? zoomRate * std::max(a.w, a.h)
                                 : length;
    const double cx = value(req, L"cx", .5) * a.w - .5, cy = value(req, L"cy", .5) * a.h - .5,
                 amount = value(req, L"amount", 1);
    const int count = std::clamp(2 * int(std::ceil(travel / 3)) + 1, 3, 41);
    std::vector<std::array<double, 4>> transforms;
    for (int k = 0; k < count; ++k) {
        double t = -.5 + double(k) / (count - 1);
        double cs = spin   ? std::cos(spinRad * t)
                    : zoom ? 1 + zoomRate * t
                           : 1.,
               sn = spin ? std::sin(spinRad * t) : 0.;
        transforms.push_back({cs, sn, (zoom || spin) ? 0 : t * length * std::cos(angle),
                              (zoom || spin) ? 0 : t * length * std::sin(angle)});
    }
    Image out = blank(a.w, a.h);
    for (int y = 0; y < a.h; ++y)
        for (int x = 0; x < a.w; ++x) {
            Color sum{};
            for (auto &t : transforms) {
                const double dx = x - cx, dy = y - cy;
                auto pixel =
                    sample(a, cx + t[0] * dx - t[1] * dy + t[2], cy + t[1] * dx + t[0] * dy + t[3]);
                for (int k = 0; k < 3; ++k)
                    sum[k] += pixel[k];
            }
            size_t i = index(x, y, a.w);
            auto c = read(a, i);
            for (int k = 0; k < 3; ++k)
                c[k] += amount * (sum[k] / count - c[k]);
            put(out, i, c);
        }
    return {std::move(out), L"双线性采样的运动模糊已完成。", {}};
}
inline Result tilt(const Request &req, const Image &a) {
    double angle = value(req, L"angle", 0) * pi / 180., width = value(req, L"width", .22);
    double cx = value(req, L"cx", .5) * a.w - .5, cy = value(req, L"cy", .5) * a.h - .5;
    double feather = parameter(req, L"feather", .18, .001, 1),
           sigma = parameter(req, L"blur", 14, 0, 60);
    Image out = blank(a.w, a.h);
    Plane alpha(area(a));
    const double dx = -std::sin(angle), dy = std::cos(angle);
    for (int y = 0; y < a.h; ++y)
        for (int x = 0; x < a.w; ++x) {
            double d = std::abs((x - cx) * dx + (y - cy) * dy) / std::min(a.h, a.w);
            double t = clip((d - width / 2) / feather);
            alpha[index(x, y, a.w)] = float(t * t * (3 - 2 * t));
        }
    for (int c = 0; c < 3; ++c) {
        Plane channel(area(a));
        for (size_t i = 0; i < channel.size(); ++i)
            channel[i] = float(a.rgb[3 * i + c] / 255.);
        auto smooth = gauss(channel, a.w, a.h, sigma);
        for (size_t i = 0; i < channel.size(); ++i)
            out.rgb[3 * i + c] = byte(channel[i] + alpha[i] * (smooth[i] - channel[i]));
    }
    return {std::move(out), L"焦平面内保持清晰，带外按距离渐变模糊。", {}};
}
template <size_t B, size_t A>
inline void classicCore(std::vector<double> &field, int w, int h, const double (&b)[B],
                        const double (&a)[A]) {
    auto line = [&](size_t start, std::ptrdiff_t stride, int length) {
        std::array<double, (B > A ? B : A)> memory{};
        auto *pixel = field.data() + start;
        for (int i = 0; i < length; ++i) {
            double in = *pixel, out = b[0] * in + memory[0];
            for (size_t k = 1; k < memory.size(); ++k)
                memory[k - 1] = memory[k] + (k < B ? b[k] * in : 0.) - (k < A ? a[k] * out : 0.);
            *pixel = out;
            if (i + 1 < length)
                pixel += stride;
        }
    };
    for (int y = 0; y < h; ++y)
        line(size_t(y) * w, 1, w);
    for (int x = 0; x < w; ++x)
        line(x, w, h);
    for (int y = 0; y < h; ++y)
        line(size_t(y) * w + w - 1, -1, w);
    for (int x = 0; x < w; ++x)
        line(size_t(h - 1) * w + x, -w, h);
}
inline Result classic(const Request &req, const Image &a) {
    const int pad = 96, w = a.w + 2 * pad, h = a.h + 2 * pad;
    const auto l = luminance(a);
    std::vector<double> field(size_t(w) * h);
    for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x)
            field[index(x, y, w)] =
                l[index(std::clamp(x - pad, 0, a.w - 1), std::clamp(y - pad, 0, a.h - 1), a.w)];
    if (req.id == L"photo_butter10")
        classicCore(field, w, h, coeff::b1, coeff::a1);
    else if (req.id == L"photo_fir4")
        classicCore(field, w, h, coeff::b2, coeff::a2);
    else
        classicCore(field, w, h, coeff::b3, coeff::a3);
    Image out = blank(a.w, a.h);
    const double amount = parameter(req, L"amount", 1, 0, 1);
    for (int y = 0; y < a.h; ++y)
        for (int x = 0; x < a.w; ++x) {
            auto i = index(x, y, a.w);
            auto c = read(a, i);
            for (auto &s : c)
                s += (field[index(x + pad, y + pad, w)] - l[i]) * amount;
            put(out, i, c);
        }
    return {std::move(out), L"MATLAB 设计的经典系数，保持亮度直流增益，横纵双向滤波。", {}};
}
} // namespace fl::edit
