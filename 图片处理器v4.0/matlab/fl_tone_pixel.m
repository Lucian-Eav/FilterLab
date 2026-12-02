function rgb = fl_tone_pixel(u)
%#codegen
% u = [red;green;blue;contrast;shadows;highlights;saturation;vibrance].
% Rec.709 tone curve and hue-preserving gamut compression from fl_photo_process.
rgb = zeros(3,1);
lum = .2126*u(1) + .7152*u(2) + .0722*u(3);
target = lum + .6*u(5)*lum*(1-lum)^2 + .6*u(6)*lum^2*(1-lum);
target = min(1,max(0,target + 3.2*u(4)*(target-.5)*target*(1-target)));
peak = max(u(1:3)); sat=(peak-min(u(1:3)))/max(peak,1e-5);
delta=(u(1:3)-lum)*(target/max(lum,1e-5))*(1+u(7))*(1+u(8)*(1-sat));
scale=max(0,min([1;(1-target)/max(max(delta),1e-7);target/max(-min(delta),1e-7)]));
for k=1:3
    rgb(k)=target+delta(k)*scale;
end
end
