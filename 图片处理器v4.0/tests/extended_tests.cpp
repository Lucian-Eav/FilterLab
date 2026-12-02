// Native integration checks. Link extended.cpp, image_io.cpp, ole32, oleaut32, and windowscodecs.
#define NOMINMAX
#include "../src/engine.hpp"
#include <windows.h>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>

namespace {
using namespace fl;
void require(bool success,const char* why){if(!success)throw std::runtime_error(why);}
Image make(int w,int h,int pattern){
    Image im{w,h,std::vector<unsigned char>(size_t(w)*h*3)};
    std::mt19937 rng(8981);constexpr double tau=6.2831853071795864769;
    for(int y=0;y<h;++y)for(int x=0;x<w;++x)for(int c=0;c<3;++c){
        double v=pattern==0?127.+18*std::sin(.028*x)+13*std::cos(.035*y):
                 pattern==1?127.+18*std::sin(.028*x)+13*std::cos(.035*y)+38*std::cos(tau*(double(x)/8+double(y)/16)):
                 70.+(rng()%115);
        im.rgb[(size_t(y)*w+x)*3+c]=static_cast<unsigned char>(std::lround(v));
    }
    return im;
}
double mae(const Image& a,const Image& b) {
    require(a.rgb.size()==b.rgb.size(),"different image shapes");
    double sum=0;for(size_t i=0;i<a.rgb.size();++i)sum+=std::abs(int(a.rgb[i])-int(b.rgb[i]));return sum/a.rgb.size();
}
Image shifted(const Image& a,int dx,int dy){
    Image b=a;
    for(int y=0;y<a.h;++y)for(int x=0;x<a.w;++x)for(int c=0;c<3;++c)b.rgb[(size_t(y)*a.w+x)*3+c]=
        a.rgb[(size_t((y-dy+a.h)%a.h)*a.w+(x-dx+a.w)%a.w)*3+c];
    return b;
}
const Image& extra(const Result& r,const wchar_t* name){
    for(auto& entry:r.extras)if(entry.first==name)return entry.second;
    throw std::runtime_error("missing expected diagnostic output");
}
std::string read(const std::filesystem::path& path){
    std::ifstream file(path,std::ios::binary);return {std::istreambuf_iterator<char>(file),{}};
}
}
int main(){
    using namespace fl;
    CoInitializeEx(nullptr,COINIT_MULTITHREADED);
    try{
        auto work=std::filesystem::temp_directory_path()/(L"filterlab-ext-test-"+std::to_wstring(GetCurrentProcessId()));
        std::filesystem::create_directories(work);
        auto start=std::chrono::steady_clock::now();
        for(auto& tool:extendedTools()) {
            Request r;r.id=tool.id;
            for(auto& opt:tool.options)r.values[opt.id]=opt.initial;
            auto result=runExtended(r);require(result.image.w>0&&!result.note.empty(),"default experiment missing output");
        }
        std::cout<<"15 default routes: "<<std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count()<<" s\n";

        auto flat=make(192,160,0),stripes=make(192,160,1),detail=make(137,93,2);
        Request req;req.id=L"ext_dehaze";req.inputs={flat};req.values[L"strength"]=0;
        require(runExtended(req).image.rgb==flat.rgb,"zero dehaze is not identity");
        req={};req.id=L"ext_moire";req.inputs={stripes};
        auto clean=runExtended(req);double before=mae(stripes,flat),after=mae(clean.image,flat);
        std::cout<<"synthetic moire MAE: "<<before<<" -> "<<after<<"\n";
        require(after<.35*before,"moire attenuation insufficient");

        req={};req.id=L"ext_allpass";req.inputs={detail};req.values[L"seed"]=847;
        auto encrypted=runExtended(req);
        require(extra(encrypted,L"restored").rgb==detail.rgb,"internal recovery changed pixels");
        require(mae(extra(encrypted,L"perturbed_key"),detail)>4,"incorrect key did not affect output");
        savePng(extra(encrypted,L"phase_cipher"),work/L"cipher.png");
        req.inputs={loadImage(work/L"cipher.png")};req.values[L"mode"]=1;
        require(runExtended(req).image.rgb==detail.rgb,"PNG ciphertext did not independently recover source");
        req.values[L"seed"]=848;require(mae(runExtended(req).image,detail)>6,"incorrect external seed recovered source");

        req={};req.id=L"ext_burst";req.inputs={detail,shifted(detail,3,-2)};req.values={{L"crop",0},{L"mode",0}};
        auto aligned=runExtended(req);
        double residual=mae(aligned.image,detail);
        std::cout<<"registered shift (+3,-2) output MAE: "<<residual<<"\n";
        require(residual<1.2,"registration failed known integer shift");
        req={};req.id=L"ext_sharpness";Image blurred=detail;
        for(int y=0;y<detail.h;++y)for(int x=0;x<detail.w;++x)for(int c=0;c<3;++c){
            int sum=0;for(int k=-3;k<=3;++k)sum+=detail.rgb[(size_t(y)*detail.w+std::clamp(x+k,0,detail.w-1))*3+c];
            blurred.rgb[(size_t(y)*detail.w+x)*3+c]=static_cast<unsigned char>(sum/7);
        }
        req.inputs={blurred,detail};require(runExtended(req).image.rgb==detail.rgb,"rank did not pick sharper photograph");

        req={};req.id=L"ext_watermark";req.inputs={flat};req.text=L"频谱";
        auto marked=runExtended(req);savePng(marked.image,work/L"mark.png");
        req.values[L"mode"]=1;auto unmarked=runExtended(req);
        req.inputs={loadImage(work/L"mark.png")};auto detected=runExtended(req);
        auto score=[](const std::wstring& note){std::wstring key=L"相关系数 ";return std::stod(note.substr(note.find(key)+key.size()));};
        std::cout<<"independent watermark correlation: "<<score(unmarked.note)<<" -> "<<score(detected.note)<<"\n";
        require(score(detected.note)>.55&&score(detected.note)>.3+score(unmarked.note),"independent watermark detection failed");
        req={};req.id=L"lesson_5";req.inputs={detail};req.values={{L"source",2},{L"shift",0},{L"mode",0}};
        auto restored=runExtended(req);require(extra(restored,L"lesson_input").rgb==restored.image.rgb,"lesson full-band reconstruction failed");
        req={};req.id=L"lesson_4";req.values={{L"source",0},{L"cycles",16},{L"mode",1},{L"cutoff",.04}};
        auto low=runExtended(req);auto& inverse=extra(low,L"lesson_inverse");
        require(*std::max_element(inverse.rgb.begin(),inverse.rgb.end())-*std::min_element(inverse.rgb.begin(),inverse.rgb.end())<=1,"lesson lowpass leaked rejected tone");
        req={};req.id=L"ext_report";req.output=work;
        auto report=runExtended(req);
        auto page=read(work/L"report.html"),csv=read(work/L"metrics.csv");
        require(!page.empty()&&!csv.empty()&&!read(work/L"summary.md").empty(),"report files incomplete");
        for(auto& [name,image]:report.extras){
            savePng(image,work/(name+L".png"));
            require(page.find(utf8(name)+".png")!=std::string::npos,"report image link mismatch");
        }
        std::cout<<"All numerical and disk round-trip checks passed.\n";
    }catch(const std::exception& e){std::cerr<<e.what()<<'\n';CoUninitialize();return 1;}
    CoUninitialize();return 0;
}
