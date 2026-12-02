// Private image primitives for the photographic experiments (included by extended.cpp).
using Grid = std::vector<double>;
using Complex = std::complex<double>;
using Field = std::vector<Complex>;
constexpr double pi = 3.14159265358979323846;

size_t count(const Image& im) { return size_t(im.w) * im.h; }
size_t at(int x, int y, int width) { return size_t(y) * width + x; }
int wrap(int x, int n) { x %= n; return x < 0 ? x + n : x; }
int mirror(int x, int n) {
    if (n < 2) return 0;
    x = wrap(x, 2 * n - 2);
    return std::min(x, 2 * n - 2 - x);
}
unsigned char byte(double x) { return static_cast<unsigned char>(std::lround(std::clamp(x, 0., 255.))); }
Image canvas(int w, int h) {
    if (w <= 0 || h <= 0 || size_t(w) > SIZE_MAX / size_t(h) / 3) throw std::runtime_error("Invalid image dimensions.");
    return {w, h, std::vector<unsigned char>(size_t(w)*h*3)};
}
void check(const Image& im) {
    if (im.w <= 0 || im.h <= 0 || im.rgb.size() / 3 != count(im) || im.rgb.size() % 3)
        throw std::runtime_error("Invalid RGB image.");
}
double option(const Request& r, const wchar_t* key, double initial, double lo, double hi) {
    double v = value(r, key, initial);
    return std::isfinite(v) ? std::clamp(v, lo, hi) : initial;
}
int integer(const Request& r, const wchar_t* key, int initial, int lo, int hi) {
    return static_cast<int>(std::lround(option(r, key, initial, lo, hi)));
}
std::wstring num(double x, int precision=4) {
    std::wostringstream os; os << std::setprecision(precision) << x; return os.str();
}
double lum(const Image& im, size_t i) {
    auto p = im.rgb.data() + 3*i;
    return .2126*p[0] + .7152*p[1] + .0722*p[2];
}
Grid luminance(const Image& im) {
    Grid result(count(im));
    for (size_t i=0;i<result.size();++i) result[i]=lum(im,i);
    return result;
}
double interpolate(const Image& im, double x, double y, int c) {
    x=std::clamp(x,0.,double(im.w-1)); y=std::clamp(y,0.,double(im.h-1));
    int x0=int(x),y0=int(y),x1=std::min(x0+1,im.w-1),y1=std::min(y0+1,im.h-1);
    double dx=x-x0,dy=y-y0;
    auto p=[&](int xx,int yy){return im.rgb[3*at(xx,yy,im.w)+c];};
    return (1-dy)*((1-dx)*p(x0,y0)+dx*p(x1,y0))+dy*((1-dx)*p(x0,y1)+dx*p(x1,y1));
}
Image areaPreview(const Image& im, int edge) {
    if (std::max(im.w,im.h)<=edge) return im;
    double s=double(edge)/std::max(im.w,im.h);
    Image out=canvas(std::max(1,int(std::round(im.w*s))),std::max(1,int(std::round(im.h*s))));
    double sx=double(im.w)/out.w, sy=double(im.h)/out.h;
    for (int y=0;y<out.h;++y) for (int x=0;x<out.w;++x) {
        double x0=x*sx,x1=(x+1)*sx,y0=y*sy,y1=(y+1)*sy,sum[3]={};
        for(int j=int(y0);j<std::min(im.h,int(std::ceil(y1)));++j)
            for(int i=int(x0);i<std::min(im.w,int(std::ceil(x1)));++i){
                double weight=(std::min(x1,double(i+1))-std::max(x0,double(i)))*
                              (std::min(y1,double(j+1))-std::max(y0,double(j)));
                for (int c=0;c<3;++c) sum[c]+=weight*im.rgb[3*at(i,j,im.w)+c];
            }
        for (int c=0;c<3;++c) out.rgb[3*at(x,y,out.w)+c]=byte(sum[c]/(sx*sy));
    }
    return out;
}
Image gray(const Grid& values,int w,int h,double lo,double hi) {
    Image out=canvas(w,h);
    for(size_t i=0;i<values.size();++i) {
        auto b=byte(255*(values[i]-lo)/std::max(hi-lo,1e-20));
        out.rgb[3*i]=out.rgb[3*i+1]=out.rgb[3*i+2]=b;
    }
    return out;
}
int signedBin(int i,int n) { return i <= (n-1)/2 ? i : i-n; }
Image centered(const Grid& g,int w,int h,double lo,double hi) {
    Grid out(g.size());
    for(int y=0;y<h;++y) for(int x=0;x<w;++x)
        out[at((x+w/2)%w,(y+h/2)%h,w)]=g[at(x,y,w)];
    return gray(out,w,h,lo,hi);
}
Image spectrumView(const Field& f,int w,int h) {
    Grid g(f.size()); double maxV=0;
    for(size_t i=0;i<g.size();++i){g[i]=std::log1p(std::abs(f[i])); maxV=std::max(maxV,g[i]);}
    return centered(g,w,h,0,maxV);
}
Grid box(const Grid& input,int w,int h,int radius) {
    Grid tmp(input.size()),out(input.size()); const double scale=1./(2*radius+1);
    for(int y=0;y<h;++y) {
        double sum=0; for(int x=-radius;x<=radius;++x) sum+=input[at(std::clamp(x,0,w-1),y,w)];
        for(int x=0;x<w;++x){
            tmp[at(x,y,w)]=sum*scale;
            sum+=input[at(std::min(w-1,x+radius+1),y,w)]-input[at(std::max(0,x-radius),y,w)];
        }
    }
    for(int x=0;x<w;++x) {
        double sum=0; for(int y=-radius;y<=radius;++y) sum+=tmp[at(x,std::clamp(y,0,h-1),w)];
        for(int y=0;y<h;++y){
            out[at(x,y,w)]=sum*scale;
            sum+=tmp[at(x,std::min(h-1,y+radius+1),w)]-tmp[at(x,std::max(0,y-radius),w)];
        }
    }
    return out;
}
Grid minWindow(const Grid& src,int w,int h,int r) {
    Grid tmp(src.size()),out(src.size());
    auto pass=[r](const Grid& input, Grid& dest, int lines, int len, int lineStep, int step){
        for(int j=0;j<lines;++j){
            size_t first=size_t(j)*lineStep;
            std::deque<int> q; int next=0;
            for(int i=0;i<len;++i){
                while(next<len && next<=i+r) {
                    while(!q.empty()&&input[first+size_t(q.back())*step]>=input[first+size_t(next)*step]) q.pop_back();
                    q.push_back(next++);
                }
                while(q.front()<i-r)q.pop_front();
                dest[first+size_t(i)*step]=input[first+size_t(q.front())*step];
            }
        }
    };
    pass(src,tmp,h,w,w,1); pass(tmp,out,w,h,1,w); return out;
}
Field transform(const Grid& g,int w,int h) {
    Field f(g.begin(),g.end()); fft2(f,w,h,false); return f;
}
Field windowed(const Image& im,int w,int h,int channel=-1) {
    int left=(im.w-w)/2,top=(im.h-h)/2;
    Grid g(size_t(w)*h); double avg=0;
    for(int y=0;y<h;++y) for(int x=0;x<w;++x){
        size_t i=at(x+left,y+top,im.w),k=at(x,y,w);
        g[k]=channel<0?lum(im,i):im.rgb[3*i+channel]; avg+=g[k];
    }
    avg/=g.size();
    for(int y=0;y<h;++y)for(int x=0;x<w;++x) {
        auto hann=[](int i,int n){return n<3?1.:.5-.5*std::cos(2*pi*i/(n-1));};
        g[at(x,y,w)]=(g[at(x,y,w)]-avg)*hann(x,w)*hann(y,h);
    }
    return transform(g,w,h);
}
double psnr(const Image& a,const Image& b) {
    double s=0; for(size_t i=0;i<a.rgb.size();++i){double d=double(a.rgb[i])-b.rgb[i];s+=d*d;}
    return s==0?std::numeric_limits<double>::infinity():10*std::log10(255.*255.*a.rgb.size()/s);
}
struct Metric {std::wstring name; double value; std::wstring unit;};
// Fixed FFT tiles with reflected halo keep working memory independent of photo size.
// The retained core is farther than the effective impulse-response radius from tile seams.
Image filterTiles(const Image& im,const Field& response,int n,int halo) {
    Image out=canvas(im.w,im.h); const int step=n-2*halo; Field plane(size_t(n)*n);
    for(int y0=0;y0<im.h;y0+=step) for(int x0=0;x0<im.w;x0+=step) for(int c=0;c<3;++c){
        for(int y=0;y<n;++y) for(int x=0;x<n;++x)
            plane[at(x,y,n)]=im.rgb[3*at(mirror(x0+x-halo,im.w),mirror(y0+y-halo,im.h),im.w)+c];
        fft2(plane,n,n,false);
        for(size_t i=0;i<plane.size();++i) plane[i]*=response[i];
        fft2(plane,n,n,true);
        for(int y=0;y<std::min(step,im.h-y0);++y)for(int x=0;x<std::min(step,im.w-x0);++x)
            out.rgb[3*at(x0+x,y0+y,im.w)+c]=byte(plane[at(x+halo,y+halo,n)].real());
    }
    return out;
}
std::pair<double,double> gradStats(const Image& im){
    double sum=0,sq=0;
    for(int y=0;y<im.h;++y) for(int x=0;x<im.w;++x) {
        auto i=at(x,y,im.w); double a=lum(im,i),dx=a-lum(im,at(std::max(0,x-1),y,im.w)),dy=a-lum(im,at(x,std::max(0,y-1),im.w));
        sum+=std::hypot(dx,dy);sq+=dx*dx+dy*dy;
    }return {sum/count(im),std::sqrt(sq/count(im))};
}
