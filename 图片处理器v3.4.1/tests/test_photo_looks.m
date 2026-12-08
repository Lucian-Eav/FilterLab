function test_photo_looks()
project=fileparts(fileparts(mfilename('fullpath'))); addpath(fullfile(project,'app'),fullfile(project,'app','core'));
work=tempname; mkdir(work); cleanup=onCleanup(@()rmdir(work,'s')); %#ok<NASGU>
previous=getenv('FILTERLAB_PROJECT_DIR'); setenv('FILTERLAB_PROJECT_DIR',work);
resetEnv=onCleanup(@()setenv('FILTERLAB_PROJECT_DIR',previous)); %#ok<NASGU>
asset=single(imread(fullfile(project,'app','assets','welcome-mountain.jpg')))/255;
base=fl_photo_resize(asset,300); dark=base*.31; light=.44+base*.56;
pa=fullfile(work,'a.png'); pb=fullfile(work,'b.png');
imwrite(uint8(255*dark),pa); imwrite(uint8(255*light),pb);
fig=FL_photo('Visible','off','SubjectBridge',fullfile(work,'absent.ps1'));
closeFig=onCleanup(@()delete(fig)); %#ok<NASGU>
api=getappdata(fig,'PhotoActions'); state=@()getappdata(fig,'PhotoState');
group=findall(fig,'Tag','HomeGroupphoto'); group.ButtonPushedFcn(group,[]);
homeCard=findall(fig,'Tag','HomeGoPhotoLooks'); homeCard.ButtonPushedFcn(homeCard,[]);
inspector=findall(fig,'Tag','PhotoToolSelect'); assert(strcmp(inspector.Value,'PhotoTabLooks'));
tabs=findall(fig,'Tag','FilterLabWorkspaces'); assert(strcmp(tabs.SelectedTab.Tag,'PhotoWorkspace'));
api.OpenQueue({pa,pb}); s=state(); assert(s.QueueIndex==1 && s.QueueCount==2);
assert(strcmp(s.AutoPending.Goal,'look') && s.AutoPending.Preset==s.LookAdvice.Preset);
names=fl_looks('names');
original=findall(fig,'Tag','PhotoLookThumb1');
assert(isequal(original.ImageSource,uint8(255*fl_photo_resize(s.PreviewResult,120))));
for k=1:numel(names)
    tile=findall(fig,'Tag',sprintf('PhotoLookThumb%d',k)); assert(~isempty(tile.ImageSource));
end
tile=findall(fig,'Tag','PhotoLookThumb21'); tile.ImageClickedFcn(tile,[]);
s=state(); assert(s.AutoPending.Preset==21 && s.HistoryIndex==1);
firstAdvice=s.LookAdvice; ev=firstAdvice.EV-.11; strength=firstAdvice.Strength-6;
api.PreviewLook(21,strength,ev); first=api.CopyPixels(); api.ApplyAuto();
s=state(); assert(s.CanUndo && isequal(first,s.FullResult)); api.Undo();
assert(~isequal(api.CopyPixels(),first)); api.Redo(); assert(isequal(api.CopyPixels(),first));
api.MoveQueue(1); s=state();
assert(s.QueueIndex==2 && s.AutoPending.Preset==21);
assert(abs(s.AutoPending.EV-max(-1,min(1,s.LookAdvice.EV-.11)))<1e-6);
assert(s.AutoPending.Strength==max(0,min(100,s.LookAdvice.Strength-6)));
assert(s.AutoPending.EV~=ev);
second=api.CopyPixels(); pathB=fullfile(work,'second.png'); api.Export(pathB);
assert(isequal(imread(pathB),uint8(255*second)));
api.MoveQueue(-1); s=state(); assert(s.CanUndo && isempty(s.AutoPending)); assert(isequal(api.CopyPixels(),first));
pathA=fullfile(work,'first.png'); api.Export(pathA); assert(isequal(imread(pathA),uint8(255*first)));
api.MoveQueue(1); s=state(); assert(s.AutoPending.Preset==21 && isequal(api.CopyPixels(),second));
draft=api.SaveDraft('两张风格照片'); fresh=api.LoadDraft(draft);
closeFresh=onCleanup(@()delete(fresh)); %#ok<NASGU>
other=getappdata(fresh,'PhotoActions'); assert(isequal(other.CopyPixels(),second));
other.MoveQueue(-1); assert(isequal(other.CopyPixels(),first));
% Mixed history must replay the committed auto correction and geometry before the style.
api.PreviewAuto('shadows',80); api.ApplyAuto(); api.Rotate(1);
beforeLook=api.CopyPixels(); api.PreviewLook(3,64,.1); api.ApplyAuto();
expected=fl_looks('apply',beforeLook,3,64,.1); assert(isequal(api.CopyPixels(),expected));
api.Undo(); api.Redo(); assert(isequal(api.CopyPixels(),expected));
% Export budget preview and save must use the very same bytes.
candidate=api.JPEGPreview(7000,true); path=fullfile(work,'budget.jpg'); fl_jpeg_write(path,candidate);
file=dir(path); assert(file.bytes==candidate.ByteCount && file.bytes<=7000 && isequal(imread(path),candidate.Preview));
assert(candidate.Width==size(expected,2) && candidate.Height==size(expected,1));
try, fl_jpeg_write(path,candidate); error('test:noError','Existing file was overwritten');
catch ex, assert(strcmp(ex.identifier,'fl_jpeg_write:exists')); end
rng(0); noise=rand(250,350,3,'single');
try, fl_jpeg_budget(noise,1300,false); error('test:noError','Expected resolution limit');
catch ex, assert(strcmp(ex.identifier,'fl_jpeg_budget:tooSmall')); end
tiny=fl_jpeg_budget(noise,1300,true); assert(tiny.ByteCount<=1300 && tiny.Width<350);
try, fl_jpeg_budget(noise,1,true); error('test:noError','Impossible cap should fail');
catch ex, assert(strcmp(ex.identifier,'fl_jpeg_budget:tooSmall')); end
% The real Windows Forms bitmap transfer runs against an isolated DataObject.
if ispc
    pasted=fl_photo_clipboard('roundtrip',expected);
    assert(isequal(uint8(255*expected),uint8(255*pasted))); api.PastePixels(pasted);
    s=state(); assert(s.QueueIndex==3 && s.QueueCount==3 && isequal(s.Original,pasted));
end
fprintf('PASS MATLAB photo thumbnails, selection, suggestions, adapted queue, mixed history, JPEG bytes/preview and clipboard image transfer.\n');
end
