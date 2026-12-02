#include "workspace.hpp"
#include <windows.h>
#include <objbase.h>
#include <iostream>

namespace fs = std::filesystem;

int wmain(int argc, wchar_t** argv) {
    if (argc < 2 || argc > 3) {
        std::wcerr << L"Usage: filterlab_examples.exe <examples directory> [draft output directory]\n";
        return 2;
    }
    const HRESULT hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(hr)) return 1;
    try {
        const fs::path root = fs::absolute(argv[1]);
        fl::Request brush;
        brush.id = L"photo_frequency";
        brush.inputs = {fl::loadImage(root / L"moire/input.png")};
        brush.points = {0.59375, 0.4375};
        brush.values = {{L"radius", .012}, {L"softness", .65}, {L"opacity", 1},
                        {L"keepDC", 1}, {L"erase", 0}};
        auto filtered = fl::runEditor(brush);
        fl::savePng(filtered.image, root / L"moire/result.png");
        fl::savePng(filtered.extras.at(0).second, root / L"moire/spectrum.png");
        fl::savePng(filtered.extras.at(1).second, root / L"moire/mask.png");

        fl::Request beads;
        beads.id = L"beads";
        beads.inputs = {fl::loadImage(root / L"beads/input.png")};
        beads.values = {{L"width", 24}, {L"colors", 8}, {L"crop", 0}};
        beads.output = root / L"beads";
        auto pattern = fl::runSampling(beads);
        fl::savePng(pattern.image, root / L"beads/result.png");
        if (argc == 3) {
            const fs::path scratch = fs::absolute(argv[2]);
            fs::create_directories(scratch);
            for (const auto* request : {&brush, &beads}) {
                fl::Workspace w;
                w.inputs = request->inputs;
                w.tool = request->id;
                auto& settings = w.settings[w.tool];
                settings.values = request->values;
                settings.points = request->points;
                fl::draft::save(w, scratch / (w.tool + L".fl40"));
            }
        }
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        CoUninitialize();
        return 1;
    }
    CoUninitialize();
    return 0;
}
