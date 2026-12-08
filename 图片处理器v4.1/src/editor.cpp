#include "editor_brush.hpp"
#include "editor_effects.hpp"
#include "editor_photo.hpp"
#include "editor_spatial.hpp"
#include "style_engine.hpp"

namespace fl {
std::vector<Tool> editorTools() {
    std::vector<Tool> tools;
    const std::wstring photo = L"照片与创意编辑", spatial = L"空间域滤波实验室";
    auto add = [&](const std::wstring &id, const std::wstring &group, const std::wstring &label,
                   std::vector<Option> params = {}) {
        tools.push_back({id, group, label, std::move(params)});
    };
    const Option amount{L"amount", L"混合强度", 0, 1, 1}, angle{L"angle", L"角度 (°)", -180, 180, 0};
    const Option cx{L"cx", L"中心 X (0–1)", 0, 1, .5}, cy{L"cy", L"中心 Y (0–1)", 0, 1, .5};
    const Option noise{L"autoNoise", L"自动估计噪声 (0/1)", 0, 1, 0};
    add(L"photo_auto", photo, L"自动调节", {{L"strength", L"效果强度 (%)", 0, 100, 100}});
    add(L"photo_styles", photo, L"照片风格与推荐",
        {{L"strength", L"风格强度 (%)", 0, 100, 80}, {L"ev", L"曝光补偿 (EV)", -1, 1, 0}});
    add(L"photo_color", photo, L"照片调色",
        {{L"exposure", L"曝光 (EV)", -3, 3, 0},
         {L"contrast", L"对比度", -1, 1, 0},
         {L"shadows", L"阴影", -1, 1, 0},
         {L"highlights", L"高光", -1, 1, 0},
         {L"saturation", L"饱和度", -1, 1, 0},
         {L"vibrance", L"自然饱和度", -1, 1, 0},
         {L"temperature", L"色温", -100, 100, 0},
         {L"tint", L"色调", -100, 100, 0},
         {L"autoWB", L"自动白平衡 (0/1)", 0, 1, 0}});
    add(L"photo_wb", photo, L"白平衡与通道增益",
        {{L"autoWB", L"自动白平衡 (0/1)", 0, 1, 1},
         {L"temperature", L"色温", -100, 100, 0},
         {L"tint", L"色调", -100, 100, 0},
         {L"red", L"红通道增益", .1, 10, 1},
         {L"green", L"绿通道增益", .1, 10, 1},
         {L"blue", L"蓝通道增益", .1, 10, 1}});
    add(L"photo_denoise", photo, L"亮度与色彩降噪",
        {{L"luma", L"亮度降噪", 0, 1, .25},
         {L"chroma", L"色彩降噪", 0, 1, .35},
         {L"detail", L"细节保护", 0, 1, .65},
         noise});
    add(L"photo_detail", photo, L"锐化与多尺度细节",
        {{L"amount", L"锐化强度", 0, 2, .35},
         {L"radius", L"半径 (px)", .3, 5, 1},
         {L"threshold", L"噪声阈值", 0, .1, .012},
         {L"fine", L"精细纹理", -1, 1, 0},
         {L"clarity", L"清晰度", -1, 1, 0},
         {L"local", L"局部对比度", -1, 1, 0},
         {L"halo", L"光晕抑制", 0, 1, .75},
         noise});
    add(L"photo_crop", photo, L"裁剪",
        {{L"left", L"左边界 (0–1)", 0, 1, .1},
         {L"top", L"上边界 (0–1)", 0, 1, .1},
         {L"right", L"右边界 (0–1)", 0, 1, .9},
         {L"bottom", L"下边界 (0–1)", 0, 1, .9}});
    add(L"photo_rotate_left", photo, L"逆时针旋转 90°");
    add(L"photo_rotate_right", photo, L"顺时针旋转 90°");
    add(L"photo_flip_h", photo, L"水平翻转");
    add(L"photo_flip_v", photo, L"垂直翻转");
    add(L"photo_butter10", photo, L"经典低通 · Butterworth 10 阶", {amount});
    add(L"photo_fir4", photo, L"经典低通 · 等纹波 FIR 4 阶", {amount});
    add(L"photo_fir12", photo, L"经典低通 · 等纹波 FIR 12 阶", {amount});
    add(L"photo_tilt", photo, L"移轴虚化",
        {cx,
         cy,
         angle,
         {L"width", L"清晰带宽", .01, 2, .22},
         {L"feather", L"过渡宽度", .001, 1, .18},
         {L"blur", L"虚化半径 (px)", 0, 60, 14}});
    add(L"photo_motion_directional", photo, L"定向运动模糊",
        {{L"length", L"长度 (px)", 0, 120, 24}, angle, amount});
    add(L"photo_motion_zoom", photo, L"缩放运动模糊",
        {{L"zoom", L"缩放幅度", 0, .7, .12}, cx, cy, amount});
    add(L"photo_motion_spin", photo, L"旋转运动模糊",
        {{L"spin", L"旋转幅度 (°)", 0, 90, 12}, cx, cy, amount});
    const Option opacity{L"opacity", L"不透明度", 0, 1, 1},
        softness{L"softness", L"边缘柔和度", 0, 1, .65}, erase{L"erase", L"擦除模式 (0/1)", 0, 1, 0};
    add(L"photo_frequency", photo, L"频域画笔",
        {{L"radius", L"频率半径（周期/像素）", .001, .5, .045},
         opacity,
         softness,
         {L"keepDC", L"保留直流 (0/1)", 0, 1, 1},
         erase});
    add(L"photo_mask", photo, L"局部蒙版与混合",
        {{L"radius", L"半径（相对短边）", .001, 1, .12},
         opacity,
         softness,
         {L"base", L"底层蒙版", 0, 1, 0},
         erase,
         {L"invert", L"反转蒙版 (0/1)", 0, 1, 0}});
    const Option boundary{L"boundary", L"边界 0复制 / 1对称 / 2补零", 0, 2, 0},
        size{L"size", L"邻域边长 (3/5/7)", 3, 7, 3};
    add(L"spatial_mean", spatial, L"均值平滑", {size, boundary});
    add(L"spatial_gaussian", spatial, L"高斯平滑",
        {size, {L"sigma", L"高斯标准差", .05, 12, 1}, boundary});
    add(L"spatial_median", spatial, L"中值滤波", {size, boundary});
    add(L"spatial_sobel", spatial, L"Sobel 梯度", {boundary});
    add(L"spatial_prewitt", spatial, L"Prewitt 梯度", {boundary});
    add(L"spatial_laplacian", spatial, L"拉普拉斯边缘", {boundary});
    add(L"spatial_directional", spatial, L"方向梯度", {angle, boundary});
    add(L"spatial_edge", spatial, L"阈值边缘", {{L"threshold", L"梯度阈值", 0, 1, .2}, boundary});
    add(L"spatial_sharpen", spatial, L"拉普拉斯锐化", {{L"amount", L"锐化强度", 0, 12, 1}, boundary});
    add(L"spatial_custom", spatial, L"自定义卷积核", {boundary});
    add(L"spatial_erode", spatial, L"形态学腐蚀", {size, boundary});
    add(L"spatial_dilate", spatial, L"形态学膨胀", {size, boundary});
    add(L"spatial_open", spatial, L"形态学开运算", {size, boundary});
    add(L"spatial_close", spatial, L"形态学闭运算", {size, boundary});
    return tools;
}

Result runEditor(const Request &req) {
    if (req.inputs.empty())
        throw std::invalid_argument("请先载入照片。");
    for (const auto &a : req.inputs)
        if (a.w <= 0 || a.h <= 0 || size_t(a.w) * a.h * 3 != a.rgb.size())
            throw std::invalid_argument("图像尺寸与像素数据不匹配。");
    const auto &a = req.inputs.front();
    const auto &id = req.id;
    if (id == L"photo_auto")
        return autoAdjust(req, a);
    if (id == L"photo_styles") {
        const int preset = int(std::clamp(value(req, L"preset", 0.), 0., double(looks::names().size() - 1)));
        Result out;
        out.image = looks::apply(a, preset, value(req, L"strength", 80.), value(req, L"ev", 0.));
        out.note = L"当前风格 · " + looks::names()[preset];
        return out;
    }
    if (id.rfind(L"spatial_", 0) == 0)
        return edit::spatial(req, a);
    if (id == L"photo_color" || id == L"photo_wb")
        return edit::color(req, a);
    if (id == L"photo_detail")
        return edit::sharpen(req, a);
    if (id == L"photo_denoise")
        return edit::denoise(req, a);
    if (id == L"photo_frequency")
        return edit::frequencyBrush(req, a);
    if (id == L"photo_mask")
        return edit::maskBrush(req, a);
    if (id == L"photo_crop" || id.rfind(L"photo_rotate_", 0) == 0 || id.rfind(L"photo_flip_", 0) == 0)
        return edit::geometry(req, a);
    if (id == L"photo_tilt")
        return edit::tilt(req, a);
    if (id.rfind(L"photo_motion_", 0) == 0)
        return edit::motion(req, a);
    if (id == L"photo_butter10" || id == L"photo_fir4" || id == L"photo_fir12")
        return edit::classic(req, a);
    throw std::invalid_argument("未识别的编辑工具。");
}
} // namespace fl
