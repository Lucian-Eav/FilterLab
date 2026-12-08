#include "ui_helpers.hpp"
#include "jpeg_dialog.hpp"
#include "style_engine.hpp"
#include "photo_chat.hpp"
#include "photo_subject.hpp"
#include "photo_chat_ids.h"
#include <dwmapi.h>
#include <memory>
#include <optional>
#include <set>
#include <shellapi.h>
#include <thread>
int verifyNative(const std::filesystem::path &dir);
namespace ui {
enum Id {
    HOME = 100,
    OPEN,
    ADD,
    SAVE_DRAFT,
    LOAD_DRAFT,
    UNDO,
    REDO,
    GROUP,
    TOOL,
    PARAM,
    VAL,
    TRACK,
    EXTRA,
    APPLY,
    KEEP,
    SAVE,
    EXPORT,
    CLEAR,
    REMOVE_POINT,
    SPEC,
    FREE,
    MATFILE,
    DEMO,
    RECENT,
    PRESET,
    POINTS,
    RESTORE_PRESET,
    SWAP,
    MORE,
    TOGGLE_NOTE,
    RESULT_INFO,
    AUTO_GOAL,
    STYLES, RECOMMEND, NEXT_STYLE, EV_EDIT, EV_TRACK, PASTE_PHOTO, COPY_PHOTO, LIMIT_JPEG, PHOTO_CHAT,
    STYLE_PREV, STYLE_NEXT, STYLE_ADVICE, VIEW_MODE,
    HOME_GROUP = 250
};
struct HomeRoute {
    int group;
    const wchar_t *id, *name, *description;
};
const HomeRoute routes[] = {
#include "home_catalog.inc"
};
const wchar_t *groupTitles[] = {L"制作与输出", L"修图与修复", L"摄影与特效", L"滤波与采样"};
const wchar_t *autoGoals[] = {L"自然调光", L"提亮暗部", L"淡化纸面阴影", L"减轻屏摄条纹", L"频域柔化细纹", L"频域细节增强"};
constexpr int TASK_BUTTON = 300;
constexpr int STYLE_CARD = 420;
constexpr UINT FINISHED = WM_APP + 1;
constexpr int defaultZoom = 110; // Percent of the Windows display scale.
constexpr int canvasLeft = 234;
constexpr UINT noticeTimer = 82;
constexpr UINT chatTimer = 83;
constexpr const wchar_t *chatExamples[] = {
    L"这张照片的构图如何？", L"柔化细碎纹理，保留大轮廓。", L"减轻照片里重复的细条纹，尽量保留其他细节。"
};
constexpr UINT subjectTimer = 84;
constexpr int stylesPerPage = 12;
INT_PTR CALLBACK photoChatProc(HWND, UINT, WPARAM, LPARAM);
const wchar_t *toolbarIcon(int id) {
    switch (id) {
    case HOME: return L"\uE80F";
    case OPEN: return L"\uE8E5";
    case ADD: return L"\uE710";
    case UNDO: return L"\uE7A7";
    case REDO: return L"\uE7A6";
    case SAVE: return L"\uE74E";
    case EXPORT: return L"\uE898";
    case COPY_PHOTO: return L"\uE8C8";
    case PASTE_PHOTO: return L"\uE77F";
    case MORE: return L"\uE712";
    default: return nullptr;
    }
}
int displayScale(UINT dpi) {
    return MulDiv(defaultZoom, dpi, USER_DEFAULT_SCREEN_DPI);
}
struct CanvasScale {
    HDC dc;
    int saved;
    CanvasScale(HDC dc, int percent) : dc(dc), saved(SaveDC(dc)) {
        SetMapMode(dc, MM_ANISOTROPIC);
        SetWindowExtEx(dc, 100, 100, nullptr);
        SetViewportExtEx(dc, percent, percent, nullptr);
    }
    ~CanvasScale() { RestoreDC(dc, saved); }
};
enum class AdviceAction { none, display, use, adapt };
struct Job {
    Result result;
    std::wstring error;
    fs::path dest;
    size_t revision = 0;
    std::optional<looks::Advice> advice;
    AdviceAction adviceMode = AdviceAction::none;
    size_t photoVersion = 0;
    double adjustedStrength = 0, adjustedEv = 0;
};
struct Studio {
    HWND hwnd{}, tips{};
    std::map<int, HWND> controls;
    std::map<int, std::wstring> tipText;
    std::set<int> placed;
    Library lib;
    Workspace work;
    Result last;
    std::vector<std::wstring> groups, ids;
    int homeGroup = 0;
    bool soloPreview = false;
    int scale = 100;
    int width = 1200, height = 780, selParam = -1, extraIdx = 0, sequence = 0;
    bool home = true, busy = false, muting = false, dirty = true, previewPending = false, painting = false,
         closing = false, showNote = false;
    size_t revision = 0;
    HFONT captionFont = font(14, 400), strong = font(18, 600), heading = font(28, 600), controlFont = font(16, 400);
    HFONT icons = CreateFontW(-20, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                              CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH, L"Segoe MDL2 Assets");
    HBRUSH black = (HBRUSH)GetStockObject(BLACK_BRUSH);
    Bitmap original, processed;
    std::vector<Bitmap> swatches;
    int stylePage = 0;
    std::optional<looks::Advice> advice;
    AdviceAction adviceMode = AdviceAction::none;
    size_t photoVersion = 0;
    std::unique_ptr<PhotoSubjectTask> subjectTask;
    std::vector<std::pair<Image, looks::Subject>> subjectCache;
    bool subjectChecked = false;
    AdviceAction refineAction = AdviceAction::none;
    size_t refineRevision = 0;
    double strengthOffset = 0, evOffset = 0;
    std::wstring jpegLimit = L"500";
    int jpegUnit = 0;
    RECT originalRect{}, resultRect{};
    fs::path draftDir, lastExport, smokeDir;
    std::wstring status, lastGroup;
    HWND chatWindow{};
    std::unique_ptr<photochat::Task> chatTask;
    std::vector<photochat::Turn> chatTurns;
    std::optional<photochat::Settings> chatSuggestion;
    std::wstring chatPrompt, chatNotice, chatError;
    size_t chatRevision{};
    ULONGLONG chatStarted{};
    HINSTANCE instance{};
    ~Studio() {
        for (auto f : {captionFont, strong, heading, icons, controlFont})
            DeleteObject(f);
    }
    int pixels(int logical) const { return MulDiv(logical, scale, 100); }
    int logical(int physical) const { return MulDiv(physical, 100, scale); }
    void resize(int cx, int cy) {
        if (cx <= 0 || cy <= 0)
            return;
        // Keep the last home row and the editor sidebar accessible in a small window.
        const int target = displayScale(GetDpiForWindow(hwnd));
        const int next = std::max(1, std::min({target, 100 * cx / 920, 100 * cy / 670}));
        if (scale != next) {
            scale = next;
            auto previous = controlFont;
            controlFont = font(pixels(16), 400);
            for (auto &[id, h] : controls) {
                SendMessage(h, WM_SETFONT, (WPARAM)controlFont, FALSE);
                if (id == GROUP || id == TOOL || id == PARAM || id == EXTRA || id == AUTO_GOAL) {
                    SendMessage(h, CB_SETITEMHEIGHT, -1, pixels(25));
                    SendMessage(h, CB_SETITEMHEIGHT, 0, pixels(24));
                    SendMessage(h, CB_SETDROPPEDWIDTH, pixels(420), 0);
                }
            }
            DeleteObject(previous);
        }
        width = logical(cx);
        height = logical(cy);
        layout();
    }
    HWND make(int id, const wchar_t *cls, const wchar_t *caption, DWORD style) {
        auto h = CreateWindowExW(0, cls, caption, WS_CHILD | WS_TABSTOP | style, 0, 0, 20, 20, hwnd,
                                 (HMENU)(INT_PTR)id, instance, nullptr);
        if (!h)
            throw std::runtime_error("创建界面控件失败");
        SendMessage(h, WM_SETFONT, (WPARAM)controlFont, FALSE);
        controls[id] = h;
        return h;
    }
    void addTip(int id, std::wstring label) {
        auto &stored = tipText.emplace(id, std::move(label)).first->second;
        TOOLINFOW t{TTTOOLINFOW_V2_SIZE};
        t.uFlags = TTF_IDISHWND | TTF_SUBCLASS;
        t.hwnd = hwnd;
        t.uId = (UINT_PTR)controls.at(id);
        t.lpszText = stored.data();
        SendMessageW(tips, TTM_ADDTOOLW, 0, (LPARAM)&t);
    }
    void create() {
        for (auto &t : lib.tools)
            if (std::find(groups.begin(), groups.end(), t.group) == groups.end())
                groups.push_back(t.group);

        const std::pair<int, const wchar_t *> btns[] = {{HOME, L"工作室首页"},
                                                        {OPEN, L"打开照片…"},
                                                        {ADD, L"追加照片…"},
                                                        {SAVE_DRAFT, L"临时保存"},
                                                        {LOAD_DRAFT, L"打开草稿…"},
                                                        {UNDO, L"撤销"},
                                                        {REDO, L"重做"},
                                                        {APPLY, L"更新预览"},
                                                        {KEEP, L"应用到照片"},
                                                        {SAVE, L"另存当前图…"},
                                                        {EXPORT, L"导出整组…"},
                                                        {CLEAR, L"清除选点"},
                                                        {REMOVE_POINT, L"撤销选点"},
                                                        {MATFILE, L"选择题目 MAT…"},
                                                        {DEMO, L"载入示例"},
                                                        {RECENT, L"继续上次草稿"},
                                                        {PRESET, L"保存参数"},
                                                        {RESTORE_PRESET, L"读取参数"},
                                                        {SWAP, L"切换首图"},
                                                        {STYLES, L"照片风格与推荐"},
                                                        {RECOMMEND, L"使用推荐参数"},
                                                        {NEXT_STYLE, L"下一张 · 沿用风格"},
                                                        {PHOTO_CHAT, L"本地看图对话…"},
                                                        {STYLE_PREV, L"上一页"},
                                                        {STYLE_NEXT, L"下一页"},
                                                        {PASTE_PHOTO, L"粘贴照片"},
                                                        {COPY_PHOTO, L"复制当前结果"},
                                                        {VIEW_MODE, L"只看预览"}, {MORE, L"更多操作"}};
        for (auto &b : btns)
            make(b.first, L"BUTTON", b.second, BS_OWNERDRAW);
        auto adviceLabel = make(STYLE_ADVICE, L"STATIC", L"", SS_LEFT | SS_NOPREFIX);
        SetWindowLongPtrW(adviceLabel, GWL_STYLE, GetWindowLongPtrW(adviceLabel, GWL_STYLE) & ~WS_TABSTOP);
        for (int i = 0; i < 4; i++)
            make(HOME_GROUP + i, L"BUTTON", groupTitles[i], BS_OWNERDRAW);
        for (int i = 0; i < (int)std::size(routes); i++)
            make(TASK_BUTTON + i, L"BUTTON", routes[i].name, BS_OWNERDRAW);
        swatches.resize(looks::names().size());
        for (int i = 0; i < (int)swatches.size(); ++i)
            make(STYLE_CARD + i, L"BUTTON", looks::names()[i].c_str(), BS_OWNERDRAW);
        for (int id : {GROUP, TOOL, PARAM, EXTRA, AUTO_GOAL}) {
            auto h =
                make(id, L"COMBOBOX", L"", CBS_DROPDOWNLIST | CBS_OWNERDRAWFIXED | CBS_HASSTRINGS | WS_VSCROLL);
            SendMessage(h, CB_SETITEMHEIGHT, -1, pixels(25));
            SendMessage(h, CB_SETITEMHEIGHT, 0, pixels(24));
            SendMessage(h, CB_SETDROPPEDWIDTH, pixels(420), 0);
        }
        for (int id : {VAL, FREE, EV_EDIT})
            make(id, L"EDIT", L"", WS_BORDER | ES_AUTOHSCROLL);
        make(TRACK, TRACKBAR_CLASSW, L"", TBS_HORZ | TBS_NOTICKS);
        make(EV_TRACK, TRACKBAR_CLASSW, L"", TBS_HORZ | TBS_NOTICKS);
        SendMessage(controls[EV_TRACK], TBM_SETRANGE, TRUE, MAKELPARAM(0, 200));
        tips = CreateWindowExW(WS_EX_TOPMOST, TOOLTIPS_CLASSW, nullptr,
                               WS_POPUP | TTS_ALWAYSTIP | TTS_NOPREFIX, 0, 0, 0, 0, hwnd, nullptr, instance, nullptr);
        for (auto [id, label] : btns) {
            std::wstring tip = label;
            if (id == OPEN) tip += L"  Ctrl+O";
            if (id == UNDO) tip += L"  Ctrl+Z";
            if (id == REDO) tip += L"  Ctrl+Y";
            if (id == APPLY) tip += L"  F5";
            if (id == PASTE_PHOTO) tip += L"  Ctrl+V";
            if (id == COPY_PHOTO) tip += L"  Ctrl+C";
            if (id == NEXT_STYLE) tip += L"；按新照片调整强度和曝光，并保留你的微调";
            if (id == PHOTO_CHAT) tip = L"向本地模型询问画面内容、构图或调色建议";
            if (id == VIEW_MODE) tip = L"切换单图预览与原图对照";
            addTip(id, tip);
        }
        for (int i = 0; i < (int)std::size(routes); ++i)
            addTip(TASK_BUTTON + i, routes[i].description);
        for (int i = 0; i < (int)swatches.size(); ++i)
            addTip(STYLE_CARD + i, looks::names()[i]);
        addTip(GROUP, L"选择工作区");
        addTip(TOOL, L"选择工具");
        addTip(PARAM, L"选择参数");
        addTip(AUTO_GOAL, L"选择想要的效果，自动生成预览");
        for (auto goal : autoGoals)
            SendMessageW(controls[AUTO_GOAL], CB_ADDSTRING, 0, (LPARAM)goal);
        addTip(EXTRA, L"选择要查看的结果图");
        SendMessage(controls[TRACK], TBM_SETRANGE, TRUE, MAKELPARAM(0, 1000));
        for (auto &g : groups)
            SendMessage(controls[GROUP], CB_ADDSTRING, 0, (LPARAM)g.c_str());
        std::ifstream cfg(exeFolder() / L"project.txt", std::ios::binary);
        std::string p;
        if (std::getline(cfg, p)) {
            if (!p.empty() && p.back() == '\r')
                p.pop_back();
            if (p.substr(0, 3) == "\xEF\xBB\xBF")
                p.erase(0, 3);
            if (fs::is_directory(fs::path(wide(p))))
                draftDir = fs::path(wide(p)) / L"临时保存";
        }
        if (draftDir.empty())
            draftDir = exeFolder() / L"临时保存";
        selectGroup(groups.front(), false);
        home = true;
        layout();
    }
    void move(int id, int x, int y, int w, int h) {
        auto v = controls[id];
        placed.insert(id);
        MoveWindow(v, pixels(x), pixels(y), pixels(x+w)-pixels(x), pixels(y+h)-pixels(y), TRUE);
        ShowWindow(v, SW_SHOW);
    }
    bool textRequired() const { return work.tool == L"spatial_custom" || work.tool == L"ext_watermark"; }
    bool styling() const { return work.tool == L"photo_styles"; }
    int stylePages() const { return (int(swatches.size()) + stylesPerPage - 1) / stylesPerPage; }
    int styleFooter() const { return styling() ? 36 + 77 * ((std::min(int(swatches.size()), stylesPerPage) + 5) / 6) : 0; }
    int selectedLook() const {
        auto &values = work.settings.at(work.tool).values;
        auto p = values.find(L"preset");
        return p == values.end() ? 0 : (int)std::clamp(p->second, 0., double(swatches.size() - 1));
    }
    bool pointTool() const {
        return work.tool == L"scan" || work.tool == L"photo_crop" || work.tool == L"photo_sampling" ||
               work.tool == L"beads" || work.tool == L"photo_mask" || work.tool == L"photo_frequency";
    }
    bool canSwitchView() const {
        return !home && original.w > 0 && !pointTool() && work.tool != L"course" && work.tool.rfind(L"lesson_", 0) != 0;
    }
    int homeInset() const { return std::max(32, (width - 1060) / 2); }
    int taskPitch() const { return std::clamp((height - 250) / 7, 50, 66); }
    void layout() {
        if (!hwnd || controls.empty())
            return;
        placed.clear();
        move(MORE, width - 54, 12, 36, 32);
        if (home) {
            const int x = homeInset(), list = x + 204;
            move(OPEN, x, 100, 146, 42);
            move(RECENT, x + 158, 100, 138, 42);
            move(PASTE_PHOTO, x + 308, 100, 106, 42);
            for (int i = 0; i < 4; i++)
                move(HOME_GROUP + i, x, 223 + i * 48, 160, 40);
            int n = 0;
            for (int i = 0; i < (int)std::size(routes); i++)
                if (routes[i].group == homeGroup) {
                    move(TASK_BUTTON + i, list, 221 + n * taskPitch(), width - x - list, taskPitch() - 2);
                    n++;
                }
        } else {
            int x = 16;
            for (int id : {HOME, OPEN, ADD, UNDO, REDO}) {
                move(id, x, 12, 36, 32);
                x += id == ADD ? 50 : 40;
            }
            move(SAVE, width - 136, 12, 36, 32);
            move(EXPORT, width - 96, 12, 36, 32);
            move(COPY_PHOTO, width - 176, 12, 36, 32);
            move(PASTE_PHOTO, width - 216, 12, 36, 32);
            if (canSwitchView()) move(VIEW_MODE, canvasLeft, 12, 104, 32);
            const int extraX = canvasLeft + (canSwitchView() ? 114 : 0);
            if (!last.extras.empty())
                move(EXTRA, extraX, 14, std::min(290, width - extraX - 236), 350);
            const int bx = 16, bw = canvasLeft - 34;
            move(GROUP, bx, 72, bw, 250);
            move(TOOL, bx, 110, bw, 450);
            int y = 168;
            if (styling()) {
                move(VAL, bx, y + 18, 61, 30);
                move(TRACK, bx + 68, y + 18, bw - 68, 30);
                move(EV_EDIT, bx, y + 78, 61, 30);
                move(EV_TRACK, bx + 68, y + 78, bw - 68, 30);
                y += 123;
            } else if (selParam >= 0) {
                move(work.tool == L"photo_auto" ? AUTO_GOAL : PARAM, bx, y, bw, 330);
                move(VAL, bx + bw - 57, y + 65, 57, 28);
                move(TRACK, bx, y + 65, bw - 65, 28);
                y += 111;
            }
            if (textRequired() || showNote) {
                move(FREE, bx, y + 24, bw, 30);
                y += 67;
            }
            const int half = (bw - 8) / 2;
            move(APPLY, bx, y, half, 34);
            move(KEEP, bx + half + 8, y, half, 34);
            y += 44;
            if (pointTool()) {
                move(REMOVE_POINT, bx, y, half, 32);
                move(CLEAR, bx + half + 8, y, half, 32);
                y += 42;
            }
            if (work.tool == L"course")
                move(MATFILE, bx, y, bw, 34);
            else if (work.inputs.size() > 1)
                if (!styling()) move(SWAP, bx, y, bw, 34);
            if (styling()) {
                move(RECOMMEND, bx, y, bw, 34);
                move(NEXT_STYLE, bx, y + 42, bw, 34);
                move(PHOTO_CHAT, bx, y + 84, bw, 34);
                move(STYLE_ADVICE, bx, y + 134, bw, height - y - 144);
                int area = width - canvasLeft - 14;
                int top = height - styleFooter() + 29;
                move(STYLE_PREV, width - 149, top - 29, 64, 25);
                move(STYLE_NEXT, width - 81, top - 29, 64, 25);
                const int first = stylePage * stylesPerPage;
                for (int i = first; i < std::min(first + stylesPerPage, int(swatches.size())); ++i) {
                    int col = (i - first) % 6;
                    move(STYLE_CARD + i, canvasLeft + col * area / 6, top + ((i - first) / 6) * 77,
                         (col + 1) * area / 6 - col * area / 6 - 5, 72);
                }
            } else if (work.tool == L"photo_auto") {
                y += work.inputs.size() > 1 ? 42 : 0;
                move(STYLES, bx, y, bw, 34);
                move(PHOTO_CHAT, bx, y + 42, bw, 34);
            } else if (work.tool.rfind(L"photo_", 0) == 0) {
                move(PHOTO_CHAT, bx, y + (work.inputs.size() > 1 ? 42 : 0), bw, 34);
            }
        }
        for (auto &[id, h] : controls)
            if (!placed.count(id))
                ShowWindow(h, SW_HIDE);
        updateEnabled();
        InvalidateRect(hwnd, nullptr, TRUE);
    }
    void updateEnabled() {
        for (auto &[id, h] : controls)
            EnableWindow(h, !closing);
        EnableWindow(controls[KEEP], !busy && !dirty && last.image.w);
        EnableWindow(controls[SAVE], !busy && !dirty && last.image.w);
        EnableWindow(controls[COPY_PHOTO], !busy && !dirty && last.image.w);
        EnableWindow(controls[NEXT_STYLE], !busy && !work.inputs.empty());
        EnableWindow(controls[RECOMMEND], !busy && !work.inputs.empty());
        EnableWindow(controls[PHOTO_CHAT], !closing && !work.inputs.empty());
        EnableWindow(controls[STYLE_PREV], !closing && stylePage > 0);
        EnableWindow(controls[STYLE_NEXT], !closing && stylePage + 1 < stylePages());
        EnableWindow(controls[UNDO], !work.undo.empty());
        EnableWindow(controls[REDO], !work.redo.empty());
        EnableWindow(controls[EXPORT], !busy);
        updateChatControls();
    }
    void stale() {
        revision++;
        dirty = true;
        issue(L"");
        last = {};
        processed = {};
        extraIdx = 0;
        SendMessage(controls[EXTRA], CB_RESETCONTENT, 0, 0);
        ShowWindow(controls[EXTRA], SW_HIDE);
        updateEnabled();
        InvalidateRect(hwnd, nullptr, FALSE);
    }
    void issue(const std::wstring &s, bool temporary = false) {
        KillTimer(hwnd, noticeTimer);
        status = s;
        if (temporary)
            SetTimer(hwnd, noticeTimer, 4000, nullptr);
        InvalidateRect(hwnd, nullptr, FALSE);
    }
    void invalidateInput(bool sameFirst = false, bool keepChat = false) {
        if (!sameFirst) {
            if (!keepChat) resetChat();
            if (subjectTask) subjectTask->stop();
            ++photoVersion;
            advice.reset();
            subjectChecked = false;
            refineAction = AdviceAction::none;
            SetWindowTextW(controls[STYLE_ADVICE], L"");
        }
        stale();
        adviceMode = AdviceAction::none;
        if (work.inputs.empty())
            original = {};
        else
            original.set(work.inputs[0]);
        updateSwatches();
    }
    void updateSwatches() {
        if (!styling()) return;
        if (work.inputs.empty()) {
            for (auto &b : swatches) b = {};
            return;
        }
        auto &im = work.inputs.front();
        double k = std::min(1., 145. / std::max(im.w, im.h));
        Image thumb = reducedPhoto(im, std::max(1, int(std::lround(k * im.w))), std::max(1, int(std::lround(k * im.h))));
        for (int i = 0; i < (int)swatches.size(); ++i) {
            swatches[i].set(i ? looks::apply(thumb, i, 85, 0) : thumb);
            InvalidateRect(controls[STYLE_CARD + i], nullptr, FALSE);
        }
    }
    void listGroup(const std::wstring &group) {
        auto &g = groups;
        auto it = std::find(g.begin(), g.end(), group);
        if (it == g.end())
            return;
        SendMessage(controls[GROUP], CB_SETCURSEL, it - g.begin(), 0);
        lastGroup = group;
        ids.clear();
        SendMessage(controls[TOOL], CB_RESETCONTENT, 0, 0);
        for (auto &t : lib.tools)
            if (t.group == group) {
                ids.push_back(t.id);
                SendMessage(controls[TOOL], CB_ADDSTRING, 0, (LPARAM)t.label.c_str());
            }
    }
    void selectGroup(const std::wstring &group, bool start) {
        listGroup(group);
        if (!ids.empty())
            selectTool(ids.front(), start);
    }
    std::wstring mediaKey(const std::wstring &id) {
        if (id.empty())
            return id;
        auto group = lib.find(id).group;
        if (group == L"照片与创意编辑" || group == L"空间域滤波实验室" || group == L"频谱教程")
            return group;
        return id;
    }
    void switchMedia(const std::wstring &id) {
        auto old = mediaKey(work.tool), next = mediaKey(id);
        if (old.empty() || old == next)
            return;
        auto found = work.sessions.find(next);
        Images seed;
        if (found == work.sessions.end() && !work.inputs.empty() && id != L"course" && id != L"stripes" &&
            id != L"ext_report")
            seed.push_back(work.inputs.front());
        MediaState incoming;
        if (found != work.sessions.end()) {
            incoming = std::move(found->second);
            work.sessions.erase(found);
        } else
            incoming.inputs = std::move(seed);
        if (!work.inputs.empty() || !work.undo.empty() || !work.redo.empty())
            work.sessions[old] = {std::move(work.inputs), std::move(work.undo), std::move(work.redo)};
        work.inputs = std::move(incoming.inputs);
        work.undo = std::move(incoming.undo);
        work.redo = std::move(incoming.redo);
    }
    void selectTool(std::wstring id, bool start, bool keepChat = false) {
        muting = true;
        showNote = false;
        auto &t = lib.find(id);
        auto it = std::find(ids.begin(), ids.end(), id);
        if (it == ids.end()) {
            listGroup(t.group);
            it = std::find(ids.begin(), ids.end(), id);
        }
        switchMedia(id);
        work.tool = id;
        home = false;
        SendMessage(controls[TOOL], CB_SETCURSEL, it - ids.begin(), 0);
        auto &s = work.settings[id];
        if (id == L"photo_auto") {
            const int index = static_cast<int>(std::lround(std::clamp(s.values[L"goal"], 0., double(std::size(autoGoals)-1))));
            SendMessage(controls[AUTO_GOAL], CB_SETCURSEL, index, 0);
        }
        SendMessage(controls[PARAM], CB_RESETCONTENT, 0, 0);
        for (auto &o : t.options)
            SendMessage(controls[PARAM], CB_ADDSTRING, 0, (LPARAM)o.label.c_str());
        selParam = t.options.empty() ? -1 : 0;
        SendMessage(controls[PARAM], CB_SETCURSEL, selParam, 0);
        syncParam();
        if (styling()) {
            syncStyleEv();
            stylePage = selectedLook() / stylesPerPage;
        }
        std::wstring free = s.text;
        if (id == L"spatial_custom" && s.kernel.size()) {
            free.clear();
            for (double k : s.kernel)
                free += numeric(k) + L" ";
        }
        SetWindowTextW(controls[FREE], free.c_str());
        muting = false;
        invalidateInput(false, keepChat);
        layout();
        if (start)
            run();
    }
    void syncParam() {
        auto &opts = lib.find(work.tool).options;
        if (selParam < 0 || selParam >= int(opts.size())) {
            SetWindowTextW(controls[VAL], L"");
            return;
        }
        auto &o = opts[selParam];
        auto &s = work.settings[work.tool];
        double v = s.values.count(o.id) ? s.values[o.id] : o.initial;
        bool old = muting;
        muting = true;
        SetWindowTextW(controls[VAL], numeric(v).c_str());
        auto p = o.hi > o.lo ? std::lround(1000 * (v - o.lo) / (o.hi - o.lo)) : 0;
        SendMessage(controls[TRACK], TBM_SETPOS, TRUE, p);
        muting = old;
    }
    void storeParam() {
        if (muting || selParam < 0)
            return;
        auto &o = lib.find(work.tool).options[selParam];
        auto raw = getText(controls[VAL]);
        wchar_t *end = nullptr;
        double n = wcstod(raw.c_str(), &end);
        if (end == raw.c_str() || *end || !std::isfinite(n) || n < o.lo || n > o.hi)
            throw std::runtime_error(utf8(L"参数范围 " + numeric(o.lo) + L" 至 " + numeric(o.hi)));
        work.settings[work.tool].values[o.id] = n;
        if (styling()) {
            const auto rawEv = getText(controls[EV_EDIT]);
            wchar_t *endEv{};
            const double ev = wcstod(rawEv.c_str(), &endEv);
            if (endEv == rawEv.c_str() || *endEv || !std::isfinite(ev) || ev < -1 || ev > 1)
                throw std::runtime_error("曝光补偿范围为 -1 至 1 EV");
            work.settings[work.tool].values[L"ev"] = ev;
            SendMessage(controls[EV_TRACK], TBM_SETPOS, TRUE, std::lround((ev + 1) * 100));
        }
    }
    void syncStyleEv() {
        const double ev = work.settings[work.tool].values[L"ev"];
        bool wasMuting = muting;
        muting = true;
        SetWindowTextW(controls[EV_EDIT], numeric(ev).c_str());
        SendMessage(controls[EV_TRACK], TBM_SETPOS, TRUE, std::lround((ev + 1) * 100));
        muting = wasMuting;
    }
    void storeFree() {
        auto &s = work.settings[work.tool];
        s.text = getText(controls[FREE]);
        if (work.tool == L"spatial_custom") {
            auto v = s.text;
            for (auto &ch : v)
                if (ch == ',' || ch == ';' || ch == L'，' || ch == L'；')
                    ch = ' ';
            std::wistringstream is(v);
            s.kernel.clear();
            double n;
            while (is >> n) {
                if (!std::isfinite(n))
                    throw std::runtime_error("卷积核含非有限值");
                s.kernel.push_back(n);
            }
            if (!is.eof())
                throw std::runtime_error("卷积核请用空格分隔数值");
        }
    }
    void remember() {
        if (!work.inputs.empty()) {
            work.undo.push_back(work.inputs);
            while (work.undo.size() > 4)
                work.undo.erase(work.undo.begin());
        }
        work.redo.clear();
    }
    Images readInputs(const std::vector<fs::path> &paths) {
        Images next;
        for (auto &p : paths)
            next.push_back(loadImage(p));
        return next;
    }
    void showInputFiles(const std::vector<fs::path> &paths, bool append) {
        showInputs(readInputs(paths), append);
    }
    void showInputs(Images next, bool append, bool adapt = false) {
        if (next.empty()) return;
        if (home) {
            auto it = std::find_if(lib.tools.begin(), lib.tools.end(),
                                   [](auto &t) { return t.group == L"照片与创意编辑"; });
            if (it != lib.tools.end())
                selectGroup(it->group, false);
        }
        const bool sameFirst = append && !work.inputs.empty();
        remember();
        if (!append) {
            work.inputs.clear();
            for (auto &entry : work.settings)
                entry.second.points.clear();
        }
        work.inputs.insert(work.inputs.end(), std::make_move_iterator(next.begin()),
                           std::make_move_iterator(next.end()));
        invalidateInput(sameFirst);
        if (adapt) adviceMode = AdviceAction::adapt;
        layout();
        run();
    }
    void nextPhoto() {
        if (busy || !styling() || work.inputs.empty()) return;
        storeParam();
        auto &values = work.settings[work.tool].values;
        strengthOffset = values.at(L"strength") - values[L"baseStrength"];
        evOffset = values.at(L"ev") - values[L"baseEv"];
        if (work.inputs.size() == 1) {
            auto paths = chooseFiles(hwnd, photoFilter, true);
            if (!paths.empty()) showInputs(readInputs(paths), false, true);
        } else {
            remember();
            std::rotate(work.inputs.begin(), work.inputs.begin() + 1, work.inputs.end());
            invalidateInput();
            adviceMode = AdviceAction::adapt;
            layout();
            run();
        }
    }
    const Image &displayedResult() const {
        return extraIdx ? last.extras.at(extraIdx - 1).second : last.image;
    }
    bool chatReady() const { return !home && work.tool.rfind(L"photo_", 0) == 0 && !work.inputs.empty() && !closing; }
    bool chatHasPreview() const { return chatReady() && !busy && !dirty && last.image.w; }
    void updateChatClock() {
        if (!chatWindow || !chatTask || chatTask->discarded) return;
        const auto seconds = (GetTickCount64() - chatStarted) / 1000;
        auto line = L"正在看图 · " + std::to_wstring(seconds) + L" 秒";
        if (getText(GetDlgItem(chatWindow, IDC_CHAT_PHASE)) != line)
            SetDlgItemTextW(chatWindow, IDC_CHAT_PHASE, line.c_str());
    }
    void updateChatControls() {
        if (!chatWindow) return;
        const bool ready = chatHasPreview();
        EnableWindow(GetDlgItem(chatWindow, IDOK), ready && !chatTask);
        EnableWindow(GetDlgItem(chatWindow, IDC_CHAT_PROMPT), chatReady() && !chatTask);
        EnableWindow(GetDlgItem(chatWindow, IDC_CHAT_STOP), chatTask && !chatTask->discarded);
        const bool canPreview = ready && chatSuggestion && revision == chatRevision && !chatTask;
        EnableWindow(GetDlgItem(chatWindow, IDC_CHAT_PREVIEW), canPreview);
        ShowWindow(GetDlgItem(chatWindow, IDC_CHAT_PREVIEW), canPreview ? SW_SHOWNA : SW_HIDE);
        ShowWindow(GetDlgItem(chatWindow, IDC_CHAT_STOP), chatTask ? SW_SHOWNA : SW_HIDE);
        ShowWindow(GetDlgItem(chatWindow, IDOK), chatTask ? SW_HIDE : SW_SHOWNA);
        for (int id : {IDC_CHAT_COMPOSITION, IDC_CHAT_TEXTURE, IDC_CHAT_STRIPES})
            EnableWindow(GetDlgItem(chatWindow, id), ready && !chatTask);
        if (chatTask && !chatTask->discarded) updateChatClock();
        else SetDlgItemTextW(chatWindow, IDC_CHAT_PHASE, chatTask ? L"正在停止" :
                             (!chatError.empty() ? L"需要重试" : (canPreview ? L"建议已就绪" : L"本机对话")));
        InvalidateRect(GetDlgItem(chatWindow, IDC_CHAT_THUMB), nullptr, FALSE);
        const wchar_t *notice = chatNotice.c_str();
        if (!chatReady()) notice = L"请在照片编辑器中打开照片。";
        else if (chatTask && !chatTask->discarded) notice = L"可以继续查看照片，或停止本次请求。";
        else if (!ready) notice = busy ? L"正在生成照片预览…" : L"在主窗口点击“更新预览”后即可提问。";
        else if (chatSuggestion && revision != chatRevision) notice = L"预览已改变。可根据新画面再次提问。";
        else if (chatNotice.empty()) notice = L"选择下方问题可编辑，Ctrl+Enter 发送。";
        SetDlgItemTextW(chatWindow, IDC_CHAT_STATUS, notice);
    }
    void drawChatLog() {
        if (!chatWindow) return;
        std::wstring lines;
        auto add = [&](const wchar_t *label, const std::wstring &msg) {
            if (!lines.empty()) lines += L"\r\n\r\n";
            lines += label;
            lines += L"\r\n";
            for (auto c : msg) {
                if (c == L'\n' && lines.back() != L'\r') lines += L'\r';
                lines += c;
            }
        };
        for (const auto &turn : chatTurns) {
            add(L"你", turn.user);
            add(L"看图助手", turn.assistant);
        }
        if (!chatPrompt.empty()) add(L"你", chatPrompt);
        if (!chatError.empty()) add(L"请求未完成", chatError);
        if (lines.empty()) lines = L"想了解这张照片，还是调整它？";
        auto log = GetDlgItem(chatWindow, IDC_CHAT_LOG);
        SetWindowTextW(log, lines.c_str());
        SendMessageW(log, EM_SETSEL, lines.size(), lines.size());
        SendMessageW(log, EM_SCROLLCARET, 0, 0);
        updateChatControls();
    }
    void stopChat() {
        if (chatTask) chatTask->stop();
    }
    void resetChat() {
        stopChat();
        chatTurns.clear();
        chatSuggestion.reset();
        chatPrompt.clear();
        chatError.clear();
        chatNotice.clear();
        if (chatWindow) SetDlgItemTextW(chatWindow, IDC_CHAT_PROMPT, L"");
        drawChatLog();
        if (chatWindow && !chatReady()) ShowWindow(chatWindow, SW_HIDE);
    }
    void openChat() {
        if (!chatReady()) return;
        if (!chatWindow && !CreateDialogParamW(instance, MAKEINTRESOURCEW(IDD_PHOTO_CHAT), hwnd,
                                               photoChatProc, reinterpret_cast<LPARAM>(this)))
            throw std::runtime_error("无法打开本地看图对话。");
        ShowWindow(chatWindow, SW_SHOW);
        SetForegroundWindow(chatWindow);
        SetFocus(GetDlgItem(chatWindow, IDC_CHAT_PROMPT));
    }
    void sendChat() {
        if (!chatWindow || chatTask || !chatHasPreview()) return;
        auto prompt = getText(GetDlgItem(chatWindow, IDC_CHAT_PROMPT));
        if (prompt.find_first_not_of(L" \t\r\n　") == std::wstring::npos) {
            chatNotice = L"请先输入问题。";
            updateChatControls();
            return;
        }
        photochat::Settings settings;
        if (styling()) {
            const auto &values = work.settings.at(work.tool).values;
            settings = {selectedLook(), int(std::lround(values.at(L"strength"))), values.at(L"ev")};
        } else if (work.tool == L"photo_auto") {
            const auto &values = work.settings.at(work.tool).values;
            settings.repair = int(values.at(L"goal"));
            settings.strength = int(std::lround(values.at(L"strength")));
        }
        chatTask = std::make_unique<photochat::Task>(photochat::snapshot(displayedResult()), prompt, chatTurns, settings);
        chatStarted = GetTickCount64();
        chatRevision = revision;
        chatPrompt = std::move(prompt);
        chatSuggestion.reset();
        chatError.clear();
        chatNotice.clear();
        SetTimer(hwnd, chatTimer, 120, nullptr);
        drawChatLog();
    }
    void finishChat() {
        if (!chatTask || !chatTask->done.load()) return;
        KillTimer(hwnd, chatTimer);
        bool discarded = chatTask->discarded;
        auto reply = std::move(chatTask->reply);
        chatTask.reset();
        if (!discarded) {
            if (reply.ok) {
                chatTurns.push_back({chatPrompt, std::move(reply.text)});
                if (chatTurns.size() > photochat::maxTurns) chatTurns.erase(chatTurns.begin());
                chatPrompt.clear();
                if (chatWindow) SetDlgItemTextW(chatWindow, IDC_CHAT_PROMPT, L"");
                if (reply.preview) {
                    chatSuggestion = reply.settings;
                    const auto &s = reply.settings;
                    const std::wstring effect = s.repair >= 0 ? autoGoals[s.repair] : looks::names().at(s.preset);
                    chatNotice = effect + L"　强度 " + std::to_wstring(s.strength) + L"%" +
                        (s.repair >= 0 ? L"" : L"　EV " + numeric(s.ev)) +
                        L"\r\n新预览从最近应用的照片计算，替换尚未应用的效果。";
                    std::wstring label = L"预览" + effect + L" · " + std::to_wstring(s.strength) + L"%";
                    SetDlgItemTextW(chatWindow, IDC_CHAT_PREVIEW, label.c_str());
                } else chatNotice = L"可继续询问这张照片。";
            } else {
                chatError = std::move(reply.text);
                chatNotice = L"问题已保留。可修改后重试。";
            }
        }
        drawChatLog();
        if (chatWindow && GetForegroundWindow() == chatWindow) SetFocus(GetDlgItem(chatWindow, IDC_CHAT_PROMPT));
    }
    void previewChat() {
        if (!chatHasPreview() || !chatSuggestion || chatTask || revision != chatRevision) return;
        const auto settings = *chatSuggestion;
        chatSuggestion.reset();
        auto target = settings.repair >= 0 ? L"photo_auto" : L"photo_styles";
        if (work.tool != target) selectTool(target, false, true);
        auto &values = work.settings[work.tool].values;
        values[L"strength"] = settings.strength;
        if (settings.repair >= 0) {
            values[L"goal"] = settings.repair;
            SendMessage(controls[AUTO_GOAL], CB_SETCURSEL, settings.repair, 0);
        } else {
            values[L"preset"] = settings.preset;
            stylePage = settings.preset / stylesPerPage;
            values[L"ev"] = settings.ev;
            syncStyleEv();
        }
        syncParam();
        stale();
        chatNotice = L"如需保留预览效果，请点击“应用到照片”。";
        run();
        ShowWindow(chatWindow, SW_HIDE);
        SetForegroundWindow(hwnd);
    }
    void showAdvice() {
        if (!advice) return;
        std::wstring label = L"主体 · " + advice->subject + L"\r\n建议 · " + looks::names().at(advice->preset) +
            L"\r\n强度 " + numeric(advice->strength) + L"%　EV " + numeric(advice->ev);
        if (subjectTask && subjectTask->version == photoVersion) label += L"\r\n正在识别具体主体…";
        SetWindowTextW(controls[STYLE_ADVICE], label.c_str());
    }
    void acceptSubject(const looks::Subject &subject) {
        advice = looks::refine(*advice, subject);
        auto &values = work.settings[work.tool].values;
        values[L"baseStrength"] = advice->strength;
        values[L"baseEv"] = advice->ev;
        if (refineAction != AdviceAction::none && refineRevision == revision) {
            // Only finish a user-requested application if nothing has been edited since.
            adviceMode = refineAction;
            refineAction = AdviceAction::none;
            stale();
            run();
        }
    }
    void updateSubject() {
        if (busy || closing) return;
        if (subjectTask) {
            if (!subjectTask->done.load()) return;
            KillTimer(hwnd, subjectTimer);
            auto task = std::move(subjectTask);
            if (styling() && chatReady() && advice && task->version == photoVersion && task->result) {
                if (subjectCache.size() == 4) subjectCache.erase(subjectCache.begin());
                subjectCache.emplace_back(std::move(task->snapshot), *task->result);
                acceptSubject(*task->result);
            }
        }
        if (!styling() || !chatReady() || !advice) return;
        if (!subjectChecked && advice->preset != 0 && !busy) {
            subjectChecked = true;
            auto image = photochat::snapshot(work.inputs.front());
            const auto cached = std::find_if(subjectCache.begin(), subjectCache.end(), [&](const auto &entry) {
                return entry.first.w == image.w && entry.first.h == image.h && entry.first.rgb == image.rgb;
            });
            if (cached != subjectCache.end()) acceptSubject(cached->second);
            else {
                subjectTask = std::make_unique<PhotoSubjectTask>(photoVersion, std::move(image));
                SetTimer(hwnd, subjectTimer, 100, nullptr);
            }
        }
        showAdvice();
    }
    void run(fs::path dest = {}) {
        if (busy) {
            if (dest.empty())
                previewPending = true;
            return;
        }
        storeParam();
        storeFree();
        Request r = lib.prepare(work);
        r.output = dest;
        if (r.inputs.empty() && lib.run.at(r.id) != runCourse && lib.run.at(r.id) != runExtended &&
            r.id != L"stripes") {
            auto path = exeFolder() / L"assets" / (r.id == L"scan" ? L"scan-demo.jpg" : L"ridge-original.png");
            r.inputs.push_back(loadImage(path));
            if (r.id == L"card")
                r.inputs.push_back(loadImage(exeFolder() / L"assets/scan-demo.jpg"));
            work.inputs = r.inputs;
            original.set(work.inputs.front());
            updateSwatches();
        }
        if (styling() && r.inputs.size() > 1) r.inputs.resize(1);
        auto f = lib.run.at(r.id);
        auto rev = revision;
        auto window = hwnd;
        auto mode = adviceMode;
        if (styling() && !advice && mode == AdviceAction::none)
            mode = AdviceAction::display;
        const auto cached = advice;
        const auto activePhoto = photoVersion;
        const double ds = strengthOffset, de = evOffset;
        adviceMode = AdviceAction::none;
        busy = true;
        issue(mode != AdviceAction::none && !cached ? L"正在本机分析照片内容…" : (dest.empty() ? L"正在计算…" : L"正在导出…"));
        updateEnabled();
        std::thread([window, f, rev, activePhoto, mode, ds, de, cached, r = std::move(r)]() mutable {
            CoInitializeEx(nullptr, COINIT_MULTITHREADED);
            auto j = std::make_unique<Job>();
            j->revision = rev;
            j->photoVersion = activePhoto;
            j->dest = r.output;
            try {
                if (mode != AdviceAction::none) {
                    auto a = cached ? *cached : looks::recommend(r.inputs.at(0));
                    j->advice = a;
                    j->adviceMode = mode;
                    if (mode == AdviceAction::use)
                        r.values[L"preset"] = a.preset;
                    if (mode == AdviceAction::use || mode == AdviceAction::adapt) {
                        const bool adapting = mode == AdviceAction::adapt;
                        j->adjustedStrength = std::clamp(a.strength + (adapting ? ds : 0.), 0., 100.);
                        j->adjustedEv = std::clamp(a.ev + (adapting ? de : 0.), -1., 1.);
                        r.values[L"strength"] = j->adjustedStrength;
                        r.values[L"ev"] = j->adjustedEv;
                    }
                }
                j->result = f(r);
                if (!r.output.empty())
                    exportImages(j->result, r.output);
            } catch (const std::exception &e) {
                j->error = wide(e.what());
            } catch (...) {
                j->error = L"处理失败";
            }
            CoUninitialize();
            if (PostMessage(window, FINISHED, 0, (LPARAM)j.get()))
                j.release();
        }).detach();
    }
    void selectExtra(int idx) {
        if (idx != extraIdx) ++revision;
        extraIdx = idx;
        auto &im = idx > 0 && idx <= (int)last.extras.size() ? last.extras[idx - 1].second : last.image;
        if (im.w)
            processed.set(im);
        else
            processed = {};
        if (work.tool == L"photo_frequency" && !last.extras.empty())
            original.set(last.extras.front().second);
        updateChatControls();
        InvalidateRect(hwnd, nullptr, FALSE);
    }
    void finish(std::unique_ptr<Job> job) {
        busy = false;
        if (closing) {
            DestroyWindow(hwnd);
            return;
        }
        if (!job->dest.empty() && job->error.empty())
            lastExport = job->dest;
        // A user may edit a slider while recognition runs. The subject still belongs to this photo.
        if (job->advice && styling() && job->photoVersion == photoVersion) {
            advice = job->advice;
            auto &values = work.settings[work.tool].values;
            values[L"baseStrength"] = advice->strength;
            values[L"baseEv"] = advice->ev;
        }
        if (job->revision == revision) {
            if (!job->error.empty()) {
                issue(job->dest.empty() ? job->error : (L"导出失败　" + job->error));
                dirty = true;
            } else {
                if (job->advice && styling() && (job->adviceMode == AdviceAction::use || job->adviceMode == AdviceAction::adapt)) {
                    auto &settings = work.settings[work.tool].values;
                    if (job->adviceMode == AdviceAction::use)
                        settings[L"preset"] = advice->preset;
                    stylePage = selectedLook() / stylesPerPage;
                    settings[L"strength"] = job->adjustedStrength;
                    settings[L"ev"] = job->adjustedEv;
                    syncParam();
                    syncStyleEv();
                    if (!subjectChecked || (subjectTask && subjectTask->version == photoVersion)) {
                        refineAction = job->adviceMode;
                        refineRevision = revision;
                    }
                }
                last = std::move(job->result);
                dirty = false;
                auto drop = controls[EXTRA];
                SendMessage(drop, CB_RESETCONTENT, 0, 0);
                SendMessage(drop, CB_ADDSTRING, 0, (LPARAM)L"处理结果");
                for (auto &item : last.extras)
                    SendMessage(drop, CB_ADDSTRING, 0, (LPARAM)item.first.c_str());
                SendMessage(drop, CB_SETCURSEL, 0, 0);
                selectExtra(0);
                if (!job->dest.empty())
                    issue(L"已导出到　" + lastExport.wstring(), true);
                else
                    issue(L"");
            }
        }
        layout();
        if (previewPending) {
            previewPending = false;
            if (!home)
                run();
        }
        updateSubject();
    }
    fs::path saveDraft() {
        storeParam();
        storeFree();
        fs::create_directories(draftDir);
        auto t = std::chrono::duration_cast<std::chrono::milliseconds>(
                     std::chrono::system_clock::now().time_since_epoch())
                     .count();
        auto p = draftDir / (L"FilterLab-" + std::to_wstring(t) + L".fl40");
        while (fs::exists(p)) {
            ++t;
            p = draftDir / (L"FilterLab-" + std::to_wstring(t) + L".fl40");
        }
        draft::save(work, p);
        issue(L"草稿已保存　" + p.filename().wstring(), true);
        return p;
    }
    void openDraft(fs::path p) {
        if (p.empty())
            return;
        auto w = draft::load(p);
        lib.find(w.tool);
        work = std::move(w);
        selectTool(work.tool, true);
    }
    void pointsAt(int x, int y, bool newStroke) {
        if (home || !inside(originalRect, x, y))
            return;
        bool scan = work.tool == L"scan", beads = work.tool == L"beads",
             roi = work.tool == L"photo_crop" || work.tool == L"photo_sampling",
             brush = work.tool == L"photo_frequency" || work.tool == L"photo_mask";
        if (!scan && !beads && !roi && !brush)
            return;
        auto &s = work.settings[work.tool];
        if ((scan && s.points.size() >= 8) || (roi && s.points.size() >= 4))
            s.points.clear();
        double px = std::clamp(double(x - originalRect.left) /
                                   std::max(1L, originalRect.right - originalRect.left - 1),
                               0., 1.),
               py = std::clamp(double(y - originalRect.top) /
                                   std::max(1L, originalRect.bottom - originalRect.top - 1),
                               0., 1.);
        if (!newStroke && s.points.size() >= 2 &&
            std::hypot(px - s.points[s.points.size() - 2], py - s.points.back()) < .008)
            return;
        if (s.points.size() >= 40000)
            return;
        if (brush && newStroke && !s.points.empty())
            s.points.insert(s.points.end(), {-1, -1});
        if (brush && newStroke) {
            for (auto &o : lib.find(work.tool).options)
                if (o.id == L"radius" || o.id == L"softness" || o.id == L"opacity" || o.id == L"erase") {
                    auto it = s.values.find(o.id);
                    s.values[L"笔_" + std::to_wstring(s.points.size() / 2) + L"_" + o.id] =
                        it == s.values.end() ? o.initial : it->second;
                }
        }
        if (beads)
            s.values[L"edit_" + std::to_wstring(s.points.size() / 2)] =
                s.values.count(L"brush") ? s.values.at(L"brush") : 1;
        s.points.insert(s.points.end(), {px, py});
        stale();
        if ((scan && s.points.size() == 8) || (roi && s.points.size() == 4) || beads)
            run();
        if (brush && newStroke) {
            painting = true;
            SetCapture(hwnd);
        }
    }
    void openJpeg() {
        if (home || busy || dirty || !last.image.w) return;
        JpegDialog dialog{displayedResult()};
        dialog.initialLimit = jpegLimit;
        dialog.initialUnit = jpegUnit;
        if (DialogBoxParamW(instance, MAKEINTRESOURCEW(IDD_LIMIT_JPEG), hwnd, jpegDialogProc,
                            (LPARAM)&dialog) == IDOK) {
            jpegLimit = dialog.initialLimit;
            jpegUnit = dialog.initialUnit;
            issue(L"已保存　" + dialog.saved.filename().wstring() + L"　" +
                  std::to_wstring(dialog.result.bytes.size()) + L" 字节", true);
        }
    }
    HMENU moreMenu() const {
        HMENU menu = CreatePopupMenu();
        auto item = [&](int id, const wchar_t *label, UINT flags = 0) {
            AppendMenuW(menu, MF_STRING | flags, id, label);
        };
        item(SAVE_DRAFT, L"临时保存草稿\tCtrl+S");
        item(LOAD_DRAFT, L"打开草稿…");
        item(PASTE_PHOTO, L"粘贴照片\tCtrl+V");
        if (!home) {
            AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
            auto outputState = dirty || busy || !last.image.w ? MF_GRAYED : MF_ENABLED;
            item(COPY_PHOTO, L"复制当前结果\tCtrl+C", outputState);
            item(LIMIT_JPEG, L"按大小导出 JPEG…", outputState);
            item(STYLES, L"照片风格与推荐");
            item(DEMO, L"载入示例");
            item(PRESET, L"保存参数预设");
            item(RESTORE_PRESET, L"读取参数预设…");
            if (!textRequired())
                item(TOGGLE_NOTE, L"显示备注", showNote ? MF_CHECKED : 0);
            item(RESULT_INFO, L"查看结果数据与说明…", last.note.empty() ? MF_GRAYED : 0);
        }
        return menu;
    }
    void command(int id, int code) {
        if (muting)
            return;
        if (id == VIEW_MODE && canSwitchView()) {
            soloPreview = !soloPreview;
            SetWindowTextW(controls[VIEW_MODE], soloPreview ? L"对照原图" : L"只看预览");
            InvalidateRect(hwnd, nullptr, TRUE);
            return;
        }
        if (id >= STYLE_CARD && id < STYLE_CARD + (int)swatches.size() && styling()) {
            storeParam();
            work.settings[work.tool].values[L"preset"] = id - STYLE_CARD;
            if (id == STYLE_CARD) {
                work.settings[work.tool].values[L"ev"] = 0;
                syncStyleEv();
            }
            stale();
            for (int i = 0; i < (int)swatches.size(); ++i) InvalidateRect(controls[STYLE_CARD+i], nullptr, FALSE);
            run();
            return;
        }
        if (id >= TASK_BUTTON && id < TASK_BUTTON + (int)std::size(routes)) {
            selectTool(routes[id - TASK_BUTTON].id, true);
            return;
        }
        if (id >= HOME_GROUP && id < HOME_GROUP + 4) {
            homeGroup = id - HOME_GROUP;
            layout();
            return;
        }
        if (id == VAL || id == FREE || id == EV_EDIT) {
            if (code == EN_CHANGE && !home) {
                stale();
            }
            return;
        }
        if (id == GROUP || id == TOOL || id == PARAM || id == EXTRA || id == AUTO_GOAL) {
            if (code != CBN_SELCHANGE)
                return;
            int n = (int)SendMessage(controls[id], CB_GETCURSEL, 0, 0);
            if (n < 0)
                return;
            if (id == AUTO_GOAL && work.tool == L"photo_auto") {
                storeParam();
                work.settings[work.tool].values[L"goal"] = n;
                stale();
                run();
                return;
            }
            if (id == GROUP || id == TOOL) {
                storeParam();
                storeFree();
            }
            if (id == GROUP)
                selectGroup(groups.at(n), true);
            if (id == TOOL)
                selectTool(ids.at(n), true);
            if (id == PARAM) {
                storeParam();
                selParam = n;
                syncParam();
                InvalidateRect(hwnd, nullptr, 0);
            }
            if (id == EXTRA)
                selectExtra(n);
            return;
        }
        switch (id) {
        case STYLE_PREV:
        case STYLE_NEXT:
            stylePage = std::clamp(stylePage + (id == STYLE_NEXT ? 1 : -1), 0, stylePages() - 1);
            layout();
            break;
        case PHOTO_CHAT:
            openChat();
            break;
        case STYLES:
            if (!home) { storeParam(); storeFree(); }
            selectTool(L"photo_styles", true);
            break;
        case RECOMMEND:
            if (!busy && styling() && !work.inputs.empty()) {
                storeParam();
                stale();
                adviceMode = AdviceAction::use;
                run();
            }
            break;
        case NEXT_STYLE:
            nextPhoto();
            break;
        case PASTE_PHOTO:
            showInputs(pastePhotos(hwnd), false);
            break;
        case COPY_PHOTO:
            if (!home && !busy && !dirty && last.image.w) {
                copyPhoto(hwnd, displayedResult());
                issue(L"已复制当前结果，可粘贴到其他应用。", true);
            }
            break;
        case LIMIT_JPEG:
            openJpeg();
            break;
        case MORE: {
            RECT r{};
            GetWindowRect(controls.at(MORE), &r);
            HMENU menu = moreMenu();
            int selected = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTALIGN | TPM_RIGHTBUTTON,
                                          r.right, r.bottom, 0, hwnd, nullptr);
            DestroyMenu(menu);
            if (selected)
                command(selected, 0);
            break;
        }
        case TOGGLE_NOTE:
            showNote = !showNote;
            layout();
            if (showNote)
                SetFocus(controls[FREE]);
            break;
        case RESULT_INFO:
            if (!last.note.empty())
                MessageBoxW(hwnd, last.note.c_str(), L"结果数据与说明", MB_OK);
            break;
        case HOME:
            if (!home) {
                storeParam();
                storeFree();
            }
            home = true;
            if (subjectTask) subjectTask->stop();
            resetChat();
            issue(L"");
            layout();
            break;
        case OPEN:
        case ADD:
            showInputFiles(chooseFiles(hwnd, photoFilter, true), id == ADD);
            break;
        case DEMO: {
            remember();
            work.inputs.clear();
            for (auto &e : work.settings)
                e.second.points.clear();
            invalidateInput();
            run();
            break;
        }
        case APPLY:
            run();
            break;
        case EXPORT: {
            auto folder = pickFolder(hwnd);
            if (!folder.empty())
                run(uniqueFolder(folder, L"FilterLab-"));
            break;
        }
        case SAVE: {
            if (dirty || !last.image.w)
                break;
            auto p = photoDest(hwnd);
            if (!p.empty()) {
                auto &img = extraIdx ? last.extras.at(extraIdx - 1).second : last.image;
                savePhoto(img, p);
                issue(L"图像已保存　" + p.filename().wstring(), true);
            }
            break;
        }
        case KEEP: {
            if (dirty || !last.image.w)
                break;
            Image im = extraIdx ? last.extras.at(extraIdx - 1).second : last.image;
            remember();
            if (work.inputs.empty())
                work.inputs.push_back(std::move(im));
            else
                work.inputs.front() = std::move(im);
            work.settings[work.tool].points.clear();
            invalidateInput();
            issue(L"已应用到原图", true);
            break;
        }
        case UNDO:
        case REDO: {
            auto &from = id == UNDO ? work.undo : work.redo;
            auto &to = id == UNDO ? work.redo : work.undo;
            if (!from.empty()) {
                to.push_back(std::move(work.inputs));
                work.inputs = std::move(from.back());
                from.pop_back();
                invalidateInput();
                if (!home) {
                    // Undo/redo has already restored the committed pixels. The old
                    // preview must not apply the same repair a second time.
                    if (styling() || work.tool == L"photo_auto") {
                        work.settings[work.tool].values[L"strength"] = 0;
                        syncParam();
                    }
                    run();
                }
            }
            break;
        }
        case SWAP:
            if (work.inputs.size() > 1) {
                remember();
                std::rotate(work.inputs.begin(), work.inputs.begin() + 1, work.inputs.end());
                invalidateInput();
                run();
            }
            break;
        case CLEAR:
        case REMOVE_POINT: {
            auto &s = work.settings[work.tool];
            if (id == CLEAR) {
                s.points.clear();
            } else if (s.points.size() >= 2)
                s.points.resize(s.points.size() - 2);
            stale();
            if (s.points.empty() || work.tool != L"scan")
                run();
            else
                issue(L"已撤销一个角点", true);
            break;
        }
        case SAVE_DRAFT:
            saveDraft();
            break;
        case LOAD_DRAFT: {
            auto p = chooseFiles(hwnd, L"FilterLab 4.0 草稿\0*.fl40\0\0", false, draftDir);
            if (p.size())
                openDraft(p[0]);
            break;
        }
        case RECENT: {
            fs::path p;
            if (fs::exists(draftDir))
                for (auto &e : fs::directory_iterator(draftDir))
                    if (e.is_regular_file() && e.path().extension() == L".fl40" &&
                        (p.empty() || fs::last_write_time(e.path()) > fs::last_write_time(p)))
                        p = e.path();
            if (p.empty())
                issue(L"还没有草稿。打开照片后，可按 Ctrl+S 临时保存。");
            else
                openDraft(p);
            break;
        }
        case MATFILE: {
            auto path = chooseFiles(hwnd, L"题目数据 (*.mat)\0*.mat\0\0", false);
            if (path.size()) {
                work.course = path[0];
                stale();
                run();
            }
            break;
        }
        case PRESET: {
            storeParam();
            storeFree();
            auto p = exeFolder() / L"参数预设";
            fs::create_directories(p);
            Workspace preset;
            preset.tool = work.tool;
            preset.settings[work.tool] = work.settings[work.tool];
            auto dest =
                p / (work.tool + L"-" +
                     std::to_wstring(std::chrono::system_clock::now().time_since_epoch().count()) + L".fl40");
            draft::save(preset, dest);
            issue(L"参数已保存　" + dest.filename().wstring(), true);
            break;
        }
        case RESTORE_PRESET: {
            auto p = chooseFiles(hwnd, L"FilterLab 预设 / 草稿\0*.fl40\0\0", false, exeFolder() / L"参数预设");
            if (!p.empty()) {
                auto preset = draft::load(p[0]);
                if (!preset.settings.count(work.tool))
                    throw std::runtime_error("此文件中没有当前工具的参数");
                work.settings[work.tool] = preset.settings.at(work.tool);
                selectTool(work.tool, true);
            }
            break;
        }
        }
    }
    void draw(HDC dc) {
        CanvasScale units(dc, scale);
        RECT rc{0, 0, width, height};
        fill(dc, rc, RGB(0, 0, 0));
        if (home) {
            const int x0 = homeInset(), list = x0 + 204;
            int left = std::max(x0 + 450, width / 2 + 24), right = width - x0, cy = 90;
            text(dc, {x0, 40, left - 20, 87}, L"图像工作室", heading);
            fill(dc, {x0, 169, right, 170}, RGB(45,45,45));
            text(dc, {x0, 179, list - 12, 217}, L"工具分类", captionFont);
            text(dc, {list, 177, right, 217}, groupTitles[homeGroup], strong);
            for (int k = 0; k < 29; k++) {
                auto pen = CreatePen(PS_SOLID, 1, RGB(52 + k * 3, 52 + k * 3, 52 + k * 3));
                auto old = SelectObject(dc, pen);
                for (int x = left; x < right; x += 2) {
                    double v = double(x - left) / std::max(1, right - left), t = k / 28.;
                    double wave = std::sin(v * 16 + t * 2.2) * std::exp(-std::pow((v - .36) * 3.1, 2)) * 34 +
                                  std::sin(v * 27 - t * 1.7) * 18 * std::sin(v * 3.14);
                    int y = int(cy + (t - .5) * 54 + wave);
                    if (x == left)
                        MoveToEx(dc, x, y, nullptr);
                    else
                        LineTo(dc, x, y);
                }
                SelectObject(dc, old);
                DeleteObject(pen);
            }
            if (!status.empty())
                text(dc, {x0, height - 25, width - x0, height - 2}, status, captionFont, DT_LEFT | DT_SINGLELINE | DT_END_ELLIPSIS);
        } else {
            auto &tool = lib.find(work.tool);
            fill(dc, {0, 55, width, 56}, RGB(48, 48, 48));
            fill(dc, {canvasLeft - 10, 64, canvasLeft - 9, height - 14}, RGB(48, 48, 48));
            if (styling()) {
                text(dc, {16, 153, canvasLeft - 18, 184}, L"风格强度 (%)", captionFont);
                text(dc, {16, 216, canvasLeft - 18, 244}, L"曝光补偿 (EV)", captionFont);
            } else if (selParam >= 0) {
                const auto &opt = tool.options.at(selParam);
                text(dc, {16, 204, canvasLeft - 18, 230}, work.tool == L"photo_auto" ? L"效果强度 (%)" : L"范围 " + numeric(opt.lo) + L" – " + numeric(opt.hi),
                     captionFont);
            }
            if (textRequired() || showNote) {
                const int y = styling() ? 291 : (selParam >= 0 ? 279 : 168);
                const wchar_t *label = work.tool == L"spatial_custom" ? L"卷积核（用空格分隔）" :
                                       work.tool == L"ext_watermark" ? L"水印署名" : L"备注";
                text(dc, {16, y, canvasLeft - 18, y + 23}, label, captionFont);
            }
            std::wstring hint = status;
            if (hint.empty()) {
                if (work.tool == L"scan") {
                    static constexpr const wchar_t *corners[] = {L"左上角", L"右上角", L"右下角", L"左下角"};
                    auto n = work.settings[work.tool].points.size() / 2;
                    if (n < 4)
                        hint = L"在原图点选" + std::wstring(corners[n]) + L"　" + std::to_wstring(n + 1) + L" / 4";
                } else if (work.tool == L"photo_crop" || work.tool == L"photo_sampling") {
                    auto n = work.settings[work.tool].points.size();
                    if (n < 4)
                        hint = n == 0 ? L"在原图点选两个对角" : L"点选另一个对角";
                } else if (work.tool == L"beads")
                    hint = L"在原图点选要换色的格子";
                else if (work.tool == L"photo_mask")
                    hint = L"在原图拖动以绘制蒙版";
                else if (work.tool == L"photo_frequency")
                    hint = L"在频谱的亮点上拖动画笔";
                else if (work.tool == L"course" || work.tool.rfind(L"lesson_", 0) == 0)
                    hint = last.note;
            }
            if (hint.empty())
                hint = last.readout;
            const int top = 89, cx = canvasLeft, mid = (width + cx) / 2;
            RECT hintBox{cx, 0, width - 16, 0};
            if (!hint.empty()) {
                SelectObject(dc, captionFont);
                DrawTextW(dc, hint.c_str(), -1, &hintBox, DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX);
            }
            const int bot = height - 12 - styleFooter() - (hint.empty() ? 0 : hintBox.bottom + 8);
            bool haveInput = original.w > 0 && work.tool != L"course" &&
                             (work.tool.rfind(L"lesson_", 0) != 0 || !work.inputs.empty());
            bool dual = haveInput && !(soloPreview && canSwitchView());
            RECT leftBox{cx, top, mid - 5, bot}, rightBox{dual ? mid + 5 : cx, top, width - 12, bot};
            originalRect = {};
            resultRect = {};
            if (dual) {
                std::wstring label = work.tool == L"photo_frequency" ? L"频谱" : L"原图";
                if (work.inputs.size() > 1)
                    label += L" · " + std::to_wstring(work.inputs.size()) + L" 张";
                text(dc, {cx, 60, mid - 8, top - 2}, label + L"　" + std::to_wstring(original.w) +
                      L" × " + std::to_wstring(original.h), captionFont);
                fill(dc, leftBox, RGB(14, 14, 14));
                originalRect = original.draw(dc, leftBox);
                auto &pts = work.settings[work.tool].points;
                for (size_t n = 0; n + 1 < pts.size(); n += 2) {
                    if (pts[n] < 0 || pts[n + 1] < 0)
                        continue;
                    int px = int(originalRect.left + pts[n] * (originalRect.right - originalRect.left - 1)),
                        py = int(originalRect.top + pts[n + 1] * (originalRect.bottom - originalRect.top - 1));
                    fill(dc, {px - 4, py - 4, px + 5, py + 5}, RGB(0, 0, 0));
                    fill(dc, {px - 3, py - 3, px + 4, py + 4}, RGB(255, 255, 255));
                }
            }
            std::wstring output = L"预览";
            if (processed.w)
                output += L"　" + std::to_wstring(processed.w) + L" × " + std::to_wstring(processed.h);
            text(dc, {rightBox.left, 60, rightBox.right, top - 2}, output, captionFont);
            fill(dc, rightBox, RGB(14, 14, 14));
            if (processed.w)
                resultRect = processed.draw(dc, rightBox);
            else if (status.empty() && hint.empty())
                text(dc, rightBox, L"点「更新预览」或按 F5", captionFont,
                     DT_CENTER | DT_SINGLELINE | DT_VCENTER);
            if (!hint.empty())
                text(dc, {cx, bot + 8, width - 16, height - 8 - styleFooter()}, hint, captionFont, DT_LEFT | DT_WORDBREAK);
            if (styling())
                text(dc, {cx, height - styleFooter(), width - 159, height - styleFooter() + 26},
                     L"风格预览  ·  " + looks::names().at(selectedLook()) + L"　　" +
                     std::to_wstring(stylePage + 1) + L" / " + std::to_wstring(stylePages()), captionFont);
        }
    }
    void ownerDraw(DRAWITEMSTRUCT &d) {
        CanvasScale units(d.hDC, scale);
        RECT r{logical(d.rcItem.left), logical(d.rcItem.top), logical(d.rcItem.right), logical(d.rcItem.bottom)};
        if (d.CtlType == ODT_COMBOBOX) {
            fill(d.hDC, r, d.itemState & ODS_SELECTED ? RGB(39, 39, 39) : 0);
            if (d.itemID != (UINT)-1) {
                int n = (int)SendMessage(d.hwndItem, CB_GETLBTEXTLEN, d.itemID, 0);
                if (n >= 0) {
                    std::wstring s(n + 1, L'\0');
                    SendMessage(d.hwndItem, CB_GETLBTEXT, d.itemID, (LPARAM)s.data());
                    s.resize(n);
                    r.left += 7;
                    text(d.hDC, r, s, captionFont, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
                }
            }
            return;
        }
        bool disabled = (d.itemState & ODS_DISABLED) != 0;
        if (d.CtlID >= STYLE_CARD && d.CtlID < STYLE_CARD + swatches.size()) {
            int index = d.CtlID - STYLE_CARD;
            bool selected = styling() && selectedLook() == index;
            fill(d.hDC, r, selected ? RGB(166, 116, 218) : RGB(41, 37, 49));
            RECT pic{r.left + 2, r.top + 2, r.right - 2, r.bottom - 21};
            fill(d.hDC, pic, RGB(16, 16, 16));
            swatches[index].draw(d.hDC, pic);
            RECT label{r.left + 2, pic.bottom, r.right - 2, r.bottom - 2};
            fill(d.hDC, label, selected ? RGB(77, 42, 113) : RGB(35, 33, 39));
            text(d.hDC, label, looks::names()[index], captionFont, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
            if (d.itemState & ODS_FOCUS) DrawFocusRect(d.hDC, &r);
            return;
        }
        bool card = d.CtlID >= TASK_BUTTON && d.CtlID < TASK_BUTTON + std::size(routes);
        COLORREF back =
            disabled ? RGB(35, 33, 38) : ((d.itemState & ODS_SELECTED) ? RGB(82, 46, 125) : RGB(64, 35, 99));
        if (d.CtlID == HOME_GROUP + homeGroup)
            back = RGB(83, 46, 127);
        const bool category = d.CtlID >= HOME_GROUP && d.CtlID < HOME_GROUP + 4;
        const bool primary = (home && d.CtlID == OPEN) || (!home && d.CtlID == KEEP);
        if (!(d.itemState & ODS_SELECTED) && !disabled) {
            if (primary || (category && d.CtlID == HOME_GROUP + homeGroup)) back = RGB(80,44,122);
            else if (category || card) back = RGB(18,18,18);
            else back = RGB(45,28,62);
        }
        fill(d.hDC, r, back);
        if (card) {
            auto &g = routes[d.CtlID - TASK_BUTTON];
            RECT title = r;
            title.left += 18;
            title.right -= 52;
            text(d.hDC, title, g.name, strong);
            RECT go{r.right - 40, r.top + 8, r.right - 4, r.bottom - 8};
            text(d.hDC, go, L"\uE76C", icons, DT_CENTER | DT_SINGLELINE | DT_VCENTER);
        } else if (category) {
            if (d.CtlID == HOME_GROUP + homeGroup) fill(d.hDC, {2, r.bottom/2-8, 4, r.bottom/2+8}, RGB(255,255,255));
            RECT title = r; title.left += 16;
            text(d.hDC, title, getText(d.hwndItem), captionFont);
        } else if (const auto *icon = toolbarIcon(d.CtlID); icon && !(home && (d.CtlID == OPEN || d.CtlID == PASTE_PHOTO))) {
            text(d.hDC, r, icon, icons, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
        } else
            text(d.hDC, r, getText(d.hwndItem), captionFont, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
        if (d.itemState & ODS_FOCUS) {
            InflateRect(&r, -3, -3);
            DrawFocusRect(d.hDC, &r);
        }
    }
    void scroll() {
        if (selParam < 0)
            return;
        auto &o = lib.find(work.tool).options[selParam];
        auto pos = SendMessage(controls[TRACK], TBM_GETPOS, 0, 0);
        double v = o.lo + (o.hi - o.lo) * pos / 1000.;
        if (o.hi - o.lo >= 2 && std::floor(o.initial) == o.initial && std::floor(o.lo) == o.lo &&
            std::floor(o.hi) == o.hi)
            v = std::round(v);
        work.settings[work.tool].values[o.id] = v;
        syncParam();
        stale();
    }
};
LRESULT CALLBACK chatButtonProc(HWND h, UINT msg, WPARAM wp, LPARAM lp, UINT_PTR id, DWORD_PTR) {
    if (msg == WM_MOUSEMOVE && !GetPropW(h, L"FilterLabChatHover")) {
        TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE, h};
        if (TrackMouseEvent(&track)) SetPropW(h, L"FilterLabChatHover", (HANDLE)1);
        InvalidateRect(h, nullptr, FALSE);
    } else if (msg == WM_MOUSELEAVE || msg == WM_NCDESTROY) {
        RemovePropW(h, L"FilterLabChatHover");
        if (msg == WM_NCDESTROY) RemoveWindowSubclass(h, chatButtonProc, id);
        else InvalidateRect(h, nullptr, FALSE);
    }
    return DefSubclassProc(h, msg, wp, lp);
}
INT_PTR CALLBACK photoChatProc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    auto *s = reinterpret_cast<Studio *>(GetWindowLongPtrW(h, DWLP_USER));
    if (msg == WM_INITDIALOG) {
        s = reinterpret_cast<Studio *>(lp);
        SetWindowLongPtrW(h, DWLP_USER, lp);
        s->chatWindow = h;
        BOOL dark = TRUE;
        DwmSetWindowAttribute(h, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark, sizeof(dark));
        RECT owner{}, dialog{};
        GetWindowRect(s->hwnd, &owner); GetWindowRect(h, &dialog);
        MONITORINFO monitor{sizeof(monitor)};
        if (GetMonitorInfoW(MonitorFromWindow(s->hwnd, MONITOR_DEFAULTTONEAREST), &monitor)) {
            const auto &area = monitor.rcWork;
            const LONG dx = dialog.right - dialog.left, dy = dialog.bottom - dialog.top;
            const LONG x = std::clamp(owner.right - dx, area.left, std::max(area.left, area.right - dx));
            const LONG y = std::clamp(owner.top, area.top, std::max(area.top, area.bottom - dy));
            SetWindowPos(h, nullptr, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
        for (int id : {IDOK, IDC_CHAT_STOP, IDC_CHAT_PREVIEW, IDC_CHAT_CLEAR, IDC_CHAT_INSTALL,
                       IDC_CHAT_COMPOSITION, IDC_CHAT_TEXTURE, IDC_CHAT_STRIPES})
            SetWindowSubclass(GetDlgItem(h, id), chatButtonProc, 1, 0);
        for (int id : {IDC_CHAT_LOG, IDC_CHAT_PROMPT}) {
            auto edit = GetDlgItem(h, id);
            SetWindowLongPtrW(edit, GWL_EXSTYLE, GetWindowLongPtrW(edit, GWL_EXSTYLE) & ~WS_EX_CLIENTEDGE);
            SetWindowPos(edit, nullptr, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_FRAMECHANGED);
            SendMessageW(edit, EM_SETMARGINS, EC_LEFTMARGIN | EC_RIGHTMARGIN, MAKELPARAM(8, 8));
        }
        SendDlgItemMessageW(h, IDC_CHAT_PROMPT, EM_SETLIMITTEXT, photochat::maxPrompt, 0);
        s->drawChatLog();
        SetFocus(GetDlgItem(h, IDC_CHAT_PROMPT));
        return FALSE;
    }
    if (!s) return FALSE;
    try {
        if (msg == WM_CTLCOLORDLG) return reinterpret_cast<INT_PTR>(s->black);
        if (msg == WM_CTLCOLOREDIT || msg == WM_CTLCOLORSTATIC) {
            auto dc = reinterpret_cast<HDC>(wp);
            int id = GetDlgCtrlID(reinterpret_cast<HWND>(lp));
            COLORREF bg = (id == IDC_CHAT_LOG || id == IDC_CHAT_PROMPT) ? RGB(19,19,19) : RGB(0,0,0);
            SetBkColor(dc, bg); SetTextColor(dc, RGB(255,255,255)); SetDCBrushColor(dc, bg);
            return reinterpret_cast<INT_PTR>(GetStockObject(DC_BRUSH));
        }
        if (msg == WM_DRAWITEM) {
            auto &item = *reinterpret_cast<DRAWITEMSTRUCT *>(lp);
            RECT r = item.rcItem;
            if (item.CtlID == IDC_CHAT_THUMB) {
                fill(item.hDC, r, RGB(16,16,16));
                if (s->chatHasPreview()) s->processed.draw(item.hDC, r);
                return TRUE;
            }
            if (item.CtlType != ODT_BUTTON) return FALSE;
            bool primary = item.CtlID == IDOK || item.CtlID == IDC_CHAT_PREVIEW;
            COLORREF bg = primary ? RGB(83,46,127) : RGB(64,35,99);
            if (GetPropW(item.hwndItem, L"FilterLabChatHover")) bg = RGB(93,57,137);
            if (item.itemState & ODS_SELECTED) bg = RGB(49,26,77);
            if (item.itemState & ODS_DISABLED) bg = RGB(36,34,38);
            fill(item.hDC, r, bg);
            if (item.itemState & ODS_SELECTED) OffsetRect(&r, 0, 1);
            auto face = reinterpret_cast<HFONT>(SendMessageW(h, WM_GETFONT, 0, 0));
            text(item.hDC, r, getText(item.hwndItem), face, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
            if (item.itemState & ODS_FOCUS) { InflateRect(&r,-3,-3); DrawFocusRect(item.hDC,&r); }
            return TRUE;
        }
        if (msg == WM_COMMAND && HIWORD(wp) == BN_CLICKED) {
            switch (LOWORD(wp)) {
            case IDC_CHAT_CLEAR:
                s->resetChat();
                SetFocus(GetDlgItem(h, IDC_CHAT_PROMPT));
                return TRUE;
            case IDC_CHAT_COMPOSITION:
            case IDC_CHAT_TEXTURE:
            case IDC_CHAT_STRIPES: {
                if (s->chatTask || !s->chatHasPreview()) return TRUE;
                auto field = GetDlgItem(h, IDC_CHAT_PROMPT);
                auto draft = getText(field);
                auto question = chatExamples[LOWORD(wp) - IDC_CHAT_COMPOSITION];
                if (std::find(std::begin(chatExamples), std::end(chatExamples), draft) != std::end(chatExamples))
                    draft.clear();
                if (!draft.empty()) draft += L"\r\n";
                draft += question;
                if (draft.size() <= photochat::maxPrompt) SetWindowTextW(field, draft.c_str());
                SetFocus(field);
                SendMessageW(field, EM_SETSEL, -1, -1);
                return TRUE;
            }
            case IDOK:
                s->sendChat();
                return TRUE;
            case IDC_CHAT_PREVIEW:
                s->previewChat();
                return TRUE;
            case IDC_CHAT_STOP:
                s->stopChat();
                s->chatPrompt.clear();
                s->chatNotice = L"已停止。可继续编辑问题。";
                s->drawChatLog();
                return TRUE;
            case IDC_CHAT_INSTALL: {
                const auto path = exeFolder() / L"assets/chat/安装本地看图模型.cmd";
                if (!fs::is_regular_file(path) ||
                    (INT_PTR)ShellExecuteW(h, L"open", path.c_str(), nullptr, path.parent_path().c_str(), SW_SHOWNORMAL) <= 32)
                    throw std::runtime_error("无法打开模型安装程序。请查看 assets/chat 目录。");
                s->chatNotice = L"请在安装窗口完成安装，随后返回这里发送问题。";
                s->updateChatControls();
                return TRUE;
            }
            case IDCANCEL:
                SendMessageW(h, WM_CLOSE, 0, 0);
                return TRUE;
            }
        } else if (msg == WM_CLOSE) {
            if (s->chatTask) {
                s->stopChat();
                s->chatPrompt.clear();
                s->chatNotice = L"已停止。可继续编辑问题。";
                s->drawChatLog();
            }
            ShowWindow(h, SW_HIDE);
            return TRUE;
        } else if (msg == WM_NCDESTROY) {
            s->chatWindow = nullptr;
        }
    } catch (const std::exception &e) {
        s->chatError = wide(e.what());
        s->drawChatLog();
    }
    return FALSE;
}
LRESULT CALLBACK proc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    auto *s = (Studio *)GetWindowLongPtr(h, GWLP_USERDATA);
    if (msg == WM_NCCREATE) {
        s = (Studio *)((CREATESTRUCT *)lp)->lpCreateParams;
        s->hwnd = h;
        SetWindowLongPtr(h, GWLP_USERDATA, (LONG_PTR)s);
    }
    if (!s)
        return DefWindowProc(h, msg, wp, lp);
    try {
        switch (msg) {
        case WM_CREATE:
            s->create();
            DragAcceptFiles(h, TRUE);
            return 0;
        case WM_DROPFILES: {
            auto drop = (HDROP)wp;
            std::vector<fs::path> paths;
            auto n = DragQueryFile(drop, 0xFFFFFFFF, nullptr, 0);
            for (UINT i = 0; i < n; i++) {
                std::wstring p(32768, 0);
                p.resize(DragQueryFile(drop, i, p.data(), 32768));
                paths.emplace_back(p);
            }
            DragFinish(drop);
            s->showInputFiles(paths, false);
            return 0;
        }
        case WM_GETMINMAXINFO: {
            auto m = (MINMAXINFO *)lp;
            m->ptMinTrackSize = {940, 665};
            return 0;
        }
        case WM_SIZE:
            s->resize(LOWORD(lp), HIWORD(lp));
            return 0;
        case WM_DPICHANGED: {
            auto r = reinterpret_cast<const RECT *>(lp);
            SetWindowPos(h, nullptr, r->left, r->top, r->right-r->left, r->bottom-r->top,
                         SWP_NOACTIVATE | SWP_NOZORDER);
            RECT client{};
            GetClientRect(h, &client);
            s->resize(client.right, client.bottom);
            return 0;
        }
        case WM_ERASEBKGND:
            return 1;
        case WM_PRINTCLIENT:
            s->draw((HDC)wp);
            return 0;
        case WM_PAINT: {
            PAINTSTRUCT ps{};
            auto dc = BeginPaint(h, &ps);
            s->draw(dc);
            EndPaint(h, &ps);
            return 0;
        }
        case WM_DRAWITEM:
            s->ownerDraw(*(DRAWITEMSTRUCT *)lp);
            return TRUE;
        case WM_MEASUREITEM:
            ((MEASUREITEMSTRUCT *)lp)->itemHeight = s->pixels(25);
            return TRUE;
        case WM_CTLCOLORSTATIC:
        case WM_CTLCOLOREDIT:
        case WM_CTLCOLORLISTBOX:
        case WM_CTLCOLORBTN: {
            auto dc = (HDC)wp;
            SetBkColor(dc, 0);
            SetTextColor(dc, 0xffffff);
            return (LRESULT)s->black;
        }
        case WM_COMMAND:
            s->command(LOWORD(wp), HIWORD(wp));
            return 0;
        case WM_HSCROLL:
            if ((HWND)lp == s->controls[TRACK]) {
                s->scroll();
                if (LOWORD(wp) == TB_ENDTRACK)
                    s->run();
            } else if ((HWND)lp == s->controls[EV_TRACK] && s->styling()) {
                auto pos = SendMessage(s->controls[EV_TRACK], TBM_GETPOS, 0, 0);
                s->work.settings[s->work.tool].values[L"ev"] = (double(pos) - 100) / 100;
                s->syncStyleEv();
                s->stale();
                if (LOWORD(wp) == TB_ENDTRACK) s->run();
            }
            return 0;
        case WM_LBUTTONDOWN:
            s->pointsAt(s->logical(GET_X_LPARAM(lp)), s->logical(GET_Y_LPARAM(lp)), true);
            return 0;
        case WM_MOUSEMOVE:
            if (s->painting && (wp & MK_LBUTTON))
                s->pointsAt(s->logical(GET_X_LPARAM(lp)), s->logical(GET_Y_LPARAM(lp)), false);
            return 0;
        case WM_LBUTTONUP:
            if (s->painting) {
                s->painting = false;
                ReleaseCapture();
                s->run();
            }
            return 0;
        case FINISHED:
            s->finish(std::unique_ptr<Job>((Job *)lp));
            return 0;
        case WM_CLOSE:
            s->stopChat();
            if (s->subjectTask) s->subjectTask->stop();
            if (s->busy) {
                s->closing = true;
                EnableWindow(h, FALSE);
                s->issue(L"正在完成处理");
            } else
                DestroyWindow(h);
            return 0;
        case WM_DESTROY:
            PostQuitMessage(0);
            return 0;
        case WM_TIMER:
            if (wp == subjectTimer) {
                s->updateSubject();
                return 0;
            }
            if (wp == chatTimer) {
                s->updateChatClock();
                s->finishChat();
                return 0;
            }
            if (wp == noticeTimer) {
                s->issue(L"");
                return 0;
            }
            if (wp == 81 && !s->smokeDir.empty()) {
                if (s->busy || s->subjectTask)
                    return 0;
                try {
                    auto require = [](bool b, const char *m) {
                        if (!b)
                            throw std::runtime_error(m);
                    };
                    auto capture = [&](const wchar_t *name) {
                        RedrawWindow(h, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN | RDW_UPDATENOW);
                        auto image = screenshot(h);
                        savePng(image, s->smokeDir / name);
                        if (std::count_if(image.rgb.begin(), image.rgb.end(), [](auto v) { return v > 50; }) <= 5000)
                            throw std::runtime_error("Blank screenshot: " + utf8(name));
                    };
                    if (s->sequence == 0) {
                        capture(L"home.png");
                        s->showInputFiles({exeFolder() / L"assets/ridge-original.png"}, false);
                        s->command(HOME, 0);
                        s->command(HOME_GROUP + 1, 0);
                        s->command(TASK_BUTTON + 5, 0);
                    } else if (s->sequence == 1) {
                        require(!s->dirty && s->work.tool == L"ext_dehaze" && s->last.image.w,
                                "Homepage route failed");
                        auto menu = s->moreMenu();
                        bool hasDraft = GetMenuState(menu, SAVE_DRAFT, MF_BYCOMMAND) != UINT(-1);
                        bool hasDetails = GetMenuState(menu, RESULT_INFO, MF_BYCOMMAND) == MF_ENABLED;
                        DestroyMenu(menu);
                        require(hasDraft && hasDetails, "Missing draft or result details in More menu");
                        TOOLINFOW tip{TTTOOLINFOW_V2_SIZE};
                        tip.hwnd = h;
                        tip.uId = (UINT_PTR)s->controls[SAVE];
                        tip.uFlags = TTF_IDISHWND;
                        wchar_t tipLabel[256]{};
                        tip.lpszText = tipLabel;
                        require(SendMessageW(s->tips, TTM_GETTOOLINFOW, 0, (LPARAM)&tip) &&
                                    std::wstring(tipLabel) == L"另存当前图…", "Missing save tooltip");
                        require(getText(s->controls[SAVE]) == L"另存当前图…", "Unnamed save icon");
                        require(!IsWindowVisible(s->controls[FREE]), "Unused notes visible");
                        s->command(TOGGLE_NOTE, 0);
                        require(IsWindowVisible(s->controls[FREE]), "Notes no longer reachable");
                        s->command(TOGGLE_NOTE, 0);
                        capture(L"dehaze.png");
                        SetWindowTextW(s->controls[VAL], L"0.55");
                        s->command(APPLY, 0);
                    } else if (s->sequence == 2) {
                        require(!s->dirty && s->work.settings[s->work.tool].values.at(L"strength") == .55,
                                "Parameter edit failed");
                        s->command(KEEP, 0);
                        require(!s->work.undo.empty(), "Apply produced no undo");
                        s->command(UNDO, 0);
                    } else if (s->sequence == 3) {
                        require(!s->dirty && !s->work.redo.empty(), "Undo failed");
                        s->command(HOME, 0);
                        s->command(HOME_GROUP + 3, 0);
                        s->command(TASK_BUTTON + 19, 0);
                    } else if (s->sequence == 4) {
                        require(!s->dirty && s->work.tool == L"course", "Course route failed");
                        capture(L"course.png");
                        auto p = s->saveDraft();
                        auto draft = draft::load(p);
                        require(draft.sessions.count(L"ext_dehaze") > 0, "Inactive workspace lost from draft");
                        s->openDraft(p);
                    } else if (s->sequence == 5) {
                        require(s->work.tool == L"course" && !s->dirty, "Draft failed to re-open");
                        s->selectTool(L"ext_dehaze", true);
                    } else if (s->sequence == 6) {
                        require(!s->dirty && !s->work.inputs.empty() &&
                                    s->work.settings.at(L"ext_dehaze").values.at(L"strength") == .55 &&
                                    !s->work.redo.empty(),
                                "Inactive workspace failed to restore");
                        s->selectTool(L"photo_crop", true);
                    } else if (s->sequence == 7 || s->sequence == 9) {
                        UpdateWindow(h);
                        const RECT image = s->originalRect;
                        require(image.right > image.left && image.bottom > image.top, "Empty crop preview");
                        for (int quarter : {1, 3}) {
                            const int x = image.left + MulDiv(image.right - image.left - 1, quarter, 4);
                            const int y = image.top + MulDiv(image.bottom - image.top - 1, quarter, 4);
                            const LPARAM mouse = MAKELPARAM(s->pixels(x), s->pixels(y));
                            SendMessageW(h, WM_LBUTTONDOWN, MK_LBUTTON, mouse);
                            SendMessageW(h, WM_LBUTTONUP, 0, mouse);
                        }
                    } else if (s->sequence == 8 || s->sequence == 10) {
                        const auto &src = s->work.inputs.front();
                        require(!s->dirty && s->work.settings.at(L"photo_crop").points.size() == 4 &&
                                    std::abs(double(s->last.image.w) / src.w - .5) < .02 &&
                                    std::abs(double(s->last.image.h) / src.h - .5) < .02,
                                "Mouse selection did not crop the displayed center half");
                        if (s->sequence == 8) {
                            SetWindowPos(h, nullptr, 0, 0, 960, 700, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
                            ++s->sequence;
                            return 0;
                        }
                        capture(L"crop-small.png");
                        s->command(HOME, 0);
                        s->showInputFiles({exeFolder() / L"assets/scan-demo.jpg"}, false);
                    } else if (s->sequence == 11) {
                        require(s->work.tool == L"photo_auto" && !s->dirty && IsWindowVisible(s->controls[AUTO_GOAL]),
                                "Opening a photo did not offer automatic adjustment");
                        SendMessage(s->controls[AUTO_GOAL], CB_SETCURSEL, 2, 0);
                        s->command(AUTO_GOAL, CBN_SELCHANGE);
                    } else if (s->sequence == 12) {
                        require(!s->dirty && s->work.settings.at(L"photo_auto").values.at(L"goal") == 2 &&
                                    s->last.image.rgb != s->work.inputs.front().rgb,
                                "Paper goal did not preview a change");
                        capture(L"automatic-paper.png");
                        auto before = s->work.inputs.front().rgb;
                        auto preview = s->last.image.rgb;
                        s->command(KEEP, 0);
                        require(s->work.inputs.front().rgb == preview, "Applying automatic preview failed");
                        s->command(UNDO, 0);
                        require(s->work.inputs.front().rgb == before, "Undo after auto adjustment failed");
                    } else if (s->sequence == 13) {
                        require(s->last.image.rgb == s->work.inputs.front().rgb, "Undo redisplayed the previous repair");
                        s->openDraft(s->saveDraft());
                    } else if (s->sequence == 14) {
                        require(!s->dirty && SendMessage(s->controls[AUTO_GOAL], CB_GETCURSEL, 0, 0) == 2,
                                "Automatic goal did not restore from draft");
                        const auto coffee = exeFolder() / L"../../tests/scene/coffee.jpg";
                        if (fs::is_regular_file(coffee)) s->showInputFiles({coffee}, false);
                        s->command(STYLES, 0);
                    } else if (s->sequence == 15) {
                        require(s->styling() && !s->dirty && s->swatches.size() == looks::names().size() &&
                                std::all_of(s->swatches.begin(), s->swatches.end(), [](auto &b){ return b.w > 0; }),
                                "Missing actual photo style thumbnails");
                        require(s->advice && !s->advice->subject.empty() && s->selectedLook() == 0 &&
                                s->work.settings[s->work.tool].values.at(L"strength") == 80 &&
                                s->work.settings[s->work.tool].values.at(L"ev") == 0 &&
                                s->last.image.rgb == s->work.inputs.front().rgb,
                                "Opening Styles must display advice and preserve existing controls");
                        s->command(STYLE_CARD + 8, 0);
                    } else if (s->sequence == 16) {
                        require(!s->dirty && s->selectedLook() == 8 && s->last.image.rgb != s->work.inputs[0].rgb,
                                "Thumbnail click did not render the selected look");
                        s->command(RECOMMEND, 0);
                    } else if (s->sequence == 17) {
                        require(!s->dirty && s->advice && !s->advice->subject.empty() &&
                                s->selectedLook() == s->advice->preset &&
                                s->work.settings[s->work.tool].values.at(L"strength") == s->advice->strength,
                                "Recommendation did not set editable parameters");
                        capture(L"styles.png");
                        s->showInputFiles({exeFolder() / L"assets/ridge-original.png"}, true);
                    } else if (s->sequence == 18) {
                        SetWindowTextW(s->controls[VAL], numeric(s->advice->strength + 13).c_str());
                        SetWindowTextW(s->controls[EV_EDIT], numeric(s->advice->ev - .09).c_str());
                        s->command(STYLE_CARD + 8, 0);
                    } else if (s->sequence == 19) {
                        require(!s->dirty && s->work.settings[s->work.tool].values.at(L"strength") == s->advice->strength + 13 &&
                                std::abs(s->work.settings[s->work.tool].values.at(L"ev") - (s->advice->ev - .09)) < 1e-7,
                                "Manual edits were lost when selecting a thumbnail");
                        s->command(NEXT_STYLE, 0);
                    } else if (s->sequence == 20) {
                        auto &v = s->work.settings[s->work.tool].values;
                        require(!s->dirty && s->advice && v.at(L"strength") == std::clamp(s->advice->strength + 13., 0., 100.) &&
                                std::abs(v.at(L"ev") - std::clamp(s->advice->ev - .09, -1., 1.)) < 1e-7 &&
                                s->selectedLook() == 8, "Next photo lost strength/exposure offsets or preset");
                        SetWindowTextW(s->controls[VAL], L"91");
                        SetWindowTextW(s->controls[EV_EDIT], L"0.75");
                        // A fresh photo has an independent meter. Opening it must leave both edits intact.
                        Image flat{16, 16, std::vector<BYTE>(16 * 16 * 3, 127)};
                        Image dark = flat;
                        for (size_t i = 0; i < dark.rgb.size(); ++i) dark.rgb[i] = BYTE(15 + (i / 3) % 15);
                        s->showInputs({flat, dark}, false);
                    } else if (s->sequence == 21) {
                        const auto &v = s->work.settings[s->work.tool].values;
                        require(!s->dirty && s->advice && s->advice->strength == 0 && s->advice->ev == 0 &&
                                s->selectedLook() == 8 && v.at(L"strength") == 91 && v.at(L"ev") == .75,
                                "Automatically refreshing the suggestion overwrote edits or retained stale advice");
                        s->command(NEXT_STYLE, 0);
                    } else {
                        const auto &v = s->work.settings[s->work.tool].values;
                        require(!s->dirty && s->advice && s->advice->strength + 91 > 100 && s->advice->ev + .75 > 1 &&
                                v.at(L"strength") == 100 && v.at(L"ev") == 1 && s->selectedLook() == 8,
                                "Adaptive parameters were not clamped at the ends of the controls");
                        std::ofstream(s->smokeDir / L"ui.txt")
                            << "PASS\nHome routes; editable strength; apply; undo; course; draft restore incl. "
                               "inactive workspace and redo; mouse crop at default and compact sizes; auto goal, "
                               "preview, apply, undo and restore; real style thumbnails, local recommendation, "
                               "automatic suggestions, preserved edits, relative strength/exposure on the next photo and clamping.\n";
                        KillTimer(h, 81);
                        PostMessage(h, WM_CLOSE, 0, 0);
                    }
                    s->sequence++;
                } catch (const std::exception &e) {
                    std::ofstream(s->smokeDir / L"ui.txt") << "FAIL " << e.what() << '\n';
                    KillTimer(h, 81);
                    PostMessage(h, WM_CLOSE, 0, 0);
                }
                return 0;
            }
        }
    } catch (const std::exception &e) {
        s->issue(wide(e.what()));
    }
    return DefWindowProc(h, msg, wp, lp);
}
} // namespace ui
int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, LPWSTR, int show) {
    using namespace ui;
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    int argc = 0;
    auto argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    int result = 1;
    try {
        if (argc >= 3 && std::wstring(argv[1]) == L"--verify") {
            result = verifyNative(argv[2]);
        } else {
            SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
            INITCOMMONCONTROLSEX cc{sizeof(cc), ICC_BAR_CLASSES | ICC_STANDARD_CLASSES};
            InitCommonControlsEx(&cc);
            Studio s;
            s.instance = instance;
            WNDCLASSW wc{};
            wc.lpfnWndProc = proc;
            wc.hInstance = instance;
            wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
            wc.hIcon = LoadIconW(instance, MAKEINTRESOURCEW(1));
            wc.lpszClassName = L"FilterLab40Studio";
            wc.hbrBackground = s.black;
            RegisterClassW(&wc);
            MONITORINFO monitor{sizeof(monitor)};
            GetMonitorInfoW(MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY), &monitor);
            const int preferred = displayScale(GetDpiForSystem());
            int w = std::min<int>(MulDiv(1330, preferred, 100), monitor.rcWork.right-monitor.rcWork.left-24),
                h = std::min<int>(MulDiv(850, preferred, 100), monitor.rcWork.bottom-monitor.rcWork.top-24);
            auto window = CreateWindowExW(0, wc.lpszClassName, L"图像工作室",
                                          WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
                                          (monitor.rcWork.left + monitor.rcWork.right - w) / 2,
                                          (monitor.rcWork.top + monitor.rcWork.bottom - h) / 2,
                                          w, h, nullptr, nullptr, instance, &s);
            if (!window)
                throw std::runtime_error("创建窗口失败");
            BOOL dark = TRUE;
            DwmSetWindowAttribute(window, 20, &dark, sizeof dark);
            ShowWindow(window, show);
            UpdateWindow(window);
            if (argc >= 3 && std::wstring(argv[1]) == L"--smoke-ui") {
                s.smokeDir = argv[2];
                fs::create_directories(s.smokeDir);
                s.draftDir = s.smokeDir / L"drafts";
                ShowWindow(window, SW_SHOWNOACTIVATE);
                RedrawWindow(window, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN | RDW_UPDATENOW);
                SetTimer(window, 81, 450, nullptr);
            } else if (argc > 1) {
                fs::path p = argv[1];
                if (p.extension() == L".fl40")
                    s.openDraft(p);
                else
                    s.showInputFiles({p}, false);
            }
            ACCEL keys[] = {{FVIRTKEY | FCONTROL, 'S', SAVE_DRAFT},
                            {FVIRTKEY | FCONTROL, 'O', OPEN},
                            {FVIRTKEY | FCONTROL, 'V', PASTE_PHOTO},
                            {FVIRTKEY | FCONTROL, 'C', COPY_PHOTO},
                            {FVIRTKEY | FCONTROL, 'Z', UNDO},
                            {FVIRTKEY | FCONTROL, 'Y', REDO},
                            {FVIRTKEY, VK_F5, APPLY}};
            auto accel = CreateAcceleratorTableW(keys, (int)std::size(keys));
            MSG msg;
            while (GetMessage(&msg, nullptr, 0, 0) > 0) {
                if (s.chatWindow && (msg.hwnd == s.chatWindow || IsChild(s.chatWindow, msg.hwnd))) {
                    if (msg.message == WM_KEYDOWN && msg.wParam == VK_RETURN && (GetKeyState(VK_CONTROL) & 0x8000))
                        SendMessageW(s.chatWindow, WM_COMMAND, IDOK, 0);
                    else if (!IsDialogMessageW(s.chatWindow, &msg)) {
                        TranslateMessage(&msg);
                        DispatchMessageW(&msg);
                    }
                    continue;
                }
                auto focus = GetFocus();
                const bool editClipboard = msg.message == WM_KEYDOWN && (msg.wParam == 'V' || msg.wParam == 'C') &&
                    (GetKeyState(VK_CONTROL) & 0x8000) && (focus == s.controls[VAL] || focus == s.controls[EV_EDIT] || focus == s.controls[FREE]);
                if ((editClipboard || !TranslateAccelerator(window, accel, &msg)) && !IsDialogMessage(window, &msg)) {
                    TranslateMessage(&msg);
                    DispatchMessage(&msg);
                }
            }
            DestroyAcceleratorTable(accel);
            result = 0;
        }
    } catch (const std::exception &e) {
        if (argc < 3)
            MessageBoxW(nullptr, wide(e.what()).c_str(), L"FilterLab", MB_ICONERROR);
    }
    if (argv)
        LocalFree(argv);
    CoUninitialize();
    return result;
}
