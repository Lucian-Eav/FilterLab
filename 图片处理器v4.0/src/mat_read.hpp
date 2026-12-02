#pragma once
#include "engine.hpp"
#include <fstream>
#include <cstring>
#include <cmath>
#include <stdexcept>
extern "C" {
#include "miniz_tinfl.h"
}
namespace fl::mat {
using Bytes=std::vector<unsigned char>;
struct Matrix{int w=0,h=0;std::vector<double> v;};
struct Item{int type;size_t n,next,start;};
inline uint32_t u32(const unsigned char* p){uint32_t v;std::memcpy(&v,p,4);return v;}
inline Item tag(const Bytes& b,size_t i,size_t end){
    if(i>end||end-i<8)throw std::runtime_error("MAT 数据块不完整");
    uint32_t t=u32(&b[i]);if(t>>16){auto n=t>>16;if(n>4)throw std::runtime_error("MAT 小数据块无效");return{int(t&65535),n,i+8,i+4};}
    auto n=u32(&b[i+4]);if(n>end-i-8)throw std::runtime_error("MAT 数据长度无效");
    return{(int)t,n,i+8+(t==15?size_t(n):((size_t(n)+7)&~size_t(7))),i+8};
}
template<class T>inline void numbers(const Bytes& b,Item a,Matrix& m){
    if(a.n!=m.v.size()*sizeof(T))throw std::runtime_error("MAT 矩阵长度不匹配");
    for(int x=0;x<m.w;x++)for(int y=0;y<m.h;y++){T v;std::memcpy(&v,&b[a.start+(size_t(x)*m.h+y)*sizeof(T)],sizeof(T));if(!std::isfinite((double)v))throw std::runtime_error("MAT 输入包含非有限值");m.v[size_t(y)*m.w+x]=v;}
}
inline void parse(const Bytes& b,size_t i,size_t end,std::map<std::string,Matrix>& vars,bool nested=false){
    while(i+8<=end){auto el=tag(b,i,end);i=el.next;
        if(el.type==15){
            if(nested)throw std::runtime_error("MAT 压缩层级无效");
            size_t cap=std::min<size_t>(std::max<size_t>(65536,el.n*3),256u<<20);
            Bytes decoded;
            for(;;){decoded.resize(cap);auto n=tinfl_decompress_mem_to_mem(decoded.data(),cap,&b[el.start],el.n,TINFL_FLAG_PARSE_ZLIB_HEADER);
                if(n!=TINFL_DECOMPRESS_MEM_TO_MEM_FAILED){decoded.resize(n);break;}
                if(cap>=(256u<<20))throw std::runtime_error("MAT 压缩块损坏或超过容量");cap=std::min<size_t>(cap*2,256u<<20);}
            parse(decoded,0,decoded.size(),vars,true);continue;
        }
        if(el.type!=14)continue;
        size_t stop=el.start+el.n;auto flags=tag(b,el.start,stop),dims=tag(b,flags.next,stop),name=tag(b,dims.next,stop);
        std::string key((const char*)b.data()+name.start,name.n);if(key!="x"&&key!="xn")continue;
        if(flags.n<8||(u32(b.data()+flags.start)&0x800)||dims.n!=8)throw std::runtime_error("题目数据应为实数二维矩阵");
        Matrix m;m.h=(int)u32(&b[dims.start]);m.w=(int)u32(&b[dims.start+4]);
        if(m.h<16||m.w<16||uint64_t(m.h)*m.w>16000000)throw std::runtime_error("题目矩阵尺寸无效");
        m.v.resize(size_t(m.h)*m.w);auto a=tag(b,name.next,stop);
        switch(a.type){case 1:numbers<int8_t>(b,a,m);break;case 2:numbers<uint8_t>(b,a,m);break;case 3:numbers<int16_t>(b,a,m);break;case 4:numbers<uint16_t>(b,a,m);break;case 5:numbers<int32_t>(b,a,m);break;case 6:numbers<uint32_t>(b,a,m);break;case 7:numbers<float>(b,a,m);break;case 9:numbers<double>(b,a,m);break;case 12:numbers<int64_t>(b,a,m);break;case 13:numbers<uint64_t>(b,a,m);break;default:throw std::runtime_error("题目矩阵数据类型不受支持");}vars[key]=std::move(m);
    }
}
// Level 4 stores five signed 32-bit fields before each name, with no file header.
// MOPT encodes machine, reserved zero, precision, and matrix class as decimal digits.
template<class T> inline T v4Scalar(const unsigned char* src,bool bigEndian) {
    T value;
    if(bigEndian)std::reverse_copy(src,src+sizeof(T),reinterpret_cast<unsigned char*>(&value));
    else std::memcpy(&value,src,sizeof(T));
    return value;
}
inline bool v4Type(int type,bool bigEndian) {
    int machine=bigEndian?1:0;
    return type>=0 && type/1000==machine && (type/100)%10==0 &&
           (type/10)%10<=5 && type%10<=2;
}
template<class T> inline void v4Values(const unsigned char* bytes,bool bigEndian,Matrix& m){
    for(int x=0;x<m.w;++x)for(int y=0;y<m.h;++y){
        size_t columnMajor=size_t(x)*m.h+y;
        double value=double(v4Scalar<T>(bytes+columnMajor*sizeof(T),bigEndian));
        if(!std::isfinite(value))throw std::runtime_error("MAT 输入包含非有限值");
        m.v[size_t(y)*m.w+x]=value;
    }
}
inline void parseV4(const Bytes& b,bool bigEndian,std::map<std::string,Matrix>& vars){
    static constexpr size_t precisionBytes[]={8,4,4,2,2,1};
    size_t pos=0;
    while(pos<b.size()){
        if(b.size()-pos<20)throw std::runtime_error("MAT v4 变量头不完整");
        auto header=[&](size_t field){return v4Scalar<int32_t>(&b[pos+field*4],bigEndian);};
        const int type=header(0),rows=header(1),cols=header(2),complex=header(3),nameLen=header(4);
        if(!v4Type(type,bigEndian)||rows<0||cols<0||(complex!=0&&complex!=1)||nameLen<2||nameLen>65536)
            throw std::runtime_error("MAT v4 变量头无效");
        pos+=20;
        if(size_t(nameLen)>b.size()-pos||b[pos+nameLen-1]!=0)throw std::runtime_error("MAT v4 变量名称不完整");
        std::string key(reinterpret_cast<const char*>(&b[pos]),size_t(nameLen-1));
        pos+=nameLen;
        const int precision=(type/10)%10;
        const uint64_t elements=uint64_t(rows)*cols;
        const size_t stride=precisionBytes[precision]*size_t(1+complex);
        if(elements>(b.size()-pos)/stride)throw std::runtime_error("MAT v4 矩阵数据被截断");
        if(key=="x"||key=="xn"){
            if(complex||type%10!=0||rows<16||cols<16||elements>16000000)
                throw std::runtime_error("题目需为尺寸有效的实数稠密矩阵");
            Matrix m{cols,rows,std::vector<double>(size_t(elements))};
            const auto* data=b.data()+pos;
            switch(precision){
                case 0:v4Values<double>(data,bigEndian,m);break;
                case 1:v4Values<float>(data,bigEndian,m);break;
                case 2:v4Values<int32_t>(data,bigEndian,m);break;
                case 3:v4Values<int16_t>(data,bigEndian,m);break;
                case 4:v4Values<uint16_t>(data,bigEndian,m);break;
                case 5:v4Values<uint8_t>(data,bigEndian,m);break;
            }
            vars[key]=std::move(m);
        }
        pos+=size_t(elements)*stride;
    }
}
inline std::pair<Matrix,Matrix> load(const std::filesystem::path& path){
    std::ifstream in(path,std::ios::binary|std::ios::ate);
    if(!in||in.tellg()<20||in.tellg()>std::streamoff(256u<<20))throw std::runtime_error("无法读取题目 MAT 文件");
    Bytes b((size_t)in.tellg());in.seekg(0);in.read((char*)b.data(),b.size());
    if(!in)throw std::runtime_error("MAT 文件读取不完整");
    if(!std::memcmp(b.data(),"MATLAB 7.3",10))
        throw std::runtime_error("MAT v7.3 请在 MATLAB 用 save(...,'x','xn','-v7') 转存。");
    std::map<std::string,Matrix> vars;
    if(v4Type(v4Scalar<int32_t>(b.data(),false),false))parseV4(b,false,vars);
    else if(v4Type(v4Scalar<int32_t>(b.data(),true),true))parseV4(b,true,vars);
    else if(b.size()>=128&&b[126]=='I'&&b[127]=='M')parse(b,128,b.size(),vars);
    else throw std::runtime_error("请选择 IEEE 大端/小端 MAT v4 或小端 v5/v7 文件。");
    if(!vars.count("x")||!vars.count("xn")||vars["x"].w!=vars["xn"].w||vars["x"].h!=vars["xn"].h)throw std::runtime_error("题目需包含同尺寸的 x 和 xn");
    return{std::move(vars["x"]),std::move(vars["xn"])};
}
}
