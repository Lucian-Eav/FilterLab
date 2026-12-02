function test_tool_drafts()
% Restore in newly constructed panels after serializing and removing both input files.
app = fullfile(fileparts(fileparts(mfilename('fullpath'))),'app');
addpath(app,fullfile(app,'core'));
folder = tempname(); mkdir(folder);
cleanup = onCleanup(@()rmdir(folder,'s')); %#ok<NASGU>
aFile = fullfile(folder,'布纹.png'); bFile = fullfile(folder,'封面.png');
[x,y] = meshgrid(uint8(1:124),uint8(1:80));
imwrite(cat(3,x,y,x+y),aFile); imwrite(cat(3,x+y,x,y),bFile);

fig = uifigure('Visible','off');
safeClose = onCleanup(@()closeFigure(fig)); %#ok<NASGU>
[beads,scan,thumbs,card,cardPanel] = createPanels(fig);
beads.Load(aFile); beads.SetROI([2 3 98 63]); beads.SetGrid(31,9);
r = beads.GetResult(); originalCode = double(r.Index(2,4));
beads.Recolor(2,4,mod(originalCode,24)+1); beads.SetDetail(true);
beads.Select(3,11); expectedBeads = beads.GetResult();
scan.LoadFile(aFile); scan.SetCorners([4 3;118 8;115 77;6 70]);
scan.SetFormat('a4landscape'); scan.SetLongEdge(180); scan.SetShadow(false); scan.SetProbe([.2 .7]);
scan.Export(fullfile(folder,'before.png'));
thumbs.ImportFiles({aFile,bFile}); thumbs.Select(2); thumbs.SetPreset('square800');
thumbs.SetOutputs({'thumb320','square800'},{'png','jpg'}); thumbs.SetROI(20,83);
old = fullfile(folder,'before'); mkdir(old);
oldFiles = thumbs.Export(old);
card.LoadA(aFile); card.LoadB(bFile); card.SetCardWidth(94);
width = findall(cardPanel,'Tag','BarrierWidth'); width.Value = 3;
width.ValueChangedFcn(width,[]);
offset = findall(cardPanel,'Tag','BarrierOffset'); offset.Value = 4;
offset.ValueChangedFcn(offset,[]);
beforeCard = findall(cardPanel,'Tag','BarrierPreview'); beforePixels = beforeCard.CData;

data = {beads.GetDraft(),scan.GetDraft(),thumbs.GetDraft(),card.GetDraft()};
file = fullfile(folder,'draft.mat'); save(file,'data'); clear data
delete(fig); delete(aFile); delete(bFile);
loaded = load(file,'data'); data = loaded.data;
fig2 = uifigure('Visible','off'); closeSecond = onCleanup(@()closeFigure(fig2)); %#ok<NASGU>
[beads,scan,thumbs,card,cardPanel] = createPanels(fig2);
beads.RestoreDraft(data{1}); assert(isequaln(expectedBeads,beads.GetResult()));
beads.Undo(); r = beads.GetResult(); assert(r.Index(2,4)==originalCode);
assert(isequaln(r.Selected,[2 4]) && sum(r.Counts)==numel(r.Index));
scan.RestoreDraft(data{2}); assert(isequaln(data{2},scan.GetDraft()));
scan.Export(fullfile(folder,'after.png'));
assert(isequal(imread(fullfile(folder,'before.png')),imread(fullfile(folder,'after.png'))));
thumbs.RestoreDraft(data{3}); assert(isequaln(data{3},thumbs.GetDraft()));
new = fullfile(folder,'after'); mkdir(new);
newFiles = thumbs.Export(new); assert(numel(newFiles)==8);
for k = 1:numel(oldFiles)
    assert(isequal(imread(oldFiles{k}),imread(newFiles{k})));
end
card.RestoreDraft(data{4}); assert(isequaln(data{4},card.GetDraft()));
afterCard = findall(cardPanel,'Tag','BarrierPreview');
assert(isequal(beforePixels,afterCard.CData));
pair = card.Export(folder); assert(isfile(pair.PDF) && isfile(pair.Base));
fprintf('PASS tool drafts: saved to disk, closed and reopened all four tools with both originals removed. Bead edits and undo, scan pixels and probe, all eight thumbnail exports, and barrier offset and A4 PDF verified.\n');
end
function [b,s,t,c,p] = createPanels(fig)
host = uigridlayout(fig,[1 4]);
b = getappdata(FL_beads_gui(host),'BeadActions');
s = getappdata(FL_scan_gui(host),'ScanActions');
t = getappdata(FL_thumbs_gui(host),'ThumbsActions');
p = FL_barrier_gui('Parent',host); c = getappdata(p,'BarrierActions');
end
function closeFigure(fig)
if isgraphics(fig), delete(fig); end
end
