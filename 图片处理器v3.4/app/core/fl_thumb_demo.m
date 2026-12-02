function X = fl_thumb_demo()
%FL_THUMB_DEMO Three woven samples with known fine, oblique threads.
% The smooth change in warp spacing produces conspicuous low-frequency
% moire when one source sample is taken for each thumbnail pixel.
[x,y] = meshgrid(single(1:1440),single(1:960));
u = (x-720)/720; v = (y-480)/480;
bg = 1-.13*(.6*u.^2+v.^2) + .04*(u-v);
X = bg.*reshape(single([201 182 159]),1,1,3);
X = swatch(X,x,y,420,390,706,550,-.22,[38 69 74],1);
X = swatch(X,x,y,950,580,654,590,.19,[157 83 55],2);
X = swatch(X,x,y,710,460,586,660,-.10,[44 109 112],3);
X = uint8(X);
end

function X = swatch(X,x,y,cx,cy,w,h,angle,color,id)
u = (x-cx)*cos(angle)+(y-cy)*sin(angle);
v = -(x-cx)*sin(angle)+(y-cy)*cos(angle);
% Distinct casting shadows and fine imperfections at the fabric edges.
outside = max(max(abs(u-13)-w/2,abs(v-19)-h/2),0);
shade = 1-.29*exp(-outside/12);
X = X.*shade;
edge = min(w/2-abs(u),h/2-abs(v));
inside = edge > 1.7*sin(v*1.45)+1.6*sin(u*1.25);
warp = 2*pi*(.228*u+.000032*u.^2+.026*v+.14*sin(v/37));
weft = 2*pi*(.204*v+.011*u);
pattern = 37*cos(warp)+14*sin(weft)+9*sin(warp).*cos(weft);
folds = 12*cos((u+.17*v)/84)+8*sin(v/56)-5*u/w;
% A woven ivory border gives a stable coarse reference around the threads.
border = (edge>22 & edge<27) | (edge>34 & edge<40);
selvage = edge<13;
for c=1:3
    band = color(c)+pattern+folds;
    band(border) = 184+(c==1)*24+pattern(border)*.6+folds(border);
    band(selvage) = band(selvage)*.65+16;
    if id == 3
        % A broad diagonal accent remains well below the target Nyquist rate.
        stripe = (u+.34*v>97 & u+.34*v<124) | (u+.34*v>139 & u+.34*v<148);
        band(stripe & ~border) = band(stripe & ~border)*.56+85;
    end
    tmp = X(:,:,c); tmp(inside) = band(inside); X(:,:,c) = tmp;
end
end
