function test_dehaze
% Test scene recovery, safety near degeneracies, and full-resolution GUI export.
project = fileparts(fileparts(mfilename('fullpath')));
oldPath = path;
resetPath = onCleanup(@()path(oldPath)); %#ok<NASGU>
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
mountain = fl_photo_load(fullfile(project,'app','assets','welcome-mountain.jpg'));
[x,y] = meshgrid(single(linspace(0,1,size(mountain,2))),single(linspace(0,1,size(mountain,1))));
transmission = .37+.23*y+.07*x;
airlight = reshape(single([.91 .94 .98]),1,1,3);
haze = mountain.*transmission + airlight.*(1-transmission);
[out,info] = fl_dehaze(haze,.85);
inputError = mean((haze(:)-mountain(:)).^2,'double');
outputError = mean((out(:)-mountain(:)).^2,'double');
assert(outputError < .4*inputError,'Synthetic haze recovery did not approach its reference.');
assert(info.Applied && info.MeanTransmission>0 && info.MeanTransmission<1);
assert(all(abs(info.Airlight-double(airlight(:)')) < .12));
assert(all(isfinite(out(:)) & out(:)>=0 & out(:)<=1));
assert(isequal(fl_dehaze(haze,0),haze));
flat = repmat(reshape(single([.13 .58 .29]),1,1,3),24,30);
assert(isequal(fl_dehaze(flat,1),flat));
night = single(.03+.04*x(1:10,:));
assert(isequal(fl_dehaze(night,1),night));
assert(isequal(fl_dehaze(uint16(65535),0),single(1)));
for dims = {[1 1500],[1500 1]}
    line = reshape(single(linspace(.3,.9,1500)),dims{1});
    lineOut = fl_dehaze(line,1);
    assert(isequal(size(lineOut),size(line)) && all(isfinite(lineOut(:))));
end
assertThrows(@()fl_dehaze([1 NaN],.8));
assertThrows(@()fl_dehaze(mountain,-.1));

f = uifigure('Visible','off','Position',[30 30 1180 720]);
closeFigure = onCleanup(@()delete(f)); %#ok<NASGU>
whole = uigridlayout(f,[1 2],'ColumnWidth',{220,'1x'});
side = uigridlayout(whole,[1 1]);
view = uigridlayout(whole,[1 1]);
panel = FL_dehaze_gui('Parent',view,'ControlsParent',side);
drawnow;
assert(~isempty(findobj(side,'Tag','DehazeStrength')) && isempty(findobj(view,'Tag','DehazeStrength')));
actions = getappdata(panel,'DehazeActions');
before = findobj(panel,'Tag','DehazeInputImage');
after = findobj(panel,'Tag','DehazeOutputImage');
assert(isequal(before.CData,haze) && isequal(after.CData,out));
actions.LoadSample('mountain');
assert(isequal(before.CData,mountain));
% The strip is deliberately wider than both preview and parameter grids.
gray = [haze(:,:,1),haze(:,end:-1:1,1)];
actions.SetImage(gray);
actions.SetStrength(0);
assert(isequal(before.CData,after.CData));
actions.SetStrength(.7);
state = getappdata(panel,'DehazeState');
assert(max(state.PreviewSize)<max(state.SourceSize) && isequal(state.SourceSize,size(gray)));
expected = fl_dehaze(gray,.7);
file = [tempname '.png'];
cleanPng = onCleanup(@()removeTemp(file)); %#ok<NASGU>
actions.Export(file);
pixels = imread(file);
assert(isequal(pixels,uint8(round(255*expected))),'PNG does not match the full-size grayscale result.');
assertThrows(@()actions.Export(file));
fprintf('PASS test_dehaze: sample PSNR %.2f -> %.2f dB, full-size %d x %d grayscale export matched pixel for pixel.\n', ...
    -10*log10(inputError),-10*log10(outputError),size(gray,2),size(gray,1));
end

function assertThrows(f)
try
    f();
catch
    return
end
error('FL:Dehaze:ExpectedError','Invalid input or existing output was accepted.');
end

function removeTemp(file)
if isfile(file), delete(file); end
end
