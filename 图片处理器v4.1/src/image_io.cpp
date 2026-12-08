#include "engine.hpp"
#include "share_io.hpp"
#include <cmath>
#include <cwctype>
#include <fstream>
#include <shellapi.h>
#include <stdexcept>
#include <wincodec.h>
#include <windows.h>
#include <wrl/client.h>
using Microsoft::WRL::ComPtr;
namespace fl {
static void check(HRESULT hr, const char *msg) {
    if (FAILED(hr))
        throw std::runtime_error(msg);
}
static ComPtr<IWICImagingFactory> factory() {
    ComPtr<IWICImagingFactory> f;
    check(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&f)),
          "Windows imaging codec unavailable");
    return f;
}
std::wstring wide(const std::string &s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring out(n, 0);
    if (n)
        MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), out.data(), n);
    return out;
}
std::string utf8(const std::wstring &s) {
    int n = WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0, nullptr, nullptr);
    std::string out(n, 0);
    if (n)
        WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), out.data(), n, nullptr, nullptr);
    return out;
}
std::filesystem::path exeFolder() {
    std::wstring p(32768, 0);
    auto n = GetModuleFileNameW(nullptr, p.data(), (DWORD)p.size());
    p.resize(n);
    return std::filesystem::path(p).parent_path();
}
static Image readFrame(IWICImagingFactory *f, IWICBitmapDecoder *dec) {
    ComPtr<IWICBitmapFrameDecode> frame;
    check(dec->GetFrame(0, &frame), "照片没有可读取的图像");
    UINT w, h;
    check(frame->GetSize(&w, &h), "无效尺寸");
    if (!w || !h || uint64_t(w) * h > 160000000)
        throw std::runtime_error("图片尺寸过大或无效");
    ComPtr<IWICFormatConverter> conv;
    check(f->CreateFormatConverter(&conv), "WIC format converter");
    check(conv->Initialize(frame.Get(), GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0,
                           WICBitmapPaletteTypeCustom),
          "WIC RGB conversion");
    std::vector<BYTE> rgba(size_t(w) * h * 4);
    check(conv->CopyPixels(nullptr, w * 4, (UINT)rgba.size(), rgba.data()), "读取像素失败");
    unsigned orientation = 1;
    ComPtr<IWICMetadataQueryReader> reader;
    if (SUCCEEDED(frame->GetMetadataQueryReader(&reader))) {
        for (auto name : {L"/app1/ifd/{ushort=274}", L"/ifd/{ushort=274}"}) {
            PROPVARIANT v{};
            if (SUCCEEDED(reader->GetMetadataByName(name, &v)) && v.vt == VT_UI2)
                orientation = v.uiVal;
            PropVariantClear(&v);
            if (orientation != 1)
                break;
        }
    }
    bool swap = orientation >= 5 && orientation <= 8;
    Image out{(int)(swap ? h : w), (int)(swap ? w : h), std::vector<BYTE>(size_t(w) * h * 3)};
    for (UINT y = 0; y < h; y++)
        for (UINT x = 0; x < w; x++) {
            UINT dx = x, dy = y;
            switch (orientation) {
            case 2:
                dx = w - 1 - x;
                break;
            case 3:
                dx = w - 1 - x;
                dy = h - 1 - y;
                break;
            case 4:
                dy = h - 1 - y;
                break;
            case 5:
                dx = y;
                dy = x;
                break;
            case 6:
                dx = h - 1 - y;
                dy = x;
                break;
            case 7:
                dx = h - 1 - y;
                dy = w - 1 - x;
                break;
            case 8:
                dx = y;
                dy = w - 1 - x;
                break;
            }
            size_t i = (size_t(y) * w + x) * 4, j = (size_t(dy) * out.w + dx) * 3;
            int a = rgba[i + 3];
            for (int c = 0; c < 3; c++)
                out.rgb[j + c] = (BYTE)((rgba[i + c] * a + 255 * (255 - a) + 127) / 255);
        }
    return out;
}
Image loadImage(const std::filesystem::path &path) {
    auto f = factory();
    ComPtr<IWICBitmapDecoder> dec;
    check(f->CreateDecoderFromFilename(path.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &dec),
          "照片无法读取或格式不受支持");
    return readFrame(f.Get(), dec.Get());
}
static void encodeToStream(const Image &im, IStream *stream, REFGUID kind, int quality = 95) {
    if (im.w < 1 || im.h < 1 || im.rgb.size() != size_t(im.w) * im.h * 3)
        throw std::runtime_error("待保存的图像无效");
    auto f = factory();
    ComPtr<IWICBitmapEncoder> enc;
    check(f->CreateEncoder(kind, nullptr, &enc), "WIC encoder");
    check(enc->Initialize(stream, WICBitmapEncoderNoCache), "WIC output");
    ComPtr<IWICBitmapFrameEncode> frame;
    ComPtr<IPropertyBag2> bag;
    check(enc->CreateNewFrame(&frame, &bag), "WIC frame");
    if (IsEqualGUID(kind, GUID_ContainerFormatJpeg)) {
        PROPBAG2 prop{};
        prop.pstrName = const_cast<wchar_t *>(L"ImageQuality");
        VARIANT q{};
        q.vt = VT_R4;
        q.fltVal = quality / 100.f;
        check(bag->Write(1, &prop, &q), "无法设置 JPEG 质量");
    }
    check(frame->Initialize(bag.Get()), "WIC encoder options");
    check(frame->SetSize(im.w, im.h), "WIC size");
    GUID fmt = GUID_WICPixelFormat24bppRGB;
    check(frame->SetPixelFormat(&fmt), "WIC pixel format");
    ComPtr<IWICBitmap> bmp;
    check(f->CreateBitmapFromMemory(im.w, im.h, GUID_WICPixelFormat24bppRGB, im.w * 3, (UINT)im.rgb.size(),
                                    const_cast<BYTE *>(im.rgb.data()), &bmp),
          "WIC source");
    check(frame->WriteSource(bmp.Get(), nullptr), "写入图像失败");
    check(frame->Commit(), "无法完成图像写入");
    check(enc->Commit(), "无法完成图像编码");
}
static void encode(const Image &im, const std::filesystem::path &p, REFGUID kind) {
    auto f = factory();
    ComPtr<IWICStream> stream;
    check(f->CreateStream(&stream), "WIC stream");
    check(stream->InitializeFromFilename(p.c_str(), GENERIC_WRITE), "无法创建输出文件");
    encodeToStream(im, stream.Get(), kind);
}
void savePng(const Image &im, const std::filesystem::path &p) {
    encode(im, p, GUID_ContainerFormatPng);
}
void savePhoto(const Image &im, const std::filesystem::path &p) {
    auto ext = p.extension().wstring();
    std::transform(ext.begin(), ext.end(), ext.begin(), ::towlower);
    if (ext == L".jpg" || ext == L".jpeg")
        encode(im, p, GUID_ContainerFormatJpeg);
    else if (ext == L".tif" || ext == L".tiff")
        encode(im, p, GUID_ContainerFormatTiff);
    else if (ext == L".bmp")
        encode(im, p, GUID_ContainerFormatBmp);
    else
        savePng(im, p);
}
#include "share_io.inc"
} // namespace fl
