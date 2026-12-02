#pragma once
#include "engine.hpp"
#include <array>
#include <cmath>
#include <complex>
#include <cstring>
#include <fstream>
#include <limits>
#include <stdexcept>

namespace fl::archive {
// MAT Level 5, uncompressed miMATRIX with mxDOUBLE_CLASS, little-endian Windows.
// Numeric payloads are column-major. Write one column at a time to bound memory.
class MatWriter {
    std::ofstream stream;
    void u32(uint32_t value) { stream.write(reinterpret_cast<const char *>(&value), sizeof(value)); }
    void tag(uint32_t type, uint32_t bytes) {
        u32(type);
        u32(bytes);
    }
    void rawDoubles(const std::vector<double> &values, int rows, int columns) {
        tag(9, static_cast<uint32_t>(values.size() * sizeof(double)));
        if (rows == 1 || columns == 1) {
            stream.write(reinterpret_cast<const char *>(values.data()), values.size() * sizeof(double));
            return;
        }
        std::vector<double> column(rows);
        for (int x = 0; x < columns; ++x) {
            for (int y = 0; y < rows; ++y)
                column[y] = values[size_t(y) * columns + x];
            stream.write(reinterpret_cast<const char *>(column.data()), rows * sizeof(double));
        }
    }

  public:
    explicit MatWriter(const std::filesystem::path &file)
        : stream(file, std::ios::binary | std::ios::trunc) {
        stream.exceptions(std::ios::badbit | std::ios::failbit);
        std::array<char, 128> header{};
        std::fill_n(header.begin(), 116, ' ');
        constexpr char label[] =
            "MATLAB 5.0 MAT-file, FilterLab 4.1 course data, IEEE 754 double precision";
        std::copy_n(label, sizeof(label) - 1, header.begin());
        header[125] = 1;
        header[126] = 'I';
        header[127] = 'M';
        stream.write(header.data(), header.size());
    }
    void matrix(const std::string &name, const std::vector<double> &values, int rows, int columns,
                const std::vector<double> *imaginary = nullptr) {
        if (rows <= 0 || columns <= 0 || size_t(rows) * columns != values.size() ||
            (imaginary && imaginary->size() != values.size()))
            throw std::invalid_argument("Course archive matrix dimensions do not match");
        const size_t alignedName = (name.size() + 7) & ~size_t(7);
        const size_t arrayBytes =
            16 + 16 + 8 + alignedName + (8 + values.size() * sizeof(double)) * (imaginary ? 2 : 1);
        if (arrayBytes > std::numeric_limits<uint32_t>::max())
            throw std::length_error("MAT array is too large");
        tag(14, static_cast<uint32_t>(arrayBytes));
        tag(6, 8);
        u32(imaginary ? 0x806 : 6);
        u32(0); // flags: MX_COMPLEX, mxDOUBLE_CLASS
        tag(5, 8);
        u32(rows);
        u32(columns);
        tag(1, static_cast<uint32_t>(name.size()));
        stream.write(name.data(), name.size());
        const std::array<char, 8> padding{};
        stream.write(padding.data(), alignedName - name.size());
        rawDoubles(values, rows, columns);
        if (imaginary)
            rawDoubles(*imaginary, rows, columns);
    }
    void row(const std::string &name, const std::vector<double> &values) {
        matrix(name, values, 1, static_cast<int>(values.size()));
    }
    void close() { stream.close(); }
};

template <class Matrix, class DesignArray, class MetricsArray, class Filter, class Response>
void save(const std::filesystem::path &directory, const Matrix &x, const Matrix &xn,
          const DesignArray &designs, const MetricsArray &metrics, Filter filter, Response response) {
    using Values = std::vector<double>;
    const auto partial = directory / L"results.mat.partial";
    try {
        MatWriter writer(partial);
        writer.matrix("x", x.v, x.h, x.w);
        writer.matrix("xn", xn.v, xn.h, xn.w);
        const size_t n = metrics.front().response.size();
        Values frequency(n), omega(n);
        for (size_t j = 0; j < n; ++j) {
            frequency[j] = double(j) / (n - 1);
            omega[j] = 3.1415926535897932384626433832795 * frequency[j];
        }
        writer.row("frequency", frequency);
        writer.row("omega", omega);
        for (size_t k = 0; k < metrics.size(); ++k) {
            const auto suffix = std::to_string(k + 1);
            const auto &f = metrics[k];
            const auto &design = designs[k];
            writer.row("b" + suffix, design.b);
            writer.row("a" + suffix, design.a);
            writer.matrix("clean" + suffix, f.output, x.h, x.w);
            writer.matrix("noisy" + suffix, f.noisy, x.h, x.w);
            auto rowOutput = [&](const Matrix &input, const std::string &name) {
                Values rows(input.v.size());
                for (int y = 0; y < input.h; ++y) {
                    const auto first = input.v.begin() + size_t(y) * input.w;
                    const auto filtered = filter(Values(first, first + input.w), design);
                    std::copy(filtered.begin(), filtered.end(), rows.begin() + size_t(y) * input.w);
                }
                writer.matrix(name + suffix, rows, input.h, input.w);
            };
            rowOutput(x, "row_clean");
            rowOutput(xn, "row_noisy");
            writer.row("step" + suffix, f.step);
            Values impulse(f.step.size());
            impulse[0] = 1;
            writer.row("impulse" + suffix, filter(impulse, design));
            Values real(n), imag(n);
            for (size_t j = 0; j < n; ++j) {
                auto h = response(design.b, omega[j]) / response(design.a, omega[j]);
                real[j] = h.real();
                imag[j] = h.imag();
            }
            writer.matrix("H" + suffix, real, 1, static_cast<int>(n), &imag);
            writer.row("magnitude" + suffix, f.response);
            writer.row("phase" + suffix, f.phase);
            writer.row("group_delay" + suffix, f.delay);
            writer.row("shift" + suffix, {double(f.dy), double(f.dx)});
            writer.row("metrics" + suffix, {f.dc, f.overshoot, f.raw, f.aligned, f.gain, f.shape, f.ring,
                                            f.gdMean, f.gdStd});
        }
        writer.close();
        std::filesystem::copy_file(exeFolder() / L"assets/replay_course.m",
                                   directory / L"replay_course.m",
                                   std::filesystem::copy_options::overwrite_existing);
        std::filesystem::rename(partial, directory / L"results.mat");
    } catch (...) {
        std::error_code ignore;
        std::filesystem::remove(partial, ignore);
        throw;
    }
}
} // namespace fl::archive
