#include "engine.hpp"
#include <cmath>
#include <iostream>
#include <stdexcept>
#include <windows.h>
#include <objbase.h>

using namespace fl;
template<class Pixel> Image grayPhoto(int w, int h, Pixel pixel) {
    Image im{w, h, std::vector<unsigned char>(size_t(w)*h*3)};
    for (int y=0; y<h; ++y) for (int x=0; x<w; ++x)
        std::fill_n(&im.rgb[3*(size_t(y)*w+x)], 3, static_cast<unsigned char>(pixel(x,y)));
    return im;
}
Result process(const Image& im, int goal, double strength=100) {
    Request r;
    r.id=L"photo_auto"; r.inputs={im}; r.values={{L"goal",double(goal)},{L"strength",strength}};
    return runEditor(r);
}
void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
int wmain(int argc, wchar_t** argv) try {
    auto dark=grayPhoto(128,128,[](int x,int){return 20+x/2;});
    auto balanced=grayPhoto(256,8,[](int x,int){return x;});
    auto bright=grayPhoto(128,32,[](int x,int){return 165+x/2;});
    require(process(dark,0).image.rgb[64*3]>dark.rgb[64*3]+10,"Dark exposure");
    int half=process(dark,0,50).image.rgb[64*3];
    require(std::abs(2*half-dark.rgb[64*3]-process(dark,0).image.rgb[64*3])<=1,"Intermediate strength");
    require(process(bright,0).image.rgb[64*3]<bright.rgb[64*3]-8,"Bright exposure");
    require(process(balanced,0).image.rgb==balanced.rgb,"Balanced ramp must remain intact");
    auto backlit=grayPhoto(100,40,[](int x,int){return x<70?40:248;});
    auto lifted=process(backlit,1).image;
    require(lifted.rgb.front()>48 && std::abs(lifted.rgb.back()-248)<=3,"Backlight highlight protection");
    auto paper=grayPhoto(256,128,[](int x,int y){return (y%16==8 && x%16<12)?28:140+x/3;});
    auto flat=process(paper,2).image;
    require(flat.rgb[0]>paper.rgb[0]+25 && flat.rgb[8*256*3]<65,"Paper and ink");
    auto sheet=grayPhoto(256,160,[](int x,int y){return x<24 || y<24 ? 80 : 149+x/3;});
    auto cleaned=process(sheet,2).image;
    require(cleaned.rgb[0]==80 && cleaned.rgb[3*(80*256+70)]>sheet.rgb[3*(80*256+70)]+15,
            "Lighten the page without whitening the dark table");
    auto stripes=grayPhoto(128,128,[](int x,int){return std::lround(135+28*std::cos(2*3.14159265359*x/8));});
    auto clean=process(stripes,3).image;
    auto at=[](const Image& im,int x){return im.rgb[3*(64*im.w+x)];};
    require(std::abs(at(clean,64)-at(clean,68))<20,"Peak attenuation");
    auto edge=grayPhoto(128,128,[](int x,int){return x<64?40:185;});
    require(process(edge,3).image.rgb==edge.rgb,"Isolated edge is not a periodic interference");
    auto texture=grayPhoto(512,32,[](int x,int){return std::lround(128+25*std::cos(2*3.14159265359*x/64)+15*std::cos(2*3.14159265359*x/4));});
    auto amplitude=[](const Image& im,int period){
        double sum=0;
        for(int x=0;x<im.w;++x) sum+=im.rgb[3*(16*im.w+x)]*std::cos(2*3.14159265359*x/period);
        return 2*sum/im.w;
    };
    auto soft=process(texture,4).image, detail=process(texture,5).image;
    require(amplitude(soft,4)<6 && amplitude(detail,4)>21 && std::abs(amplitude(soft,64)-25)<2,"Frequency response across tile boundaries");
    for(int goal=0;goal<6;++goal){
        require(process(dark,goal,0).image.rgb==dark.rgb,"Zero blend");
        auto tiny=grayPhoto(1,1,[](int,int){return 42;});
        require(process(tiny,goal).image.rgb==tiny.rgb,"Flat single pixel");
    }
    if(argc==2) {
        CoInitializeEx(nullptr,COINIT_MULTITHREADED);
        std::filesystem::path sample=argv[1];
        auto input=loadImage(sample/L"input.png"), reference=loadImage(sample/L"clean.png");
        auto output=process(input,3).image;
        auto rmse=[&](const Image& im) {
            require(im.rgb.size()==reference.rgb.size(),"Reference image size");
            double sum=0;
            for(size_t i=0;i<im.rgb.size();++i) {
                const int error=int(im.rgb[i])-reference.rgb[i];
                sum+=error*error;
            }
            return std::sqrt(sum/im.rgb.size());
        };
        const double before=rmse(input), after=rmse(output);
        std::cout<<"Screen stripe fixture RGB RMSE: "<<before<<" -> "<<after<<'\n';
        require(after<before*.65,"Bundled stripe fixture should approach the clean reference");
        CoUninitialize();
    }
    return 0;
} catch(const std::exception& e) { std::cerr<<e.what()<<'\n'; return 1; }
