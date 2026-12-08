// Included in image_io.cpp to share the WIC codec and EXIF/alpha handling.
Image reducedPhoto(const Image &im, int w, int h) {
    if (im.w <= 0 || im.h <= 0 || w <= 0 || h <= 0)
        throw std::runtime_error("缩图尺寸无效");
    if (w == im.w && h == im.h)
        return im;
    auto f = factory();
    ComPtr<IWICBitmap> src;
    check(f->CreateBitmapFromMemory(im.w, im.h, GUID_WICPixelFormat24bppRGB, im.w * 3, (UINT)im.rgb.size(),
                                    const_cast<BYTE *>(im.rgb.data()), &src), "无法读取缩图像素");
    ComPtr<IWICBitmapScaler> scale;
    check(f->CreateBitmapScaler(&scale), "无法创建缩图器");
    check(scale->Initialize(src.Get(), w, h, WICBitmapInterpolationModeFant), "无法缩放照片");
    Image out{w, h, std::vector<BYTE>(size_t(w) * h * 3)};
    check(scale->CopyPixels(nullptr, w * 3, (UINT)out.rgb.size(), out.rgb.data()), "无法生成缩图");
    return out;
}

static std::vector<BYTE> jpegBytes(const Image &im, int quality) {
    ComPtr<IStream> stream;
    check(CreateStreamOnHGlobal(nullptr, TRUE, &stream), "无法创建内存图像");
    encodeToStream(im, stream.Get(), GUID_ContainerFormatJpeg, quality);
    STATSTG stat{};
    check(stream->Stat(&stat, STATFLAG_NONAME), "无法测量 JPEG 大小");
    if (stat.cbSize.HighPart || !stat.cbSize.LowPart)
        throw std::runtime_error("JPEG 大小无效");
    std::vector<BYTE> bytes(stat.cbSize.LowPart);
    check(stream->Seek({}, STREAM_SEEK_SET, nullptr), "无法读取 JPEG");
    ULONG got = 0;
    check(stream->Read(bytes.data(), (ULONG)bytes.size(), &got), "无法读取 JPEG");
    if (got != bytes.size())
        throw std::runtime_error("读取 JPEG 不完整");
    return bytes;
}
static Image decodeMemory(BYTE *bytes, size_t length) {
    if (!length || length > MAXDWORD)
        throw std::runtime_error("图片数据无效");
    auto f = factory();
    ComPtr<IWICStream> stream;
    check(f->CreateStream(&stream), "无法打开内存图像");
    check(stream->InitializeFromMemory(bytes, (DWORD)length), "无法读取内存图像");
    ComPtr<IWICBitmapDecoder> dec;
    check(f->CreateDecoderFromStream(stream.Get(), nullptr, WICDecodeMetadataCacheOnDemand, &dec),
          "内存图像格式不受支持");
    return readFrame(f.Get(), dec.Get());
}
SizedJpeg fitJpeg(const Image &im, size_t maxBytes) {
    if (!maxBytes || im.w <= 0 || im.h <= 0)
        throw std::runtime_error("请输入有效的文件大小上限");
    const Image *current = &im;
    Image reduced;
    SizedJpeg result;
    for (;;) {
        auto high = jpegBytes(*current, 95);
        if (high.size() <= maxBytes) {
            result.bytes = std::move(high);
            result.quality = 95;
            break;
        }
        // Preserve useful detail. Reduce dimensions only if the quality floor exceeds the budget.
        const bool atMinimum = current->w == 1 && current->h == 1;
        const int minimum = atMinimum ? 1 : 35;
        auto low = jpegBytes(*current, minimum);
        if (low.size() <= maxBytes) {
            result.bytes = std::move(low);
            result.quality = minimum;
            int left = minimum + 1, right = 94;
            while (left <= right) {
                int q = (left + right) / 2;
                auto bytes = jpegBytes(*current, q);
                if (bytes.size() <= maxBytes) {
                    result.bytes = std::move(bytes);
                    result.quality = q;
                    left = q + 1;
                } else {
                    right = q - 1;
                }
            }
            break;
        }
        if (atMinimum)
            throw std::runtime_error("上限太小，无法容纳最小 JPEG。请增加大小上限。");
        const double ratio = std::min(.88, .95 * std::sqrt(double(maxBytes) / low.size()));
        int w = std::max(1, int(current->w * ratio)), h = std::max(1, int(current->h * ratio));
        reduced = reducedPhoto(im, w, h);
        current = &reduced;
    }
    result.preview = decodeMemory(result.bytes.data(), result.bytes.size());
    return result;
}
void writeJpeg(const SizedJpeg &jpeg, const std::filesystem::path &path) {
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    out.write(reinterpret_cast<const char *>(jpeg.bytes.data()), jpeg.bytes.size());
    out.close();
    if (!out)
        throw std::runtime_error("JPEG 写入失败");
}

