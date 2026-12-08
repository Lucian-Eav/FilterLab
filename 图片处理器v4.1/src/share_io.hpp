#pragma once
#include "engine.hpp"
#include <windows.h>
namespace fl {
struct SizedJpeg {
    std::vector<unsigned char> bytes;
    Image preview;
    int quality = 0;
};
Image reducedPhoto(const Image &im, int w, int h);
SizedJpeg fitJpeg(const Image &im, size_t maxBytes);
void writeJpeg(const SizedJpeg &jpeg, const std::filesystem::path &path);
HGLOBAL makePhotoDib(const Image &im); // Caller takes ownership of the packed CF_DIB memory.
Image readPhotoDib(HGLOBAL dib);
void copyPhoto(HWND owner, const Image &im);
std::vector<Image> pastePhotos(HWND owner);
}
