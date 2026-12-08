function result=fl_looks(action,X,varargin)
%FL_LOOKS Photo style catalog, offline suggestions and full-resolution rendering.
persistent presets recipes
if isempty(presets)
    paths=fl_app_paths();
    f=fopen(fullfile(paths.Assets,'looks','presets.tsv'),'rt','n','UTF-8');
    if f<0, error('FilterLab:LooksCatalog','缺少滤镜参数文件 assets/looks/presets.tsv。'); end
    closeFile=onCleanup(@()fclose(f)); %#ok<NASGU>
    rows=textscan(f,'%s%s%s%f%f%f%f%f%f%f%f','HeaderLines',1,'Delimiter','\t');
    count=numel(rows{1});
    if count<2 || ~strcmp(rows{1}{1},'original') || numel(unique(rows{1}))~=count || ...
            any(~isfinite([rows{4:end}]),'all')
        error('FilterLab:LooksCatalog','滤镜目录不完整。');
    end
    presets=struct('Names',{rows{2}'},'Mode',{rows{3}'},'Params',[rows{4:end}]);
end
if strcmp(action,'names'), result=presets.Names; return; end
if strcmp(action,'refine')
    if isempty(recipes)
        paths=fl_app_paths();
        f=fopen(fullfile(paths.Assets,'looks','subjects.tsv'),'rt','n','UTF-8');
        if f<0, error('FilterLab:LooksCatalog','缺少主体推荐参数文件。'); end
        closeRecipes=onCleanup(@()fclose(f)); %#ok<NASGU>
        rows=textscan(f,'%s%f%f%f','HeaderLines',1,'Delimiter','\t');
        if isempty(rows{1}) || numel(unique(rows{1}))~=numel(rows{1}) || ...
                any(~isfinite([rows{2:4}]),'all') || ...
                any(rows{2}~=fix(rows{2}) | rows{2}<0 | rows{2}>=numel(presets.Names)) || ...
                any(rows{3}~=fix(rows{3}))
            error('FilterLab:LooksCatalog','主体推荐参数表无效。');
        end
        recipes=struct('Profiles',{rows{1}},'Presets',1+rows{2},'Strength',rows{3},'EV',rows{4});
    end
    result=X; fine=varargin{1};
    if X.Preset==1 || isempty(fine), return; end
    row=find(strcmp(recipes.Profiles,fine.profile),1);
    if isempty(row) && ~strcmp(fine.profile,'other'), return; end
    result.Subject=fine.subject;
    if ~isempty(row)
        result.Preset=recipes.Presets(row);
        result.Strength=min(100,max(0,X.Strength+recipes.Strength(row)));
        offset=recipes.EV(row);
        if X.P98>=.96, offset=min(0,offset); end
        result.EV=min(1,max(-1,round(100*(X.EV+offset))/100));
    end
    return
end
if ~isnumeric(X) || isempty(X) || size(X,3)~=3, error('FilterLab:LooksRGB','需要 RGB 照片。'); end
X=single(X);
switch action
    case 'recommend'
        if isempty(varargin), scenePixels=X; else, scenePixels=varargin{1}; end
        result=suggest(X,scenePixels);
    case 'apply'
        index=varargin{1}; strength=varargin{2}; ev=varargin{3};
        validateattributes(index,{'numeric'},{'integer','scalar','>=',1,'<=',numel(presets.Names)});
        validateattributes(strength,{'numeric'},{'scalar','real','finite','>=',0,'<=',100});
        validateattributes(ev,{'numeric'},{'scalar','real','finite','>=',-1,'<=',1});
        if index==1 || strength==0, result=X; return; end
        result=renderLook(X,presets.Mode{index},presets.Params(index,:),strength/100,ev);
    otherwise
        error('FilterLab:LooksAction','未知滤镜操作。');
end
end