struct OpenImageClipboard {
    explicit OpenImageClipboard(HWND owner) {
        if (!OpenClipboard(owner))
            throw std::runtime_error("剪贴板正被占用，请重试");
    }
    ~OpenImageClipboard() { CloseClipboard(); }
};
HGLOBAL makePhotoDib(const Image &im) {
    if (im.w <= 0 || im.h <= 0 || im.rgb.size() != size_t(im.w) * im.h * 3)
        throw std::runtime_error("没有可复制的结果");
    const size_t stride = (size_t(im.w) * 3 + 3) & ~size_t(3);
    HGLOBAL mem = GlobalAlloc(GHND, sizeof(BITMAPINFOHEADER) + stride * im.h);
    auto header = mem ? static_cast<BITMAPINFOHEADER *>(GlobalLock(mem)) : nullptr;
    if (!header) {
        if (mem) GlobalFree(mem);
        throw std::runtime_error("复制照片的内存不足");
    }
    header->biSize = sizeof(*header);
    header->biWidth = im.w;
    header->biHeight = im.h;
    header->biPlanes = 1;
    header->biBitCount = 24;
    header->biSizeImage = (DWORD)(stride * im.h);
    auto dest = reinterpret_cast<BYTE *>(header + 1);
    for (int y = 0; y < im.h; ++y) {
        auto row = dest + stride * (im.h - 1 - y);
        auto src = im.rgb.data() + size_t(y) * im.w * 3;
        for (int x = 0; x < im.w; ++x, row += 3, src += 3) {
            row[0] = src[2];
            row[1] = src[1];
            row[2] = src[0];
        }
    }
    GlobalUnlock(mem);
    return mem;
}
void copyPhoto(HWND owner, const Image &im) {
    OpenImageClipboard opened(owner);
    auto mem = makePhotoDib(im);
    if (!EmptyClipboard() || !SetClipboardData(CF_DIB, mem)) {
        GlobalFree(mem);
        throw std::runtime_error("未能将图像写入剪贴板");
    }
}
Image readPhotoDib(HGLOBAL dib) {
    auto mem = static_cast<const BYTE *>(GlobalLock(dib));
    if (mem) {
        struct Unlock { HGLOBAL h; ~Unlock() { GlobalUnlock(h); } } unlock{dib};
        size_t length = GlobalSize(dib);
        BITMAPINFOHEADER header{};
        if (length >= sizeof(header)) memcpy(&header, mem, sizeof(header));
        const int64_t height = std::abs(int64_t(header.biHeight));
        if (header.biSize == sizeof(header) && header.biWidth > 0 && height > 0 &&
            uint64_t(header.biWidth) * height <= 160000000 && header.biPlanes == 1 &&
            header.biCompression == BI_RGB && (header.biBitCount == 24 || header.biBitCount == 32)) {
            const size_t channels = header.biBitCount / 8;
            const size_t row = (size_t(header.biWidth) * channels + 3) & ~size_t(3);
            const uint64_t offset = sizeof(header) + uint64_t(header.biClrUsed) * sizeof(RGBQUAD);
            if (offset + row * height <= length) {
                Image image{header.biWidth, (int)height, std::vector<BYTE>(size_t(header.biWidth) * height * 3)};
                for (int y = 0; y < image.h; ++y) {
                    auto src = mem + offset + row * (header.biHeight < 0 ? y : image.h - y - 1);
                    auto dest = image.rgb.data() + size_t(y) * image.w * 3;
                    for (int x = 0; x < image.w; ++x, src += channels, dest += 3) {
                        dest[0] = src[2]; dest[1] = src[1]; dest[2] = src[0];
                    }
                }
                return image;
            }
        }
    }
    return {};
}
std::vector<Image> pastePhotos(HWND owner) {
    std::vector<std::filesystem::path> files;
    {
        OpenImageClipboard opened(owner);
        if (auto png = GetClipboardData(RegisterClipboardFormatW(L"PNG"))) {
            auto *data = static_cast<BYTE *>(GlobalLock(png));
            if (data) {
                try {
                    auto image = decodeMemory(data, GlobalSize(png));
                    GlobalUnlock(png);
                    return {std::move(image)};
                } catch (const std::exception &) {
                    GlobalUnlock(png);
                }
            }
        }
        if (auto dib = GetClipboardData(CF_DIB)) {
            auto bitmap = readPhotoDib(dib);
            if (bitmap.w) {
                std::vector<Image> result;
                result.push_back(std::move(bitmap));
                return result;
            }
        }
        // Other bitmap formats can be converted by GDI.
        if (auto bitmap = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP))) {
            BITMAP bm{};
            if (GetObjectW(bitmap, sizeof(bm), &bm) && bm.bmWidth > 0 && bm.bmHeight > 0 &&
                uint64_t(bm.bmWidth) * bm.bmHeight <= 160000000) {
                BITMAPINFO format{};
                format.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
                format.bmiHeader.biWidth = bm.bmWidth;
                format.bmiHeader.biHeight = -bm.bmHeight;
                format.bmiHeader.biPlanes = 1;
                format.bmiHeader.biBitCount = 32;
                std::vector<BYTE> bgra(size_t(bm.bmWidth) * bm.bmHeight * 4);
                auto dc = GetDC(nullptr);
                auto rows = GetDIBits(dc, bitmap, 0, bm.bmHeight, bgra.data(), &format, DIB_RGB_COLORS);
                ReleaseDC(nullptr, dc);
                if (rows == bm.bmHeight) {
                    Image image{bm.bmWidth, bm.bmHeight, std::vector<BYTE>(bgra.size() / 4 * 3)};
                    for (size_t i = 0; i < bgra.size() / 4; ++i)
                        for (int c = 0; c < 3; ++c)
                            image.rgb[3 * i + c] = bgra[4 * i + 2 - c];
                    return {std::move(image)};
                }
            }
        }
        if (auto drop = static_cast<HDROP>(GetClipboardData(CF_HDROP))) {
            auto count = DragQueryFileW(drop, 0xffffffff, nullptr, 0);
            for (UINT i = 0; i < count; ++i) {
                const UINT n = DragQueryFileW(drop, i, nullptr, 0);
                std::wstring path(n + 1, L'\0');
                DragQueryFileW(drop, i, path.data(), n + 1);
                path.resize(n);
                files.emplace_back(path);
            }
        }
    }
    std::vector<Image> images;
    for (const auto &p : files)
        images.push_back(loadImage(p));
    if (images.empty())
        throw std::runtime_error("剪贴板中没有可读取的图像或照片文件");
    return images;
}
