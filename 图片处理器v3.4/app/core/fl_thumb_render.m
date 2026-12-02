function [filtered,direct] = fl_thumb_render(source,preset)
%FL_THUMB_RENDER Sample the same field of view with and without a low-pass.
% Shrink by integrating each output pixel's complete footprint (box filter).
% Enlarge with bilinear interpolation. Output is the exact exportable RGB8.
p = fl_thumb_presets();
index = find(strcmp({p.ID},preset),1);
if isempty(index), error('thumb:preset','无效的预设。'); end
if isempty(source) || ndims(source) > 3 || ~ismember(size(source,3),[1 3])
    error('thumb:source','请选择灰度或 RGB 图像。');
end
if isa(source,'uint8')
    intensity = 1;
elseif isa(source,'uint16')
    intensity = 255/65535;
elseif islogical(source) || isfloat(source)
    if ~isreal(source) || any(~isfinite(source(:)) | source(:)<0 | source(:)>1)
        error('thumb:range','浮点图像应在 [0,1] 范围内。');
    end
    intensity = 255;
else
    error('thumb:type','不支持该像素类型。');
end
inH = size(source,1);
inW = size(source,2);
spec = p(index);
if spec.Height == 0
    factor = spec.Width/max(inW,inH);
    outW = max(1,round(factor*inW));
    outH = max(1,round(factor*inH));
    spanX = inW; spanY = inH;
else
    outW = spec.Width; outH = spec.Height;
    unit = min(inW/outW,inH/outH);
    spanX = outW*unit; spanY = outH*unit;
end
[Wx,col] = samples(inW,outW,spanX);
[Wy,row] = samples(inH,outH,spanY);
bands = size(source,3);
filtered = zeros(outH,outW,3,'uint8');
if nargout>1, direct = filtered; end
for c = 1:bands
    src = double(source(:,:,c));
    % Reduce the larger dimension first for panoramic and portrait inputs.
    if inW/outW > inH/outH
        scaled = Wy*(src*Wx');
    else
        scaled = (Wy*src)*Wx';
    end
    filtered(:,:,c) = uint8(full(scaled)*intensity);
    if nargout>1, direct(:,:,c) = uint8(src(row,col)*intensity); end
end
if bands==1
    filtered = repmat(filtered(:,:,1),1,1,3);
    if nargout>1, direct = repmat(direct(:,:,1),1,1,3); end
end
end

function [W,nearest] = samples(n,m,span)
% Source pixel i covers [i-1,i]. Centers and filter edges share an origin.
spacing = span/m;
origin = (n-span)/2;
left = max(0,origin+(0:m-1)*spacing);
right = min(n,origin+(1:m)*spacing);
center = (left+right)/2;
nearest = min(n,max(1,floor(center)+1));
if spacing <= 1
    coord = max(1,min(n,center+.5));
    base = floor(coord); frac = coord-base;
    W = sparse([1:m,1:m],[base,min(n,base+1)],[1-frac,frac],m,n);
else
    % Only the first and last contributing source pixel can be fractional.
    first = max(1,floor(left)+1);
    last = min(n,ceil(right));
    counts = last-first+1;
    group = repelem(1:m,counts);
    starts = cumsum([1,counts(1:end-1)]);
    ix = first(group)+(1:numel(group))-starts(group);
    weights = (min(right(group),ix)-max(left(group),ix-1))/spacing;
    W = sparse(group,ix,weights,m,n);
end
end
