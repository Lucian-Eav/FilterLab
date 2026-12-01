function [Y, info] = fl_spatial_filter(X, kind, opts)
%FL_SPATIAL_FILTER 空间域实验室。输入为 [0,1] 的 single/double 灰度或 RGB 图。
% 输出为原尺寸、[0,1] 的 single。边缘类算子先取 Rec.709 亮度，其余逐通道。
% opts 可设 Size (3/5/7)、Sigma、Amount、Angle、Threshold、Kernel、Boundary。
% Boundary: replicate 复制端点；symmetric 对称并重复端点；zero 补零。
% Kernel 是卷积核（卷积时翻转），不自动归一化；带符号响应裁剪到 [0,1]。
% Sobel/Prewitt 各轴分别除以 4/3，使单位阶跃峰值为 1；合幅后限幅。
% Angle 沿亮度梯度法线方向，0° 向右，90° 向下，输出投影绝对值。
% info.Kernel 是实际卷积核，双核或非线性算子返回 []。
if nargin < 3, opts = struct(); end
if ~(isa(X,'single') || isa(X,'double')) || issparse(X) || ~isreal(X) ...
        || isempty(X) || ndims(X) > 3 || ~ismember(size(X,3), [1 3]) ...
        || any(~isfinite(X(:))) || min(X(:)) < 0 || max(X(:)) > 1
    error('FL:SpatialImage','图像须为 [0,1] 的有限实数灰度或 RGB 矩阵。');
end
if ~(isstruct(opts) && isscalar(opts))
    error('FL:SpatialOptions','参数须为标量结构体。');
end
kind = textValue(kind, '算子');
boundary = textValue(option(opts,'Boundary','replicate'), '边界');
if ~ismember(boundary, {'replicate','symmetric','zero'})
    error('FL:SpatialBoundary','边界模式须为 replicate、symmetric 或 zero。');
end
kernel = [];
if ismember(kind, {'mean','gaussian','median','erode','dilate','open','close'})
    width = numberOption(opts, 'Size', 3, 3, 7);
    if ~ismember(width,[3 5 7])
        error('FL:SpatialSize','邻域尺寸须为 3、5 或 7。');
    end
end
if ismember(kind, {'sobel','prewitt','laplacian','directional','edge'}) && size(X,3) == 3
    X = fl_ft_luma(X);
end

lap = [0 1 0; 1 -4 1; 0 1 0];
switch kind
    case 'mean'
        kernel = ones(width) / width^2;
        Y = filterChannels(X, kernel, boundary);
        description = sprintf('%d×%d 邻域等权平均，核系数之和为 1。',width,width);
    case 'gaussian'
        sigma = numberOption(opts,'Sigma',1,0,Inf);
        if sigma == 0
            error('FL:SpatialSigma','高斯标准差须大于 0。');
        end
        radius = floor(width/2);
        weights = exp(-0.5 * (((-radius:radius) / sigma).^2));
        weights = weights / sum(weights);
        kernel = weights' * weights;
        Y = filterChannels(X, kernel, boundary);
        description = sprintf('%d×%d 高斯加权平均，σ = %g，核系数之和为 1。',width,width,sigma);
    case 'median'
        Y = zeros(size(X),'single');
        for c = 1:size(X,3)
            Y(:,:,c) = localMedian(single(X(:,:,c)), width, boundary);
        end
        description = sprintf('取 %d×%d 邻域中位数，抑制孤立的亮点和暗点。',width,width);
    case {'sobel','prewitt','directional','edge'}
        isPrewitt = strcmp(kind,'prewitt');
        if isPrewitt, smooth = [1 1 1]; else, smooth = [1 2 1]; end
        smooth = smooth / sum(smooth);
        [gx, gy] = gradientPair(X, smooth, boundary);
        if strcmp(kind,'directional')
            angle = numberOption(opts,'Angle',0,-Inf,Inf);
            dx = cosd(angle);
            dy = sind(angle);
            kx = smooth' * [1 0 -1];
            kernel = dx*kx + dy*kx';
            Y = abs(dx * gx + dy * gy);
            description = sprintf('取 Sobel 梯度沿 %g° 的投影绝对值。0° 向右、90° 向下，角度表示边缘法线。',angle);
        else
            Y = min(1, hypot(gx,gy));
            if strcmp(kind,'edge')
                threshold = numberOption(opts,'Threshold',.2,0,1);
                Y = single(Y > threshold);
                description = sprintf('Sobel 亮度梯度幅值严格大于 %g 的像素置 1，其余置 0。',threshold);
            elseif isPrewitt
                description = 'Prewitt 横纵响应各除以 3，取梯度幅值，大于 1 的值记为 1。单位阶跃峰值为 1。';
            else
                description = 'Sobel 横纵响应各除以 4，取梯度幅值，大于 1 的值记为 1。单位阶跃峰值为 1。';
            end
        end
    case 'laplacian'
        kernel = lap/4;
        Y = abs(filterChannels(X, kernel, boundary));
        description = '四邻域拉普拉斯响应取绝对值并除以 4，显示两种极性的亮度突变。';
    case 'sharpen'
        amount = numberOption(opts,'Amount',1,0,realmax/8);
        kernel = -amount*lap;
        kernel(2,2) = kernel(2,2) + 1;
        Y = filterChannels(X, kernel, boundary);
        description = sprintf('从原图减去 %g 倍四邻域拉普拉斯响应，结果裁剪至 [0,1]。',amount);
    case 'custom'
        identity = [0 0 0; 0 1 0; 0 0 0];
        kernel = option(opts,'Kernel',identity);
        if ~isnumeric(kernel) || issparse(kernel) || ~isreal(kernel) || isempty(kernel) ...
                || ~ismatrix(kernel) || any(mod(size(kernel),2) ~= 1) || any(~isfinite(kernel(:)))
            error('FL:SpatialKernel','卷积核须为非空、奇数行和奇数列的有限实数矩阵。');
        end
        kernel = double(kernel);
        Y = filterChannels(X, kernel, boundary);
        description = '按所给系数做二维卷积（翻转核），保留响应符号后裁剪至 [0,1]。';
    case {'erode','dilate','open','close'}
        switch kind
            case 'erode'
                steps = false;
                action = '取邻域最小值，使亮区收缩';
            case 'dilate'
                steps = true;
                action = '取邻域最大值，使亮区扩张';
            case 'open'
                steps = [false true];
                action = '先腐蚀后膨胀，去除小亮点';
            case 'close'
                steps = [true false];
                action = '先膨胀后腐蚀，填补小暗孔';
        end
        Y = zeros(size(X),'single');
        for c = 1:size(X,3)
            plane = single(X(:,:,c));
            for dilate = steps
                plane = localExtrema(plane, width, boundary, dilate);
            end
            Y(:,:,c) = plane;
        end
        description = sprintf('%d×%d 平坦方形邻域，%s。',width,width,action);
    otherwise
        error('FL:SpatialKind','未知的空间域算子 “%s”。',kind);
