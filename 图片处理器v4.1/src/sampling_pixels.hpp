#pragma once
#include "engine.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <numeric>
#include <sstream>
#include <stdexcept>

namespace fl::sampling {
using RGB = std::array<double,3>;
using Byte = unsigned char;
inline Byte u8(double x) { return static_cast<Byte>(std::clamp(x + .5,0.,255.)); }
inline int param(const Request& r,const std::wstring& id,int def,int low,int high) {
    const double v = value(r,id,def);
    if (!std::isfinite(v) || v < low || v > high) throw std::runtime_error("参数超出允许范围");
    return static_cast<int>(std::lround(v));
}
inline Image make(int w,int h,int fill=0) {
    if(w<1 || h<1 || static_cast<uint64_t>(w)*h>100000000) throw std::runtime_error("输出图像尺寸过大或为空");
    return {w,h,std::vector<Byte>(static_cast<size_t>(w)*h*3,static_cast<Byte>(fill))};
}
inline const Byte* pixel(const Image& a,int x,int y) {return a.rgb.data()+3*(size_t(y)*a.w+x);}
inline Byte* pixel(Image& a,int x,int y) {return a.rgb.data()+3*(size_t(y)*a.w+x);}
inline void put(Image& a,int x,int y,const RGB& c) {
    auto* p=pixel(a,x,y); for(int k=0;k<3;++k) p[k]=u8(c[k]);
}
inline RGB bilinear(const Image& a,double x,double y) {
    x=std::clamp(x,0.,double(a.w-1)); y=std::clamp(y,0.,double(a.h-1));
    int ix=int(x),iy=int(y),jx=std::min(ix+1,a.w-1),jy=std::min(iy+1,a.h-1);
    const auto *tl=pixel(a,ix,iy),*tr=pixel(a,jx,iy),*bl=pixel(a,ix,jy),*br=pixel(a,jx,jy);
    double dx=x-ix,dy=y-iy; RGB out{};
    for(int k=0;k<3;++k) out[k]=(tl[k]*(1-dx)+tr[k]*dx)*(1-dy)+(bl[k]*(1-dx)+br[k]*dx)*dy;
    return out;
}
struct Span {double x,y,w,h;};
struct Tap {int src; double weight;};
struct Axis {std::vector<std::vector<Tap>> taps; std::vector<int> nearest;};
// A destination cell covers [left,right] in source coordinates. A source
// pixel i covers [i,i+1]. Small enlargement footprints can use interpolation.
inline Axis axis(int n,int m,double origin,double span,bool boxAlways) {
    Axis a; a.taps.resize(m); a.nearest.resize(m); double step=span/m;
    for(int j=0;j<m;++j) {
        double left=std::clamp(origin+j*step,0.,double(n)),right=std::clamp(origin+(j+1)*step,0.,double(n));
        double center=(left+right)*.5;
        a.nearest[j]=std::clamp(int(std::floor(center)),0,n-1);
        if(!boxAlways && step<=1) {
            double coord=std::clamp(center-.5,0.,double(n-1));
            int i=int(coord); double frac=coord-i;
            a.taps[j].push_back({i,1-frac});
            if(frac>0) a.taps[j].push_back({i+1,frac});
        } else {
            for(int i=std::max(0,int(std::floor(left)));i<std::min(n,int(std::ceil(right)));++i){
                double length=std::min(right,i+1.)-std::max(left,double(i));
                if(length>0) a.taps[j].push_back({i,length/(right-left)});
            }
        }
    }
    return a;
}
inline Image resize(const Image& a,int w,int h,Span s,bool boxAlways=false,Image* direct=nullptr) {
    auto ax=axis(a.w,w,s.x,s.w,boxAlways),ay=axis(a.h,h,s.y,s.h,boxAlways);
    Image out=make(w,h);
    if(direct) *direct=make(w,h);
    for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
        RGB sum{};
        for(const Tap& v:ay.taps[y]) for(const Tap& u:ax.taps[x]) {
            const auto* p=pixel(a,u.src,v.src); double weight=u.weight*v.weight;
            for(int k=0;k<3;++k) sum[k]+=p[k]*weight;
        }
        put(out,x,y,sum);
        if(direct) std::copy_n(pixel(a,ax.nearest[x],ay.nearest[y]),3,pixel(*direct,x,y));
    }
    return out;
}
inline Span centered(const Image& a,double ratio) {
    double w=std::min(double(a.w),a.h*ratio),h=w/ratio;
    return {(a.w-w)/2,(a.h-h)/2,w,h};
}
inline void checkPoints(const Request& r) {
    if(r.points.size()%2 || std::any_of(r.points.begin(),r.points.end(),[](double n){return !std::isfinite(n)||n<0||n>1;}))
        throw std::runtime_error("选点应位于图像范围内");
}
inline void check(const Image& a) {
    if(a.w<1 || a.h<1 || a.rgb.size()!=static_cast<uint64_t>(a.w)*a.h*3) throw std::runtime_error("图像像素不完整");
}
inline void writeText(const std::filesystem::path& path,const std::string& text) {
    std::ofstream f(path,std::ios::binary); f.exceptions(std::ios::badbit|std::ios::failbit);f<<text;
    f.close();
}
inline void blit(Image& out,const Image& in,int left,int top) {
    for(int y=0;y<in.h;++y) std::copy_n(pixel(in,0,y),size_t(in.w)*3,pixel(out,left,top+y));
}
}
