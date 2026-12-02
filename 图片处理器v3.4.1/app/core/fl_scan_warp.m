function Y = fl_scan_warp(X,G,u,v,light)
%FL_SCAN_WARP Inverse projective rectification with bilinear interpolation.
% u and v are independent vectors of normalized output coordinates. Supply
% subranges for a detail view or all pixel centers for full-size export.
if nargin<3 || isempty(u), u = linspace(0,1,G.OutputSize(2)); end
if nargin<4 || isempty(v), v = linspace(0,1,G.OutputSize(1)); end
if nargin<5, light = []; end
u = double(u(:).'); v = double(v(:));
[h,w,channels] = size(X);
H = G.H;
Y = zeros(numel(v),numel(u),channels,'single');
tileRows = max(1,floor(128000/numel(u)));
for start = 1:tileRows:numel(v)
    rows = start:min(start+tileRows-1,numel(v));
    vv = v(rows);
    denom = (H(3,1)*u + H(3,2)*vv) + H(3,3);
    x = ((H(1,1)*u + H(1,2)*vv) + H(1,3))./denom;
    y = ((H(2,1)*u + H(2,2)*vv) + H(2,3))./denom;
    x = min(w,max(1,x)); y = min(h,max(1,y));
    ix = min(w-1,floor(x)); iy = min(h-1,floor(y));
    wx = single(x-ix); wy = single(y-iy);
    idx = iy + (ix-1)*h;
    if ~isempty(light)
        shade = interp2(light,1+u*(size(light,2)-1),1+vv*(size(light,1)-1),'linear');
    end
    for c = 1:channels
        k = idx+(c-1)*h*w;
        a = X(k).*(1-wx)+X(k+h).*wx;
        b = X(k+1).*(1-wx)+X(k+h+1).*wx;
        plane = a.*(1-wy)+b.*wy;
        if ~isempty(light), plane = min(1,.96*plane./max(.16,shade)); end
        Y(rows,:,c) = plane;
    end
end
end
