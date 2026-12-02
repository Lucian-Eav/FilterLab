#pragma once
#include "sampling_pixels.hpp"

namespace fl::sampling {
using Swatch = std::array<int,3>;
constexpr std::array<Swatch,24> palette{{
    {32,32,42},{76,79,97},{147,153,168},{246,244,236},{239,210,175},{204,153,113},
    {148,94,66},{88,60,54},{246,179,184},{226,108,137},{188,65,73},{242,138,74},
    {245,201,93},{226,221,162},{159,190,129},{78,143,99},{42,96,81},{107,195,188},
    {141,193,222},{88,145,188},{62,91,140},{58,57,101},{134,112,168},{197,168,207}
}};
constexpr const char* beadNames[]={"墨黑","石墨灰","雾灰","瓷白","浅肤","暖沙","栗棕","深褐","浅粉","蔷薇","砖红","杏橙","金黄","麦芽","嫩叶","草绿","松绿","湖青","天蓝","晴蓝","海蓝","靛蓝","紫罗兰","淡紫"};
template<class C> RGB lab(const C& rgb) {
    RGB linear{};
    for(int i=0;i<3;++i){double x=rgb[i]/255.;linear[i]=x>.04045?std::pow((x+.055)/1.055,2.4):x/12.92;}
    auto [r,g,b]=linear;
    auto f=[](double x){constexpr double d=6./29;return x>d*d*d?std::cbrt(x):x/(3*d*d)+4./29;};
    double x=f((.4124564*r+.3575761*g+.1804375*b)/.95047);
    double y=f(.2126729*r+.7151522*g+.072175*b);
    double z=f((.0193339*r+.119192*g+.9503041*b)/1.08883);
    return {116*y-16,500*(x-y),200*(y-z)};
}
inline std::string code(int index) {return (index<9?"0":"")+std::to_string(index+1);}
inline std::string hex(const Swatch& c) {
    std::ostringstream s;s<<'#'<<std::hex<<std::uppercase<<std::setfill('0');
    for(int n:c) s<<std::setw(2)<<n;
    return s.str();
}
inline void beadSheets(const std::filesystem::path& path,int w,int h,const std::vector<int>& ids,const std::array<int,24>& counts) {
    std::ostringstream html,csv;
    html<<"<!doctype html><html lang='zh-CN'><meta charset='utf-8'><title>拼豆图纸</title><style>"
        <<"@page{size:A4 portrait;margin:12mm}body{font:12px sans-serif;color:#20202a}h1{font-size:20px}table{border-collapse:collapse}td,th{padding:0;text-align:center;width:6.3mm;height:6.3mm;border:1px solid #888;font:10px monospace}section{break-after:page}section:last-child{break-after:auto}td{print-color-adjust:exact;-webkit-print-color-adjust:exact}</style><body>";
    csv<<"\xEF\xBB\xBF"<<"色号,颜色,十六进制,数量\r\n";
    for(int i=0;i<24;++i) if(counts[i]) csv<<code(i)<<","<<beadNames[i]<<","<<hex(palette[i])<<","<<counts[i]<<"\r\n";
    for(int top=0;top<h;top+=32) for(int left=0;left<w;left+=24) {
        html<<"<section class=\"sheet\"><h1>拼豆图纸 · "<<w<<" × "<<h<<" 格</h1><p>第 "<<top+1<<"–"<<std::min(top+32,h)<<" 行，第 "<<left+1<<"–"<<std::min(left+24,w)<<" 列。按格内色号取豆。</p><table><tr><th></th>";
        for(int x=left;x<std::min(left+24,w);++x) html<<"<th scope=\"col\">"<<x+1<<"</th>";
        html<<"</tr>";
        for(int y=top;y<std::min(top+32,h);++y) {
            html<<"<tr><th scope=\"row\">"<<y+1<<"</th>";
            for(int x=left;x<std::min(left+24,w);++x) {
                int i=ids[y*w+x];auto c=palette[i];int lum=c[0]*299+c[1]*587+c[2]*114;
                html<<"<td style=\"background:"<<hex(c)<<";color:"<<(lum<129000?"#fff":"#171717")<<"\">"<<code(i)<<"</td>";
            }
            html<<"</tr>";
        }
        html<<"</table></section>";
    }
    html<<"</body></html>";
    writeText(path/L"材料清单.csv",csv.str());writeText(path/L"拼豆图纸.html",html.str());
}
inline Result beads(const Request& r,const Image& a) {
    int w=param(r,L"width",40,8,160),limit=param(r,L"colors",12,2,24);
    int crop=param(r,L"crop",0,0,3),brush=param(r,L"brush",1,1,24);
    double ratios[]={1,1,.75,4./3};
    Span s=crop?centered(a,ratios[crop]):Span{0,0,double(a.w),double(a.h)};
    int h=std::max(1,int(std::lround(w*s.h/s.w)));
    if(h>320) throw std::runtime_error("图纸超过 320 行，请减小格数或选择裁剪比例");
    auto ax=axis(a.w,w,s.x,s.w,true),ay=axis(a.h,h,s.y,s.h,true);
    std::array<RGB,24> swatches{};
    std::transform(palette.begin(),palette.end(),swatches.begin(),[](const auto& c){return lab(c);});
    std::vector<int> ids(w*h);std::vector<std::array<double,24>> dist(w*h);
    std::array<bool,24> available{};
    for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
        RGB mean{};
        for(auto v:ay.taps[y]) for(auto u:ax.taps[x]) {
            auto p=pixel(a,u.src,v.src); for(int k=0;k<3;++k) mean[k]+=v.weight*u.weight*p[k];
        }
        auto c=lab(mean);auto& d=dist[y*w+x];
        for(int i=0;i<24;++i) for(int k=0;k<3;++k) d[i]+=(c[k]-swatches[i][k])*(c[k]-swatches[i][k]);
        ids[y*w+x]=int(std::min_element(d.begin(),d.end())-d.begin());available[ids[y*w+x]]=true;
    }
    if(std::count(available.begin(),available.end(),true)>limit) {
        std::vector<double> best(ids.size(),1e30);
        for(int n=0;n<limit;++n) {
            int chosen=-1;double bestCost=1e100;
            for(int i=0;i<24;++i) if(available[i]) {
                double cost=0;for(size_t cell=0;cell<ids.size();++cell) cost+=std::min(best[cell],dist[cell][i]);
                if(cost<bestCost){chosen=i;bestCost=cost;}
            }
            available[chosen]=false;
            for(size_t cell=0;cell<ids.size();++cell) if(dist[cell][chosen]<best[cell]) {
                best[cell]=dist[cell][chosen];ids[cell]=chosen;
            }
        }
    }
    // Imported v3 plans store sparse cell corrections (1-based row, column,
    // permanent palette code). New edits remain independently undoable.
    if(r.kernel.size()%3) throw std::runtime_error("迁移图纸的补色数据不完整");
    for(size_t i=0;i<r.kernel.size();i+=3) {
        double row=r.kernel[i],col=r.kernel[i+1],color=r.kernel[i+2];
        if(!std::isfinite(row)||!std::isfinite(col)||!std::isfinite(color)||color<1||color>24)
            throw std::runtime_error("迁移图纸的色号无效");
        if(row>=1&&row<=h&&col>=1&&col<=w) ids[(int(row)-1)*w+int(col)-1]=int(color)-1;
    }
    for(size_t i=0;i<r.points.size()/2;++i) {
        double fx=(r.points[2*i]*(a.w-1)+.5-s.x)/s.w,fy=(r.points[2*i+1]*(a.h-1)+.5-s.y)/s.h;
        if(fx<0||fx>1||fy<0||fy>1) continue;
        int x=std::clamp(int(fx*w),0,w-1),y=std::clamp(int(fy*h),0,h-1);
        ids[y*w+x]=param(r,L"edit_"+std::to_wstring(i),brush,1,24)-1;
    }
    int zoom=std::clamp(720/std::max(w,h),2,18);
    Result out;out.image=make(w*zoom,h*zoom);
    std::array<int,24> counts{};
    for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
        const int id=ids[y*w+x];counts[id]++;
        for(int j=0;j<zoom;++j) for(int i=0;i<zoom;++i) {
            auto* dst=pixel(out.image,x*zoom+i,y*zoom+j);
            for(int k=0;k<3;++k) dst[k]=Byte(palette[id][k]);
        }
    }
    if(!r.output.empty()) beadSheets(r.output,w,h,ids,counts);
    out.note=std::to_wstring(w)+L" × "+std::to_wstring(h)+L" 格，共 "+std::to_wstring(w*h)+L" 颗，使用 "+
        std::to_wstring(std::count_if(counts.begin(),counts.end(),[](int n){return n>0;}))+L" 色。套件含分块编号图纸（HTML）和材料清单（CSV）。";
    return out;
}
}
