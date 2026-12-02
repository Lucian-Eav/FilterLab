#pragma once
#include <algorithm>
#include <cmath>
#include <complex>
#include <stdexcept>
#include <vector>

namespace fl::fft_detail {
using Complex = std::complex<double>;
constexpr double pi = 3.1415926535897932384626433832795;

// Radix-2 FFT; Bluestein uses this same routine for its chirp convolution.
class Radix2 {
    std::vector<size_t> reversed;
    std::vector<Complex> roots;

  public:
    explicit Radix2(size_t n) : reversed(n), roots(n / 2) {
        for (size_t i = 1; i < n; ++i)
            reversed[i] = (reversed[i / 2] >> 1) | ((i & 1) * (n / 2));
        for (size_t i = 0; i < n / 2; ++i)
            roots[i] = std::polar(1., -2 * pi * i / n);
    }
    void run(std::vector<Complex> &a, bool invert = false) const {
        const auto n = a.size();
        for (size_t i = 0; i < n; ++i)
            if (i < reversed[i])
                std::swap(a[i], a[reversed[i]]);
        for (size_t len = 2; len <= n; len *= 2) {
            const auto half = len / 2, step = n / len;
            for (size_t j = 0; j < n; j += len)
                for (size_t k = 0; k < half; ++k) {
                    const Complex w = roots[k * step], u = a[j + k];
                    const Complex v = a[j + half + k] * (invert ? std::conj(w) : w);
                    a[j + k] = u + v;
                    a[j + half + k] = u - v;
                }
        }
        if (invert)
            for (auto &v : a)
                v /= static_cast<double>(n);
    }
};

inline size_t transformLength(size_t n) {
    if ((n & (n - 1)) == 0)
        return n;
    size_t m = 1;
    while (m < 2 * n - 1)
        m *= 2;
    return m;
}

class Plan {
    size_t n, m;
    Radix2 radix;
    std::vector<Complex> chirp, kernel, work;

  public:
    explicit Plan(size_t length) : n(length), m(transformLength(n)), radix(m) {
        if (n == m)
            return;
        chirp.resize(n);
        kernel.resize(m);
        work.resize(m);
        for (size_t k = 0; k < n; ++k) {
            // Reduce the integer phase before converting to double on long scanlines.
            const auto phase = (static_cast<unsigned long long>(k) * k) % (2 * n);
            chirp[k] = std::polar(1., -pi * phase / n);
            kernel[k] = std::conj(chirp[k]);
            if (k)
                kernel[m - k] = kernel[k];
        }
        radix.run(kernel);
    }
    void run(std::vector<Complex> &a, bool invert) {
        if (n == m) {
            radix.run(a, invert);
            return;
        }
        std::fill(work.begin(), work.end(), Complex{});
        for (size_t i = 0; i < n; ++i)
            work[i] = (invert ? std::conj(a[i]) : a[i]) * chirp[i];
        radix.run(work);
        for (size_t i = 0; i < m; ++i)
            work[i] *= kernel[i];
        radix.run(work, true);
        for (size_t i = 0; i < n; ++i) {
            const auto z = work[i] * chirp[i];
            a[i] = invert ? std::conj(z) / static_cast<double>(n) : z;
        }
    }
};
} // namespace fl::fft_detail

namespace fl {
// Native DFT order. The inverse includes the conventional 1/(width*height) factor.
inline void fft2(std::vector<std::complex<double>> &data, int w, int h, bool inverse = false) {
    if (w <= 0 || h <= 0 || static_cast<size_t>(w) * h != data.size())
        throw std::invalid_argument("Invalid two-dimensional FFT dimensions");
    fft_detail::Plan row(w), column(h);
    std::vector<fft_detail::Complex> line(w);
    for (int y = 0; y < h; ++y) {
        auto first = data.begin() + static_cast<size_t>(y) * w;
        std::copy_n(first, w, line.begin());
        row.run(line, inverse);
        std::copy(line.begin(), line.end(), first);
    }
    line.resize(h);
    for (int x = 0; x < w; ++x) {
        for (int y = 0; y < h; ++y)
            line[y] = data[static_cast<size_t>(y) * w + x];
        column.run(line, inverse);
        for (int y = 0; y < h; ++y)
            data[static_cast<size_t>(y) * w + x] = line[y];
    }
}
} // namespace fl
