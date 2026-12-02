struct PolePair {double radius,angle;};
std::vector<PolePair> generateKey(std::mt19937& rng,int pairs,bool matlabSequence) {
    auto uniform=[&](){return double(rng())/4294967296.;};
    std::vector<PolePair> key(pairs);
    if(matlabSequence){
        auto rand53=[&](){
            uint32_t high=rng()>>5;
            uint32_t low=rng()>>6;
            return (double(high)*67108864.+low)/9007199254740992.;
        };
        for(auto& pole:key)pole.radius=.82+.12*rand53();
        for(auto& pole:key)pole.angle=pi*(.12+.76*rand53());
    }else{
        for(auto& pole:key)pole={.82+.12*uniform(),pi*(.12+.76*uniform())};
    }
    return key;
}
Field allpassResponse(int n,const std::vector<PolePair>& key,double perturbation){
    Field response(n);
    for(int i=0;i<n;++i){
        auto z=std::polar(1.,-2*pi*signedBin(i,n)/n);Complex h=1;
        for(auto p:key) {
            double rad=std::min(.985,p.radius+perturbation),a=-2*rad*std::cos(p.angle);
            h*=(rad*rad+a*z+z*z)/(1.+a*z+rad*rad*z*z);
        }
        response[i]=h/std::abs(h);
    }return response;
}
constexpr size_t headerSize=24;
void put32(std::vector<unsigned char>& data,size_t at,uint32_t x){
    for(int k=0;k<4;++k)data[at+k]=static_cast<unsigned char>(x>>(8*k));
}
uint32_t get32(const std::vector<unsigned char>& data,size_t at){
    uint32_t x=0;for(int k=0;k<4;++k)x|=uint32_t(data[at+k])<<(8*k);return x;
}
uint32_t checksum(const unsigned char* data,size_t length){
    uint32_t v=2166136261u;for(size_t i=0;i<length;++i){v^=data[i];v*=16777619u;}return v;
}
Image emptyCarrier(int w,int h){
    size_t bytes=headerSize+size_t(w)*h*12,rows=(bytes+size_t(w)*3-1)/(size_t(w)*3);
    if(rows>INT_MAX)throw std::runtime_error("Image too tall.");
    Image packed=canvas(w,int(rows));
    std::memcpy(packed.rgb.data(),"FLAPF32!",8);put32(packed.rgb,8,w);put32(packed.rgb,12,h);put32(packed.rgb,16,2);
    return packed;
}
void readCarrierSize(const Image& packed,int& w,int& h) {
    if(packed.rgb.size()<headerSize||std::memcmp(packed.rgb.data(),"FLAPF32!",8)||(get32(packed.rgb,16)!=1&&get32(packed.rgb,16)!=2))
        throw std::runtime_error(u8"解密需要导出的 phase_cipher.png 原文件。");
    auto storedW=get32(packed.rgb,8),storedH=get32(packed.rgb,12);
    if(!storedW||!storedH||storedW!=uint32_t(packed.w)||storedH>INT_MAX||
       uint64_t(storedW)*storedH>(packed.rgb.size()-headerSize)/12)
        throw std::runtime_error(u8"密文尺寸信息无效。");
    w=int(storedW);h=int(storedH);
    if(get32(packed.rgb,20)!=checksum(packed.rgb.data()+headerSize,size_t(w)*h*12))
        throw std::runtime_error(u8"密文校验失败，请使用原始导出 PNG。");
}
Result allpass(const Request& r,const Image& im,std::vector<Metric>* metrics=nullptr){
    int w=im.w,h=im.h,mode=integer(r,L"mode",0,0,1),pairs=integer(r,L"pairs",14,1,24);
    int seed=integer(r,L"seed",3,0,1000000);
    double delta=option(r,L"delta",.01,0,.08);
    if(mode)readCarrierSize(im,w,h);
    bool matlabSequence=!mode||get32(im.rgb,16)==2;
    std::mt19937 rng(matlabSequence&&seed==0?5489:seed);
    auto row=generateKey(rng,pairs,matlabSequence),col=generateKey(rng,pairs,matlabSequence);
    auto xH=allpassResponse(w,row,0),yH=allpassResponse(h,col,0),wrongX=allpassResponse(w,row,delta),wrongY=allpassResponse(h,col,delta);
    size_t pixels=size_t(w)*h;
    Result out;out.image=canvas(w,h);Image recovered=canvas(w,h),wrong=canvas(w,h),packed;
    bool carrierWanted=!mode&&!metrics;
    if(carrierWanted)packed=emptyCarrier(w,h);
    double energyIn=0,energyOut=0,maxErr=0,minV=1e100,maxV=-1e100,maxMagnitudeErr=0;
    std::vector<float> visual(mode?0:pixels*3);
    for(int c=0;c<3;++c){
        Field a(pixels);
        for(size_t i=0;i<pixels;++i){
            if(mode){
                uint32_t bits=get32(im.rgb,headerSize+4*(3*i+c));float v=0;std::memcpy(&v,&bits,4);
                if(!std::isfinite(v))throw std::runtime_error(u8"密文包含无效浮点数。");
                a[i]=v;
            }else {a[i]=im.rgb[3*i+c];energyIn+=std::norm(a[i]);}
        }
        fft2(a,w,h,false);
        if(!mode){
            for(int y=0;y<h;++y)for(int x=0;x<w;++x){auto i=at(x,y,w);double initial=std::abs(a[i]);a[i]*=xH[x]*yH[y];maxMagnitudeErr=std::max(maxMagnitudeErr,std::abs(std::abs(a[i])-initial));}
            fft2(a,w,h,true);
            for(size_t i=0;i<pixels;++i){
                double v=a[i].real();energyOut+=v*v;minV=std::min(minV,v);maxV=std::max(maxV,v);
                float f=static_cast<float>(v);visual[3*i+c]=f;
                if(carrierWanted){uint32_t bits;std::memcpy(&bits,&f,4);put32(packed.rgb,headerSize+4*(3*i+c),bits);}
                a[i]=v;
            }
            fft2(a,w,h,false);
        }
        if(!mode){
            Field q=a;for(int y=0;y<h;++y)for(int x=0;x<w;++x)q[at(x,y,w)]*=std::conj(wrongX[x]*wrongY[y]);
            fft2(q,w,h,true);for(size_t i=0;i<pixels;++i)wrong.rgb[3*i+c]=byte(q[i].real());
        }
        for(int y=0;y<h;++y)for(int x=0;x<w;++x)a[at(x,y,w)]*=std::conj(xH[x]*yH[y]);
        fft2(a,w,h,true);
        for(size_t i=0;i<pixels;++i){recovered.rgb[3*i+c]=byte(a[i].real());if(!mode)maxErr=std::max(maxErr,std::abs(a[i].real()-im.rgb[3*i+c]));}
    }
    if(mode){out.image=std::move(recovered);out.note=L"已从浮点密文恢复图像。请使用编码时的种子和节数。";return out;}
    for(size_t i=0;i<visual.size();++i)out.image.rgb[i]=maxV-minV<1e-10?byte(visual[i]):byte(255*(visual[i]-minV)/(maxV-minV));
    if(carrierWanted){put32(packed.rgb,20,checksum(packed.rgb.data()+headerSize,pixels*12));out.extras.emplace_back(L"phase_cipher",std::move(packed));}
    double energyError=std::abs(energyOut-energyIn)/std::max(1.,energyIn),wrongScore=psnr(im,wrong);
    out.extras.emplace_back(L"restored",std::move(recovered));out.extras.emplace_back(L"perturbed_key",std::move(wrong));
    out.note=L"正确密钥最大重建误差 "+num(maxErr)+L" 灰度级。能量相对误差 "+num(energyError)+L"，扰动密钥 PSNR "+num(wrongScore)+L" dB。";
    if(carrierWanted)out.note+=L"重载 phase_cipher.png 并设置相同种子与节数可独立解密。";
    if(metrics){metrics->push_back({L"相对能量误差",energyError,L"1"});metrics->push_back({L"幅度谱保持误差",maxMagnitudeErr,L"幅度"});metrics->push_back({L"重建最大误差",maxErr,L"灰度级"});metrics->push_back({L"扰动密钥 PSNR",wrongScore,L"dB"});}
    return out;
}
// GDI supplies the same installed script fonts to the encoder and detector.
Image textStencil(const std::wstring& text){
    if(text.size()>100)throw std::runtime_error(u8"水印署名最多 100 个字符。");
    HDC dc=CreateCompatibleDC(nullptr);
    if(!dc)throw std::runtime_error("Cannot create font context.");
    HFONT font=CreateFontW(-32,0,0,0,FW_BOLD,FALSE,FALSE,FALSE,DEFAULT_CHARSET,OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,
                           ANTIALIASED_QUALITY,DEFAULT_PITCH,L"Microsoft YaHei UI");
    if(!font){DeleteDC(dc);throw std::runtime_error("Cannot create font.");}
    auto oldFont=SelectObject(dc,font);SIZE measured{};
    GetTextExtentPoint32W(dc,text.c_str(),int(text.size()),&measured);
    int w=std::max(1,int(measured.cx)+4),h=std::max(1,int(measured.cy)+4);
    BITMAPINFO bi{};bi.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);bi.bmiHeader.biWidth=w;bi.bmiHeader.biHeight=-h;
    bi.bmiHeader.biPlanes=1;bi.bmiHeader.biBitCount=32;void* data=nullptr;
    auto bitmap=CreateDIBSection(dc,&bi,DIB_RGB_COLORS,&data,nullptr,0);
    if(!bitmap){SelectObject(dc,oldFont);DeleteObject(font);DeleteDC(dc);throw std::runtime_error("Cannot render watermark.");}
    auto oldBitmap=SelectObject(dc,bitmap);std::memset(data,0,size_t(w)*h*4);
    SetBkMode(dc,TRANSPARENT);SetTextColor(dc,RGB(255,255,255));TextOutW(dc,2,2,text.c_str(),int(text.size()));GdiFlush();
    Image out=canvas(w,h);
    for(size_t i=0;i<count(out);++i)out.rgb[3*i]=out.rgb[3*i+1]=out.rgb[3*i+2]=static_cast<unsigned char*>(data)[4*i];
    SelectObject(dc,oldBitmap);SelectObject(dc,oldFont);DeleteObject(bitmap);DeleteObject(font);DeleteDC(dc);return out;
}
Result watermark(const Request& r,const Image& im){
    if(std::min(im.w,im.h)<24)throw std::runtime_error(u8"水印至少需要 24 × 24 像素。");
    int mode=integer(r,L"mode",0,0,1),shape=integer(r,L"template",0,0,3);double strength=option(r,L"strength",.24,.05,.60);
    Image pattern;
    if(shape==0)pattern=textStencil(r.text.empty()?L"FILTERLAB":r.text);
    else if(shape==3){if(r.inputs.size()<2)throw std::runtime_error(u8"自定义水印需要将图案作为第二张图片载入。");pattern=r.inputs[1];}
    else{
        pattern=canvas(21,21);
        for(int y=0;y<21;++y)for(int x=0;x<21;++x){double u=(x-10)/10.,v=(y-10)/10.;bool on=shape==1?aperture(u,v,4):(std::abs(u)<.24||std::abs(v)<.24);for(int c=0;c<3;++c)pattern.rgb[3*at(x,y,21)+c]=on?255:0;}
    }
    double scale=std::min({.22*im.h/pattern.h,.75*im.w/pattern.w,2.});
    int pw=std::max(2,int(std::round(pattern.w*scale))),ph=std::max(2,int(std::round(pattern.h*scale)));
    int firstX=-pw/2,firstY=-int(std::round(.23*im.h))-ph/2;
    Grid pat(size_t(pw)*ph);double mn=255,mx=0;
    for(int y=0;y<ph;++y)for(int x=0;x<pw;++x){size_t i=at(x,y,pw);pat[i]=lum(pattern,at(std::min(pattern.w-1,int((x+.5)*pattern.w/pw)),std::min(pattern.h-1,int((y+.5)*pattern.h/ph)),pattern.w));mn=std::min(mn,pat[i]);mx=std::max(mx,pat[i]);}
    if(mx<=mn)throw std::runtime_error(u8"模板缺少前景或背景，请缩短署名或选用更大的图像。");
    for(auto& v:pat)v=v>(mn+mx)/2?1.:0.;
    size_t foreground=size_t(std::accumulate(pat.begin(),pat.end(),0.));auto l=luminance(im);auto f=transform(l,im.w,im.h);
    Result out;out.image=im;
    if(!mode){
        double amp=strength*.036*255*count(im)/std::sqrt(2.*foreground);
        for(int y=0;y<ph;++y)for(int x=0;x<pw;++x)if(pat[at(x,y,pw)]){
            int dx=firstX+x,dy=firstY+y;size_t i=at(wrap(dx,im.w),wrap(dy,im.h),im.w),j=at(wrap(-dx,im.w),wrap(-dy,im.h),im.w);
            double mag=std::abs(f[i]);f[i]+=mag>1e-9?f[i]*(amp/mag):Complex(amp,0);f[j]=std::conj(f[i]);
        }
        fft2(f,im.w,im.h,true);
        for(size_t i=0;i<count(im);++i){double diff=f[i].real()-l[i];for(int c=0;c<3;++c)out.image.rgb[3*i+c]=byte(im.rgb[3*i+c]+diff);}
        f=transform(luminance(out.image),im.w,im.h);
    }
    Grid patch(pat.size());double sum=0,fore=0,back=0,backSq=0;
    for(int y=0;y<ph;++y)for(int x=0;x<pw;++x){size_t i=at(x,y,pw);double v=patch[i]=std::log1p(std::abs(f[at(wrap(x+firstX,im.w),wrap(y+firstY,im.h),im.w)]));sum+=v;if(pat[i])fore+=v;else{back+=v;backSq+=v*v;}}
    double p=double(foreground)/patch.size(),q=sum/patch.size(),cov=0,pp=0,qq=0;
    for(size_t i=0;i<patch.size();++i){double a=pat[i]-p,b=patch[i]-q;cov+=a*b;pp+=a*a;qq+=b*b;}
    double corr=cov/std::sqrt(std::max(1e-20,pp*qq)),background=double(patch.size()-foreground),meanBg=back/background;
    double contrast=std::abs(fore/foreground-meanBg)/std::max(1e-10,std::sqrt(std::max(0.,backSq/background-meanBg*meanBg)));
    auto mm=std::minmax_element(patch.begin(),patch.end());out.extras={{L"watermark_template",gray(pat,pw,ph,0,1)},{L"watermark_region",gray(patch,pw,ph,*mm.first,*mm.second)},{L"watermark_spectrum",spectrumView(f,im.w,im.h)}};
    out.note=(mode?std::wstring(L"已独立检测当前图像"):std::wstring(L"已嵌入共轭频谱水印并从量化图中重新检测"))+L"。模板相关系数 "+num(corr)+L"，前景相对背景 "+num(20*std::log10(std::max(contrast,1e-10)))+L" dB。检测时使用同一模板与图像尺寸。";
    if(!mode)out.note+=L" 嵌入 PSNR "+num(psnr(im,out.image))+L" dB。";
    return out;
}
