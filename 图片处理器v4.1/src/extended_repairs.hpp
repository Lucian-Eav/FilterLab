Result dehaze(const Request& r,const Image& original){
    Image preview;
    if(std::max(original.w,original.h)>768)preview=areaPreview(original,768);
    const Image& im=preview.w?preview:original;
    const double modelScale=double(std::max(im.w,im.h))/std::max(original.w,original.h);
    const int radius=std::max(1,int(std::round(integer(r,L"radius",7,1,40)*modelScale)));
    const double strength=option(r,L"strength",.85,0,1),floor=option(r,L"floor",.15,.05,1);
    Grid guide=luminance(im);
    auto limits=guide;
    size_t low=size_t(.005*(limits.size()-1)),high=size_t(.995*(limits.size()-1));
    std::nth_element(limits.begin(),limits.begin()+low,limits.end());
    double lo=limits[low]/255.;
    std::nth_element(limits.begin(),limits.begin()+high,limits.end());
    double hi=limits[high]/255.;
    double confidence=std::clamp((hi-.12)/.23,0.,1.)*std::clamp((hi-lo-.008)/.06,0.,1.);
    if(confidence==0||strength==0){
        Result out;out.image=original;
        Image clear=canvas(im.w,im.h);std::fill(clear.rgb.begin(),clear.rgb.end(),static_cast<unsigned char>(255));
        out.extras.emplace_back(L"transmission",std::move(clear));
        out.note=strength==0?L"去雾强度为零，透射率为 1。":L"亮度或场景对比度过低，保留了原图。";
        out.readout = out.note;
        return out;
    }
    Grid dark(count(im));
    for(size_t i=0;i<dark.size();++i)dark[i]=std::min({im.rgb[3*i],im.rgb[3*i+1],im.rgb[3*i+2]});
    dark=minWindow(dark,im.w,im.h,radius);
    std::array<size_t,256> hist{};
    for(double v:dark)++hist[size_t(v)];
    size_t used=0,target=std::min(dark.size(),std::max<size_t>(8,dark.size()*3/1000));
    int cutoff=255;
    for(;cutoff>0;--cutoff){used+=hist[cutoff];if(used>=target)break;}
    std::vector<size_t> candidates;
    for(size_t i=0;i<dark.size();++i)if(dark[i]>=cutoff)candidates.push_back(i);
    std::stable_sort(candidates.begin(),candidates.end(),[&](size_t a,size_t b){return guide[a]>guide[b];});
    candidates.resize(std::max<size_t>(1,target/2));
    double air[3];
    for(int c=0;c<3;++c){
        std::vector<int> samples;for(size_t i:candidates)samples.push_back(im.rgb[3*i+c]);
        auto mid=samples.begin()+samples.size()/2;std::nth_element(samples.begin(),mid,samples.end());
        air[c]=std::max(20,*mid);
    }
    for(size_t i=0;i<dark.size();++i)
        dark[i]=std::min({im.rgb[3*i]/air[0],im.rgb[3*i+1]/air[1],im.rgb[3*i+2]/air[2]});
    auto transmission=minWindow(dark,im.w,im.h,radius);
    for(double& t:transmission)t=std::clamp(1-strength*confidence*.94*t,floor,1.);
    // Guided filter uses local covariance with luminance to retain depth boundaries.
    Grid square(guide.size()),cross(guide.size());
    for(size_t i=0;i<guide.size();++i){guide[i]/=255.; square[i]=guide[i]*guide[i];cross[i]=guide[i]*transmission[i];}
    int qr=2*radius;
    auto meanI=box(guide,im.w,im.h,qr),meanT=box(transmission,im.w,im.h,qr);
    square=box(square,im.w,im.h,qr); cross=box(cross,im.w,im.h,qr);
    for(size_t i=0;i<guide.size();++i){
        cross[i]=(cross[i]-meanI[i]*meanT[i])/(std::max(0.,square[i]-meanI[i]*meanI[i])+.001);
        square[i]=meanT[i]-cross[i]*meanI[i];
    }
    cross=box(cross,im.w,im.h,qr);square=box(square,im.w,im.h,qr);
    Result out;out.image=canvas(original.w,original.h);
    for(size_t i=0;i<dark.size();++i)transmission[i]=std::clamp(cross[i]*guide[i]+square[i],floor,1.);
    for(int y=0;y<original.h;++y)for(int x=0;x<original.w;++x){
        size_t i=at(x,y,original.w);double t;
        if(!preview.w)t=transmission[i];
        else{
            double xx=std::clamp((x+.5)*im.w/original.w-.5,0.,double(im.w-1));
            double yy=std::clamp((y+.5)*im.h/original.h-.5,0.,double(im.h-1));
            int x0=int(xx),y0=int(yy),x1=std::min(x0+1,im.w-1),y1=std::min(y0+1,im.h-1);
            double dx=xx-x0,dy=yy-y0;
            auto interpolateGrid=[&](const Grid& g){
                return (1-dy)*((1-dx)*g[at(x0,y0,im.w)]+dx*g[at(x1,y0,im.w)])
                    +dy*((1-dx)*g[at(x0,y1,im.w)]+dx*g[at(x1,y1,im.w)]);
            };
            t=std::clamp(interpolateGrid(cross)*lum(original,i)/255.+interpolateGrid(square),floor,1.);
        }
        for(int c=0;c<3;++c)out.image.rgb[3*i+c]=byte((original.rgb[3*i+c]-air[c])/t+air[c]);
    }
    out.extras.emplace_back(L"transmission",gray(transmission,im.w,im.h,0,1));
    out.note=L"暗通道去雾 · 估计大气光 RGB ("+num(air[0])+L", "+num(air[1])+L", "+num(air[2])+L")。透射率图越暗，补偿越强。";
    out.readout = L"大气光 RGB　" + num(air[0]) + L", " + num(air[1]) + L", " + num(air[2]);
    return out;
}
Result moire(const Request& r,const Image& im,std::vector<Metric>* metrics=nullptr,bool automatic=false){
    const int w=std::min(im.w,512),h=std::min(im.h,512);
    auto noPeak = [&]() -> Result {
        const wchar_t* msg = L"未检测到明确的周期条纹，已保留原图。";
        return {im, msg, {}, msg};
    };
    if(automatic && std::min(w,h)<24) return noPeak();
    Grid power(size_t(w)*h);
    for(int c=0;c<3;++c){
        const auto f=windowed(im,w,h,c);
        for(size_t i=0;i<f.size();++i)power[i]+=std::norm(f[i]);
    }
    double maxPower=-1;int kx=0,ky=0;
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        int bx=signedBin(x,w),by=signedBin(y,h);double rad=std::hypot(double(bx)/w,double(by)/h);
        if(rad<.025||rad>.48||bx<0||(bx==0&&by<0))continue;
        if(power[at(x,y,w)]>maxPower){maxPower=power[at(x,y,w)];kx=x;ky=y;}
    }
    auto sub=[&](int dx,int dy){
        auto p=[&](int i){return std::log(1e-25+power[at(wrap(kx+i*dx,w),wrap(ky+i*dy,h),w)]);};
        double a=p(-1),b=p(0),c=p(1),d=a-2*b+c;
        return d< -1e-9?std::clamp(.5*(a-c)/d,-.5,.5):0.;
    };
    double fx=(signedBin(kx,w)+sub(1,0))/w,fy=(signedBin(ky,h)+sub(0,1))/h;
    if(option(r,L"frequency",0,0,.48)>0){
        double rad=option(r,L"frequency",0,0,.48),angle=option(r,L"angle",0,-180,180)*pi/180;
        fx=rad*std::cos(angle);fy=rad*std::sin(angle);
    }
    double bw=option(r,L"bandwidth",.018,.008,.08),strength=option(r,L"strength",1,0,1);
    if(automatic){
        // Compare the candidate to the total AC energy and reject broad, non-periodic edges.
        const double total=std::accumulate(power.begin(),power.end(),0.);
        const double fraction=maxPower/std::max(1.,total);
        const auto idx=at(kx,ky,w);
        const double binDistance=std::hypot(signedBin(kx,w),signedBin(ky,h));
        for(int dy=-1;dy<=1;++dy) for(int dx=-1;dx<=1;++dx)
            if(power[at(wrap(kx+dx,w),wrap(ky+dy,h),w)]>power[idx]) return noPeak();
        const double amplitude=8.*std::sqrt(std::max(0.,maxPower)/3.)/(double(w)*h);
        if(binDistance<4 || fraction<.016 || amplitude<2.5) return noPeak();
        bw=std::clamp(1.6/std::min(w,h),.008,.022);
        strength=std::clamp(fraction*8.,.35,.94);
    }
    constexpr int n=256; Field response(n*n);
    for(int y=0;y<n;++y)for(int x=0;x<n;++x){
        double u=double(signedBin(x,n))/n,v=double(signedBin(y,n))/n;
        auto notch=[&](double a,double b){
            double dx=std::remainder(u-a,1.),dy=std::remainder(v-b,1.);
            return 1-strength*std::exp(-(dx*dx+dy*dy)/(2*bw*bw));
        };
        response[at(x,y,n)]=notch(fx,fy)*notch(-fx,-fy);
    }
    response[0]=1; Result out;
    out.image=filterTiles(im,response,n,std::min(72,int(std::ceil(.55/bw))));
    if(automatic){
        out.note=L"检测到约每 "+num(1./std::hypot(fx,fy),3)+L" 像素重复的纹理，已按峰值调整陷波强度。";
        out.readout=out.note+L" 请对照原图检查规则花纹。";
        return out;
    }
    Grid logPower(power.size());
    std::transform(power.begin(),power.end(),logPower.begin(),[](double p){return std::log1p(p);});
    out.extras.emplace_back(L"power_spectrum",centered(logPower,w,h,0,*std::max_element(logPower.begin(),logPower.end())));
    auto after=windowed(out.image,w,h);
    auto before=windowed(im,w,h);
    auto bx=wrap(int(std::round(fx*w)),w),by=wrap(int(std::round(fy*h)),h);
    double att=20*std::log10((std::abs(before[at(bx,by,w)])+1e-9)/(std::abs(after[at(bx,by,w)])+1e-9));
    out.note=L"共轭双陷波 · 频率 "+num(std::hypot(fx,fy))+L" 周期/像素，方向 "+num(std::atan2(fy,fx)*180/pi)+L"°，检测窗口内亮度谱峰衰减 "+num(att)+L" dB。频率设为 0 可自动寻峰。";
    if(metrics){metrics->push_back({L"陷波频率",std::hypot(fx,fy),L"周期/像素"});metrics->push_back({L"谱峰衰减",att,L"dB"});}
    return out;
}
Result document(const Request& r,const Image& im,std::vector<Metric>* metrics=nullptr){
    Grid rows(im.h),line(im.w),time(im.h);
    const int quantile=std::max(0,int(std::round(.75*im.w))-1);
    double s2=0,s4=0,b0=0,b1=0,b2=0;
    for(int y=0;y<im.h;++y){
        for(int x=0;x<im.w;++x){size_t i=3*at(x,y,im.w);line[x]=(im.rgb[i]+im.rgb[i+1]+im.rgb[i+2])/3.;}
        std::nth_element(line.begin(),line.begin()+quantile,line.end());
        rows[y]=line[quantile];double t=time[y]=2.*y/std::max(1,im.h-1)-1,tt=t*t;
        s2+=tt;s4+=tt*tt;b0+=rows[y];b1+=t*rows[y];b2+=tt*rows[y];
    }
    double denom=im.h*s4-s2*s2;
    double quadratic=denom>1e-9?(im.h*b2-s2*b0)/denom:0;
    double intercept=(b0-quadratic*s2)/im.h,slope=s2>0?b1/s2:0;
    for(int y=0;y<im.h;++y)rows[y]=(rows[y]-intercept-slope*time[y]-quadratic*time[y]*time[y])*(.5-.5*std::cos(2*pi*y/std::max(1,im.h-1)));
    auto f=transform(rows,1,im.h);int peak=0;double best=0;
    for(int i=std::max(3,int(std::ceil(.04*im.h)));i<=int(.4*im.h);++i)if(std::norm(f[i])>best){peak=i;best=std::norm(f[i]);}
    int half=int(std::round(peak*.5));
    if(half>=1&&std::norm(f[half])>.35*best)peak=half;
    double offset=0;
    if(peak>0&&peak+1<im.h){
        double a=std::log(std::norm(f[peak-1])+1e-16),b=std::log(std::norm(f[peak])+1e-16),c=std::log(std::norm(f[peak+1])+1e-16),curvature=a-2*b+c;
        if(curvature< -1e-12)offset=std::clamp(.5*(a-c)/curvature,-.5,.5);
    }
    double period=option(r,L"period",0,0,100);
    if(period<3) period=peak?double(im.h)/(peak+offset):16.;
    double strength=option(r,L"strength",.9,0,1);
    int radius=integer(r,L"radius",22,2,120);
    Field response(256*256);
    for(int y=0;y<256;++y){
        double v=std::abs(double(signedBin(y,256))/256),sig=std::max(.006,.13/period);
        double gain=1.;for(int k=1;k<=2;++k)if(double(k)/period<.49)gain*=1-strength*std::exp(-.5*std::pow((v-double(k)/period)/sig,2));
        std::fill_n(response.begin()+y*256,256,y?gain:1.);
    }
    auto filtered=filterTiles(im,response,256,58);
    auto l=luminance(im),bg=box(l,im.w,im.h,radius);
    for(size_t i=0;i<l.size();++i)bg[i]=std::max(bg[i],l[i]);
    bg=box(bg,im.w,im.h,radius); Result out;out.image=canvas(im.w,im.h);
    double rawBg=0,rawSq=0,afterBg=0,afterSq=0;size_t bgN=0;
    for(size_t i=0;i<bg.size();++i){
        double paper=std::max(12.,bg[i]),ink=std::clamp((.96-l[i]/paper)/.31,0.,1.);
        for(int c=0;c<3;++c){
            double v=filtered.rgb[3*i+c]; v-=ink*std::max(0.,v-im.rgb[3*i+c]);
            out.image.rgb[3*i+c]=byte((1-strength)*im.rgb[3*i+c]+strength*240*v/paper);
        }
        if(l[i]>.96*paper){double a=l[i],b=lum(out.image,i);rawBg+=a;rawSq+=a*a;afterBg+=b;afterSq+=b*b;++bgN;}
    }
    auto sd=[&](double s,double q){return bgN?std::sqrt(std::max(0.,q/bgN-std::pow(s/bgN,2))):0.;};
    double s0=sd(rawBg,rawSq),s1=sd(afterBg,afterSq);
    out.extras={{L"illumination",gray(bg,im.w,im.h,0,255)},{L"line_rejection",std::move(filtered)}};
    out.note=L"横线周期 "+num(period)+L" 像素。保留深色笔画后按估计纸面亮度归一化，背景标准差 "+num(s0)+L" → "+num(s1)+L" 灰度级。";
    if(metrics){metrics->push_back({L"横线周期",period,L"像素"}); metrics->push_back({L"校正前背景标准差",s0,L"灰度级"});metrics->push_back({L"校正后背景标准差",s1,L"灰度级"});}
    return out;
}
Result motionFIR(const Request& r,const Image& im,std::vector<Metric>* metrics){
    const int level=integer(r,L"level",3,1,5);
    const double angle=option(r,L"angle",30,-180,180)*pi/180;
    const double co=std::cos(angle),si=std::sin(angle),cx=(im.w-1)*.5,cy=(im.h-1)*.5;
    std::ifstream file(referenceFolder()/L"motion_fir.tsv");
    std::string line;Grid taps;
    while(std::getline(file,line)){
        std::istringstream row(line);int candidate=0;row>>candidate;
        if(candidate!=level)continue;
        double coefficient;while(row>>coefficient)taps.push_back(coefficient);break;
    }
    if(taps.empty()||!(taps.size()%2))throw std::runtime_error(u8"找不到原版运动增强 FIR 系数，请检查 extension-reference/motion_fir.tsv。");
    const int half=int(taps.size()/2);
    auto toRotated=[&](int x,int y){return std::pair<double,double>{
        cx+co*(x-cx)+si*(y-cy),cy-si*(x-cx)+co*(y-cy)};};
    Result out;out.image=canvas(im.w,im.h);
    // Rotation of the reflected extension, symmetric FIR, inverse rotation.
    // A rotated lattice per tile gives both bilinear passes their original
    // full-frame center without allocating the padded diagonal-sized square.
    for(int top=0;top<im.h;top+=96)for(int left=0;left<im.w;left+=96){
        const int right=std::min(im.w-1,left+95),bottom=std::min(im.h-1,top+95);
        double minX=1e20,minY=1e20,maxX=-1e20,maxY=-1e20;
        for(int y:{top,bottom})for(int x:{left,right}){
            const auto p=toRotated(x,y);minX=std::min(minX,p.first);maxX=std::max(maxX,p.first);
            minY=std::min(minY,p.second);maxY=std::max(maxY,p.second);
        }
        const int x0=int(std::floor(minX)),y0=int(std::floor(minY));
        const int w=int(std::floor(maxX))-x0+2,h=int(std::floor(maxY))-y0+2,rw=w+2*half;
        Grid rotated(size_t(rw)*h),filtered(size_t(w)*h);
        for(int c=0;c<3;++c){
            for(int y=0;y<h;++y)for(int x=0;x<rw;++x){
                double rx=x+x0-half-cx,ry=y+y0-cy;
                double sx=cx+co*rx-si*ry,sy=cy+si*rx+co*ry;
                int ix=int(std::floor(sx)),iy=int(std::floor(sy));
                double dx=sx-ix,dy=sy-iy;
                auto sample=[&](int xx,int yy){return im.rgb[3*at(mirror(xx,im.w),mirror(yy,im.h),im.w)+c];};
                rotated[at(x,y,rw)]=(1-dy)*((1-dx)*sample(ix,iy)+dx*sample(ix+1,iy))+dy*((1-dx)*sample(ix,iy+1)+dx*sample(ix+1,iy+1));
            }
            for(int y=0;y<h;++y)for(int x=0;x<w;++x)
                filtered[at(x,y,w)]=std::inner_product(taps.begin(),taps.end(),rotated.begin()+at(x,y,rw),0.);
            for(int y=top;y<=bottom;++y)for(int x=left;x<=right;++x){
                const auto p=toRotated(x,y);int ix=int(std::floor(p.first))-x0,iy=int(std::floor(p.second))-y0;
                double dx=p.first-(ix+x0),dy=p.second-(iy+y0);
                double value=(1-dy)*((1-dx)*filtered[at(ix,iy,w)]+dx*filtered[at(ix+1,iy,w)])
                           +dy*((1-dx)*filtered[at(ix,iy+1,w)]+dx*filtered[at(ix+1,iy+1,w)]);
                out.image.rgb[3*at(x,y,im.w)+c]=byte(value);
            }
        }
    }
    Grid step(taps.size());std::partial_sum(taps.begin(),taps.end(),step.begin());
    double overshoot=100*(*std::max_element(step.begin(),step.end())/step.back()-1);
    out.note=L"按 v3.4.1 第 "+std::to_wstring(level)+L" 档方向 FIR 复算，阶数 "+std::to_wstring(taps.size()-1)+L"，阶跃超调 "+num(overshoot)+L"%，方向 "+num(angle*180/pi)+L"°。";
    if(metrics){metrics->push_back({L"原生 FIR 阶数",double(taps.size()-1),L"阶"});metrics->push_back({L"原生 FIR 阶跃超调",overshoot,L"%"});}
    return out;
}
Result motion(const Request& r,const Image& im,std::vector<Metric>* metrics=nullptr){
    if(integer(r,L"method",0,0,1))return motionFIR(r,im,metrics);
    int length=integer(r,L"length",9,1,45);
    double angle=option(r,L"angle",0,-180,180)*pi/180,strength=option(r,L"strength",.75,0,1),regularization=option(r,L"regularization",.035,.005,.25);
    constexpr int n=256;Field psf(n*n);
    const int samples=std::max(1,4*length);
    for(int j=0;j<samples;++j){
        double offset=(length-1)*((j+.5)/samples-.5),x=offset*std::cos(angle),y=offset*std::sin(angle);
        int x0=int(std::floor(x)),y0=int(std::floor(y));
        for(int dy=0;dy<2;++dy)for(int dx=0;dx<2;++dx)
            psf[at(wrap(x0+dx,n),wrap(y0+dy,n),n)]+=(1-std::abs(x-x0-dx))*(1-std::abs(y-y0-dy))/samples;
    }
    fft2(psf,n,n,false);
    for(auto& v:psf)v=(1-strength)+strength*(1+regularization)*std::conj(v)/(std::norm(v)+regularization);
    Result out;out.image=filterTiles(im,psf,n,std::clamp(2*length,24,80));
    const double a=gradStats(im).second,b=gradStats(out.image).second;
    out.note=L"沿 "+num(angle*180/pi)+L"°、"+num(length)+L" 像素线性运动核进行维纳复原。梯度 RMS "+num(a)+L" → "+num(b)+L"。若出现重影，请调整方向、长度或增大正则化。";
    if(metrics){metrics->push_back({L"复原前梯度 RMS",a,L"灰度级/像素"});metrics->push_back({L"复原后梯度 RMS",b,L"灰度级/像素"});}
    return out;
}
