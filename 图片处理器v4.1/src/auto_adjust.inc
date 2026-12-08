// Included alongside the repair tools to share their FFT and image helpers.
struct LumaHistogram {
    std::array<size_t, 256> bins{};
    size_t samples = 0;

    void add(double luma) {
        ++bins[byte(luma)];
        ++samples;
    }
    int percentile(double fraction) const {
        size_t rank = size_t(fraction * (samples - 1));
        for (int level = 0; level < 256; ++level) {
            if (rank < bins[level]) return level;
            rank -= bins[level];
        }
        return 255;
    }
};

Result unchanged(const Image& image, const wchar_t* reason) {
    return {image, reason, {}, reason};
}

Result automaticLight(const Image& image, bool shadowsOnly) {
    LumaHistogram levels;
    const int stride = std::max(1, int(std::ceil(std::sqrt(count(image) / 150000.0))));
    for (int y = 0; y < image.h; y += stride)
        for (int x = 0; x < image.w; x += stride)
            levels.add(lum(image, at(x, y, image.w)));
    const auto low = levels.percentile(.10), mid = levels.percentile(.50), high = levels.percentile(.98);
    if (high - low < 5) return unchanged(image, L"亮度接近均匀，已保留原图。");

    // Meter the midtones in linear light. Leave a neutral band and keep room for highlights.
    double ev = 0, shadows = 0;
    if (shadowsOnly) {
        shadows = std::clamp((105. - low) / 85., 0., 1.);
    } else if (mid < 103 || mid > 151) {
        const double middle = edit::decode(std::max(1, mid) / 255.);
        ev = std::clamp(.72 * std::log2(edit::decode(.49) / middle), -1.20, 1.45);
        if (ev > 0) {
            const double room = -std::log2(edit::decode(high / 255.));
            const double limited = std::min(ev, room * .85);
            shadows = std::clamp(ev - limited, 0., 1.);
            ev = limited;
        }
    }
    if (std::abs(ev) < .01 && shadows < .02)
        return unchanged(image, L"当前亮度已在目标范围内，已保留原图。");
    Request settings;
    settings.values = {{L"exposure", ev}, {L"shadows", shadows}};
    auto result = edit::color(settings, image);
    result.note = L"根据原图亮度分布估计曝光 " + num(ev, 2) + L" EV，阴影补偿 " + num(shadows, 2) + L"。";
    result.readout = shadowsOnly ? L"已提亮暗部并保护高光。" : L"已按当前照片调整亮度。";
    return result;
}

Result automaticPaper(const Image& image) {
    // A high percentile per tile estimates the paper even when dark letters cross it.
    int cols = std::clamp(image.w / 32, 1, 24), rows = std::clamp(image.h / 32, 1, 24);
    Image field = canvas(cols, rows);
    LumaHistogram paper;
    for (int row = 0; row < rows; ++row) for (int col = 0; col < cols; ++col) {
        LumaHistogram tile;
        const int x0 = int(int64_t(col) * image.w / cols), x1 = int(int64_t(col+1) * image.w / cols);
        const int y0 = int(int64_t(row) * image.h / rows), y1 = int(int64_t(row+1) * image.h / rows);
        for (int y = y0; y < y1; y += std::max(1, (y1-y0)/60))
            for (int x = x0; x < x1; x += std::max(1, (x1-x0)/60))
                tile.add(lum(image, at(x, y, image.w)));
        const auto white = tile.percentile(.82);
        std::fill_n(&field.rgb[3*at(col,row,cols)], 3, static_cast<unsigned char>(white));
        paper.add(white);
    }
    const int target = paper.percentile(.95);
    if (target < 100 || target - paper.percentile(.05) < 8)
        return unchanged(image, L"未发现明显的纸面明暗差异，已保留原图。");
    Image corrected = image;
    for (int y = 0; y < image.h; ++y) for (int x = 0; x < image.w; ++x) {
        const double background = interpolate(field, (x+.5)*cols/image.w-.5, (y+.5)*rows/image.h-.5, 0);
        const auto i = at(x,y,image.w);
        const double light = lum(image,i);
        const double inkGuard = std::clamp(light / std::max(1., background), 0., 1.);
        // Avoid lifting the dark table around a page or brightening past the estimated paper white.
        const double paperWeight = std::clamp((light/target - .42) / .21, 0., 1.);
        const double lift = std::clamp(target - std::max(light, background), 0., 95.)
                          * inkGuard * inkGuard * paperWeight * paperWeight * (3 - 2*paperWeight);
        for (int c=0; c<3; ++c) corrected.rgb[3*i+c] = byte(image.rgb[3*i+c] + lift);
    }
    return {std::move(corrected), L"按各区域纸面亮度估计阴影，深色笔画获得较少补偿。", {},
            L"已淡化纸面阴影，可对照检查笔画。"};
}

// Measure texture scale on native pixels. Exclude DC/large-scale illumination
// and choose a soft transition from the radial distribution of luminance power.
Result spectralTexture(const Image& image, bool enhance) {
    const int w = std::min(256, image.w), h = std::min(256, image.h);
    const auto spectrum = windowed(image, w, h);
    std::array<double, 128> power{};
    for (int y = 0; y < h; ++y) for (int x = 0; x < w; ++x) {
        double f = std::hypot(double(signedBin(x,w))/w, double(signedBin(y,h))/h);
        if (f >= .025 && f < .5) power[int(f*256)] += std::norm(spectrum[at(x,y,w)]);
    }
    double remaining = .6 * std::accumulate(power.begin(), power.end(), 0.);
    int band = 0;
    while (band < 127 && remaining > power[band]) remaining -= power[band++];
    const double cutoff = std::clamp((band+.5)/256., .055, .20);
    constexpr int n = 256;
    Field response(n*n);
    for (int y = 0; y < n; ++y) for (int x = 0; x < n; ++x) {
        double f = std::hypot(double(signedBin(x,n))/n, double(signedBin(y,n))/n);
        double low = std::exp(-std::log(2.) * (f/cutoff)*(f/cutoff));
        response[at(x,y,n)] = enhance ? 1. + .8*(1.-low) : low;
    }
    auto note = std::wstring(enhance ? L"频域细节增强" : L"频域柔化细纹") +
        L" · 低通半幅频率 " + num(cutoff,3) + L" 周期/像素";
    return {filterTiles(image,response,n,24),note,{},note};
}

Result automaticPreview(const Request& request, const Image& image) {
    const double mix = option(request, L"strength", 100, 0, 100) / 100.;
    if (mix == 0) return unchanged(image, L"效果强度为零，当前为原图。");
    Result result;
    switch (integer(request, L"goal", 0, 0, 5)) {
    case 0: result = automaticLight(image, false); break;
    case 1: result = automaticLight(image, true); break;
    case 2: result = automaticPaper(image); break;
    case 3: result = moire(request, image, nullptr, true); break;
    case 4: result = spectralTexture(image, false); break;
    case 5: result = spectralTexture(image, true); break;
    }
    if (mix < 1)
        for (size_t i = 0; i < image.rgb.size(); ++i)
            result.image.rgb[i] = byte(image.rgb[i] + mix * (result.image.rgb[i] - image.rgb[i]));
    return result;
}
