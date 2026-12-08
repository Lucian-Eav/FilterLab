#include "style_engine.hpp"
#include <objbase.h>
#include <cmath>
#include <iostream>
#include <set>
#include <stdexcept>

using namespace fl;
int wmain(int argc,wchar_t** argv) try {
    Image photo{139,137,std::vector<unsigned char>(139*137*3)};
    for(int y=0;y<photo.h;++y) for(int x=0;x<photo.w;++x) {
        auto* p=&photo.rgb[3*(y*photo.w+x)];
        p[0]=(x*3+y)%256; p[1]=(x+5*y)%256; p[2]=(x/8*19+y/11*17)%256;
    }
    bool emit=argc==2;
    if(emit) { CoInitializeEx(nullptr,COINIT_MULTITHREADED); std::filesystem::create_directories(argv[1]); }
    const auto n=looks::names().size();
    std::set<std::vector<unsigned char>> effects;
    for(int i=0;i<int(n);++i) {
        if(looks::apply(photo,i,0,.3).rgb!=photo.rgb) throw std::runtime_error("zero strength is not identity");
        auto output=looks::apply(photo,i,81,.23);
        if(!i && output.rgb!=photo.rgb) throw std::runtime_error("original changed");
        effects.insert(output.rgb);
        if(emit) savePng(output,std::filesystem::path(argv[1])/(std::to_wstring(i)+L".png"));
    }
    if(n<21 || effects.size()!=n) throw std::runtime_error("expanded catalog is incomplete or contains duplicate renderings");
    auto mono=looks::apply(photo,5,100,0);
    for(size_t i=0;i<mono.rgb.size();i+=3)
        if(mono.rgb[i]!=mono.rgb[i+1] || mono.rgb[i]!=mono.rgb[i+2]) throw std::runtime_error("silver color cast");
    Image uniform{3,2,std::vector<unsigned char>(18,110)};
    if(looks::recommend(uniform).preset!=0) throw std::runtime_error("uniform image changed");
    auto meterAt = [](int middle) {
        Image steps{10, 1, std::vector<unsigned char>(30)};
        for (int x = 0; x < steps.w; ++x)
            std::fill_n(steps.rgb.data() + 3*x, 3, static_cast<unsigned char>(x < 2 ? 40 : x < 8 ? middle : 200));
        return looks::recommend(steps).ev;
    };
    if (std::abs(meterAt(96) - meterAt(97)) > .02 || std::abs(meterAt(158) - meterAt(159)) > .02)
        throw std::runtime_error("one gray level at a neutral exposure boundary caused a visible jump");
    const auto base = looks::recommend(photo);
    const auto coffee = looks::refine(base, {L"咖啡", "coffee"});
    const auto cat = looks::refine(base, {L"猫", "cat"});
    if (coffee.preset != 11 || cat.preset != 18 || coffee.strength != base.strength + 8 ||
        cat.strength != base.strength - 7 || coffee.subject != L"咖啡" || cat.subject != L"猫")
        throw std::runtime_error("confirmed subjects should refine the metered advice");
    const auto other = looks::refine(base, {L"陶罐", "other"});
    if (other.subject != L"陶罐" || other.preset != base.preset || other.ev != base.ev || other.strength != base.strength)
        throw std::runtime_error("unmatched objects should preserve metered parameters");
    const auto bright = looks::refine({L"自然景物", 3, 50, -.1, .97}, {L"雪山", "snow"});
    if (bright.ev != -.1) throw std::runtime_error("snow recipe blew bright highlights");
    const auto bounded = looks::refine({L"自然景物", 3, 98, -1, .85}, {L"夕阳", "sunset"});
    if (bounded.strength != 100 || bounded.ev != -1) throw std::runtime_error("unbounded recipe offsets");
    if(emit) CoUninitialize();
    return 0;
} catch(const std::exception& e) { std::cerr<<e.what()<<'\n'; return 1; }
