function [Y,note]=fl_auto_adjust(X,goal,strength)
%FL_AUTO_ADJUST Goal-based correction of normalized sRGB, using base MATLAB.
goal=validatestring(goal,{'natural','shadows','paper','stripes','freqsoft','freqdetail'});
validateattributes(strength,{'numeric'},{'scalar','real','finite','>=',0,'<=',100});
X=single(X); Y=X;
if strength==0, note='效果强度为零，当前为原图。'; return; end
switch goal
    case {'natural','shadows'}
        [Y,note]=light(X,strcmp(goal,'shadows'));
    case 'paper'
        [Y,note]=paper(X);
    case 'stripes'
        [Y,note]=stripes(X);
    case {'freqsoft','freqdetail'}
        [Y,note]=spectralTexture(X,strcmp(goal,'freqdetail'));
end
if strength~=100, Y=X+single(strength/100).*(Y-X); end
end

function y=luminance(X)
y=.2126*X(:,:,1)+.7152*X(:,:,2)+.0722*X(:,:,3);
end

function q=levels(x,f)
% Use order statistics of 8-bit luminance for the same meter as the C++ tool.
v=sort(uint8(x(:)*255)); q=double(v(1+floor(f*(numel(v)-1))))/255;
end

function v=linear(s)
v=s/12.92; k=s>.04045; v(k)=((s(k)+.055)/1.055).^2.4;
end

function [Y,note]=light(X,shadowsOnly)
stride=max(1,ceil(sqrt(size(X,1)*size(X,2)/150000)));
q=levels(luminance(X(1:stride:end,1:stride:end,:)),[.1 .5 .98]);
Y=X; note='当前亮度已在目标范围内，已保留原图。';
if q(3)-q(1)<4.99/255, return; end
ev=0; shadows=0;
if shadowsOnly
    shadows=min(1,max(0,(105-255*q(1))/85));
elseif q(2)<103/255 || q(2)>151/255
    ev=min(1.45,max(-1.2,.72*log2(linear(.49)/linear(max(q(2),1/255)))));
    if ev>0
        limited=min(ev,-.85*log2(linear(q(3))));
        shadows=min(1,ev-limited); ev=limited;
    end
end
if abs(ev)<.01 && shadows<.02, return; end
if ev~=0
    L=min(1,linear(X)*single(2^ev)); Y=12.92*L; k=L>.0031308;
    Y(k)=1.055*L(k).^(1/2.4)-.055;
end
if shadows~=0
    l=luminance(Y); target=l+.6*single(shadows)*l.*(1-l).^2;
    delta=(Y-l).*(target./max(l,single(1e-5)));
    % Uniformly scale chroma when a lifted channel would exceed the RGB gamut.
    gain=min(1,min((1-target)./max(max(delta,[],3),eps('single')), ...
        target./max(-min(delta,[],3),eps('single'))));
    Y=min(1,max(0,target+gain.*delta));
end
note=sprintf('曝光 %+.2f EV，阴影补偿 %.0f%%。',ev,100*shadows);
end

function [Y,note]=paper(X)
[h,w,~]=size(X); cols=min(24,max(1,floor(w/32))); rows=min(24,max(1,floor(h/32)));
field=zeros(rows,cols,'single'); l=luminance(X);
for r=1:rows
    y0=floor((r-1)*h/rows)+1; y1=floor(r*h/rows);
    for c=1:cols
        x0=floor((c-1)*w/cols)+1; x1=floor(c*w/cols);
        tile=l(y0:max(1,floor((y1-y0+1)/60)):y1,x0:max(1,floor((x1-x0+1)/60)):x1);
        field(r,c)=levels(tile,.82);
    end
end
q=levels(field,[.05 .95]); target=q(2); Y=X;
if target<100/255 || target-q(1)<7.99/255
    note='未发现明显的纸面明暗差异，已保留原图。'; return
