function test_beads(qaFolder)
%TEST_BEADS Test colour math, editing, linked views, and printable tile contents.
% test_beads(qaFolder) also keeps an export and screenshots in an existing directory.
if nargin<1, qaFolder = ''; end
project = fileparts(fileparts(mfilename('fullpath')));
oldPath = path; resetPath = onCleanup(@()path(oldPath));
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
p = fl_bead_palette();
assert(numel(unique(p.Code))==24 && size(unique(p.RGB,'rows'),1)==24);
originalCodes = uint8([1:24;24:-1:1;circshift(1:24,5)]);
pixels = reshape(p.RGB(double(originalCodes(:)),:),3,24,3);
source = single(repelem(pixels,3,3,1))/255;
r = fl_bead_pattern(source,[1 1 72 9],24,24);
assert(isequal(r.Index,originalCodes) && all(r.Counts==3));
% Confirm that high frequency detail is averaged and not aliased by sampling.
checker = repmat(single([0 1;1 0]),8,8,3);
r = fl_bead_pattern(checker,[1 1 16 16],8,24);
flat = fl_bead_pattern(single(ones(16,16,3)/2),[1 1 16 16],8,24);
assert(isequal(r.Index,flat.Index));
r = fl_bead_pattern(source,[10 1 24 9],8,24);
assert(isequal(r.Index,originalCodes(:,4:11)));
r = fl_bead_pattern(source,[1 1 72 9],24,5);
assert(nnz(r.Counts)==5 && sum(r.Counts)==72);
assertFails(@()fl_bead_pattern(source,[1 1 73 9],24,5));
assertFails(@()fl_bead_pattern(source,[1 1 72 9],161,5));
assertFails(@()fl_bead_pattern(source,[1 1 1 9],160,5));

folder = tempname; mkdir(folder);
cleanFolder = onCleanup(@()rmdir(folder));
exerciseGUI(folder,qaFolder,project);
fprintf('PASS test_beads: exact swatches, anti-aliasing, crop and limits, edit/undo, linked selection, every printed cell, material counts, PNG and unique exports.\n');
end

function exerciseGUI(folder,qaFolder,project)
fig = uifigure('Visible','off','Position',[40 50 1150 655]);
cleanFig = onCleanup(@()delete(fig));
host = uigridlayout(fig,[1 1],'Padding',[0 0 0 0]);
child = FL_beads_gui(host);
api = getappdata(child,'BeadActions'); demo = api.GetResult();
assert(demo.Width==40 && demo.Height==48);
if ~isempty(qaFolder), drawnow; exportapp(fig,fullfile(qaFolder,'beads-full.png')); end
api.Load(fullfile(project,'app','assets','welcome-mountain.jpg'));
crop = findobj(child,'Tag','BeadCropPreset'); old = crop.Value; crop.Value = '人像 3∶4';
crop.ValueChangedFcn(crop,struct('PreviousValue',old));
r = api.GetResult();
assert(isequal(r.ROI,[31 1 540 720]));
api.SetROI([20 40 536 274]);
api.SetGrid(61,9);
r = api.GetResult();
assert(isequal(size(r.Index),[31 61]) && nnz(r.Counts)<=9);
api.SetDetail(true);
im = findobj(child,'Tag','BeadSourceImage');
im.ButtonDownFcn(im,struct('IntersectionPoint',[33 18 0]));
r = api.GetResult(); assert(isequal(r.Selected,[18 33]));
left = findobj(child,'Tag','BeadSourceAxes'); right = findobj(child,'Tag','BeadResultAxes');
assert(isequal(left.XLim,right.XLim) && isequal(left.YLim,right.YLim) && diff(left.XLim)==12);
before = r.Index(18,33); id = mod(double(before),24)+1;
button = findobj(child,'Tag',['BeadSwatch' r.Palette.Code{id}]);
button.ButtonPushedFcn(button,[]);
edited = api.GetResult(); assert(edited.Index(18,33)==id && nnz(edited.Index~=r.Index)==1);
assert(edited.Counts(id)==r.Counts(id)+1 && edited.Counts(before)==r.Counts(before)-1);
api.Undo(); restored = api.GetResult();
assert(isequal(restored.Index,r.Index) && isequal(restored.Counts,r.Counts));
api.Recolor(18,33,sprintf('%02d',id)); api.Select(1,1);
edited = api.GetResult(); assert(isequal(edited.Selected,[1 1]) && left.XLim(1)==.5 && left.YLim(1)==.5);
api.Select(18,33);
if ~isempty(qaFolder), drawnow; exportapp(fig,fullfile(qaFolder,'beads-detail.png')); end
paths = api.Export(folder);
removeFirst = onCleanup(@()removeExport(paths));
paths2 = api.Export(folder);
removeSecond = onCleanup(@()removeExport(paths2));
assert(~strcmp(paths.Folder,paths2.Folder) && isfile(paths.HTML) && isfile(paths2.Preview));
checkExport(paths,edited);
api.SetGrid(160,12);
wide = api.GetResult();
assert(wide.Width==160 && wide.Height>32);
if isempty(qaFolder)
    wideFiles = api.Export(folder);
    removeWide = onCleanup(@()removeExport(wideFiles));
else
    wideFiles = api.Export(qaFolder);
    fprintf('Wide printable example: %s\n',wideFiles.HTML);
end
checkExport(wideFiles,wide);
api.SetROI([20 40 1 1]); api.SetDetail(false);
assert(isequal(size(im.CData),[2 2 3]) && all(diff(im.XData)>0) && all(diff(im.YData)>0));
api.Demo(); fresh = api.GetResult(); assert(isequal(fresh.ROI,demo.ROI));
end

function checkExport(files,r)
html = fileread(files.HTML);
tilesX = ceil(r.Width/24); tilesY = ceil(r.Height/32);
tiles = regexp(html,'<section class="sheet">(.*?)</section>','tokens');
assert(numel(tiles)==tilesX*tilesY);
for y = 1:tilesY
    rows = (y-1)*32+1:min(y*32,r.Height);
    for x = 1:tilesX
        cols = (x-1)*24+1:min(x*24,r.Width);
        tile = tiles{(y-1)*tilesX+x}{1};
        tags = regexp(tile,'<td [^>]+>(\d\d)</td>','tokens');
        ids = cellfun(@(token)str2double(token{1}),tags);
        assert(isequal(reshape(ids,numel(cols),numel(rows))',double(r.Index(rows,cols))));
        assert(contains(tile,sprintf('<th scope="col">%d</th>',cols(end))));
        assert(contains(tile,sprintf('<th scope="row">%d</th>',rows(end))));
    end
end
csv = readcell(files.CSV,'Encoding','UTF-8','Delimiter',',');
counts = cell2mat(csv(2:end,4));
assert(sum(counts)==numel(r.Index) && isequal(counts,r.Counts(r.Counts>0)));
preview = imread(files.Preview);
scale = size(preview,2)/r.Width;
sample = preview(1:scale:end,1:scale:end,:);
expected = reshape(r.Palette.RGB(double(r.Index(:)),:),r.Height,r.Width,3);
assert(isequal(sample,expected));
end

function removeExport(files)
delete(files.HTML); delete(files.CSV); delete(files.Preview); rmdir(files.Folder);
end

function assertFails(fn)
try
    fn();
catch
    return
end
error('test_beads:ExpectedError','预期非法数据会触发错误。');
end
