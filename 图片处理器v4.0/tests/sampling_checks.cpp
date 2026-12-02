// Standalone native regression tests. Pass an empty directory for PNG/PDF
// samples (also used by sampling_reference.m to compare with v3.4.1).
#include "../src/engine.hpp"
#include <windows.h>
#include <array>
#include <cmath>
#include <fstream>
#include <iostream>
#include <stdexcept>
using namespace fl;
namespace {
void require(bool ok,const char* msg){if(!ok)throw std::runtime_error(msg);}
Image fixture(int w,int h) {
    Image a{w,h,std::vector<unsigned char>(size_t(w)*h*3)};
    for(int y=0;y<h;++y)for(int x=0;x<w;++x) {
        size_t i=(size_t(y)*w+x)*3;
        a.rgb[i]=static_cast<unsigned char>((x*5+y*7)%256);
        a.rgb[i+1]=static_cast<unsigned char>((x*3+y*2)%256);
        a.rgb[i+2]=static_cast<unsigned char>((x+y*11)%256);
    }
    return a;
}
std::string contents(const std::filesystem::path& p) {
    std::ifstream f(p,std::ios::binary);
    return {std::istreambuf_iterator<char>(f),std::istreambuf_iterator<char>()};
}
void checks(const std::filesystem::path& dir) {
    std::filesystem::create_directories(dir);
    Image a=fixture(117,73),b=fixture(55,96);savePng(a,dir/L"source.png");savePng(b,dir/L"second.png");
    Request r;r.inputs={a};r.id=L"phase";r.values[L"rounds"]=2;
    auto phases=runSampling(r);
    require(phases.extras.size()==17&&phases.extras.back().second.rgb==a.rgb,"Odd image did not reassemble");
    r.inputs.clear();for(int i=0;i<16;++i)r.inputs.push_back(phases.extras[i].second);
    r.values[L"join"]=1;require(runSampling(r).image.rgb==a.rgb,"External tile join failed");
    r.inputs.pop_back();bool rejected=false;try{runSampling(r);}catch(...){rejected=true;}require(rejected,"Incomplete tiles accepted");
    r=Request{};r.id=L"stripes";auto stripes=runSampling(r);
    require(stripes.note.find(L"24/24")!=std::wstring::npos,"Expected frequency folding 24 and 40 -> 24 at step four");
    r=Request{};r.id=L"photo_sampling";r.inputs={a};r.points={.125,.125,.875,.875};r.values[L"step"]=4;
    auto photo=runSampling(r);auto& direct=photo.extras[0].second;
    require(direct.w==22&&direct.h==14,"Incorrect sampling lattice");
    savePng(photo.extras[0].second,dir/L"point.png");savePng(photo.extras[1].second,dir/L"aa.png");
    r=Request{};r.id=L"scan";r.inputs={a};r.values[L"shadow"]=0;
    require(runSampling(r).image.rgb==a.rgb,"Identity scan changed pixels");
    r.points={.08,.12,.88,.04,.95,.94,.12,.87};r.values[L"format"]=1;r.values[L"edge"]=195;
    auto page=runSampling(r);require(page.image.w==138&&page.image.h==195,"Wrong A4 aspect");
    savePng(page.image,dir/L"scan.png");r.values[L"shadow"]=1;savePng(runSampling(r).image,dir/L"scan-light.png");
    r.points={0,0,1,1,1,0,0,1};rejected=false;try{runSampling(r);}catch(...){rejected=true;}require(rejected,"Crossed corners accepted");
    r=Request{};r.id=L"beads";r.inputs={a};r.values[L"width"]=47;r.values[L"colors"]=8;r.output=dir;
    auto beads=runSampling(r);savePng(beads.image,dir/L"beads.png");
    auto html=contents(dir/L"拼豆图纸.html");
    int cells=0;size_t p=0;while((p=html.find("<td style",p))!=std::string::npos){++cells;++p;}
    require(cells==47*29,"Printed bead tiles missing cells");
    r.points={0,0};r.values[L"edit_0"]=24;
    auto edited=runSampling(r);require(edited.image.rgb[0]==197&&edited.image.rgb[1]==168,"Bead edit not applied");
    r.points.clear();runSampling(r);
    r=Request{};r.id=L"card";r.inputs={a,b};r.output=dir;auto card=runSampling(r);
    savePng(card.extras.front().second,dir/L"base.png");
    auto overlay=loadImage(dir/L"透明光栅.png");require(overlay.rgb[0]==255&&overlay.rgb[12]==0&&overlay.rgb[116*3]==0,"Incorrect partial grating");
    auto pdf=contents(dir/L"变画卡_A4.pdf");
    require(pdf.find("/Count 2")!=std::string::npos&&pdf.find("100.00 x 62.39 mm")!=std::string::npos&&pdf.find("Slide 3.419 mm")!=std::string::npos,"PDF geometry");
    r=Request{};r.id=L"thumbs";r.inputs={a,b};r.output=dir;r.values[L"all"]=1;r.values[L"format"]=2;runSampling(r);
    int jpg=0;int png=0;for(auto& file:std::filesystem::directory_iterator(dir)) {
        if(file.path().filename().wstring().find(L"图片")!=0)continue;
        if(file.path().extension()==L".jpg")++jpg;
        if(file.path().extension()==L".png")++png;
    }
    require(jpg==8&&png==8,"Each input must produce four sizes in two formats");
    require(loadImage(dir/L"图片2_1200x800.jpg").w==1200,"JPEG not readable");
    auto tone=fixture(1280,64);
    for(int y=0;y<64;++y) for(int x=0;x<1280;++x)for(int c=0;c<3;++c)
        tone.rgb[(size_t(y)*1280+x)*3+c]=static_cast<unsigned char>(std::lround(255*(.5+.46*std::cos(2*3.141592653589793*.23*x))));
    r=Request{};r.id=L"thumbs";r.inputs={tone};
    auto filtered=runSampling(r).image;r.values[L"view"]=1;auto aliased=runSampling(r).image;
    double e1=0,e2=0;for(int x=0;x<320;++x){e1+=std::pow(filtered.rgb[x*3]-127.5,2);e2+=std::pow(aliased.rgb[x*3]-127.5,2);}
    require(std::sqrt(e1/e2)<.115,"High-frequency rejection regression");
    std::cout<<"Checks across seven tools passed. Ripple ratio "<<std::sqrt(e1/e2)<<"\n";
}
}
int wmain(int argc,wchar_t** argv){
    if(argc!=2){std::cerr<<"Pass a temporary output directory.\n";return 2;}
    CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    try{checks(argv[1]);CoUninitialize();return 0;}catch(const std::exception& e){std::cerr<<e.what()<<"\n";CoUninitialize();return 1;}
}
