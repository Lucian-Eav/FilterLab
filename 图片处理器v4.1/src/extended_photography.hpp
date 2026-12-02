struct Shift { double x=0,y=0,confidence=0; };
Shift estimateShift(const Field& reference,const Image& frame,int w,int h) {
    auto corr=windowed(frame,w,h);
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        size_t i=at(x,y,w);auto c=corr[i]*std::conj(reference[i]);
        double fx=double(signedBin(x,w))/w,fy=double(signedBin(y,h))/h;
        corr[i]=std::exp(-.5*(fx*fx+fy*fy)/(.19*.19))*c/(std::abs(c)+1e-10);
    }
    fft2(corr,w,h,true);
    size_t peak=std::max_element(corr.begin(),corr.end(),[](Complex a,Complex b){return a.real()<b.real();})-corr.begin();
    int x=int(peak%w),y=int(peak/w);
    auto vertex=[&](int dx,int dy){
        auto v=[&](int s){return corr[at(wrap(x+s*dx,w),wrap(y+s*dy,h),w)].real();};
        double d=v(-1)-2*v(0)+v(1);
        return d< -1e-12?std::clamp(.5*(v(-1)-v(1))/d,-.5,.5):0.;
    };
    double sum=0,sq=0;int samples=0;
    for(int j=0;j<h;++j)for(int i=0;i<w;++i){
        if(std::abs(signedBin(wrap(j-y,h),h))<=3&&std::abs(signedBin(wrap(i-x,w),w))<=3)continue;
        double v=corr[at(i,j,w)].real();sum+=v;sq+=v*v;++samples;
    }
    double mean=sum/std::max(1,samples),sd=std::sqrt(std::max(0.,sq/std::max(1,samples)-mean*mean));
    return {signedBin(x,w)+vertex(1,0),signedBin(y,h)+vertex(0,1),(corr[peak].real()-mean)/std::max(sd,1e-9)};
}
Result burst(const Request& r,const std::vector<Image>& frames){
    if(frames.empty())throw std::runtime_error("Load a burst of equal-sized photographs.");
    const size_t ref=size_t(integer(r,L"reference",1,1,int(frames.size()))-1);
    const auto& im=frames[ref];const int w=std::min(512,im.w),h=std::min(512,im.h);
    for(auto& a:frames)if(a.w!=im.w||a.h!=im.h)throw std::runtime_error(u8"连拍照片需要相同尺寸。");
    if(std::min(w,h)<8)throw std::runtime_error(u8"连拍照片至少需要 8 × 8 像素。");
    const auto reference=windowed(im,w,h); std::vector<Shift> shifts(frames.size());
    int left=0,top=0,right=im.w-1,bottom=im.h-1;
    for(size_t i=0;i<frames.size();++i)if(i!=ref){
        auto s=shifts[i]=estimateShift(reference,frames[i],w,h);
        left=std::max(left,int(std::ceil(-s.x))); right=std::min(right,int(std::floor(im.w-1-s.x)));
        top=std::max(top,int(std::ceil(-s.y))); bottom=std::min(bottom,int(std::floor(im.h-1-s.y)));
    }
    const bool crop=integer(r,L"crop",1,0,1)!=0;
    if(!crop){left=top=0;right=im.w-1;bottom=im.h-1;}
    if(left>right||top>bottom)throw std::runtime_error(u8"这些照片没有共同的平移重叠区域。");
    int mode=integer(r,L"mode",1,0,2);
    Result out;out.image=canvas(right-left+1,bottom-top+1);
    std::vector<double> samples;samples.reserve(frames.size()); double before=0,after=0;size_t n=0;
    for(int y=top;y<=bottom;++y)for(int x=left;x<=right;++x)for(int c=0;c<3;++c){
        double a=im.rgb[3*at(x,y,im.w)+c];samples.clear();
        for(size_t k=0;k<frames.size();++k){
            double xx=x+shifts[k].x,yy=y+shifts[k].y;
            if(xx<0||yy<0||xx>im.w-1||yy>im.h-1)continue;
            double v=interpolate(frames[k],xx,yy,c);samples.push_back(v);
            if(k!=ref){before+=std::abs(a-frames[k].rgb[3*at(x,y,im.w)+c]);after+=std::abs(a-v);++n;}
        }
        double total=std::accumulate(samples.begin(),samples.end(),0.),v=total/samples.size();
        if(mode==1){
            auto mid=samples.begin()+samples.size()/2;std::nth_element(samples.begin(),mid,samples.end());
            v=*mid;if(!(samples.size()&1))v=(v+*std::max_element(samples.begin(),mid))/2;
        }else if(mode==2&&samples.size()>2){
            auto mm=std::minmax_element(samples.begin(),samples.end());v=(total-*mm.first-*mm.second)/(samples.size()-2);
        }
        out.image.rgb[3*at(x-left,y-top,out.image.w)+c]=byte(v);
    }
    out.note=L"以第 "+std::to_wstring(ref+1)+L" 帧配准。重叠区平均绝对残差 "+num(before/std::max<size_t>(1,n))+L" → "+num(after/std::max<size_t>(1,n))+L" 灰度级。";
    std::wostringstream csv;csv<<L"frame,dx_px,dy_px,peak_to_sidelobe\n";
    for(size_t k=0;k<frames.size();++k){
        auto s=shifts[k];out.note+=L"\n帧 "+std::to_wstring(k+1)+L"：Δx "+num(s.x)+L"，Δy "+num(s.y)+L" px";
        csv<<k+1<<L','<<s.x<<L','<<s.y<<L','<<s.confidence<<L'\n';
    }
    if(!r.output.empty())writeText(r.output/L"registration.csv",csv.str());
    return out;
}
struct SharpScore{size_t index;double ratio,moment,score; std::array<double,18> sectors;};
Result sharpness(const Request& r,const std::vector<Image>& frames){
    int edge=integer(r,L"edge",384,96,640);
    for(auto& a:frames)edge=std::min(edge,std::max(a.w,a.h));
    std::vector<SharpScore> scores;
    for(size_t k=0;k<frames.size();++k){
        auto im=areaPreview(frames[k],edge);auto f=windowed(im,im.w,im.h);
        double base=0,high=0,mid=0,wm=0;SharpScore item{};item.index=k;
        for(int y=0;y<im.h;++y)for(int x=0;x<im.w;++x){
            double fx=double(signedBin(x,im.w))/im.w,fy=double(signedBin(y,im.h))/im.h,rad=2*std::hypot(fx,fy);
            double power=std::norm(f[at(x,y,im.w)]);
            if(rad>=.03&&rad<=.75)base+=power;
            if(rad>=.18&&rad<=.75)high+=power;
            if(rad>=.05&&rad<=.75){mid+=power;wm+=power*rad*rad;}
            if(rad>=.16&&rad<=.65)item.sectors[wrap(int(std::floor((std::atan2(fy,fx)*180/pi+5)/10)),18)]+=power;
        }
        item.ratio=high/std::max(1e-12,base);item.moment=wm/std::max(1e-12,mid);item.score=std::sqrt(item.ratio*item.moment);
        scores.push_back(item);
    }
    std::stable_sort(scores.begin(),scores.end(),[](const auto& a,const auto& b){return a.score>b.score;});
    Result out;out.image=frames[scores.front().index];
    out.note=L"按加窗频谱中的高频能量与二阶矩排序。建议比较同一场景、相近取景的照片。\n";
    std::wostringstream csv;csv<<L"rank,frame,score,high_frequency_ratio,spectral_moment\n";
    for(size_t j=0;j<scores.size();++j){
        auto item=scores[j];double score=100*item.score/std::max(1e-15,scores[0].score);
        csv<<j+1<<L','<<item.index+1<<L','<<score<<L','<<item.ratio<<L','<<item.moment<<L'\n';
        std::wstring info;
        if(j>0){
            Complex harmonic{};double total=0;
            for(int k=0;k<18;++k){double relative=item.sectors[k]/std::max(1e-8,scores[0].sectors[k]);harmonic+=relative*std::polar(1.,2*pi*k/18);total+=relative;}
            if(total>0&&std::abs(harmonic)/total>.33)
                info=L"  疑似方向性模糊 "+num(std::fmod(270+std::arg(harmonic)*90/pi,180.),3)+L"°";
        }
        out.note+=std::to_wstring(j+1)+L". 第 "+std::to_wstring(item.index+1)+L" 帧  "+num(score)+L" 分"+info+L"\n";
    }
    auto best=areaPreview(out.image,edge);out.extras.emplace_back(L"best_spectrum",spectrumView(windowed(best,best.w,best.h),best.w,best.h));
    if(!r.output.empty())writeText(r.output/L"sharpness.csv",csv.str());
    return out;
}
bool aperture(double x,double y,int shape){
    double rad=std::hypot(x,y),a=std::atan2(y,x);
    if(shape==3)return rad>=.46&&rad<.91;
    if(shape==4){x/= .79;y/= -.79;return std::pow(x*x+y*y-1,3)<=x*x*y*y*y;}
    int sides=shape==1?8:shape==2?5:6;return rad*std::cos(std::remainder(a,2*pi/sides))<=.92*std::cos(pi/sides);
}
Result optics(const Request& r,const Image& im){
    int mode=integer(r,L"mode",0,0,1),shape=integer(r,L"shape",0,0,5),radius=integer(r,L"radius",18,3,64);
    double threshold=option(r,L"threshold",.65,.4,.98),intensity=option(r,L"intensity",.85,0,2.5),angle=option(r,L"angle",15,-180,180)*pi/180;
    auto sample=[&](double x,double y){
        double u=x*std::cos(angle)+y*std::sin(angle),v=-x*std::sin(angle)+y*std::cos(angle);
        if(shape==5){
            if(r.inputs.size()<2)throw std::runtime_error(u8"自定义光圈需要将黑白光圈图作为第二张图载入。");
            auto& p=r.inputs[1];double scale=.5*std::max(p.w-1,p.h-1),xx=u*scale+.5*(p.w-1),yy=v*scale+.5*(p.h-1);
            return xx>=0&&yy>=0&&xx<=p.w-1&&yy<=p.h-1&&lum(p,at(int(xx),int(yy),p.w))>=128;
        }
        return aperture(u,v,shape);
    };
    constexpr int n=256;
    Field pupil(n*n);
    for(int y=0;y<n;++y)for(int x=0;x<n;++x)pupil[at(x,y,n)]=sample((x-n/2)/68.,(y-n/2)/68.)?1.:0.;
    Grid pv(pupil.size());for(size_t i=0;i<pv.size();++i)pv[i]=pupil[i].real();
    if(mode==0)fft2(pupil,n,n,false);
    int size=2*radius+1;Grid kernel(size_t(size)*size);double sum=0,peak=0;
    for(int y=-radius;y<=radius;++y)for(int x=-radius;x<=radius;++x){
        double v=mode?double(sample(double(x)/radius,double(y)/radius)):
            std::pow(std::norm(pupil[at(wrap(x,n),wrap(y,n),n)]),.76)*(1-std::exp(-std::pow(std::hypot(x,y)/2.8,4)));
        kernel[at(x+radius,y+radius,size)]=v;sum+=v;peak=std::max(peak,v);
    }
    if(sum<=0)throw std::runtime_error(u8"光圈图没有透光区域。");
    Field transfer(n*n);
    for(int y=-radius;y<=radius;++y)for(int x=-radius;x<=radius;++x)
        transfer[at(wrap(x,n),wrap(y,n),n)]=kernel[at(x+radius,y+radius,size)]/sum;
    fft2(transfer,n,n,false);
    std::array<double,256> linear;for(int i=0;i<256;++i)linear[i]=std::pow(i/255.,2.2);
    Grid gate(count(im));size_t active=0;
    for(size_t i=0;i<gate.size();++i){
        double l=.2126*linear[im.rgb[3*i]]+.7152*linear[im.rgb[3*i+1]]+.0722*linear[im.rgb[3*i+2]];
        gate[i]=std::pow(std::max(0.,l-threshold)/(1-threshold),1.6);if(gate[i]>0)++active;
    }
    Result out;out.image=im;Field tile(n*n);
    int step=n-2*radius;
    if(intensity&&active)for(int y0=0;y0<im.h;y0+=step)for(int x0=0;x0<im.w;x0+=step)for(int c=0;c<3;++c){
        std::fill(tile.begin(),tile.end(),0.);
        for(int y=0;y<n;++y)for(int x=0;x<n;++x){
            int xx=x0+x-radius,yy=y0+y-radius;if(xx<0||xx>=im.w||yy<0||yy>=im.h)continue;
            size_t i=at(xx,yy,im.w);tile[at(x,y,n)]=gate[i]*linear[im.rgb[3*i+c]];
        }
        fft2(tile,n,n,false);for(size_t i=0;i<tile.size();++i)tile[i]*=transfer[i];fft2(tile,n,n,true);
        for(int y=0;y<std::min(step,im.h-y0);++y)for(int x=0;x<std::min(step,im.w-x0);++x){
            size_t k=3*at(x+x0,y+y0,im.w)+c;double v=linear[im.rgb[k]],extra=std::max(0.,tile[at(x+radius,y+radius,n)].real())*intensity;
            double room=1-v;out.image.rgb[k]=byte(255*std::pow(v-room*std::expm1(-extra/std::max(1e-12,room)),1/2.2));
        }
    }
    for(auto& v:kernel)v=std::log1p(200*v/peak)/std::log(201.);
    out.extras={{L"aperture",gray(pv,n,n,0,1)},{L"psf",gray(kernel,size,size,0,1)},{L"highlight_gate",gray(gate,im.w,im.h,0,1)}};
    out.note=(mode?std::wstring(L"散景使用几何光圈"):std::wstring(L"星芒取光圈傅里叶变换的平方模"))+L"。高光占 "+num(100.*active/count(im))+L"%，核为 "+std::to_wstring(size)+L" × "+std::to_wstring(size)+L"。";
    return out;
}
