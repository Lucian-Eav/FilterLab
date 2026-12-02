#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <wincodec.h>
#include <wrl/client.h>
#include "sampling_pixels.hpp"

namespace fl::sampling {
inline void wicCheck(HRESULT result) {
    if(FAILED(result)) throw std::runtime_error("无法编码导出图像，请检查目标文件夹及可用磁盘空间");
}
// Straight alpha keeps the printable black bars and clear gaps distinct.
inline void saveGrating(const std::filesystem::path& path,const Image& a,int stripe) {
    struct Apartment {
        HRESULT status=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
        ~Apartment(){if(SUCCEEDED(status)) CoUninitialize();}
    } apartment;
    if(apartment.status!=RPC_E_CHANGED_MODE) wicCheck(apartment.status);
    using Microsoft::WRL::ComPtr;
    ComPtr<IWICImagingFactory> factory; ComPtr<IWICStream> stream;
    ComPtr<IWICBitmapEncoder> writer; ComPtr<IWICBitmapFrameEncode> frame;
    wicCheck(CoCreateInstance(CLSID_WICImagingFactory,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&factory)));
    wicCheck(factory->CreateStream(&stream));
    wicCheck(stream->InitializeFromFilename(path.c_str(),GENERIC_WRITE));
    wicCheck(factory->CreateEncoder(GUID_ContainerFormatPng,nullptr,&writer));
    wicCheck(writer->Initialize(stream.Get(),WICBitmapEncoderNoCache));
    wicCheck(writer->CreateNewFrame(&frame,nullptr)); wicCheck(frame->Initialize(nullptr));
    wicCheck(frame->SetSize(a.w,a.h));
    WICPixelFormatGUID actual=GUID_WICPixelFormat32bppBGRA;
    wicCheck(frame->SetPixelFormat(&actual));
    if(!IsEqualGUID(actual,GUID_WICPixelFormat32bppBGRA)) throw std::runtime_error("Windows 编码器不支持透明光栅");
    std::vector<Byte> row(size_t(a.w)*4);
    for(int x=0;x<a.w;++x) row[x*4+3]=(x/stripe)%2?255:0;
    for(int y=0;y<a.h;++y)
        wicCheck(frame->WritePixels(1,UINT(row.size()),UINT(row.size()),row.data()));
    wicCheck(frame->Commit());wicCheck(writer->Commit());
}
inline std::string decimal(double v,int digits=6) {
    std::ostringstream s;s.imbue(std::locale::classic());s<<std::fixed<<std::setprecision(digits)<<v;return s.str();
}
inline void cardPdf(const std::filesystem::path& path,const Image& base,int stripe,double widthMM) {
    constexpr double pt=72./25.4;
    double heightMM=widthMM*base.h/base.w;
    if(heightMM>236.000001) throw std::runtime_error("卡片高度超出 A4 纸，请减小成品宽度");
    std::ofstream f(path,std::ios::binary);f.exceptions(std::ios::badbit|std::ios::failbit);
    f.imbue(std::locale::classic()); f<<"%PDF-1.4\n";
    std::array<std::streamoff,9> offsets{};
    auto start=[&](int id){offsets[id]=f.tellp();f<<id<<" 0 obj\n";};
    auto object=[&](int id,const std::string& text){start(id); f<<text<<"\nendobj\n";};
    object(1,"<< /Type /Catalog /Pages 2 0 R /ViewerPreferences << /PrintScaling /None >> >>");
    object(2,"<< /Type /Pages /Count 2 /Kids [3 0 R 4 0 R] >>");
    for(int i=0;i<2;++i) object(i+3,"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 "+decimal(210*pt)+" "+decimal(297*pt)+"] /Resources << /Font << /F1 5 0 R >> /XObject << /Img 6 0 R >> >> /Contents "+std::to_string(i+7)+" 0 R >>");
    object(5,"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>");
    // PDF accepts raw RGB scanlines. This preserves every source byte and
    // does not require an external PDF program, printer driver or runtime.
    start(6);
    f<<"<< /Type /XObject /Subtype /Image /Width "<<base.w<<" /Height "<<base.h
     <<" /ColorSpace /DeviceRGB /BitsPerComponent 8 /Interpolate false /Length "<<base.rgb.size()<<" >>\nstream\n";
    f.write(reinterpret_cast<const char*>(base.rgb.data()),base.rgb.size());f<<"\nendstream\nendobj\n";
    double x=(210-widthMM)*pt/2,y=(257-heightMM)*pt,w=widthMM*pt,h=heightMM*pt;
    for(int page=0;page<2;++page) {
        std::ostringstream s;s.imbue(std::locale::classic());s<<std::fixed<<std::setprecision(7);
        auto text=[&](double xpos,double ypos,int size,const std::string& words){
            s<<"BT /F1 "<<size<<" Tf "<<xpos<<" "<<ypos<<" Td ("<<words<<") Tj ET\n";
        };
        text(18*pt,279*pt,18,page?"02  /  GRATING - PRINT ON TRANSPARENCY":"01  /  BASE - PRINT ON PAPER");
        text(18*pt,270*pt,10,"A4  /  Print actual size 100%  /  "+decimal(widthMM,2)+" x "+decimal(heightMM,2)+" mm  /  Slide "+decimal(widthMM*stripe/base.w,3)+" mm");
        if(!page) s<<"q "<<w<<" 0 0 "<<h<<" "<<x<<" "<<y<<" cm /Img Do Q\n";
        else for(int col=stripe;col<base.w;col+=2*stripe) {
            s<<x+w*col/base.w<<" "<<y<<" "<<w*std::min(stripe,base.w-col)/base.w<<" "<<h<<" re f\n";
        }
        auto line=[&](double a,double b,double c,double d){s<<a<<" "<<b<<" m "<<c<<" "<<d<<" l S\n";};
        s<<"0 G 0.45 w\n";
        for(int i=0;i<2;++i) for(int j=0;j<2;++j) {
            double a=x+i*w,b=y+j*h,dx=(2*i-1)*pt,dy=(2*j-1)*pt;
            line(a+dx,b,a+3*dx,b);line(a,b+dy,a,b+3*dy);
        }
        line(18*pt,12*pt,68*pt,12*pt);
        for(int i=0;i<=10;++i) line((18+i*5)*pt,12*pt,(18+i*5)*pt,(i%2?13.6:15)*pt);
        text(72*pt,12*pt,9,"50 mm calibration");
        auto data=s.str();start(7+page);f<<"<< /Length "<<data.size()<<" >>\nstream\n"<<data<<"\nendstream\nendobj\n";
    }
    auto tail=f.tellp();f<<"xref\n0 9\n0000000000 65535 f \n";
    for(int i=1;i<=8;++i) f<<std::setfill('0')<<std::setw(10)<<offsets[i]<<" 00000 n \n";
    f<<"trailer\n<< /Size 9 /Root 1 0 R >>\nstartxref\n"<<tail<<"\n%%EOF\n";f.close();
}
inline Result card(const Request& r,const Image& a) {
    if(r.inputs.size()<2) throw std::runtime_error("请添加第二张照片，按导入顺序分别作为 A 和 B");
    auto& b=r.inputs[1]; int stripe=param(r,L"stripe",4,1,128),offset=param(r,L"offset",0,0,256);
    double widthMM=value(r,L"mm",100);
    if(!std::isfinite(widthMM)||widthMM<1||widthMM>180) throw std::runtime_error("成品宽度须在 1 至 180 毫米之间");
    Image base=a;double scale=std::max(double(a.w)/b.w,double(a.h)/b.h);
    for(int y=0;y<a.h;++y) for(int x=0;x<a.w;++x) if((x/stripe)%2) {
        put(base,x,y,bilinear(b,(x+.5-a.w*.5)/scale+b.w*.5-.5,(y+.5-a.h*.5)/scale+b.h*.5-.5));
    }
    Result out;out.image=base;int view=param(r,L"view",0,0,1);
    if(!view) for(int y=0;y<a.h;++y) for(int x=0;x<a.w;++x) {
        int mod=(x-offset)%(2*stripe); if(mod<0) mod+=2*stripe;
        if(mod>=stripe) std::fill_n(pixel(out.image,x,y),3,Byte{0});
    }
    if(!r.output.empty()) {
        cardPdf(r.output/L"变画卡_A4.pdf",base,stripe,widthMM);
        saveGrating(r.output/L"透明光栅.png",base,stripe);
        writeText(r.output/L"打印说明.txt",u8"打印 PDF 的第 1 页到白纸、第 2 页到透明胶片。使用 A4、100% 实际大小并关闭适合页面。先核对 50 毫米刻度，再沿四角标记裁切。两层对齐时看到 A，横向平移一条纹宽时看到 B。\r\n");
    }
    out.extras.emplace_back(L"交错底图.png",std::move(base));
    std::wostringstream note;note<<L"光栅偏移 "<<offset<<L" px。滑动 "<<std::fixed<<std::setprecision(2)
        <<widthMM*stripe/a.w<<L" mm 切换 A/B。整套导出包含双页 A4 打印 PDF 和透明光栅 PNG。";out.note=note.str();
    return out;
}
}
