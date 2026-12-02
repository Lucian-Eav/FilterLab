function G = fl_scan_geometry(corners,sourceSize,format,longEdge)
%FL_SCAN_GEOMETRY Map normalized paper coordinates [u,v] to photo pixels [x,y].
% Corners follow the paper clockwise: top-left, top-right, bottom-right, bottom-left.
if nargin < 3, format = 'original'; end
if nargin < 4, longEdge = 0; end
validateattributes(sourceSize,{'numeric'},{'real','vector','finite','integer','>=',2});
if numel(sourceSize)<2
    error('FL:Scan:Size','照片宽、高均须至少为 2 像素。');
end
validateattributes(corners,{'numeric'},{'real','finite','size',[4 2]});
validateattributes(longEdge,{'numeric'},{'real','finite','integer','scalar','nonnegative','<=',12000});
if longEdge==1, error('FL:Scan:Size','导出长边须至少为 2 像素。'); end
corners = double(corners);
h = sourceSize(1); w = sourceSize(2);
if any(corners(:,1)<1 | corners(:,1)>w | corners(:,2)<1 | corners(:,2)>h)
    error('FL:Scan:Corners','角点必须位于照片内。');
end
edge = corners([2 3 4 1],:) - corners;
lengths = hypot(edge(:,1),edge(:,2));
next = [2 3 4 1];
turn = edge(:,1).*edge(next,2)-edge(:,2).*edge(next,1);
if any(lengths<.9) || any(turn<=1e-4*lengths.*lengths(next)) || ...
        mean(corners([1 2],2))>=mean(corners([3 4],2)) || ...
        mean(corners([1 4],1))>=mean(corners([2 3],1))
    error('FL:Scan:Corners','请按左上、右上、右下、左下放置四点，纸张边缘不可交叉或重合。');
end

% Opposite-edge means estimate apparent size when no physical ratio is known.
natural = 1+[mean(lengths([2 4])),mean(lengths([1 3]))];
format = validatestring(format,{'original','a4portrait','a4landscape'});
switch format
    case 'original',    ratio = natural(2)/natural(1);
    case 'a4portrait',  ratio = 210/297;
    case 'a4landscape', ratio = 297/210;
end
if longEdge==0, longEdge = round(max(natural)); end
shape = [1 ratio];
outSize = max(2,round(longEdge*shape/max(shape)));

% Solve in a centered, scaled coordinate system to avoid a dependence on
% where the paper lies within a large original photo.
origin = mean(corners,1);
scale = max(lengths);
xy = (corners-origin)/scale;
unit = [0 0;1 0;1 1;0 1];
P = [unit,ones(4,1)];
A = [P,zeros(4,3),-xy(:,1).*unit; zeros(4,3),P,-xy(:,2).*unit];
if rcond(A)<1e-10, error('FL:Scan:Corners','这组角点太接近一条直线。'); end
coeff = A\xy(:);
H = [scale 0 origin(1);0 scale origin(2);0 0 1]*reshape([coeff;1],3,3).';
G = struct('H',H,'OutputSize',outSize,'Corners',corners,'Format',format);
end
