// Native counterparts of fl_photo_samples, fl_stripe_samples, fl_phase_*,
// fl_thumb_render, fl_bead_*, fl_scan_* and fl_barrier_* from v3.4.1.
#include "sampling_print.hpp"
#include "sampling_beads.hpp"
#include "sampling_scan.hpp"
#include <complex>

namespace fl::sampling {
constexpr double pi=3.14159265358979323846;

inline void line(Image& a,int x,int y,int endX,int endY,const RGB& c) {
    int dx=std::abs(endX-x),sx=x<endX?1:-1,dy=-std::abs(endY-y),sy=y<endY?1:-1;
    int err=dx+dy;
    for(;;) {
        if(x>=0&&x<a.w&&y>=0&&y<a.h) put(a,x,y,c);
        if(x==endX&&y==endY) break;
        int twice=2*err;
        if(twice>=dy){err+=dy;x+=sx;}
        if(twice<=dx){err+=dx;y+=sy;}
    }
}
Result stripes(const Request& r) {
    int exponent=param(r,L"power",2,0,5),step=1<<exponent,count=256/step;
    std::array<int,2> freq={param(r,L"a",24,0,128),param(r,L"b",40,0,128)};
    std::array<int,2> peaks{};
    std::array<std::array<double,256>,2> waves{};
    const std::array<RGB,2> ink{{{103,228,212},{255,188,97}}};
    const RGB grid{91,99,113};
    Image chart=make(800,372,28);
    // Each row compares a 256-column original (left) to the held samples
    // (right). Plots use the full-width DFT and the left 32+ source pixels.
    int span=std::min(255,std::max(32,4*step));
    for(int x0:{10,410}) {
        for(int tick=0;tick<=4;++tick) line(chart,x0,350-tick*35,x0+376,350-tick*35,grid);
        line(chart,x0,205,x0,350,grid);
    }
    for(int j=0;j<2;++j) {
        for(int x=0;x<256;++x) {
            int phase=(x*freq[j])%256;
            waves[j][x]=.5+.5*std::cos(2*pi*std::min(phase,256-phase)/256);
        }
        for(int half=0;half<2;++half) {
            int x0=half?407:8,y0=9+j*91;
            for(int x=0;x<385;++x) {
                int source=x*256/385;if(half) source=(source/step)*step;
                double v=255*waves[j][source];
                for(int y=y0;y<y0+78;++y) put(chart,x0+x,y,{v,v,v});
            }
        }
        auto profileY=[&](int x){return 350-int(std::lround(140*waves[j][x]));};
        for(int x=1;x<=span;++x) line(chart,10+376*(x-1)/span,profileY(x-1),10+376*x/span,profileY(x),ink[j]);
        for(int x=0;x<=span;x+=step) {
            int cx=10+376*x/span,cy=profileY(x);
            line(chart,cx-2,cy-2,cx+2,cy+2,ink[j]);line(chart,cx-2,cy+2,cx+2,cy-2,ink[j]);
        }
        double strongest=-1;
        for(int k=0;k<=count/2;++k) {
            std::complex<double> z{};
            for(int n=0;n<count;++n) z+=(waves[j][n*step]-.5)*std::polar(1.,-2*pi*k*n/count);
            double amp=std::abs(z)/count*(k==0||k==count/2?1:2);
            if(amp>strongest){strongest=amp;peaks[j]=k;}
            int cx=410+376*k/(count/2),cy=350-int(std::lround(280*amp));
            line(chart,cx+j,350,cx+j,cy,ink[j]);
            if(amp>.005) line(chart,cx-3,cy,cx+3,cy,ink[j]);
        }
    }
    bool coincident=true;for(int x=0;x<256;x+=step) if(std::abs(waves[0][x]-waves[1][x])>1e-12) coincident=false;
    Result out;out.image=std::move(chart);
    out.note=L"上两行是 A、B 条纹，左原图、右抽样。下方是剖面与单边频谱。步长 "+std::to_wstring(step)+
        L" px，奈奎斯特频率 "+std::to_wstring(count/2)+L"，峰值 A/B = "+std::to_wstring(peaks[0])+L"/"+
        std::to_wstring(peaks[1])+L" 周期/图宽。"+(coincident?L"两组采样点重合。":L"两组采样点不同。");
    return out;
}
Result photoSampling(const Request& r,const Image& a) {
    int left=0,top=0,right=a.w-1,bottom=a.h-1,step=param(r,L"step",4,1,16);
    if(!r.points.empty()){
        if(r.points.size()!=4) throw std::runtime_error("请在原图上选取矩形的两个对角");
        int x1=int(std::lround(r.points[0]*(a.w-1))),x2=int(std::lround(r.points[2]*(a.w-1)));
        int y1=int(std::lround(r.points[1]*(a.h-1))),y2=int(std::lround(r.points[3]*(a.h-1)));
        left=std::min(x1,x2);right=std::max(x1,x2);top=std::min(y1,y2);bottom=std::max(y1,y2);
    }
    int w=1+(right-left)/step,h=1+(bottom-top)/step;
    Image direct=make(w,h),filtered=make(w,h);
    double sigma=.6*step;int radius=step==1?0:int(std::ceil(3*sigma));
    std::vector<double> kernel(2*radius+1);double sum=0;
    for(int i=-radius;i<=radius;++i) sum+=kernel[i+radius]=std::exp(-.5*i*i/(sigma*sigma));
    for(double& v:kernel) v/=sum;
    // Ring buffer computes each horizontally filtered scanline once per
    // occurrence. Clamp to the source photo edge, including outside the ROI.
    int capacity=2*radius+1,last=top-radius-1;
    std::vector<RGB> ring(size_t(w)*capacity);
    auto slot=[&](int sy){int n=sy%capacity;return (n<0?n+capacity:n)*size_t(w);};
    for(int y=0;y<h;++y) {
        int center=top+y*step;
        while(last<center+radius) {
            ++last;int sy=std::clamp(last,0,a.h-1);
            for(int x=0;x<w;++x) {
                RGB v{};for(int j=-radius;j<=radius;++j) {
                    auto p=pixel(a,std::clamp(left+x*step+j,0,a.w-1),sy);
                    for(int k=0;k<3;++k) v[k]+=p[k]*kernel[j+radius];
                }
                ring[slot(last)+x]=v;
            }
        }
        for(int x=0;x<w;++x) {
            std::copy_n(pixel(a,left+x*step,center),3,pixel(direct,x,y));
            RGB v{};for(int j=-radius;j<=radius;++j) for(int k=0;k<3;++k)
                v[k]+=ring[slot(center+j)+x][k]*kernel[j+radius];
            put(filtered,x,y,v);
        }
    }
    Result out;
    int view=param(r,L"view",0,0,2);
    if(view==0){out.image=make(2*w+1,h,128);blit(out.image,direct,0,0);blit(out.image,filtered,w+1,0);}
    else out.image=view==1?direct:filtered;
    out.extras.emplace_back(L"直接抽样.png",std::move(direct));
    out.extras.emplace_back(L"低通后抽样.png",std::move(filtered));
    out.note=L"直接抽样（左）与高斯低通后抽样（右）使用同一组 "+std::to_wstring(w)+L" × "+std::to_wstring(h)+
        L" 采样点。步长 "+std::to_wstring(step)+L" px。";
    return out;
}
Image join(const std::vector<Image>& tiles,int step) {
    if(int(tiles.size())!=step*step) throw std::runtime_error("请按行优先顺序提供全部相位图");
    int w=0,h=0;for(int i=0;i<step;++i){w+=tiles[i].w;h+=tiles[i*step].h;}
    Image out=make(w,h);
    for(int y=0;y<step;++y) for(int x=0;x<step;++x) {
        const auto& tile=tiles[y*step+x];
        if(tile.w!=(w+step-1-x)/step||tile.h!=(h+step-1-y)/step)
            throw std::runtime_error("相位图尺寸或导入次序不正确");
        for(int j=0;j<tile.h;++j) for(int i=0;i<tile.w;++i)
            std::copy_n(pixel(tile,i,j),3,pixel(out,x+i*step,y+j*step));
    }
    return out;
}
Result phase(const Request& r,const Image& a) {
    int rounds=param(r,L"rounds",1,1,2),step=1<<rounds;
    Result out;
    if(param(r,L"join",0,0,1)) {
        out.image=join(r.inputs,step);out.note=L"已按行列相位将全部输入交织回原尺寸。";return out;
    }
    if(a.w<step||a.h<step) throw std::runtime_error("图像宽、高均须大于或等于采样步长");
    std::vector<Image> tiles;Image mosaic=make(a.w+(step-1)*2,a.h+(step-1)*2,96);
    int top=0;
    for(int y=0;y<step;++y) {
        int left=0,th=(a.h+step-1-y)/step;
        for(int x=0;x<step;++x) {
            int tw=(a.w+step-1-x)/step;
            auto tile=make(tw,th);
            for(int j=0;j<th;++j) for(int i=0;i<tw;++i)
                std::copy_n(pixel(a,x+i*step,y+j*step),3,pixel(tile,i,j));
            blit(mosaic,tile,left,top);left+=tw+2;
            tiles.push_back(std::move(tile));
        }
        top+=th+2;
    }
    auto joined=join(tiles,step);bool exact=joined.rgb==a.rgb;
    for(int i=0;i<step*step;++i) out.extras.emplace_back(L"phase_r"+std::to_wstring(1+i/step)+L"_c"+
        std::to_wstring(1+i%step)+L".png",std::move(tiles[i]));
    int view=param(r,L"view",0,0,17);
    if(view==0) out.image=std::move(mosaic);
    else if(view==17)out.image=joined;
    else if(view<=step*step)out.image=out.extras[view-1].second;
    else throw std::runtime_error("当前分解轮数下没有该相位");
    out.extras.emplace_back(L"joined.png",std::move(joined));
    out.note=std::to_wstring(step*step)+L" 个相位各保存原始像素。"+(exact?L"重组与原图逐字节相同。":L"重组存在差异。");
    return out;
}
Result thumbs(const Request& r) {
    const int preset=param(r,L"preset",0,0,3),all=param(r,L"all",0,0,1);
    int mask=param(r,L"mask",0,0,15);if(all) mask=15;else if(!mask)mask=1<<preset;
    const int format=param(r,L"format",0,0,2),view=param(r,L"view",0,0,2);
    Result out;
    int item=0,count=0;
    for(auto& a:r.inputs) {
        ++item;
        for(int p=0;p<4;++p) {
            bool selected=(mask&(1<<p))!=0;
            if(p!=preset && !(selected&&!r.output.empty())) continue;
            bool preview=(item==1&&p==preset);
            if(!preview&&r.output.empty()) continue;
            Span s{0,0,double(a.w),double(a.h)};int w,h;
            if(p<2){double scale=(p==0?320.:640.)/std::max(a.w,a.h);w=std::max(1,int(std::lround(a.w*scale)));h=std::max(1,int(std::lround(a.h*scale)));}
            else{w=p==2?800:1200;h=800;s=centered(a,double(w)/h);}
            Image direct;Image reduced=resize(a,w,h,s,false,preview&&view!=0?&direct:nullptr);
            if(preview){
                if(view==0) out.image=reduced;
                else if(view==1) out.image=std::move(direct);
                else{out.image=make(2*w+1,h,128);blit(out.image,direct,0,0);blit(out.image,reduced,w+1,0);}
            }
            if(!r.output.empty()&&selected) {
                const std::wstring filename=L"图片"+std::to_wstring(item)+L"_"+std::to_wstring(w)+L"x"+std::to_wstring(h);
                if(format!=0) {savePhoto(reduced,r.output/(filename+L".jpg"));++count;}
                if(format!=1) {savePng(reduced,r.output/(filename+L".png"));++count;}
            }
        }
    }
    out.note=r.output.empty()?L"已载入 "+std::to_wstring(r.inputs.size())+L" 张。预览首张，套件按所选规格和格式批量导出。":
            L"已按所选规格和格式导出 "+std::to_wstring(count)+L" 个缩略图文件。";
    return out;
}
}
namespace fl {
std::vector<Tool> samplingTools() {
    const std::wstring s=L"空间采样",m=L"制作与输出";
    return {
        {L"stripes",s,L"条纹采样与混叠",{{L"power",L"步长指数（步长=2ⁿ）",0,5,2},{L"a",L"条纹 A 周期/图宽",0,128,24},{L"b",L"条纹 B 周期/图宽",0,128,40}}},
        {L"photo_sampling",s,L"照片抗混叠",{{L"step",L"采样步长（像素）",1,16,4},{L"view",L"显示 0 对照 / 1 直接 / 2 低通",0,2,0}}},
        {L"phase",s,L"多相拆图与重组",{{L"rounds",L"分解轮数（1/2）",1,2,1},{L"view",L"0 全览 / 1–16 相位 / 17 重组",0,17,0},{L"join",L"从导入的相位图重建（0/1）",0,1,0}}},
        {L"beads",m,L"拼豆图纸与材料清单",{{L"width",L"图纸宽度（格）",8,160,40},{L"colors",L"最多用色",2,24,12},{L"crop",L"裁剪 0 全图 / 1 方 / 2 竖 / 3 横",0,3,0},{L"brush",L"补色笔色号（01–24）",1,24,1}}},
        {L"scan",m,L"纸张四角扫描",{{L"format",L"0 原比例 / 1 A4 竖 / 2 A4 横",0,2,0},{L"edge",L"输出长边（0 为原始）",0,12000,0},{L"shadow",L"校正阴影（0/1）",0,1,1}}},
        {L"thumbs",m,L"批量缩图与封面",{{L"preset",L"规格 0=320 / 1=640 / 2=方800 / 3=横1200",0,3,0},{L"all",L"导出全部四种规格（0/1）",0,1,0},{L"format",L"格式 0 PNG / 1 JPG / 2 两者",0,2,0},{L"view",L"显示 0 低通 / 1 点采样 / 2 对照",0,2,0},{L"mask",L"规格组合 0 当前 / 1,2,4,8 相加",0,15,0}}},
        {L"card",m,L"双图变画卡与打印",{{L"stripe",L"单条宽度（像素）",1,128,4},{L"offset",L"光栅右移（像素）",0,256,0},{L"mm",L"成品宽度（毫米）",1,180,100},{L"view",L"显示 0 光栅叠加 / 1 交错底图",0,1,0}}}
    };
}
Result runSampling(const Request& r) {
    using namespace sampling;
    if(r.id==L"stripes") return stripes(r);
    if(r.inputs.empty()) throw std::runtime_error("请先导入图像");
    for(auto& a:r.inputs) check(a);
    checkPoints(r);const auto& a=r.inputs.front();
    if(r.id==L"phase") return phase(r,a);
    if(r.id==L"photo_sampling") return photoSampling(r,a);
    if(r.id==L"thumbs") return thumbs(r);
    if(r.id==L"beads") return beads(r,a);
    if(r.id==L"card") return card(r,a);
    if(r.id==L"scan") return scan(r,a);
    throw std::runtime_error("未知采样工具");
}
}
