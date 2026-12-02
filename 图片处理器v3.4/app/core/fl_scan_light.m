function light = fl_scan_light(X,G)
%FL_SCAN_LIGHT Estimate paper illumination independently of export resolution.
shape = max(2,round(180*G.OutputSize/max(G.OutputSize)));
thumb = fl_scan_warp(X,G,linspace(0,1,shape(2)),linspace(0,1,shape(1)));
if size(thumb,3)==3
    light = fl_ft_luma(thumb);
else
    light = thumb;
end
% A closing fills dark strokes. Smoothing the remaining paper samples
% retains slow lighting changes and avoids reintroducing stroke outlines.
light = fl_spatial_filter(light,'close',struct('Size',7));
for pass = 1:3
    light = fl_spatial_filter(light,'gaussian',struct('Size',7,'Sigma',2));
end
end