function out=suggest(X,scenePixels)
stride=max(1,ceil(sqrt(size(X,1)*size(X,2)/40000)));
sample=X(1:stride:end,1:stride:end,:);
lum=sort(reshape(uint8(255*luma(sample)),[],1));
q=double(lum(1+floor((numel(lum)-1)*[.05 .50 .98])))/255;
spread=q(3)-q(1);
out=struct('Subject','近似纯色','Preset',1,'Strength',0,'EV',0,'P98',q(3));
if spread<.016, return; end
chroma=mean(max(sample,[],3)-min(sample,[],3),'all','double');
code=fl_scene_subject(scenePixels);
switch code
    case 'animal',   out.Subject='动物'; out.Preset=2;
    case 'nature',   out.Subject='自然景物'; out.Preset=4;
    case 'food',     out.Subject='食物'; out.Preset=3;
    case 'city',     out.Subject='建筑或街景'; out.Preset=5;
    case 'portrait', out.Subject='人物相关'; out.Preset=8;
    otherwise
        out.Subject='主体不确定'; out.Preset=2;
        if chroma<.027, out.Subject='主体不确定 · 近黑白'; out.Preset=6;
        elseif spread<.38, out.Subject='主体不确定 · 低对比'; out.Preset=4; end
end
if q(2)<.38 || q(2)>.62
    boundary=min(.62,max(.38,q(2)));
    out.EV=min(.9,max(-.75,.45*log2(decode(boundary)/decode(max(1/255,q(2))))));
    if out.EV>0, out.EV=min(out.EV,.15-.85*log2(decode(q(3)))); end
end
out.EV=round(out.EV*100)/100;
out.Strength=round(100*min(.76,max(.36,.68-.48*chroma+.08*(spread<.38))));
end

function Y=renderLook(X,mode,p,mix,ev)
[h,w,~]=size(X);
Y=zeros(size(X),'single');
exposure=single(2^ev);
useEdges=any(strcmp(mode,{'poster','sketch'}));
% The one-row halo on each strip is sufficient for the centred gradient.
for first=1:128:h
    last=min(h,first+127);
    rows=max(1,first-1):min(h,last+1);
    original=X(first:last,:,:);
    rgb=X(rows,:,:);
    if ev~=0, rgb=encode(min(1,decode(rgb)*exposure)); end
    l=luma(rgb);
    sub=(first:last)-rows(1)+1;
    if useEdges
        dx=l(sub,[2:w w])-l(sub,[1 1:w-1]);
        dy=l(min(size(l,1),sub+1),:)-l(max(1,sub-1),:);
        edge=min(1,2.4*hypot(dx,dy));
    end
    rgb=rgb(sub,:,:); l=l(sub,:);
    t=min(1,max(0,(l-.5)*p(1)+.5)).^p(5);
    t=p(3)+(p(4)-p(3))*t;
    tint=p(6)*(1-t).^2+p(7)*t.^2;
    v=t+(rgb-l)*p(2)+tint.*reshape(single([1 .09 -.85]),1,1,3);
    switch mode
        case 'duo'
            blue=reshape(single([.025 .13 .27]),1,1,3);
            paper=reshape(single([.94 .975 .965]),1,1,3);
            v=blue+t.*(paper-blue);
        case 'poster'
            v=round(min(1,max(0,v))*6)/6.*(1-.46*edge);
        case 'sketch'
            v=.97-.14*(1-l)-.78*sqrt(edge);
    end
    if p(8)~=0
        seed=uint32(mod(73856093*mod(0:w-1,4096)+19349663*mod((first-1:last-1)',4096)+2654435769,2^32));
        seed=bitxor(seed,bitshift(seed,13)); seed=bitxor(seed,bitshift(seed,-17)); seed=bitxor(seed,bitshift(seed,5));
        v=v+p(8)*(single(bitand(seed,uint32(255)))/255-.5);
    end
    Y(first:last,:,:)=original+mix*(min(1,max(0,v))-original);
end
end
function y=luma(X)
y=.2126*X(:,:,1)+.7152*X(:,:,2)+.0722*X(:,:,3);
end
function y=decode(x)
y=x/12.92; k=x>.04045; y(k)=((x(k)+.055)/1.055).^2.4;
end
function y=encode(x)
y=12.92*x; k=x>.0031308; y(k)=1.055*x(k).^(1/2.4)-.055;
end
