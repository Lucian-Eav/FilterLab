#include "scene_model.hpp"
#include <iostream>
#include <windows.h>
#include <objbase.h>

// A narrow, local-only bridge so MATLAB and the native UI evaluate identical
// pixels with the same model and thresholds. stdout is the machine-readable code.
int wmain(int argc, wchar_t **argv) {
    if (argc != 2) return 2;
    if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) return 3;
    int status = 0;
    try {
        std::string subject;
        if (!fl::scene::tryClassify(fl::loadImage(argv[1]), subject)) status = 5;
        std::cout << subject << '\n';
    } catch (...) {
        std::cout << "unknown\n";
        status = 4;
    }
    CoUninitialize();
    return status;
}
