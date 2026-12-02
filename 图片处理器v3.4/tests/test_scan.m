function test_scan(qaFolder)
%TEST_SCAN Check projective inverse, page orientation, a drag and full PNG export.
if nargin<1, qaFolder = ''; end
project = fileparts(fileparts(mfilename('fullpath')));
previousPath = path;
restorePath = onCleanup(@()path(previousPath)); %#ok<NASGU>
addpath(fullfile(project,'app'),fullfile(project,'app','core'));

% Define a known projective map with nonzero denominator slopes. Linear
% color ramps encode the source xy location at every rectified output pixel.
[h,w] = deal(245,318);
[xx,yy] = meshgrid(1:w,1:h);
rgb = single(cat(3,(xx-1)/(w-1),(yy-1)/(h-1),(.3*xx+.5*yy)/(w+h)));
truth = [218,10,33;17,231,12;.13,.21,1];
uv = [0 1 1 0;0 0 1 1;1 1 1 1];
xy = truth*uv; corners = (xy(1:2,:)./xy(3,:)).';
g = fl_scan_geometry(corners,[h,w],'a4portrait',875);
assert(isequal(g.OutputSize,[875,619]));
pixels = fl_scan_warp(rgb,g);
expected = analytic(truth,g.OutputSize,h,w);
warpError = max(abs(pixels-expected),[],'all');
assert(warpError<5e-7,'Interior positions or corner orientation are incorrect.');
rect = [1 1;w 1;w h;1 h];
plain = fl_scan_geometry(rect,[h w],'original',0);
assert(isequal(plain.OutputSize,[h w]));
identity = fl_scan_warp(rgb,plain);
assert(max(abs(identity-rgb),[],'all')<5e-7);
wide = fl_scan_geometry(rect,[h w],'a4landscape',875);
assert(isequal(wide.OutputSize,[619 875]));
assertThrows(@()fl_scan_geometry(rect([1 3 2 4],:),[h w]),'FL:Scan:Corners');
assertThrows(@()fl_scan_geometry(rect([1 2 2 4],:),[h w]),'FL:Scan:Corners');
assertThrows(@()fl_scan_geometry(rect([2 3 4 1],:),[h w]),'FL:Scan:Corners');
assertThrows(@()fl_scan_geometry(rect+2,[h w]),'FL:Scan:Corners');

% An off-center shadow and black printed strokes. Check paper uniformity and
% relative ink contrast instead of only confirming that the switch changes pixels.
paper = single(.48+.47*(xx-1)/(w-1));
strokes = mod(yy,35)<=2 & xx>30 & xx<w-30;
paper(strokes) = .16*paper(strokes);
corrected = fl_scan_warp(paper,plain,[],[],fl_scan_light(paper,plain));
bg = ~strokes & xx>12 & xx<w-12;
beforeStd = std(paper(bg)); afterStd = std(corrected(bg));
assert(afterStd<.16*beforeStd && mean(corrected(strokes))<.3*mean(corrected(bg)));

f = uifigure('Name','FilterLab · 扫描件','Color',[21 18 29]/255, ...
    'Position',[50 50 1130 760]);
closeFig = onCleanup(@()delete(f)); %#ok<NASGU>
host = uigridlayout(f,[1 1],'Padding',[0 0 0 0]);
p = FL_scan_gui(host); a = getappdata(p,'ScanActions');
drawnow;
state = getappdata(p,'ScanState'); old = state.Corners;
inputAxes = findobj(p,'Tag','ScanInputAxes');
driver = matlab.uitest.TestCase.forInteractiveUse;
driver.drag(inputAxes,old(1,:),old(1,:)+[54 32]); drawnow;
changed = getappdata(p,'ScanState');
assert(norm(changed.Corners(1,:)-old(1,:)-[54 32])<12,'The corner did not follow an actual drag.');
assert(isequal(changed.Corners(2:4,:),old(2:4,:)),'Dragging moved unrelated corners.');
assert(isempty(f.WindowButtonMotionFcn) && isempty(f.WindowButtonUpFcn),'Mouse callbacks were not restored.');
driver.press(findobj(p,'Tag','ScanReset')); drawnow;
assert(isequal(getappdata(p,'ScanState').Corners,old));
oldDetail = findobj(p,'Tag','ScanFineDetailImage').CData;
driver.press(findobj(p,'Tag','ScanOutputAxes'),[.65 .76].*fliplr(state.PreviewSize)); drawnow;
assert(~isequal(oldDetail,findobj(p,'Tag','ScanFineDetailImage').CData));

a.SetShadow(false);
a.SetImage(rgb,corners);
a.SetFormat('a4portrait'); a.SetLongEdge(875);
state = getappdata(p,'ScanState');
assert(isequal(state.OutputSize,g.OutputSize) && max(state.PreviewSize)<max(state.OutputSize));
assertThrows(@()a.SetCorners(corners([1,3,2,4],:)),'FL:Scan:Corners');
assert(isequal(getappdata(p,'ScanState').Corners,corners),'A rejected drag changed the last valid polygon.');
png = [tempname '.png']; removePng = onCleanup(@()removeTemp(png)); %#ok<NASGU>
a.Export(png);
saved = imread(png);
delta = abs(double(saved)-double(uint8(round(255*expected))));
assert(isequal(size(saved),size(expected)) && max(delta,[],'all')<=1 && mean(delta,'all')<.001);
a.LoadFile(png);
assert(isequal(getappdata(p,'ScanState').SourceSize,[875 619]));
a.LoadSample(); a.SetFormat('a4portrait'); a.SetLongEdge(1600); a.SetShadow(true);
if ~isempty(qaFolder)
    if ~isfolder(qaFolder), mkdir(qaFolder); end
    exportapp(f,fullfile(qaFolder,'扫描件工作台.png'));
    a.Export(fullfile(qaFolder,'扫描件示例-A4纵向.png'));
    a.SetFormat('a4landscape');
    assert(isequal(getappdata(p,'ScanState').OutputSize,[1131,1600]));
end
fprintf('PASS test_scan: projective error %.3g; shadow std %.4f -> %.4f; real drag, linked detail and %d x %d PNG verified.\n', ...
    warpError,beforeStd,afterStd,size(saved,2),size(saved,1));
end

function Y = analytic(H,shape,h,w)
[u,v] = meshgrid(linspace(0,1,shape(2)),linspace(0,1,shape(1)));
d = H(3,1)*u + H(3,2)*v + H(3,3);
x = (H(1,1)*u + H(1,2)*v + H(1,3))./d;
y = (H(2,1)*u + H(2,2)*v + H(2,3))./d;
Y = single(cat(3,(x-1)/(w-1),(y-1)/(h-1),(.3*x+.5*y)/(w+h)));
end

function assertThrows(action,id)
try
    action();
catch ex
    assert(strcmp(ex.identifier,id),ex.message);
    return
end
error('FL:Scan:Test','An invalid setting was accepted.');
end

function removeTemp(file)
if isfile(file), delete(file); end
end
