#include "scene_model.hpp"
#include <array>
#include <cmath>
#include <future>
#include <winrt/Windows.AI.MachineLearning.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.FaceAnalysis.h>
#include <winrt/Windows.Security.Cryptography.h>
#include <winrt/Windows.Storage.Streams.h>

namespace fl::scene {
namespace {
namespace ml = winrt::Windows::AI::MachineLearning;
namespace imaging = winrt::Windows::Graphics::Imaging;
using winrt::Windows::Media::FaceAnalysis::FaceDetector;

constexpr int side = 224;
enum class Subject { unknown, animal, food, city, nature, portrait };
const char *name(Subject s) {
    constexpr const char *names[]{"unknown", "animal", "food", "city", "nature", "portrait"};
    return names[static_cast<int>(s)];
}

// Zero-based indices in the ImageNet-1k synset order shipped with this model.
Subject subjectFor(int i) {
    if (i >= 0 && i <= 397) return Subject::animal;
    if ((i >= 924 && i <= 957) || (i >= 959 && i <= 969)) return Subject::food;
    if ((i >= 970 && i <= 980 && i != 971) || (i >= 984 && i <= 998)) return Subject::nature;
    if (i >= 981 && i <= 983) return Subject::portrait;
    switch (i) {
    case 504: case 509: case 766: case 809: return Subject::food; // coffee mug, sweets, rotisserie, soup bowl
    case 815: case 958: return Subject::nature; // spider web, hay
    case 407: case 415: case 424: case 436: case 442: case 454: case 466: case 467:
    case 468: case 483: case 497: case 498: case 511: case 538: case 547: case 555:
    case 562: case 569: case 582: case 609: case 624: case 627: case 654: case 656:
    case 663: case 668: case 682: case 698: case 704: case 705: case 717: case 727:
    case 734: case 743: case 779: case 788: case 817: case 820: case 821: case 829:
    case 832: case 839: case 858: case 860: case 864: case 865: case 867: case 873:
    case 874: case 888: case 900: case 919: case 920: return Subject::city;
    default: return Subject::unknown;
    }
}

std::filesystem::path modelPath() {
    const auto folder = exeFolder();
    constexpr wchar_t filename[] = L"squeezenet1.1-7.onnx";
    for (const auto &p : {folder / L"assets" / L"vision" / filename, folder / filename}) {
        if (std::filesystem::is_regular_file(p)) return p;
    }
    return {};
}

// Match the model's ImageNet evaluation crop: resize the short edge to 256,
// take the central 224 square and normalise RGB NCHW with the published stats.
std::vector<float> inputTensor(const Image &im) {
    constexpr float mean[]{0.485f, 0.456f, 0.406f}, sd[]{0.229f, 0.224f, 0.225f};
    const double scale = std::min(im.w, im.h) / 256.0;
    const double left = (im.w - side * scale) * .5, top = (im.h - side * scale) * .5;
    std::vector<float> out(3 * side * side);
    for (int y = 0; y < side; ++y) {
        const double sy = std::clamp(top + (y + .5) * scale - .5, 0.0, double(im.h - 1));
        const int y0 = int(sy), y1 = std::min(y0 + 1, im.h - 1);
        const double fy = sy - y0;
        for (int x = 0; x < side; ++x) {
            const double sx = std::clamp(left + (x + .5) * scale - .5, 0.0, double(im.w - 1));
            const int x0 = int(sx), x1 = std::min(x0 + 1, im.w - 1);
            const double fx = sx - x0;
            for (int c = 0; c < 3; ++c) {
                const auto at = [&](int xx, int yy) { return im.rgb[(size_t(yy) * im.w + xx) * 3 + c]; };
                const double a = (1 - fx) * at(x0, y0) + fx * at(x1, y0);
                const double b = (1 - fx) * at(x0, y1) + fx * at(x1, y1);
                out[c * side * side + y * side + x] = (float(((1 - fy) * a + fy * b) / 255.) - mean[c]) / sd[c];
            }
        }
    }
    return out;
}

// The Windows face detector covers ordinary portraits, a label missing from
// ImageNet. A small bystander in a landscape must not override the main scene.
bool hasProminentFace(const Image &im) {
    if (!FaceDetector::IsSupported() ||
        !FaceDetector::IsBitmapPixelFormatSupported(imaging::BitmapPixelFormat::Gray8)) return false;
    const double scale = std::min(1., 480. / std::max(im.w, im.h));
    const int w = std::max(1, int(std::lround(im.w * scale))), h = std::max(1, int(std::lround(im.h * scale)));
    if (std::min(w, h) < 32) return false;
    std::vector<uint8_t> gray(size_t(w) * h);
    for (int y = 0; y < h; ++y) {
        const int yy = std::min(im.h - 1, int((y + .5) / scale));
        for (int x = 0; x < w; ++x) {
            const int xx = std::min(im.w - 1, int((x + .5) / scale));
            const auto *p = &im.rgb[3 * (size_t(yy) * im.w + xx)];
            gray[size_t(y) * w + x] = uint8_t((77 * p[0] + 150 * p[1] + 29 * p[2] + 128) >> 8);
        }
    }
    const auto bytes = winrt::Windows::Security::Cryptography::CryptographicBuffer::CreateFromByteArray(gray);
    const auto bitmap = imaging::SoftwareBitmap::CreateCopyFromBuffer(bytes, imaging::BitmapPixelFormat::Gray8, w, h);
    const auto detector = FaceDetector::CreateAsync().get();
    const auto faces = detector.DetectFacesAsync(bitmap).get();
    for (const auto &face : faces) {
        const auto b = face.FaceBox();
        if (double(b.Width) * b.Height >= .022 * w * h) return true;
    }
    return false;
}

Subject chooseSubject(std::array<float, 1000> &scores) {
    // SqueezeNet 1.1-7 exports logits. Also accept normalised probabilities.
    double sum = 0;
    float minimum = scores[0];
    for (float p : scores) {
        if (!std::isfinite(p)) return Subject::unknown;
        sum += p;
        minimum = std::min(minimum, p);
    }
    const auto best = std::max_element(scores.begin(), scores.end());
    const Subject subject = subjectFor(int(best - scores.begin()));
    if (subject == Subject::unknown) return subject;
    if (minimum < 0 || std::abs(sum - 1.) > .001) {
        const float maxScore = *best;
        sum = 0;
        for (float &p : scores) { p = std::exp(p - maxScore); sum += p; }
        for (float &p : scores) p = float(p / sum);
    }
    float mass = 0;
    for (int i = 0; i < int(scores.size()); ++i)
        if (subjectFor(i) == subject) mass += scores[i];
    // Requiring a strong leading label avoids the 398 animal classes winning
    // purely by aggregate mass on unfamiliar or abstract images.
    return *best >= .10f && mass >= .43f ? subject : Subject::unknown;
}

Subject run(const Image &im, const std::filesystem::path &path) {
    try {
        if (hasProminentFace(im)) return Subject::portrait;
    } catch (const winrt::hresult_error &) {
        // Some Windows installations lack the optional face detector.
    }
    const auto model = ml::LearningModel::LoadFromFilePath(path.wstring());
    const ml::LearningModelSession session(model, ml::LearningModelDevice(ml::LearningModelDeviceKind::Cpu));
    const ml::LearningModelBinding binding(session);
    const auto input = inputTensor(im);
    const auto tensor = ml::TensorFloat::CreateFromArray({1, 3, side, side}, input);
    binding.Bind(model.InputFeatures().GetAt(0).Name(), tensor);
    const auto result = session.Evaluate(binding, L"");
    const auto values = result.Outputs().Lookup(model.OutputFeatures().GetAt(0).Name()).as<ml::TensorFloat>().GetAsVectorView();
    std::array<float, 1000> scores{};
    if (values.Size() != scores.size() || values.GetMany(0, scores) != scores.size()) return Subject::unknown;
    return chooseSubject(scores);
}
} // namespace

bool tryClassify(const Image &image, std::string &subject) {
    subject = "unknown";
    try {
        if (image.w < 24 || image.h < 24 || image.rgb.size() != size_t(image.w) * image.h * 3) return true;
        const auto path = modelPath();
        if (path.empty()) return false;
        // Async WinRT calls may not be awaited synchronously on the studio's
        // STA UI thread. The worker owns all COM objects until they are released.
        subject = std::async(std::launch::async, [&] {
            winrt::init_apartment();
            struct Apartment { ~Apartment() { winrt::uninit_apartment(); } } apartment;
            return name(run(image, path));
        }).get();
        return true;
    } catch (...) { return false; }
}

std::string classify(const Image &image) {
    std::string subject;
    tryClassify(image, subject);
    return subject;
}
}