end
Y = single(min(1, max(0, Y)));
info = struct('Kernel',kernel,'Description',description);
end

function value = option(opts,name,fallback)
if isfield(opts,name), value = opts.(name); else, value = fallback; end
end

function value = numberOption(opts,name,fallback,lo,hi)
value = option(opts,name,fallback);
if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value) || value < lo || value > hi
    error('FL:SpatialParameter','参数 %s 超出允许范围或不是有限实数。',name);
end
value = double(value);
end

function value = textValue(value,label)
if isstring(value) && isscalar(value), value = char(value); end
if ~ischar(value) || ~isrow(value) || isempty(value)
    error('FL:SpatialText','%s须为非空文本。',label);
end
value = lower(strtrim(value));
end

function Y = filterChannels(X,kernel,boundary)
pad = (size(kernel)-1)/2;
Y = zeros(size(X),'single');
% Use double accumulation so signed contributions cancel before rounding.
% Scaling extreme kernels keeps the accumulation finite before clipping.
scale = 1;
peak = max(abs(kernel(:)));
if peak > realmax/numel(kernel)
    scale = peak;
    kernel = kernel/scale;
end
for c = 1:size(X,3)
    P = paddedPlane(X(:,:,c),pad,boundary);
    response = conv2(double(P),kernel,'valid');
    Y(:,:,c) = single(scale * response);
end
end

function [gx,gy] = gradientPair(X,smooth,boundary)
P = paddedPlane(X,[1 1],boundary);
% Opposite samples are subtracted first, so gradients of constants are exactly 0.
smooth = cast(smooth,'like',X);
gx = conv2(P(:,3:end)-P(:,1:end-2),smooth','valid');
gy = conv2(P(3:end,:)-P(1:end-2,:),smooth,'valid');
end

function P = paddedPlane(X,pad,boundary)
[rows,cols] = size(X);
if strcmp(boundary,'zero')
    P = zeros(rows+2*pad(1),cols+2*pad(2),'like',X);
    P(pad(1)+(1:rows),pad(2)+(1:cols)) = X;
else
    ir = borderIndices(rows,pad(1),boundary);
    ic = borderIndices(cols,pad(2),boundary);
    P = X(ir,ic);
end
end

function index = borderIndices(count,radius,boundary)
index = (1-radius):(count+radius);
if strcmp(boundary,'replicate')
    index = max(1,min(count,index));
else
    phase = mod(index-1, 2*count);
    index = 1 + min(phase, 2*count-1-phase);
end
end

function Y = localExtrema(X,width,boundary,dilate)
radius = floor(width/2);
P = paddedPlane(X,[radius radius],boundary);
% Flat square extrema separate exactly into a vertical then a horizontal pass.
if dilate
    stripe = movmax(P,[0 width-1],1,'Endpoints','discard');
    Y = movmax(stripe,[0 width-1],2,'Endpoints','discard');
else
    stripe = movmin(P,[0 width-1],1,'Endpoints','discard');
    Y = movmin(stripe,[0 width-1],2,'Endpoints','discard');
end
end

function Y = localMedian(X,width,boundary)
[rows,cols] = size(X);
radius = floor(width/2);
P = paddedPlane(X,[radius radius],boundary);
Y = zeros(rows,cols,'like',X);
% Bound the neighborhood buffer to about 4 MiB, even for panoramic photos.
tileSide = floor(sqrt(2^20 / width^2));
for col = 1:tileSide:cols
    cc = col:min(cols,col+tileSide-1);
    for row = 1:tileSide:rows
        rr = row:min(rows,row+tileSide-1);
        stack = zeros(numel(rr),numel(cc),width^2,'like',X);
        for j = 0:width-1
            for i = 0:width-1
                stack(:,:,1+i+j*width) = P(rr+i,cc+j);
            end
        end
        Y(rr,cc) = median(stack,3);
    end
end
end
