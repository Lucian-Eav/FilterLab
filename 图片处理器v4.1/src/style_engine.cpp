#include "style_engine.hpp"
#include "scene_model.hpp"
#include "editor_pixels.hpp"
#include <fstream>
#include <sstream>

namespace fl::looks {
namespace {
enum class Mode { tone, mono, duo, poster, sketch };
struct Preset {
    std::wstring name;
    Mode mode;
    double contrast, saturation, black, white, gamma, shadowWarm, highWarm, grain;
};
const std::vector<Preset>& catalog() {
    static const auto presets=[] {
        std::ifstream input(exeFolder()/L"assets/looks/presets.tsv",std::ios::binary);
        std::vector<Preset> rows;
        std::string line;
        std::getline(input,line);
        while(std::getline(input,line)) {
            std::istringstream row(line);
            std::string id, label, mode;
            Preset entry{};
            if(!(row>>id>>label>>mode>>entry.contrast>>entry.saturation>>entry.black>>entry.white
                    >>entry.gamma>>entry.shadowWarm>>entry.highWarm>>entry.grain))
                throw std::runtime_error(u8"风格参数文件有误。");
            entry.name=wide(label);
            if(mode=="mono") entry.mode=Mode::mono;
            else if(mode=="duo") entry.mode=Mode::duo;
            else if(mode=="poster") entry.mode=Mode::poster;
            else if(mode=="sketch") entry.mode=Mode::sketch;
            else if(mode!="tone") throw std::runtime_error(u8"未知滤镜类型。");
            rows.push_back(std::move(entry));
        }
        if(rows.size()<8) throw std::runtime_error(u8"缺少基础风格参数，请保留程序旁的 assets/looks 文件夹。");
        return rows;
    }();
    return presets;
}
double decode(double s) { return s<=.04045 ? s/12.92 : std::pow((s+.055)/1.055,2.4); }
double encode(double s) { return s<=.0031308 ? 12.92*s : 1.055*std::pow(s,1/2.4)-.055; }
double noise(int x,int y) {
    uint32_t n=73856093u*(uint32_t(x)%4096)+19349663u*(uint32_t(y)%4096)+0x9e3779b9u;
    n^=n<<13; n^=n>>17; n^=n<<5;
    return double(n&255)/255-.5;
}
void validateImage(const Image& im) {
    if(im.w<=0 || im.h<=0 || uint64_t(im.w)*im.h*3!=im.rgb.size()) throw std::invalid_argument(u8"照片尺寸无效。");
}
}

const std::vector<std::wstring>& names() {
    static const auto labels=[] {
        std::vector<std::wstring> result;
        for(const auto& preset:catalog()) result.push_back(preset.name);
        return result;
    }();
    return labels;
}

Advice recommend(const Image& image) {
    validateImage(image);
    std::array<int,256> bins{};
    const int stride=std::max(1,int(std::ceil(std::sqrt(edit::area(image)/40000.))));
    int count=0;
    double chroma=0;
    for(int y=0;y<image.h;y+=stride) for(int x=0;x<image.w;x+=stride) {
        auto pixel=edit::read(image,edit::index(x,y,image.w));
        ++bins[edit::byte(edit::luma(pixel))];
        auto extrema=std::minmax_element(pixel.begin(),pixel.end());
        chroma+=*extrema.second-*extrema.first; ++count;
    }
    auto percentile=[&](double fraction) {
        int rank=int(fraction*(count-1));
        for(int i=0;i<256;++i) { if(rank<bins[i]) return i/255.; rank-=bins[i]; }
        return 1.;
    };
    const double lo=percentile(.05), mid=percentile(.5), hi=percentile(.98);
    if(hi-lo<.016) return {L"近似纯色",0,0,0};
    const auto code=scene::classify(image);
    const std::map<std::string,std::pair<const wchar_t*,int>> subjects{
        {"animal",{L"动物",1}},{"nature",{L"自然景物",3}},{"food",{L"食物",2}},
        {"city",{L"建筑或街景",4}},{"portrait",{L"人物相关",7}}};
    Advice out{L"主体不确定",1,55,0,hi};
    if(auto it=subjects.find(code); it!=subjects.end()) {
        out.subject=it->second.first; out.preset=it->second.second;
    } else if(chroma/count<.027) { out.subject=L"主体不确定 · 近黑白"; out.preset=5; }
    else if(hi-lo<.38) { out.subject=L"主体不确定 · 低对比"; out.preset=3; }
    if(mid<.38 || mid>.62) {
        const double target = std::clamp(mid, .38, .62);
        out.ev=std::clamp(.45*std::log2(decode(target)/decode(std::max(1/255.,mid))),-.75,.9);
        if(out.ev>0) out.ev=std::min(out.ev,.15-.85*std::log2(decode(hi)));
    }
    out.strength=std::round(100*std::clamp(.68-.48*chroma/count+(hi-lo<.38?.08:0),.36,.76));
    out.ev=std::round(out.ev*100)/100;
    return out;
}

Advice refine(Advice metered, const Subject &subject) {
    if (metered.preset == 0 || subject.name.empty()) return metered;
    struct Recipe { int preset; double strengthOffset, evOffset; };
    static const auto recipes = [] {
        std::ifstream input(exeFolder() / L"assets/looks/subjects.tsv", std::ios::binary);
        std::map<std::string, Recipe> entries;
        std::string line;
        std::getline(input, line);
        while (std::getline(input, line)) {
            std::istringstream row(line);
            std::string profile;
            Recipe recipe{};
            if (row >> profile >> recipe.preset >> recipe.strengthOffset >> recipe.evOffset &&
                recipe.preset > 0 && size_t(recipe.preset) < names().size() &&
                std::isfinite(recipe.strengthOffset) && std::isfinite(recipe.evOffset))
                entries.emplace(profile, recipe);
        }
        return entries;
    }();
    metered.subject = subject.name;
    const auto match = recipes.find(subject.profile);
    if (match == recipes.end()) return metered;
    const auto &recipe = match->second;
    metered.preset = recipe.preset;
    metered.strength = std::clamp(metered.strength + recipe.strengthOffset, 0., 100.);
    if (recipe.evOffset <= 0 || metered.highlight < .96)
        metered.ev = std::round(100 * std::clamp(metered.ev + recipe.evOffset, -1., 1.)) / 100;
    return metered;
}

Image apply(const Image& image,int index,double strength,double ev) {
    validateImage(image);
    const auto& preset=catalog().at(size_t(index));
    if(!std::isfinite(strength)||!std::isfinite(ev)) throw std::invalid_argument(u8"滤镜参数必须是有限数值。");
    const double mix=std::clamp(strength,0.,100.)/100.;
    if(index==0 || mix==0) return image;
    std::array<double,256> exposure{};
    for(int i=0;i<256;++i) exposure[i]=encode(std::min(1.,decode(i/255.)*std::exp2(std::clamp(ev,-1.,1.))));
    auto exposed=[&](size_t i) -> edit::Color {
        const auto* p=&image.rgb[3*i]; return {exposure[p[0]],exposure[p[1]],exposure[p[2]]};
    };
    // A small interpolated curve avoids an exponentiation for every output pixel.
    std::array<double,1025> curve{};
    for(int j=0;j<=1024;++j) {
        auto t=edit::clip((j/1024.-.5)*preset.contrast+.5);
        curve[j]=preset.black+(preset.white-preset.black)*std::pow(t,preset.gamma);
    }
    const bool edges=preset.mode==Mode::poster || preset.mode==Mode::sketch;
    Image out=edit::blank(image.w,image.h);
    for(int y=0;y<image.h;++y) for(int x=0;x<image.w;++x) {
        const size_t i=edit::index(x,y,image.w);
        const auto rgb=exposed(i);
        const double l=edit::clip(edit::luma(rgb)), coord=l*1024;
        const int j=std::min(1023,int(coord));
        const double t=curve[j]+(coord-j)*(curve[j+1]-curve[j]);
        double edge=0.;
        if(edges) {
            auto lightAt=[&](int xx,int yy) {
                return edit::luma(exposed(edit::index(std::clamp(xx,0,image.w-1),std::clamp(yy,0,image.h-1),image.w)));
            };
            edge=std::min(1.,2.4*std::hypot(lightAt(x+1,y)-lightAt(x-1,y),lightAt(x,y+1)-lightAt(x,y-1)));
        }
        const double tint=preset.shadowWarm*(1-t)*(1-t)+preset.highWarm*t*t;
        const double grain=preset.grain!=0?preset.grain*noise(x,y):0;
        constexpr edit::Color warm{1.,.09,-.85}, blue{.025,.13,.27}, paper{.94,.975,.965};
        for(int c=0;c<3;++c) {
            double v=t+(rgb[c]-l)*preset.saturation + tint*warm[c];
            if(preset.mode==Mode::duo) v=blue[c]+t*(paper[c]-blue[c]);
            else if(preset.mode==Mode::poster) v=std::round(edit::clip(v)*6)/6*(1-.46*edge);
            else if(preset.mode==Mode::sketch) v=.97-.14*(1-l)-.78*std::sqrt(edge);
            const double original=image.rgb[3*i+c]/255.;
            out.rgb[3*i+c]=edit::byte(original+mix*(edit::clip(v+grain)-original));
        }
    }
    return out;
}
}
