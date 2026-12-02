#pragma once
#include "sampling_pixels.hpp"

namespace fl::sampling {
struct Point { double x,y; };
struct Quad {
    std::array<Point,4> p;
    double g,h;
    int width,height;
    Point project(double u,double v) const {
        double q=1+g*u+h*v;
        return {
            (p[0].x+(p[1].x*(1+g)-p[0].x)*u+(p[3].x*(1+h)-p[0].x)*v)/q,
            (p[0].y+(p[1].y*(1+g)-p[0].y)*u+(p[3].y*(1+h)-p[0].y)*v)/q};
    }
};
inline Quad geometry(const Request& r,const Image& a) {
    if(a.w<2||a.h<2) throw std::runtime_error("扫描照片宽、高均须至少为 2 像素");
    std::array<Point,4> p{{{0,0},{1,0},{1,1},{0,1}}};
    if(!r.points.empty()) {
        if(r.points.size()!=8) throw std::runtime_error("请按左上、右上、右下、左下依次选择四角");
        for(int i=0;i<4;++i) p[i]={r.points[2*i],r.points[2*i+1]};
    }
    for(auto& pt:p) {pt.x*=a.w-1;pt.y*=a.h-1;}
    std::array<Point,4> edge{};std::array<double,4> len{};
    for(int i=0;i<4;++i) {
        auto next=p[(i+1)%4];edge[i]={next.x-p[i].x,next.y-p[i].y};len[i]=std::hypot(edge[i].x,edge[i].y);
    }
    for(int i=0;i<4;++i) {
        auto e=edge[i],n=edge[(i+1)%4];
        if(len[i]<.9||e.x*n.y-e.y*n.x<=.0001*len[i]*len[(i+1)%4])
            throw std::runtime_error("四角过近或纸边交叉，请按顺时针重新选择");
    }
    if(p[0].y+p[1].y>=p[2].y+p[3].y || p[0].x+p[3].x>=p[1].x+p[2].x)
        throw std::runtime_error("四角顺序应为左上、右上、右下、左下");
    double dx1=p[1].x-p[2].x, dx2=p[3].x-p[2].x,dx3=p[0].x-p[1].x+p[2].x-p[3].x;
    double dy1=p[1].y-p[2].y, dy2=p[3].y-p[2].y,dy3=p[0].y-p[1].y+p[2].y-p[3].y;
    double det=dx1*dy2-dx2*dy1;
    double g=(dx3*dy2-dx2*dy3)/det,h=(dx1*dy3-dx3*dy1)/det;
    double naturalW=1+(len[0]+len[2])*.5,naturalH=1+(len[1]+len[3])*.5;
    int format=param(r,L"format",0,0,2),longEdge=param(r,L"edge",0,0,12000);
    if(longEdge==1) throw std::runtime_error("输出长边最少 2 像素，输入 0 使用原始长度");
    if(!longEdge) longEdge=int(std::lround(std::max(naturalW,naturalH)));
    double ratio=format==0?naturalW/naturalH:format==1?210./297:297./210;
    return {p,g,h,std::max(2,int(std::lround(longEdge*std::min(ratio,1.)))),
                  std::max(2,int(std::lround(longEdge*std::min(1./ratio,1.))))};
}
inline std::vector<double> illumination(const Image& a,const Quad& q,int w,int h) {
    std::vector<double> shade(size_t(w)*h), next(shade.size());
    for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
        auto pt=q.project(double(x)/(w-1),double(y)/(h-1));auto c=bilinear(a,pt.x,pt.y);
        shade[y*w+x]=c[0]*.2126+c[1]*.7152+c[2]*.0722;
    }
    // A 7x7 grayscale closing fills ink strokes before the Gaussian passes.
    for(int pass=0;pass<4;++pass) {
        for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
            double acc=pass<2?0:255;
            for(int k=-3;k<=3;++k) {
                int xx=std::clamp(x+(pass%2?0:k),0,w-1),yy=std::clamp(y+(pass%2?k:0),0,h-1);
                acc=pass<2?std::max(acc,shade[yy*w+xx]):std::min(acc,shade[yy*w+xx]);
            }
            next[y*w+x]=acc;
        }
        shade.swap(next);
    }
    std::array<double,7> kernel{};
    for(int i=-3;i<=3;++i) kernel[i+3]=std::exp(-i*i/8.);
    double sum=std::accumulate(kernel.begin(),kernel.end(),0.);
    for(int pass=0;pass<6;++pass) {
        for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
            double acc=0;
            for(int k=-3;k<=3;++k) {
                int xx=std::clamp(x+(pass%2?0:k),0,w-1),yy=std::clamp(y+(pass%2?k:0),0,h-1);
                acc+=kernel[k+3]*shade[yy*w+xx];
            }
            next[y*w+x]=acc/sum;
        }
        shade.swap(next);
    }
    return shade;
}
inline Result scan(const Request& r,const Image& a) {
    const Quad q=geometry(r,a);
    bool shadow=param(r,L"shadow",1,0,1)!=0;
    int tw=std::max(2,int(std::lround(180.*q.width/std::max(q.height,q.width))));
    int th=std::max(2,int(std::lround(180.*q.height/std::max(q.height,q.width))));
    auto shade=shadow?illumination(a,q,tw,th):std::vector<double>{};
    Result out;out.image=make(q.width,q.height);
    for(int y=0;y<q.height;++y) for(int x=0;x<q.width;++x) {
        double u=double(x)/(q.width-1),v=double(y)/(q.height-1);
        auto pt=q.project(u,v);auto c=bilinear(a,pt.x,pt.y);
        if(shadow) {
            double xx=u*(tw-1),yy=v*(th-1);int ix=int(xx),iy=int(yy);
            int right=std::min(ix+1,tw-1),bottom=std::min(iy+1,th-1);
            double dx=xx-ix,dy=yy-iy;
            double light=(shade[iy*tw+ix]*(1-dx)+shade[iy*tw+right]*dx)*(1-dy)
                        +(shade[bottom*tw+ix]*(1-dx)+shade[bottom*tw+right]*dx)*dy;
            for(auto& v2:c) v2*=244.8/std::max(40.8,light);
        }
        put(out.image,x,y,c);
    }
    out.note=L"透视校正 "+std::to_wstring(q.width)+L" × "+std::to_wstring(q.height)+
        (shadow?L" px，已均衡纸张阴影。":L" px，保留原始照明。");
    return out;
}
}
