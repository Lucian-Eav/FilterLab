function [result, info, previewModel] = fl_dehaze(image, strength)
%FL_DEHAZE Recover a grayscale or RGB photograph from a daylight haze model.
% STRENGTH is in [0,1]. The result is single precision in [0,1]. Airlight
% and transmission are estimated from a dark channel (He, Sun & Tang,
% CVPR 2009). A luminance-guided filter refines the transmission edges.
if nargin < 2, strength = 0.85; end
validateattributes(strength,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
if ~(islogical(image) || isa(image,'uint8') || isa(image,'uint16') || ...
        isa(image,'single') || isa(image,'double')) || isempty(image) || issparse(image) || ...
        ~isreal(image) || ~(ismatrix(image) || (ndims(image)==3 && size(image,3)==3))
    error('FL:Dehaze:Image','需要非空的灰度或 RGB 图像。');
end
if isinteger(image)
    image = single(image) / single(intmax(class(image)));
elseif isfloat(image)
    if any(~isfinite(image(:))) || any(image(:)<0 | image(:)>1)
        error('FL:Dehaze:Range','浮点图像必须是 [0,1] 内的有限数。');
    end
    image = single(image);
else
    image = single(image);
end
[h,w,channels] = size(image);
result = image;
previewModel = [];
info = struct('Airlight',[],'MeanTransmission',1,'Strength',double(strength), ...
    'Applied',false,'Reason','identity');
if strength == 0, return; end

% Bound the memory needed by the estimator. The final reconstruction still
% uses each original pixel and refines its transmission with that pixel's luminance.
scale = min(1,768/max(h,w));
rows = unique(round(linspace(1,h,max(min(2,h),round(h*scale)))));
cols = unique(round(linspace(1,w,max(min(2,w),round(w*scale)))));
small = image(rows,cols,:);
guide = luminance(small);
sorted = sort(guide(:));
n = numel(sorted);
lo = sorted(max(1,round(.005*n)));
hi = sorted(max(1,round(.995*n)));
% Low exposure or almost no spatial contrast gives no reliable haze cue.
% Taper the estimate near these limits to avoid magnifying shadow noise.
confidence = min(1,max(0,(hi-.12)/.23)) * min(1,max(0,(hi-lo-.008)/.06));
if confidence == 0
    info.Reason = 'lowSignal';
    if nargout>=3, previewModel = struct('Info',info); end
    return
end

radius = max(2,round(min(size(guide))/65));
dark = localMin(min(small,[],3),radius);
% The brightest local dark channels give candidate patches. Estimate the
% airlight from the brighter half of their pixels to avoid isolated glints.
count = min(n,max(8,ceil(.003*n)));
[~,indices] = maxk(dark(:),count);
[~,order] = maxk(guide(indices),ceil(count/2));
pixels = reshape(small,[],channels);
air = median(pixels(indices(order),:),1);
air = max(air,.08);
air = reshape(air,1,1,channels);
normalized = min(small ./ air,[],3);
raw = 1 - .94*min(1,localMin(normalized,radius));

% Write the guided estimate as a(x)*luminance(x)+b(x). Interpolate only
% these slowly varying coefficients when applying it to a larger original.
smoothing = max(3,2*radius);
meanGuide = localMean(guide,smoothing);
meanRaw = localMean(raw,smoothing);
covariance = localMean(guide.*raw,smoothing) - meanGuide.*meanRaw;
variance = max(0,localMean(guide.^2,smoothing) - meanGuide.^2);
a = covariance ./ (variance+.001);
b = meanRaw - a.*meanGuide;
a = localMean(a,smoothing);
b = localMean(b,smoothing);

totalT = 0;
amount = single(strength)*confidence;
tileRows = max(1,min(256,floor(2e6/w)));
fullGrid = numel(rows)==h && numel(cols)==w;
if nargout>=3
    previewModel = struct('Transmission',zeros(h,w,'single'),'Confidence',confidence,'Air',air);
end
for first = 1:tileRows:h
    rr = first:min(h,first+tileRows-1);
    block = image(rr,:,:);
    if fullGrid
        slope = a(rr,:);
        bias = b(rr,:);
    else
        slope = interpolate(a,rows,cols,rr,1:w);
        bias = interpolate(b,rows,cols,rr,1:w);
    end
    t = min(1,max(.22,slope.*luminance(block)+bias));
    if nargout>=3, previewModel.Transmission(rr,:) = t; end
    t = 1 - amount.*(1-t);
    result(rr,:,:) = max(0,min(1,air + (block-air)./t));
    totalT = totalT + sum(t(:),'double');
end
info.Airlight = reshape(double(air),1,channels);
info.MeanTransmission = totalT/(h*w);
info.Applied = true;
info.Reason = 'estimated';
if nargout>=3, previewModel.Info=info; end
end

function y = luminance(x)
if size(x,3)==1
    y = x;
else
    y = .2126*x(:,:,1) + .7152*x(:,:,2) + .0722*x(:,:,3);
end
end

function y = localMin(x,r)
y = movmin(movmin(x,[r r],1),[r r],2);
end

function y = localMean(x,r)
y = movmean(movmean(x,[r r],1),[r r],2);
end

function y = interpolate(v,rows,cols,r,c)
if numel(rows)==1
    y = interp1(cols,v(:),c,'linear');
elseif numel(cols)==1
    y = interp1(rows,v(:),r(:),'linear');
else
    [xx,yy] = meshgrid(c,r);
    y = interp2(cols,rows,v,xx,yy,'linear');
end
y = single(y);
end
