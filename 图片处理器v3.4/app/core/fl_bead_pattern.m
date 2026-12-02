function result = fl_bead_pattern(source,roi,width,maxColors)
%FL_BEAD_PATTERN Area-average a source crop and match a subset of the fixed palette.
% ROI = [left top width height] in 1-based photo pixels. Index(row,col) is
% the permanent 1-based colour code. Image data use sRGB in the range [0,1].
if ~(isfloat(source) && isreal(source) && ndims(source)==3 && size(source,3)==3 && ~isempty(source))
    error('fl_bead_pattern:Image','需要 [0,1] 范围内的浮点 RGB 照片。');
end
validateattributes(roi,{'numeric'},{'vector','numel',4,'finite','integer','positive'});
validateattributes(width,{'numeric'},{'scalar','real','finite','integer','>=',8,'<=',160});
validateattributes(maxColors,{'numeric'},{'scalar','real','finite','integer','>=',2,'<=',24});
roi = reshape(double(roi),1,4);
width = double(width);
height = max(1,round(width*roi(4)/roi(3)));
if roi(1)+roi(3)-1>size(source,2) || roi(2)+roi(4)-1>size(source,1)
    error('fl_bead_pattern:ROI','裁剪范围超出原图边界。');
end
if height>320
    error('fl_bead_pattern:Height','当前比例会超过 320 行。请减小图纸宽度或缩短裁剪区域。');
end
palette = fl_bead_palette();
rows = roi(2)+(0:roi(4)-1); cols = roi(1)+(0:roi(3)-1);
vertical = areaWeights(roi(4),height);
horizontal = areaWeights(roi(3),width);
samples = zeros(height,width,3);
for channel = 1:3
    plane = double(source(rows,cols,channel));
    if any(~isfinite(plane(:))) || any(plane(:)<0) || any(plane(:)>1)
        error('fl_bead_pattern:Range','裁剪区域包含超出 [0,1] 范围的像素。');
    end
    samples(:,:,channel) = vertical * plane * horizontal';
end
lab = toLab(reshape(samples,[],3));
swatches = toLab(double(palette.RGB)/255);
distance = zeros(size(lab,1),size(swatches,1));
for k = 1:size(swatches,1)
    distance(:,k) = sum((lab-swatches(k,:)).^2,2);
end
[~,nearest] = min(distance,[],2);
available = unique(nearest);
if numel(available)>maxColors
    % Choose the swatch that most reduces total squared colour error at
    % each step. Consider only shades actually requested by the photo.
    selected = zeros(1,maxColors);
    bestSoFar = inf(size(nearest));
    for k = 1:maxColors
        [~,position] = min(sum(min(distance(:,available),bestSoFar),1));
        selected(k) = available(position);
        bestSoFar = min(bestSoFar,distance(:,selected(k)));
        available(position) = [];
    end
    [~,slot] = min(distance(:,selected),[],2);
    nearest = selected(slot);
end
index = reshape(uint8(nearest),height,width);
result = struct('Width',width,'Height',height,'MaxColors',double(maxColors),'ROI',roi, ...
    'Index',index,'Counts',accumarray(double(index(:)),1,[24 1]),'Palette',palette);
end

function weights = areaWeights(n,m)
% Intersect two partitions of the same interval (also valid when m > n).
edges = unique([0:n,(0:m)*(n/m)]);
edges(end) = n;
span = diff(edges);
center = edges(1:end-1)+span/2;
src = min(n,1+floor(center));
dst = min(m,1+floor(center*(m/n)));
weights = sparse(dst,src,span*(m/n),m,n);
end

function lab = toLab(rgb)
linear = rgb/12.92;
bright = rgb>0.04045;
linear(bright) = ((rgb(bright)+.055)/1.055).^2.4;
xyz = linear*[.4124564 .2126729 .0193339; .3575761 .7151522 .1191920; .1804375 .0721750 .9503041];
xyz = xyz./[.95047 1 1.08883];
d = 6/29;
f = xyz/(3*d^2)+4/29;
above = xyz>d^3;
f(above) = nthroot(xyz(above),3);
lab = [116*f(:,2)-16,500*(f(:,1)-f(:,2)),200*(f(:,2)-f(:,3))];
end
