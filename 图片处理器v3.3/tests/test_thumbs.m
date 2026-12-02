function test_thumbs(qaFolder)
%TEST_THUMBS Test alias rejection, matching preview/export pixels and batches.
project = fileparts(fileparts(mfilename('fullpath')));
previous = path;
restorePath = onCleanup(@()path(previous)); %#ok<NASGU>
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
if nargin<1, qaFolder = ''; end
scratch = tempname;
mkdir(scratch);
scratchCleaner = onCleanup(@()rmdir(scratch,'s')); %#ok<NASGU>

% At 4:1, a 0.23-cycles/source-pixel cosine folds to a resolvable beat.
x = 0:1279;
texture = repmat(.5+.46*cos(2*pi*.23*x),64,1);
[aa,point] = fl_thumb_render(texture,'thumb320');
aaRipple = std(double(aa(8,:,1))); aliasRipple = std(double(point(8,:,1)));
assert(aliasRipple > 75 && aaRipple < .115*aliasRipple,'Folded tone was not sufficiently rejected.');
assert(abs(mean(double(aa(:)))-127.5)<1,'Low-pass changed the DC component.');
% Constant preservation tests fractional footprints and single-pixel inputs.
uniform = fl_thumb_render(ones(13,937,'single')*(181/255),'thumb320');
assert(all(uniform(:)==181) && isequal(size(uniform),[4 320 3]));
flat = fl_thumb_render(uint8(109),'square800');
assert(isequal(size(flat),[800 800 3]) && all(flat(:)==109));
% A square cut from an exact 800-high image should be the center 800 columns.
wide = uint8(mod(0:999,251));
native = repmat(wide,800,1);
square = fl_thumb_render(native,'square800');
assert(isequal(square(:,:,1),native(:,101:900)));
assert(isequal(size(fl_thumb_render(native','wide1200')),[800 1200 3]));

% Exercise the published actions on two distinct real image inputs with
% identical base names. They must both survive a real multi-format export.
assets = fullfile(project,'app','assets');
mkdir(fullfile(scratch,'a')); mkdir(fullfile(scratch,'b'));
fileA = fullfile(scratch,'a','商品.jpg');
fileB = fullfile(scratch,'b','商品.png');
copyfile(fullfile(assets,'welcome-mountain.jpg'),fileA);
copyfile(fullfile(assets,'ridge-original.png'),fileB);
out = fullfile(scratch,'output'); mkdir(out);
f = uifigure('Position',[50 50 1030 622],'Color',[.08 .07 .11]);
closeWindow = onCleanup(@()delete(f)); %#ok<NASGU>
g = uigridlayout(f,[1 1],'Padding',[0 0 0 0]);
panel = FL_thumbs_gui(g);
actions = getappdata(panel,'ThumbsActions');
drawnow;
actions.LoadDemo();
hero = findobj(panel,'Tag','ThumbsPreview');
rawPatch = findobj(panel,'Tag','ThumbsDirect');
aaPatch = findobj(panel,'Tag','ThumbsFiltered');
demo = fl_thumb_demo();
[a,d] = fl_thumb_render(demo,'thumb320');
% Browser-backed layout arrives asynchronously after the uifigure is shown.
deadline = tic;
while toc(deadline)<6
    drawnow; pause(.05);
    ready = actions.GetState();
    if isequal(ready.PreviewRect,[1 1 320 213]) && ready.ROI(3)>120, break; end
end
assert(isequal(ready.PreviewRect,[1 1 320 213]) && ready.ROI(3)>120, ...
    'The first visible frame did not update to the actual viewport size.');
actions.SetROI(78,40);
s = actions.GetState(); r = s.ROI;
assert(isequal(rawPatch.ImageSource,repelem(patchOf(d,r),2,2,1)));
assert(isequal(aaPatch.ImageSource,repelem(patchOf(a,r),2,2,1)));
assert(~isequal(rawPatch.ImageSource,aaPatch.ImageSource));
assert(isequal(hero.ImageSource,patchOf(a,s.PreviewRect)) && strcmp(hero.ScaleMethod,'none'));
actions.SetROI(50,50);
if ~isempty(qaFolder)
    if ~isfolder(qaFolder), mkdir(qaFolder); end
    drawnow; exportapp(f,fullfile(qaFolder,'细纹对比.png'));
end
actions.ImportFiles({fileA,fileB,fileA});
s = actions.GetState();
assert(numel(s.Assets)==2 && s.Selected==1);
actions.Select(2); actions.SetPreset('square800'); actions.SetROI(100,100);
b = fl_photo_load(fileB);
expected = fl_thumb_render(b,'square800');
s = actions.GetState();
assert(s.PreviewRect(1)+s.PreviewRect(3)-1 == 800 && s.PreviewRect(2)+s.PreviewRect(4)-1 == 800);
assert(isequal(hero.ImageSource,patchOf(expected,s.PreviewRect)));
actions.SetOutputs({'thumb320','square800'},{'png','jpg'});
if ~isempty(qaFolder)
    actions.SetROI(50,50);
    zoom = findobj(panel,'Tag','ThumbsZoom'); zoom.Value = 'fit'; zoom.ValueChangedFcn(zoom,[]);
    drawnow; exportapp(f,fullfile(qaFolder,'实图封面.png'));
end
% An existing filename and previously exported runs must stay untouched.
sentinelPath = fullfile(out,'商品_square800_800x800.png');
sentinel = uint8([22 77;45 66]); imwrite(sentinel,sentinelPath);
files = actions.Export(out);
assert(numel(files)==8 && numel(unique(files))==8);
assert(isequal(imread(sentinelPath),sentinel));
for i=1:2
    input = fl_photo_load(s.Assets(i).Path);
    for k=1:2
        ids = {'thumb320','square800'};
        ref = fl_thumb_render(input,ids{k}); offset = (i-1)*4+(k-1)*2;
        lossless = imread(files{offset+1}); lossy = imread(files{offset+2});
        assert(isequal(lossless,ref) && isequal(size(lossy),size(ref)));
        assert(mean(abs(double(lossy(:))-double(ref(:)))) < 12);
    end
end
second = actions.Export(out);
assert(isempty(intersect(files,second)) && all(isfile(files)));
assert(isequal(imread(sentinelPath),sentinel));
if ~isempty(qaFolder)
    examples = fullfile(qaFolder,'双素材批量导出'); if ~isfolder(examples), mkdir(examples); end
    for i=1:numel(files), copyfile(files{i},examples); end
end
fprintf('THUMBS PASS: ripple %.2f -> %.2f RGB8 (%.1f%% reduction); 2 real inputs x 2 sizes x 2 formats, native ROI and no-overwrite verified.\n', ...
    aliasRipple,aaRipple,100*(1-aaRipple/aliasRipple));
end
function p = patchOf(image,r)
p = image(r(2):r(2)+r(4)-1,r(1):r(1)+r(3)-1,:);
end
