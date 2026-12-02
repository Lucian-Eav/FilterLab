#include "course_archive.hpp"
#include "mat_read.hpp"
#include <complex>
#include <iomanip>
#include <numeric>
#include <sstream>
namespace fl {
namespace {
using V = std::vector<double>;
using mat::Matrix;
struct Design {
    V b, a;
};
const Design designs[] = {
#include "course_design.inc"
};
const wchar_t *names[] = {L"Butterworth 10 阶", L"等纹波 FIR 4 阶", L"等纹波 FIR 12 阶"};
struct Metrics {
    double dc, overshoot, gdMean, gdStd, raw = 0, aligned = 0, gain = 0, shape = 0, ring = 0;
    int dy = 0, dx = 0;
    V output, noisy, step, response, phase, delay;
};
constexpr double pi = 3.14159265358979323846;
V filter(const V &input, const Design &d) {
    V out(input.size());
    for (size_t i = 0; i < input.size(); i++) {
        double sum = 0;
        for (size_t k = 0; k < d.b.size() && k <= i; k++)
            sum += d.b[k] * input[i - k];
        for (size_t k = 1; k < d.a.size() && k <= i; k++)
            sum -= d.a[k] * out[i - k];
        out[i] = sum / d.a[0];
    }
    return out;
}
V cascade(const Matrix &m, const Design &d) {
    V out = m.v;
    for (int y = 0; y < m.h; y++) {
        V row(out.begin() + y * m.w, out.begin() + (y + 1) * m.w);
        auto tmp = filter(row, d);
        std::copy(tmp.begin(), tmp.end(), out.begin() + y * m.w);
    }
    for (int x = 0; x < m.w; x++) {
        V col(m.h);
        for (int y = 0; y < m.h; y++)
            col[y] = out[y * m.w + x];
        auto tmp = filter(col, d);
        for (int y = 0; y < m.h; y++)
            out[y * m.w + x] = tmp[y];
    }
    return out;
}
double mse(const Matrix &x, const V &y, int dy, int dx, int h, int w, double gain = 1) {
    double s = 0;
    for (int r = 0; r < h; r++)
        for (int c = 0; c < w; c++) {
            const double e = y[(r + dy) * x.w + c + dx] / gain - x.v[r * x.w + c];
            s += e * e;
        }
    return s / (double(h) * w);
}
std::complex<double> response(const V &coeff, double w) {
    std::complex<double> sum{}, z = std::polar(1., -w);
    for (auto i = coeff.rbegin(); i != coeff.rend(); ++i)
        sum = sum * z + *i;
    return sum;
}
Metrics compute(const Matrix &x, const Matrix &xn, int k) {
    auto &d = designs[k];
    Metrics m{};
    m.dc = std::accumulate(d.b.begin(), d.b.end(), 0.) / std::accumulate(d.a.begin(), d.a.end(), 0.);
    m.step = filter(V(320, 1.), d);
    m.overshoot = std::max(0., *std::max_element(m.step.begin(), m.step.end()) - m.dc);
    for (int i = 0; i <= 4096; i++) {
        double w = pi * i / 4096;
        auto h = response(d.b, w) / response(d.a, w);
        double phase = std::arg(h);
        if (i)
            phase = m.phase.back() + std::remainder(phase - m.phase.back(), 2 * pi);
        m.phase.push_back(phase);
        m.response.push_back(std::abs(h));
    }
    for (int i = 0; i <= 4096; i++) {
        int a = std::max(0, i - 1), b = std::min(4096, i + 1);
        m.delay.push_back(-(m.phase[b] - m.phase[a]) / ((b - a) * pi / 4096));
    }
    int band = int(.36 * 4096) + 1;
    m.gdMean = std::accumulate(m.delay.begin(), m.delay.begin() + band, 0.) / band;
    double s = 0;
    for (int i = 0; i < band; i++)
        s += std::pow(m.delay[i] - m.gdMean, 2);
    m.gdStd = std::sqrt(s / (band - 1));
    m.output = cascade(x, d);
    m.noisy = cascade(xn, d);
    m.raw = mse(x, m.noisy, 0, 0, x.h, x.w);
    auto mm = std::minmax_element(x.v.begin(), x.v.end());
    auto fm = std::minmax_element(m.output.begin(), m.output.end());
    m.ring = std::max({0., *fm.second / (m.dc * m.dc) - *mm.second, *mm.first - *fm.first / (m.dc * m.dc)});
    if (k) {
        m.dx = m.dy = k == 1 ? 2 : 6;
    } else {
        int lim = std::min(8, std::min(x.w, x.h) / 4);
        double best = 1e300;
        for (int dy = 0; dy <= lim; dy++)
            for (int dx = 0; dx <= lim; dx++) {
                double err = mse(x, m.output, dy, dx, x.h - lim, x.w - lim, m.dc * m.dc);
                if (err < best) {
                    m.dy = dy;
                    m.dx = dx;
                    best = err;
                }
            }
    }
    return m;
}
Image panel(const std::vector<const V *> &cols, int w, int h) {
    Image img{w * int(cols.size()), h, {}};
    img.rgb.resize(size_t(img.w) * h * 3);
    for (int n = 0; n < int(cols.size()); n++)
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++) {
                auto v = (unsigned char)std::lround(255 * std::clamp((*cols[n])[size_t(y) * w + x], 0., 1.));
                size_t i = (size_t(y) * img.w + n * w + x) * 3;
                std::fill_n(img.rgb.begin() + i, 3, v);
            }
    return img;
}
Image graph(const std::vector<V> &series, double lo, double hi) {
    Image im{800, 300, std::vector<unsigned char>(800 * 300 * 3, 15)};
    const unsigned char colors[][3] = {{245, 245, 245}, {159, 173, 220}, {218, 157, 98}, {120, 200, 158}};
    for (int y = 20; y < 281; y += 52)
        for (int x = 12; x < 788; x++)
            for (int c = 0; c < 3; c++)
                im.rgb[(y * 800 + x) * 3 + c] = 49;
    for (int j = 0; j < (int)series.size(); j++) {
        const auto &v = series[j];
        int prior = -1;
        for (int x = 0; x < 776; x++) {
            auto pos = size_t(std::round(double(x) * (v.size() - 1) / 775));
            int y = 279 - int(259 * std::clamp((v[pos] - lo) / (hi - lo), 0., 1.));
            for (int yy = std::min(y, prior < 0 ? y : prior); yy <= std::max(y, prior < 0 ? y : prior); yy++)
                for (int c = 0; c < 3; c++)
                    im.rgb[(yy * 800 + x + 12) * 3 + c] = colors[j % 4][c];
            prior = y;
        }
    }
    return im;
}
std::wstring num(double x) {
    std::wostringstream s;
    s << std::setprecision(6) << x;
    return s.str();
}
} // namespace
std::vector<Tool> courseTools() {
    return {{L"course", L"课程六问", L"因果滤波与课程报告", {{L"question", L"查看第几问（1–6）", 1, 6, 1}}}};
}
Result runCourse(const Request &r) {
    auto [x, xn] = mat::load(r.dataFile.empty() ? exeFolder() / L"assets/plus.mat" : r.dataFile);
    std::vector<Metrics> fs;
    for (int k = 0; k < 3; k++)
        fs.push_back(compute(x, xn, k));
    int dy = 0, dx = 0;
    for (const auto &f : fs) {
        dy = std::max(dy, f.dy);
        dx = std::max(dx, f.dx);
    }
    for (auto &f : fs) {
        f.aligned = mse(x, f.noisy, f.dy, f.dx, x.h - dy, x.w - dx);
        f.gain = mse(x, f.noisy, f.dy, f.dx, x.h - dy, x.w - dx, f.dc * f.dc);
        f.shape = mse(x, f.output, f.dy, f.dx, x.h - dy, x.w - dx, f.dc * f.dc);
    }
    auto best = [&](double Metrics::*field, bool largest) {
        int k = 0;
        for (int i = 1; i < 3; i++)
            if (largest ? (fs[i].*field > fs[k].*field) : (fs[i].*field < fs[k].*field))
                k = i;
        return k;
    };
    auto &a = fs[0];
    auto &b = fs[1];
    auto &c = fs[2];
    std::vector<std::wstring> text = {
        L"滤波器设计　Wc = 0.4，Butterworth 10 阶和等纹波 FIR 4 / 12 阶。保留原始直流增益 " + num(a.dc) +
            L" / " + num(b.dc) + L" / " + num(c.dc),
        L"幅频与相位　两组线性相位 FIR 延迟 2 / 6 个样本，IIR 通带群延迟均值 " + num(a.gdMean) + L"，标准差 " +
            num(a.gdStd),
        L"阶跃与超调　绝对超调最大的是 " + std::wstring(names[best(&Metrics::overshoot, true)]) +
            L"，峰值高于稳态 " + num(fs[best(&Metrics::overshoot, true)].overshoot),
        L"行列级联　零初始状态先逐行再逐列处理，边界越界最大的是 " +
            std::wstring(names[best(&Metrics::ring, true)]),
        L"轮廓与对称性　补偿位移与直流增益后的形状 MSE 分别为 " + num(a.shape) + L" / " + num(b.shape) +
            L" / " + num(c.shape) + L"。非线性相位会改变轮廓。",
        L"含噪比较　原始 MSE 最小为 " + std::wstring(names[best(&Metrics::raw, false)]) + L"，同域对齐后为 " +
            names[best(&Metrics::aligned, false)] + L"，再补偿增益后为 " + names[best(&Metrics::gain, false)] +
            L"。"};
    std::vector<V> profiles;
    for (auto *v : {&x.v, &a.output, &b.output, &c.output})
        profiles.emplace_back(v->begin() + (x.h / 2) * x.w, v->begin() + (x.h / 2 + 1) * x.w);
    Result out;
    out.extras = {{L"01-input", panel({&x.v, &xn.v}, x.w, x.h)},
                  {L"02-response", graph({a.response, b.response, c.response}, 0, 1.5)},
                  {L"03-step", graph({a.step, b.step, c.step}, 0, 1.6)},
                  {L"04-clean", panel({&a.output, &b.output, &c.output}, x.w, x.h)},
                  {L"05-profile", graph(profiles, -.3, 2)},
                  {L"06-noise", panel({&a.noisy, &b.noisy, &c.noisy}, x.w, x.h)},
                  {L"phase", graph({a.phase, b.phase, c.phase}, -25, 4)},
                  {L"passband-delay", graph({V(a.delay.begin(), a.delay.begin() + 1475),
                                             V(b.delay.begin(), b.delay.begin() + 1475),
                                             V(c.delay.begin(), c.delay.begin() + 1475)},
                                            0, 13)}};
    int q = std::clamp(int(value(r, L"question", 1)), 1, 6) - 1;
    out.image = out.extras[q].second;
    out.note = text[q];
    if (!r.output.empty()) {
        std::filesystem::create_directories(r.output);
        archive::save(r.output, x, xn, designs, fs, filter, response);
        std::ofstream t(r.output / L"metrics.tsv");
        t << "filter\tdc\tovershoot\tdy\tdx\traw_mse\taligned_mse\tgain_mse\tshape_mse\tgd_mean\tgd_std\n"
          << std::setprecision(17);
        for (int i = 0; i < 3; i++) {
            auto &f = fs[i];
            t << i + 1 << '\t' << f.dc << '\t' << f.overshoot << '\t' << f.dy << '\t' << f.dx << '\t' << f.raw
              << '\t' << f.aligned << '\t' << f.gain << '\t' << f.shape << '\t' << f.gdMean << '\t' << f.gdStd
              << '\n';
        }
        std::ofstream html(r.output / L"report.html");
        html << u8"<!doctype html><meta charset=utf-8><title>FilterLab 4.0 · "
                u8"课程六问</title><style>body{background:#111;color:white;font:17px "
                u8"system-ui;max-width:980px;margin:50px "
                u8"auto}img{max-width:100%;max-height:400px}a{color:white}section{margin:48px "
                u8"0}</style><h1>课程六问 · 因果行列滤波</h1><p>三组滤波器按 Butterworth 10 阶、FIR 4 阶、FIR "
                u8"12 阶的顺序显示。<a href='metrics.tsv'>下载指标表</a> · <a href='results.mat'>下载全精度 "
                u8"MAT 数据</a> · <a href='replay_course.m'>下载 MATLAB 复现脚本</a></p>";
        for (int i = 0; i < 6; i++)
            html << "<section><h2>" << i + 1 << "</h2><p>" << utf8(text[i]) << "</p><img src='"
                 << utf8(out.extras[i].first) << ".png'></section>";
        html << u8"<h2>相位与通带群延迟</h2><img src='phase.png'><img "
                u8"src='passband-delay.png'><h2>原始系数</h2><pre>";
        for (int i = 0; i < 3; i++) {
            html << utf8(names[i]) << "\nb = " << std::setprecision(17);
            for (double n : designs[i].b)
                html << n << ' ';
            html << "\na = ";
            for (double n : designs[i].a)
                html << n << ' ';
            html << "\n\n";
        }
        html << "</pre>";
        if (!html || !t)
            throw std::runtime_error("课程报告写入失败");
    }
    return out;
}
} // namespace fl