end
x=min(cols,max(1,((1:w)-.5)*cols/w+.5)); y=min(rows,max(1,((1:h)'-.5)*rows/h+.5));
left=floor(x); top=floor(y); dx=single(x-left); dy=single(y-top);
rowValues=field(:,left).*(1-dx)+field(:,min(left+1,cols)).*dx;
bg=rowValues(top,:).*(1-dy)+rowValues(min(top+1,rows),:).*dy;
ink=min(1,l./max(single(1/255),bg)); weight=min(1,max(0,(l/target-.42)/.21));
lift=min(single(95/255),max(0,target-max(l,bg))).*ink.^2.*weight.^2.*(3-2*weight);
Y=min(1,X+lift); note='已淡化纸面阴影，可对照检查笔画。';
end

function [Y,note]=stripes(X)
[h,w,~]=size(X); nr=min(512,h); nc=min(512,w); Y=X;
note='未检测到明确的周期条纹，已保留原图。';
if min(nr,nc)<24, return; end
rows=floor((h-nr)/2)+(1:nr); cols=floor((w-nc)/2)+(1:nc);
window=(.5-.5*cos(2*pi*(0:nr-1)'/(nr-1)))*(.5-.5*cos(2*pi*(0:nc-1)/(nc-1)));
power=zeros(nr,nc);
for c=1:3
    v=double(X(rows,cols,c))*255;
    power=power+abs(fftshift(fft2((v-mean(v(:))).*window))).^2;
end
fx=((0:nc-1)-floor(nc/2))/nc; fy=((0:nr-1)'-floor(nr/2))/nr;
rad=hypot(fx,fy); mask=rad>=.025 & rad<=.48 & (fx>0 | (fx==0 & fy>=0));
candidates=power; candidates(~mask)=-Inf; [peak,index]=max(candidates(:));
[r,c]=ind2sub(size(power),index);
neighbors=power(mod(r-1+(-1:1),nr)+1,mod(c-1+(-1:1),nc)+1);
share=peak/max(1,sum(power(:)));
if any(neighbors(:)>peak) || hypot(fx(c)*nc,fy(r)*nr)<4 || share<.016 || ...
        8*sqrt(peak/3)/(nr*nc)<2.5, return; end
u=fx(c)+offset(neighbors(2,:))/nc; v=fy(r)+offset(neighbors(:,2))/nr;
band=min(.022,max(.008,1.6/min(nr,nc))); depth=min(.94,max(.35,8*share));
% Fixed FFT tiles with reflected halos keep scratch space independent of photo size.
n=256; halo=min(72,ceil(.55/band));
axis=ifftshift((-n/2:n/2-1)/n);
notch=@(a,b) 1-depth*exp(-(wrap(axis-a).^2+wrap(axis'-b).^2)/(2*band^2));
response=single(notch(u,v).*notch(-u,-v)); response(1)=1;
Y=filterTiles(X,response,halo);
note=sprintf('已减轻周期约 %.1f 像素的条纹，可对照检查规则花纹。',1/hypot(u,v));
end
function [Y,note]=spectralTexture(X,enhance)
[h,w,~]=size(X); nr=min(256,h); nc=min(256,w);
rows=floor((h-nr)/2)+(1:nr); cols=floor((w-nc)/2)+(1:nc);
patch=double(luminance(X(rows,cols,:)));
power=abs(fft2((patch-mean(patch(:))).*hannAxis(nr)'.*hannAxis(nc))).^2;
radius=hypot(ifftshift((-floor(nc/2):ceil(nc/2)-1)/nc),ifftshift((-floor(nr/2):ceil(nr/2)-1)'/nr));
valid=radius>=.025 & radius<.5;
indices=1+floor(256*radius(valid)); energies=power(valid);
bands=accumarray(indices(:),energies(:),[128,1]);
band=find(cumsum(bands)>=.6*sum(bands),1)-1;
cutoff=max(.055,min(.20,(band+.5)/256));
axis=ifftshift((-128:127)/256);
response=exp(-log(2)*(axis.^2+axis'.^2)/cutoff^2);
name='频域柔化细纹';
if enhance, response=1+.8*(1-response); name='频域细节增强'; end
Y=filterTiles(X,single(response),24);
note=sprintf('%s · 低通半幅频率 %.3f 周期/像素',name,cutoff);
end
function v=hannAxis(n)
if n<3, v=ones(1,n); else, v=.5-.5*cos(2*pi*(0:n-1)/(n-1)); end
end
function Y=filterTiles(X,response,halo)
[h,w,~]=size(X); n=size(response,1); step=n-2*halo; Y=X;
for y=1:step:h
    iy=reflect(y-halo+(0:n-1),h); dy=1:min(step,h-y+1);
    for x=1:step:w
        ix=reflect(x-halo+(0:n-1),w); dx=1:min(step,w-x+1);
        tile=ifft2(fft2(X(iy,ix,:)).*response,'symmetric');
        Y(y-1+dy,x-1+dx,:)=min(1,max(0,tile(halo+dy,halo+dx,:)));
    end
end
end
function x=wrap(x)
x=mod(x+.5,1)-.5;
end
function d=offset(p)
p=log(p+1e-25); curvature=p(1)-2*p(2)+p(3); d=0;
if curvature < -1e-9, d=min(.5,max(-.5,.5*(p(1)-p(3))/curvature)); end
end
function i=reflect(i,n)
if n==1, i=ones(size(i)); return; end
t=mod(i-1,2*(n-1)); i=1+min(t,2*(n-1)-t);
end
