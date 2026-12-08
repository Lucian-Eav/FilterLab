#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "engine.hpp"
#include "editor_fft.hpp"
#include "editor_photo.hpp"
#include <windows.h>
#include <array>
#include <climits>
#include <cmath>
#include <complex>
#include <cstring>
#include <deque>
#include <fstream>
#include <iomanip>
#include <limits>
#include <numeric>
#include <random>
#include <sstream>
#include <stdexcept>
#pragma comment(lib,"gdi32.lib")
#pragma comment(lib,"user32.lib")

namespace fl {
namespace {
std::filesystem::path referenceFolder(){
    const std::filesystem::path sub=L"assets/extension-reference";
    for(const auto& base:{exeFolder(),std::filesystem::current_path(),std::filesystem::current_path()/L"图片处理器v4.1"})
        if(std::filesystem::is_regular_file(base/sub/L"sources.tsv"))return base/sub;
    return {};
}
void writeText(const std::filesystem::path& file,const std::wstring& text) {
    std::ofstream out(file,std::ios::binary);
    out<<utf8(text);
    if(!out)throw std::runtime_error(u8"无法写入实验报告。");
}
#include "extended_image.hpp"
#include "extended_repairs.hpp"
#include "auto_adjust.inc"
#include "extended_photography.hpp"
#include "extended_phase.hpp"
#include "extended_reference.hpp"

const wchar_t* lessonNames[]={
    L"1　找到直流与峰对",L"2　量出条纹频率",L"3　平移与相位",
    L"4　选择低通或高通",L"5　用复频谱还原"
};
Result lesson(const Request& r,int step){
    int source=integer(r,L"source",step==5&&!r.inputs.empty()?2:0,0,2);
    int cycles=integer(r,L"cycles",step==4?16:8,1,32);
    int shift=integer(r,L"shift",step==3?8:0,-128,128);
    int mode=integer(r,L"mode",step==4?1:0,0,2);
    double cutoff=option(r,L"cutoff",.04,0,.5);
    int view=integer(r,L"view",step==3?1:step==4?2:0,0,2);
    int w=256,h=256;Grid input;
    if(source==2){
        if(r.inputs.empty())throw std::runtime_error(u8"照片源需要先载入照片，或选择竖/横条纹。");
        auto photo=areaPreview(r.inputs.front(),256);w=photo.w;h=photo.h;input=luminance(photo);
        for(double& v:input)v/=255.;
    }else{
        input.resize(size_t(w)*h);
        for(int y=0;y<h;++y)for(int x=0;x<w;++x)input[at(x,y,w)]=.5+.5*std::sin(2*pi*cycles*(source==1?y:x)/256.);
    }
    Grid shifted(input.size());
    for(int y=0;y<h;++y)for(int x=0;x<w;++x)
        shifted[at(x,y,w)]=input[at(wrap(x-(source==1?0:shift),w),wrap(y-(source==1?shift:0),h),w)];
    auto f=transform(shifted,w,h);
    double total=0,retained=0,dc=f[0].real();
    int peakX=0,peakY=0;double strongest=0,maxMag=0;
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        double mag=std::abs(f[at(x,y,w)]);maxMag=std::max(maxMag,mag);
        int dx=signedBin(x,w),dy=signedBin(y,h);
        if((dx>0||(dx==0&&dy>0))&&mag>strongest){strongest=mag;peakX=dx;peakY=dy;}
    }
    auto magImg=spectrumView(f,w,h);
    Grid phase(f.size()),mask(f.size());double phaseAtPeak=std::arg(f[at(wrap(peakX,w),wrap(peakY,h),w)]);
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        size_t i=at(x,y,w);double fr=std::hypot(double(signedBin(x,w))/w,double(signedBin(y,h))/h);
        bool pass=mode==0||(mode==1?fr<=cutoff:fr>cutoff);
        phase[i]=std::abs(f[i])>1e-8*maxMag?std::arg(f[i]):0;
        mask[i]=pass?1.:0.;total+=std::norm(f[i]);
        if(pass)retained+=std::norm(f[i]);else f[i]=0.;
    }
    fft2(f,w,h,true);Grid reconstructed(f.size());double maxError=0;
    for(size_t i=0;i<f.size();++i){
        double recovered=f[i].real(),error=std::abs(recovered-shifted[i]);
        maxError=std::max(maxError,error);
        // The grayscale input may fall exactly on an RGB8 rounding boundary.
        // Disregard sub-picogray FFT roundoff only for the raster display.
        reconstructed[i]=error<1e-12?shifted[i]:recovered;
    }
    auto inputImg=gray(shifted,w,h,0,1),phaseImg=centered(phase,w,h,-pi,pi),maskImg=centered(mask,w,h,0,1);
    auto inverse=gray(reconstructed,w,h,mode==2?-1:0,1);
    Result out;out.image=step==5?inverse:view==1?phaseImg:view==2?maskImg:magImg;
    out.extras={{L"lesson_input",std::move(inputImg)},{L"lesson_magnitude",std::move(magImg)},
                {L"lesson_phase",std::move(phaseImg)},{L"lesson_passband",std::move(maskImg)},{L"lesson_inverse",std::move(inverse)}};
    const wchar_t* guide[]={L"切换竖/横条纹，观察对称亮峰的连线如何改变。直流是像素之和。",
        L"把周期数从 8 改为 16，比较峰到中心的距离和条纹间距。",
        L"比较平移 0 与 8 像素时的幅度和峰相位。相位变化为 −2π f·Δx。",
        L"试用截止 0.04、0.08 的低通和高通。掩膜白色表示通过，高通重建中的中灰表示零。",
        L"选择全通，再试低通。比较逆变换图与输入，观察最大误差和保留能量。"};
    double frequency=std::hypot(double(peakX)/w,double(peakY)/h);
    out.note=std::wstring(guide[step-1])+L"\n直流 "+num(dc)+L"，正半平面主峰 ("+std::to_wstring(peakX)+L", "+std::to_wstring(peakY)+L")，频率 "+num(frequency)+L" 周期/像素";
    if(frequency>0)out.note+=L"，周期 "+num(1/frequency)+L" 像素";
    out.note+=L"，峰相位 "+num(phaseAtPeak)+L" rad。保留能量 "+num(100*retained/std::max(total,1e-30))+L"%，重建最大误差 "+num(maxError)+L"（0–1）。";
    return out;
}
Image demo(int type){
    Image im=canvas(256,192);
    for(int y=0;y<im.h;++y)for(int x=0;x<im.w;++x){
        int k=(x/13+y/12)%2;double base=89+38*k+29*std::sin(.035*x)+24*std::cos(.046*y)+16*std::cos(.09*x+.04*y);
        for(int c=0;c<3;++c){
            double v=base+16*std::sin(.015*x+.03*y+c);
            if(type==1)v+=40*std::sin(2*pi*(.125*x+.0625*y)+c*.21);
            if(type==2){
                v=216+20*std::cos(.012*x+.017*y)-20*std::cos(2*pi*y/16);
                if(y%36>=12&&y%36<=23&&x>20&&x<229&&((x%15<=2)||(x%15<11&&(y%12==1||y%12==6))))v=55;
            }
            if(type==3)v=v*.44+145.;
            if(type==4){
                v=11+.11*y+4*c;
                for(int j=0;j<13;++j){
                    double d=std::hypot(x-((61*j+42)%250),y-((47*j+23)%180));
                    if(d<2+(j%3))v=255-5*((j+c)%4);
                }
            }
            im.rgb[3*at(x,y,im.w)+c]=byte(v);
        }
    }return im;
}
std::vector<Image> burstDemo(bool ranking) {
    Image base=demo(0);std::vector<Image> out;std::mt19937 rng(77);std::normal_distribution<double> noise(0,5);
    for(int k=0;k<4;++k){
        Image frame=base;
        for(int y=0;y<base.h;++y)for(int x=0;x<base.w;++x)for(int c=0;c<3;++c){
            double val=0;int dx=ranking?0:k-1,dy=ranking?0:2-k,radius=ranking?k:0;
            for(int q=-radius;q<=radius;++q)val+=base.rgb[3*at(mirror(x-dx+q,base.w),mirror(y-dy,base.h),base.w)+c];
            frame.rgb[3*at(x,y,base.w)+c]=byte(val/(2*radius+1)+(ranking?0:noise(rng)));
        }
        out.push_back(std::move(frame));
    }return out;
}
Image blurredDemo(){
    auto base=demo(0),out=base;
    for(int y=0;y<base.h;++y)for(int x=0;x<base.w;++x)for(int c=0;c<3;++c){
        int sum=0;for(int j=-4;j<=4;++j)sum+=base.rgb[3*at(mirror(x+j,base.w),y,base.w)+c];
        out.rgb[3*at(x,y,base.w)+c]=byte(sum/9.);
    }return out;
}
Result report(const Request& r){
    int selection=integer(r,L"module",0,0,4);
    int maxEdge=integer(r,L"edge",512,128,2048);
    const wchar_t* names[]={L"拍屏摩尔纹",L"纸面底纹与照明",L"运动去模糊",L"全通相位置乱"};
    const wchar_t* stems[]={L"moire",L"document",L"motion",L"allpass"};
    auto archive=r.inputs.empty()?referenceFolder():std::filesystem::path{};
    bool reference=!archive.empty();
    Result report;std::wostringstream csv,md,html;
    csv<<L"module,metric,value,unit\n"<<std::setprecision(15);
    md<<L"# FilterLab 扩展实验报告\n\n";
    html<<L"<!doctype html><html lang=\"zh-CN\"><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width\"><title>扩展实验报告</title>"
        L"<style>body{font:16px/1.6 system-ui;color:#253332;max-width:900px;margin:32px auto;padding:0 16px}img{width:48%;max-height:380px;object-fit:contain}td,th{padding:4px 12px;text-align:left;border-bottom:1px solid #ccd}table{border-collapse:collapse}</style><h1>FilterLab 扩展实验报告</h1>";
    for(int j=0;j<4;++j){
        if(selection&&selection!=j+1)continue;
        Image input;
        std::wstring prefix=L"module"+std::to_wstring(j+1)+L"_";
        if(reference)input=loadImage(archive/(prefix+L"input.png"));
        else if(r.inputs.empty())input=j==2?blurredDemo():demo(j==0?1:j==1?2:0);
        else input=areaPreview(r.inputs[std::min<size_t>(j,r.inputs.size()-1)],maxEdge);
        std::vector<Metric> metrics;Result one;
        Request defaults;
        if(reference&&j==2){defaults.values[L"method"]=1;defaults.values[L"angle"]=30;}
        if(j==0)one=moire(defaults,input,&metrics);
        else if(j==1)one=document(defaults,input,&metrics);
        else if(j==2)one=motion(defaults,input,&metrics);
        else one=allpass(defaults,input,&metrics);
        Image legacy;
        if(reference){
            legacy=loadImage(archive/(prefix+L"result.png"));
            metrics.push_back({L"原生与 MATLAB 显示图 PSNR",psnr(one.image,legacy),L"dB"});
            if(j==0){
                auto cleanPath=archive/L"moire_clean.png";
                if(std::filesystem::exists(cleanPath)){
                    auto clean=loadImage(cleanPath);
                    metrics.push_back({L"原生滤波前 PSNR（对干净真值）",psnr(input,clean),L"dB"});
                    metrics.push_back({L"原生滤波后 PSNR（对干净真值）",psnr(one.image,clean),L"dB"});
                }
            }
        }
        std::wstring stem=stems[j],source=std::wstring(reference?L"v3.4.1 固定样本，原生 RGB8 复算":r.inputs.empty()?L"内置示例":L"载入图像")+L"（"+std::to_wstring(input.w)+L" × "+std::to_wstring(input.h)+L"）";
        report.note+=std::wstring(names[j])+L" · "+one.note+L"\n";
        csv<<std::setprecision(15);
        md<<L"## "<<names[j]<<L"\n\n"<<source<<L"。"<<one.note<<L"\n\n|指标|数值|单位|\n|---|---:|---|\n";
        html<<L"<h2>"<<names[j]<<L"</h2><p>"<<source<<L"。"<<one.note<<L"</p><table><tr><th>指标<th>数值<th>单位</tr>";
        for(auto& m:metrics){csv<<j+1<<L','<<m.name<<L','<<m.value<<L','<<m.unit<<L'\n';md<<L'|'<<m.name<<L" | "<<num(m.value,10)<<L" | "<<m.unit<<L" |\n";html<<L"<tr><td>"<<m.name<<L"<td>"<<num(m.value,10)<<L"<td>"<<m.unit<<L"</tr>";}
        html<<L"</table><p><img alt=\"输入\" src=\""<<stem<<L"_input.png\"> <img alt=\"结果\" src=\""<<stem<<L"_output.png\"></p>";
        md<<L"\n![输入]("<<stem<<L"_input.png) ![结果]("<<stem<<L"_output.png)\n\n";
        if(!report.image.w)report.image=one.image;
        report.extras.emplace_back(stem+L"_input",std::move(input));
        report.extras.emplace_back(stem+L"_output",std::move(one.image));
        if(reference)appendReference(r.output,archive,j+1,std::move(legacy),report,md,html);
    }
    if(!r.output.empty()){
        if(reference){
            for(auto file:{L"sources.tsv",L"inputs.mat",L"差异说明.md"})std::filesystem::copy_file(archive/file,r.output/file,std::filesystem::copy_options::overwrite_existing);
            html<<L"<p><a href='sources.tsv'>固定样本来源</a> · <a href='inputs.mat'>双精度输入、真值与参数</a> · <a href='差异说明.md'>原生结果与 MATLAB 的差异</a></p>";
            md<<L"\n[固定样本来源](sources.tsv) · [双精度输入、真值与参数](inputs.mat) · [原生结果与 MATLAB 的差异](差异说明.md)\n";
        }
        writeText(r.output/L"metrics.csv",csv.str());writeText(r.output/L"summary.md",md.str());writeText(r.output/L"report.html",html.str());
    }
    return report;
}
}
Result autoAdjust(const Request& request, const Image& input) {
    return automaticPreview(request, input);
}
std::vector<Tool> extendedTools(){
    const std::wstring g=L"扩展图像处理功能",s=L"频谱教程";
    std::vector<Tool> tools={
        {L"ext_dehaze",g,L"给照片去雾",{{L"strength",L"去雾强度",0,1,.85},{L"radius",L"暗通道半径",1,40,7},{L"floor",L"最低透射率",.05,1,.15}}},
        {L"ext_moire",g,L"去除摩尔纹",{{L"frequency",L"频率（0 自动，周期/像素）",0,.48,0},{L"angle",L"手动频率方向（°）",-180,180,0},{L"bandwidth",L"陷波宽度",.008,.08,.018},{L"strength",L"去除强度",0,1,1}}},
        {L"ext_document",g,L"清理纸面底纹",{{L"period",L"横线周期（0 自动，像素）",0,100,0},{L"radius",L"照明估计半径",2,120,22},{L"strength",L"清理强度",0,1,.9}}},
        {L"ext_motion",g,L"减轻运动模糊",{{L"method",L"0 维纳复原 / 1 课程方向 FIR",0,1,0},{L"angle",L"运动方向（°）",-180,180,0},{L"length",L"维纳模糊长度（像素）",1,45,9},{L"strength",L"维纳复原强度",0,1,.75},{L"regularization",L"维纳正则化",.005,.25,.035},{L"level",L"课程 FIR 强度档位",1,5,3}}},
        {L"ext_burst",g,L"对齐并叠加连拍",{{L"reference",L"参考帧序号",1,999,1},{L"mode",L"0 均值 / 1 中值 / 2 截尾",0,2,1},{L"crop",L"裁到共同区域（1 开）",0,1,1}}},
        {L"ext_sharpness",g,L"挑选清晰照片",{{L"edge",L"比较预览长边（像素）",96,640,384}}},
        {L"ext_watermark",g,L"嵌入与检测水印",{{L"mode",L"0 嵌入 / 1 独立检测",0,1,0},{L"template",L"0 署名 / 1 心 / 2 十字 / 3 图像",0,3,0},{L"strength",L"嵌入强度",.05,.60,.24}}},
        {L"ext_optics",g,L"星芒与散景",{{L"mode",L"0 星芒 / 1 散景",0,1,0},{L"shape",L"光圈：六/八/五边/环/心/图",0,5,0},{L"radius",L"半径（像素）",3,64,18},{L"threshold",L"高光门限",.4,.98,.65},{L"intensity",L"高光强度",0,2.5,.85},{L"angle",L"光圈旋转（°）",-180,180,15}}},
        {L"ext_allpass",g,L"可逆全通相位置乱",{{L"mode",L"0 置乱 / 1 读取密文解密",0,1,0},{L"seed",L"密钥种子",0,1000000,3},{L"pairs",L"二阶全通节数",1,24,14},{L"delta",L"测试密钥半径扰动",0,.08,.01}}},
        {L"ext_report",g,L"扩展实验报告",{{L"module",L"0 全部 / 1 摩尔 / 2 纸 / 3 运动 / 4 全通",0,4,0},{L"edge",L"报告图像长边上限",128,2048,512}}}
    };
    for(int i=1;i<=5;++i)tools.push_back({L"lesson_"+std::to_wstring(i),s,lessonNames[i-1],{
        {L"source",L"0 竖条 / 1 横条 / 2 照片",0,2,0},
        {L"cycles",L"每 256 像素周期数",1,32,i==4?16.:8.},
        {L"shift",L"循环平移（像素）",-128,128,i==3?8.:0.},
        {L"mode",L"0 全通 / 1 低通 / 2 高通",0,2,i==4?1.:0.},
        {L"cutoff",L"截止频率（周期/像素）",0,.5,.04},
        {L"view",L"0 幅度 / 1 相位 / 2 掩膜",0,2,i==3?1.:i==4?2.:0.}
    }});
    return tools;
}
Result runExtended(const Request& r){
    for(auto& input:r.inputs)check(input);
    if(r.id.size()==8&&r.id.substr(0,7)==L"lesson_"&&r.id.back()>=L'1'&&r.id.back()<=L'5')return lesson(r,r.id.back()-L'0');
    if(r.id==L"ext_report")return report(r);
    if(r.id==L"ext_burst"||r.id==L"ext_sharpness"){
        bool rank=r.id==L"ext_sharpness";std::vector<Image> generated;
        if(r.inputs.empty())generated=burstDemo(rank);
        const auto& inputs=r.inputs.empty()?generated:r.inputs;
        return rank?sharpness(r,inputs):burst(r,inputs);
    }
    Image sample;
    if(r.inputs.empty())sample=r.id==L"ext_motion"?blurredDemo():demo(r.id==L"ext_moire"?1:r.id==L"ext_document"?2:r.id==L"ext_dehaze"?3:r.id==L"ext_optics"?4:0);
    auto& input=r.inputs.empty()?sample:r.inputs.front();
    if(r.id==L"ext_dehaze")return dehaze(r,input);
    if(r.id==L"ext_moire")return moire(r,input);
    if(r.id==L"ext_document")return document(r,input);
    if(r.id==L"ext_motion")return motion(r,input);
    if(r.id==L"ext_watermark")return watermark(r,input);
    if(r.id==L"ext_optics")return optics(r,input);
    if(r.id==L"ext_allpass")return allpass(r,input);
    throw std::invalid_argument(u8"未知的扩展图像实验。");
}
}
