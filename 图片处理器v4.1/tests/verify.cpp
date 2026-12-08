// Built into the GUI binary for --verify <directory>. Uses the production tool registry.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "../src/workspace.hpp"
#include "../src/mat_read.hpp"
#include "../src/share_io.hpp"
#include <windows.h>
#include <objbase.h>
#include <array>
#include <functional>
#include <iomanip>
#include <locale>
#include <set>
#include <sstream>

namespace {
namespace fs = std::filesystem;
using namespace fl;

void demand(bool condition,const std::string& explanation){
    if(!condition)throw std::runtime_error(explanation);
}
Image testPhoto(int w,int h){
    Image image{w,h,std::vector<unsigned char>(size_t(w)*h*3)};
    uint32_t state=1986;
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        state=1664525u*state+1013904223u;
        for(int c=0;c<3;++c){
            int v=33+((x*7+y*3+c*13)%71)+((x/9+y/7)%2)*37+int(state>>29)*6;
            image.rgb[(size_t(y)*w+x)*3+c]=static_cast<unsigned char>(v);
        }
    }
    return image;
}
Image translate(const Image& a,int dx,int dy){
    auto b=a;
    for(int y=0;y<a.h;++y)for(int x=0;x<a.w;++x){
        int sx=(x-dx+a.w)%a.w,sy=(y-dy+a.h)%a.h;
        std::copy_n(a.rgb.begin()+(size_t(sy)*a.w+sx)*3,3,b.rgb.begin()+(size_t(y)*a.w+x)*3);
    }
    return b;
}
void validateImage(const Image& a){
    demand(a.w>0&&a.h>0&&a.rgb.size()==size_t(a.w)*a.h*3,"Invalid result image dimensions or channel count.");
}
bool equal(const Image& a,const Image& b){return a.w==b.w&&a.h==b.h&&a.rgb==b.rgb;}
bool equal(const Images& a,const Images& b){
    return a.size()==b.size()&&std::equal(a.begin(),a.end(),b.begin(),[](const Image& x,const Image& y){return equal(x,y);});
}
double mae(const Image& a,const Image& b){
    demand(a.w==b.w&&a.h==b.h,"Images have different dimensions.");
    double sum=0;
    for(size_t i=0;i<a.rgb.size();++i)sum+=std::abs(int(a.rgb[i])-int(b.rgb[i]));
    return sum/a.rgb.size();
}
uint64_t pixelHash(const Image& a){
    uint64_t hash=14695981039346656037ULL;
    for(auto v:a.rgb){hash^=v;hash*=1099511628211ULL;}
    return hash;
}
const Image& getExtra(const Result& r,const std::wstring& stem){
    for(auto& pair:r.extras)if(fl::pngName(pair.first)==fl::pngName(stem))return pair.second;
    throw std::runtime_error("Missing result image "+fl::utf8(stem));
}
fs::path locate(const fs::path& dir,const wchar_t* name){
    fs::path cwd=fs::current_path(),exe=exeFolder();
    for(const auto& base:{exe/L"assets",cwd/L"assets",cwd/L"tests",dir,dir/L"assets",dir/L"tests",
                           cwd/L"图片处理器v4.1"/L"assets",cwd/L"图片处理器v4.1"/L"tests",exe.parent_path()/L"assets",exe.parent_path()/L"tests"})
        if(fs::is_regular_file(base/name))return base/name;
    throw std::runtime_error("Missing reference or input file: "+utf8(name));
}
struct Table {
    std::vector<std::string> header;
    std::vector<std::vector<double>> rows;
};
Table readTsv(const fs::path& file){
    std::ifstream stream(file);
    demand(bool(stream),"Cannot open numeric table: "+utf8(file.wstring()));
    Table t;std::string line;
    demand(bool(std::getline(stream,line)),"Missing TSV header.");
    if(line.compare(0,3,"\xEF\xBB\xBF")==0)line.erase(0,3);
    std::istringstream head(line);std::string field;
    while(head>>field)t.header.push_back(field);
    while(std::getline(stream,line)){
        std::istringstream row(line);row.imbue(std::locale::classic());
        std::vector<double> values;double v;
        while(row>>v){demand(std::isfinite(v),"Non-finite TSV metric.");values.push_back(v);}
        if(values.empty()&&row.eof())continue;
        demand(row.eof()&&values.size()==t.header.size(),"Malformed numeric TSV row.");
        t.rows.push_back(std::move(values));
    }return t;
}
template<class T>void emitNumber(std::ofstream& file,T value,bool bigEndian){
    std::array<char,sizeof(T)> bytes{};std::memcpy(bytes.data(),&value,sizeof(T));
    if(bigEndian)std::reverse(bytes.begin(),bytes.end());
    file.write(bytes.data(),bytes.size());
}
double fixtureSample(int x,int y,int precision,int frame){
    const int integral=(3*x+5*y+frame*7)%97;
    if(precision<=1)return .125*integral-2.5;
    return precision<=3?integral-42:integral;
}
void makeV4Fixture(const fs::path& path,bool bigEndian,int precision){
    std::ofstream file(path,std::ios::binary);
    for(int frame=0;frame<2;++frame){
        std::string name=frame?"xn":"x";
        for(int field:{(bigEndian?1000:0)+precision*10,17,19,0,int(name.size()+1)})emitNumber(file,int32_t(field),bigEndian);
        file.write(name.c_str(),name.size()+1);
        for(int x=0;x<19;++x)for(int y=0;y<17;++y){
            double v=fixtureSample(x,y,precision,frame);
            switch(precision){
                case 0:emitNumber(file,v,bigEndian);break;
                case 1:emitNumber(file,float(v),bigEndian);break;
                case 2:emitNumber(file,int32_t(v),bigEndian);break;
                case 3:emitNumber(file,int16_t(v),bigEndian);break;
                case 4:emitNumber(file,uint16_t(v),bigEndian);break;
                case 5:emitNumber(file,uint8_t(v),bigEndian);break;
            }
        }
    }
}
struct Verification {
    std::ofstream log,measures;
    int pass=0,fail=0;
    explicit Verification(const fs::path& dir,const fs::path& run):
        log(dir/L"summary.txt",std::ios::binary|std::ios::trunc),
        measures(run/L"numerical-checks.tsv",std::ios::binary){
        demand(bool(log)&&bool(measures),"Cannot create verification records.");
        log<<u8"FilterLab 4.1 原生交付验收\n结果目录 "<<utf8(run.filename().wstring())<<"\n\n";
        measures<<"measure\tactual\treference\tabsolute_error\n"<<std::setprecision(17);
    }
    void test(const std::wstring& name,const std::function<void()>& action){
        try{action();++pass;log<<"PASS\t"<<utf8(name)<<'\n';}
        catch(const std::exception& err){++fail;log<<"FAIL\t"<<utf8(name)<<"\t"<<err.what()<<'\n';}
        catch(...){++fail;log<<"FAIL\t"<<utf8(name)<<"\tUnknown native exception\n";}
        log.flush();
    }
    bool measure(const std::string& name,double actual,double reference,double tolerance){
        double error=std::abs(actual-reference);
        measures<<name<<'\t'<<actual<<'\t'<<reference<<'\t'<<error<<'\n';
        return std::isfinite(error)&&error<=tolerance;
    }
};
}
int verifyNative(const std::filesystem::path& directory){
    fs::path dir=directory;
    const HRESULT com=CoInitializeEx(nullptr,COINIT_MULTITHREADED);
    struct CleanupCom{HRESULT hr;~CleanupCom(){if(SUCCEEDED(hr))CoUninitialize();}} cleanup{com};
    try{
        fs::create_directories(dir);
        fs::path run=uniqueFolder(dir,L"evidence-");
        Verification checks(dir,run);
        demand(SUCCEEDED(com)||com==RPC_E_CHANGED_MODE,"Cannot initialize Windows COM imaging.");
        Library lib;
        Image first=testPhoto(113,83),second=translate(first,3,-2);
        checks.test(L"WIC 中文路径 RGB PNG 无损往返",[&]{
            auto path=run/L"中文图像·水印与频谱.png";
            savePng(first,path);
            auto loaded=loadImage(path);validateImage(loaded);
            demand(checks.measure("WIC roundtrip RGB MAE",mae(first,loaded),0,0)&&equal(first,loaded),"PNG round trip changed pixels.");
        });
        checks.test(L"按实际字节上限生成 JPEG 并解码预览",[&]{
            auto path = run / L"大小受限.jpg";
            auto photo = testPhoto(411, 273);
            auto capped = fitJpeg(photo, 2400);
            demand(!capped.bytes.empty() && capped.bytes.size() <= 2400 && capped.preview.w < photo.w,
                   "JPEG did not reduce dimensions to meet the cap");
            writeJpeg(capped, path);
            demand(fs::file_size(path) == capped.bytes.size() && equal(loadImage(path), capped.preview),
                   "Saved JPEG is different from compression preview");
            bool rejected = false;
            try { fitJpeg(first, 32); } catch (const std::exception &) { rejected = true; }
            demand(rejected, "Impossible size cap was silently exceeded");
        });
        checks.test(L"Windows 剪贴板位图编码与解码",[&]{
            const auto handle = makePhotoDib(first);
            struct FreeDib { HGLOBAL h; ~FreeDib(){ GlobalFree(h); } } guard{handle};
            demand(equal(readPhotoDib(handle), first), "Clipboard changed RGB channels, row order or padding");
            auto header = static_cast<BITMAPINFOHEADER *>(GlobalLock(handle));
            header->biWidth = 100000;
            GlobalUnlock(handle);
            demand(!readPhotoDib(handle).w, "Clipboard accepted a truncated bitmap");
        });
        checks.test(L"FL40WS04 草稿读写、撤销与重做",[&]{
            Workspace original;
            original.tool=L"ext_watermark";original.course=run/L"课程输入·十字.mat";
            original.inputs={first,second};original.undo={{second},{first,second}};original.redo={{first}};
            auto& s=original.settings[original.tool];s.values={{L"strength",.33},{L"template",0}};
            s.text=L"频谱署名·张";s.points={.125,.75,.875,.25};s.kernel={1,2,1,0,0,0,-1,-2,-1};
            fs::path file=run/L"恢复验收.fl40";
            draft::save(original,file);std::ifstream raw(file,std::ios::binary);std::string header(8,'\0');raw.read(header.data(),8);
            demand(header=="FL40WS04","Draft version marker differs.");
            Workspace restored=draft::load(file);
            auto& v=restored.settings.at(original.tool);
            demand(restored.tool==original.tool&&restored.course==original.course&&equal(restored.inputs,original.inputs),"Draft lost tool, data path, or image inputs.");
            demand(v.values==s.values&&v.text==s.text&&v.points==s.points&&v.kernel==s.kernel,"Draft changed numeric, text, point, or kernel controls.");
            demand(restored.undo.size()==2&&restored.redo.size()==1&&equal(restored.undo[0],original.undo[0])&&
                   equal(restored.undo[1],original.undo[1])&&equal(restored.redo[0],original.redo[0]),"Draft changed undo/redo snapshots.");
            auto prepared=lib.prepare(restored);
            demand(prepared.text==s.text&&prepared.points==s.points&&prepared.kernel==s.kernel&&prepared.values.at(L"strength")==.33,"Reopened settings do not reach the engine.");
            auto output=lib.run.at(prepared.id)(prepared);validateImage(output.image);
            std::ofstream broken(run/L"incomplete.fl40",std::ios::binary);broken.write("FL40WS04",8);broken.close();
            bool rejected=false;
            try{draft::load(run/L"incomplete.fl40");}catch(const std::exception&){rejected=true;}
            demand(rejected,"Truncated draft was accepted.");
        });
        std::ofstream outputs(run/L"tools.tsv",std::ios::binary);
        demand(bool(outputs),"Cannot write tool manifest.");
        outputs<<"tool\twidth\theight\tdiagnostics\trgb_fnv1a64\n";
        checks.log<<u8"\n已注册工具 "<<lib.tools.size()<<u8" 项。输入为 113 × 83 合成图，连拍、排序和变画卡另载入第 2 帧。\n";
        for(const auto& tool:lib.tools){
            checks.test(tool.group+L" / "+tool.label+L" ["+tool.id+L"]",[&]{
                Workspace w;w.tool=tool.id;w.inputs={first};
                if(tool.id==L"ext_burst"||tool.id==L"ext_sharpness"||tool.id==L"card"||tool.id==L"thumbs")w.inputs.push_back(second);
                if(tool.id==L"course")w.course=locate(dir,L"plus.mat");
                auto req=lib.prepare(w);
                auto result=lib.run.at(tool.id)(req);validateImage(result.image);
                for(auto& item:result.extras)validateImage(item.second);
                outputs<<utf8(tool.id)<<'\t'<<result.image.w<<'\t'<<result.image.h<<'\t'<<result.extras.size()<<'\t'<<std::hex<<pixelHash(result.image)<<std::dec<<'\n';
            });
        }
        checks.test(L"多相拆分与重建（奇数尺寸，两轮）",[&]{
            Request r;r.id=L"phase";r.inputs={first};r.values={{L"rounds",2},{L"view",17}};
            Result result=lib.run.at(r.id)(r);
            demand(equal(first,result.image)&&checks.measure("4x4 polyphase join RGB MAE",mae(result.image,first),0,0),"Polyphase round trip was not pixel-exact.");
        });
        checks.test(L"平移配准与堆栈已知位移 (+3,−2)",[&]{
            Request r;r.id=L"ext_burst";r.inputs={first,second};r.values={{L"crop",0},{L"mode",0}};r.output=run;
            Result result=lib.run.at(r.id)(r);
            double inputError=mae(first,second),error=mae(first,result.image);
            checks.measure("Before registration RGB MAE",inputError,0,std::numeric_limits<double>::infinity());
            demand(checks.measure("Aligned stack RGB MAE",error,0,1.)&&error<inputError*.10,"Known translation was not aligned.");
        });
        checks.test(L"浮点密文 PNG 重载后逐像素可逆",[&]{
            Request r;r.id=L"ext_allpass";r.inputs={first};r.values[L"seed"]=501;
            auto encoded=lib.run.at(r.id)(r);
            fs::path cipher=run/L"独立解密密文.png";savePng(getExtra(encoded,L"phase_cipher"),cipher);
            r.inputs={loadImage(cipher)};r.values[L"mode"]=1;
            auto decoded=lib.run.at(r.id)(r);
            demand(checks.measure("All-pass external recovery RGB MAE",mae(decoded.image,first),0,0)&&equal(decoded.image,first),"Ciphertext did not independently recover original pixels.");
        });
        checks.test(L"MAT v4 双字节序、六种精度和截断输入",[&]{
            fs::path examples=run/L"mat-v4";fs::create_directory(examples);
            for(int endian=0;endian<2;++endian)for(int precision=0;precision<=5;++precision){
                fs::path path=examples/(std::wstring(endian?L"big-":L"little-")+std::to_wstring(precision)+L".mat");
                makeV4Fixture(path,endian!=0,precision);
                auto matrices=mat::load(path);
                for(int frame=0;frame<2;++frame){
                    auto& m=frame?matrices.second:matrices.first;
                    demand(m.w==19&&m.h==17,"Transposed MAT v4 matrix.");
                    for(int y=0;y<m.h;++y)for(int x=0;x<m.w;++x)
                        demand(m.v[size_t(y)*m.w+x]==fixtureSample(x,y,precision,frame),"Incorrect MAT v4 sample.");
                }
            }
            auto bad=examples/L"truncated.mat";
            makeV4Fixture(bad,true,0);fs::resize_file(bad,fs::file_size(bad)-1);
            bool rejected=false;
            try{mat::load(bad);}catch(const std::exception&){rejected=true;}
            demand(rejected,"Truncated big-endian MAT v4 file was accepted.");
        });
        checks.test(L"扩展报告的四项 MATLAB 基准、图表与原生复算",[&]{
            auto folder=run/L"扩展实验报告";fs::create_directory(folder);
            Request r;r.id=L"ext_report";r.output=folder;
            auto result=runExtended(r);exportImages(result,folder);
            for(int module=1;module<=4;++module){
                auto prefix=L"module"+std::to_wstring(module)+L"_";
                demand(fs::file_size(folder/(prefix+L"metrics.tsv"))>100&&fs::file_size(folder/(prefix+L"curves.tsv"))>100,
                       "Legacy metrics or curve samples are missing.");
                validateImage(loadImage(folder/(prefix+L"view1.png")));validateImage(loadImage(folder/(prefix+L"view2.png")));
            }
            // A wrongly oriented rotation or an incompatible random sequence
            // produces different native pixels on the fixed MATLAB test images.
            double fir=mae(getExtra(result,L"motion_output"),getExtra(result,L"module3_result"));
            double phase=mae(getExtra(result,L"allpass_output"),getExtra(result,L"module4_result"));
            demand(checks.measure("Native directional FIR vs MATLAB RGB MAE",fir,0,.2)&&
                   checks.measure("Native allpass display vs MATLAB RGB MAE",phase,0,.3),"Native FFT/FIR benchmark mismatch.");
            demand(fs::file_size(folder/L"inputs.mat")>0&&fs::file_size(folder/L"motion_sweep.tsv")>0,"Missing reproducible MATLAB samples or FIR sweep.");
        });
        auto verifyCourse=[&](bool historical){
            fs::path course=run/(historical?L"课程原题":L"课程六问");fs::create_directory(course);
            auto assets=exeFolder()/L"assets";
            auto input=assets/(historical?L"course-original.mat":L"plus.mat");
            Request r;r.id=L"course";r.output=course;
            if(historical)r.dataFile=input; // Leave the default path empty for the regular launch behavior.
            auto result=runCourse(r);exportImages(result,course);
            demand(result.extras.size()>=6&&fs::is_regular_file(course/L"report.html"),"Course report or figures are incomplete.");
            auto original=mat::load(input), archived=mat::load(course/L"results.mat");
            demand(fs::is_regular_file(course/L"replay_course.m")&&original.first.v==archived.first.v&&
                   original.second.v==archived.second.v&&original.first.w==archived.first.w&&
                   original.first.h==archived.first.h,"Course archive cannot reproduce the input matrices.");
            for(auto& item:result.extras){
                auto path=course/pngName(item.first);demand(fs::is_regular_file(path)&&equal(loadImage(path),item.second),"Course diagnostic PNG failed to round trip.");
            }
            auto reference=assets/(historical?L"course-original-reference.tsv":L"course-reference.tsv");
            Table expected=readTsv(reference),actual=readTsv(course/L"metrics.tsv");
            const std::vector<std::string> names={"filter","dc","overshoot","dy","dx","raw_mse","aligned_mse","gain_mse","shape_mse","gd_mean","gd_std"};
            demand(expected.header==names&&actual.header==names&&expected.rows.size()==3&&actual.rows.size()==3,"Incorrect course metrics table schema.");
            size_t mismatches=0;double worst=0;
            for(size_t row=0;row<3;++row)for(size_t col=0;col<names.size();++col){
                double baseline=expected.rows[row][col],observed=actual.rows[row][col];
                double tolerance=(col==0||col==3||col==4)?0.:1e-8*std::max(1.,std::abs(baseline));
                std::string key=historical?"original.filter":"course.filter";
                if(!checks.measure(key+std::to_string(row+1)+"."+names[col],observed,baseline,tolerance))++mismatches;
                worst=std::max(worst,std::abs(observed-baseline));
            }
            checks.log<<u8"课程表 33 个字段实测最大绝对误差 "<<std::setprecision(10)<<worst<<"\n";
            demand(!mismatches,std::to_string(mismatches)+" course metric(s) exceeded tolerance. See numerical-checks.tsv.");
        };
        checks.test(L"课程六问默认十字图：导出、MAT 重读及 SciPy 数值对照",[&]{verifyCourse(false);});
        if(fs::is_regular_file(exeFolder()/L"assets/course-original.mat") &&
           fs::is_regular_file(exeFolder()/L"assets/course-original-reference.tsv"))
            checks.test(L"本地原题：MAT 数据、报告及 MATLAB 数值对照",[&]{verifyCourse(true);});
        checks.log<<"\n"<<u8"通过 "<<checks.pass<<u8" 项，失败 "<<checks.fail<<u8" 项。\n";
        checks.measures.flush();outputs.flush();checks.log.flush();
        return checks.fail||!checks.log||!checks.measures||!outputs?1:0;
    }catch(const std::exception& err){
        std::ofstream log(dir/L"summary.txt",std::ios::app|std::ios::binary);
        log<<"FAIL\tverifyNative\t"<<err.what()<<'\n';return 1;
    }
}
