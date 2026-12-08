#pragma once
#include <algorithm>
#include <cstdint>
#include <filesystem>
#include <map>
#include <string>
#include <utility>
#include <vector>

namespace fl {
struct Image {
    int w = 0, h = 0;
    std::vector<unsigned char> rgb; // RGB8, interleaved, top row first
};
struct Option {
    std::wstring id, label;
    double lo, hi, initial;
};
struct Tool {
    std::wstring id, group, label;
    std::vector<Option> options;
};
struct Request {
    std::wstring id;
    std::vector<Image> inputs;
    std::map<std::wstring, double> values;
    std::filesystem::path output;
    std::vector<double> points, kernel;
    std::wstring text;
    std::filesystem::path dataFile;
};
struct Result {
    Image image;
    std::wstring note;
    std::vector<std::pair<std::wstring, Image>> extras;
    std::wstring readout; // Short result or measurement shown beside the preview.
};
inline double value(const Request &r, const std::wstring &key, double fallback) {
    auto it = r.values.find(key);
    return it == r.values.end() ? fallback : it->second;
}
std::vector<Tool> editorTools(), samplingTools(), extendedTools(), courseTools();
Result runEditor(const Request &), runSampling(const Request &), runExtended(const Request &),
    runCourse(const Request &);
Result autoAdjust(const Request &, const Image &);
void savePng(const Image &, const std::filesystem::path &);
void savePhoto(const Image &, const std::filesystem::path &);
Image loadImage(const std::filesystem::path &);
std::filesystem::path exeFolder();
std::string utf8(const std::wstring &);
std::wstring wide(const std::string &);
} // namespace fl
