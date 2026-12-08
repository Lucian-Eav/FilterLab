function test_auto_adjust()
project=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
rgb=@(v)repmat(single(v)/255,1,1,3);
dark=rgb(repmat(20+(0:127)/2,64,1)); bright=dark+single(.55);
assert(mean(fl_auto_adjust(dark,'natural',100),'all')>mean(dark,'all')+.04);
assert(mean(fl_auto_adjust(bright,'natural',100),'all')<mean(bright,'all')-.03);
backlit=rgb([40*ones(48,80) 248*ones(48,20)]);
raised=fl_auto_adjust(backlit,'shadows',100);
assert(raised(1)>backlit(1)+8/255 && abs(raised(end)-backlit(end))<3/255);
[x,y]=meshgrid(0:255,0:127); paper=140+x/3; ink=mod(y,16)==8 & mod(x,16)<12;
paper(ink)=28; paper=rgb(paper); clean=fl_auto_adjust(paper,'paper',100);
assert(clean(1)>paper(1)+.10 && clean(9,1,1)<65/255);
edge=rgb([40*ones(64) 185*ones(64)]);
assert(isequal(fl_auto_adjust(edge,'stripes',100),edge));
% Separate known spatial frequencies and exercise a tile boundary.
x=0:511; slow=cos(2*pi*x/64); fine=cos(2*pi*x/4);
pattern=rgb(repmat(128+25*slow+15*fine,32,1));
measure=@(img,wave) 2*mean(double(img(16,:,1)).*wave)*255;
soft=fl_auto_adjust(pattern,'freqsoft',100); detail=fl_auto_adjust(pattern,'freqdetail',100);
assert(measure(soft,fine)<6 && measure(detail,fine)>21 && abs(measure(soft,slow)-25)<2);
for goal={'natural','shadows','paper','stripes','freqsoft','freqdetail'}
    assert(isequal(fl_auto_adjust(dark,goal{1},0),dark));
    assert(isequal(fl_auto_adjust(rgb(42),goal{1},100),rgb(42)));
end
samples=fullfile(fileparts(project),'图片处理器v4.1','examples','moire');
if isfolder(samples)
    source=single(imread(fullfile(samples,'input.png')))/255;
    clean=single(imread(fullfile(samples,'clean.png')))/255;
    corrected=fl_auto_adjust(source,'stripes',100);
    rmse=@(v)255*sqrt(mean((v-clean).^2,'all','double'));
    fprintf('MATLAB stripe sample RGB RMSE %.3f -> %.3f\n',rmse(source),rmse(corrected));
    assert(rmse(corrected)<.65*rmse(source));
end
temp=tempname; mkdir(temp);
before=getenv('FILTERLAB_PROJECT_DIR'); envCleanup=onCleanup(@()setenv('FILTERLAB_PROJECT_DIR',before)); %#ok<NASGU>
setenv('FILTERLAB_PROJECT_DIR',temp);
image=fullfile(temp,'photo.png'); imwrite(uint8(255*dark),image);
fig=FL_photo('File',image,'Visible','off'); closeFig=onCleanup(@()delete(fig)); %#ok<NASGU>
api=getappdata(fig,'PhotoActions'); state=@()getappdata(fig,'PhotoState');
s=state(); assert(strcmp(s.AutoPending.Goal,'natural') && s.HistoryIndex==1);
api.OpenHomeTask('AutoAdjust');
goal=findall(fig,'Tag','PhotoAutoGoal'); goal.Value='shadows'; goal.ValueChangedFcn(goal,[]);
slider=findall(fig,'Tag','PhotoAutoStrength'); slider.Value=75; slider.ValueChangedFcn(slider,[]);
s=state(); assert(s.AutoPending.Strength==75 && strcmp(s.AutoPending.Goal,'shadows'), ...
    'Unexpected preview: %s, %g; status: %s',s.AutoPending.Goal,s.AutoPending.Strength,findall(fig,'Tag','PhotoStatus').Text);
assert(s.HistoryIndex==1 && ~isequal(s.Result,s.FullResult));
preview=s.Result; original=s.FullResult;
pending=api.SaveDraft('未应用的调节');
btn=findall(fig,'Tag','PhotoAutoApply'); btn.ButtonPushedFcn(btn,[]);
s=state(); assert(isempty(s.AutoPending) && s.HistoryIndex==2 && isequal(s.FullResult,preview));
api.Undo(); s=state(); assert(isequal(s.FullResult,original));
api.Redo(); s=state(); assert(isequal(s.FullResult,preview));
out=fullfile(temp,'out.png'); api.Export(out); assert(isequal(imread(out),uint8(255*preview)));
fresh=api.LoadDraft(pending); cleanupFresh=onCleanup(@()delete(fresh)); %#ok<NASGU>
s=getappdata(fresh,'PhotoState');
assert(s.HistoryIndex==1 && isequal(s.Result,preview) && s.AutoPending.Strength==75);
% A legacy photo draft carries neither AutoPending nor AutoSteps in its history.
saved=load(pending); d=rmfield(saved.session.Photo,'AutoPending');
d.Creative=rmfield(d.Creative,'AutoSteps');
d.History{1}.Creative=d.Creative; d.Page='PhotoTabColor'; saved.session.Photo=d;
legacy=fullfile(temp,'legacy.mat'); save(legacy,'-struct','saved');
older=api.LoadDraft(legacy); cleanupLegacy=onCleanup(@()delete(older)); %#ok<NASGU>
s=getappdata(older,'PhotoState'); assert(isempty(s.Creative.AutoSteps)&&isempty(s.AutoPending));
% A fit preview of a large photo should not force a full-size render until needed.
imwrite(repmat(uint8(255*dark),1,12,1),image); api.Open(image); s=state();
assert(~s.FullValid && size(s.Result,2)==1200);
api.SetZoom('100'); s=state(); assert(s.FullValid && size(s.Result,2)==1536);
preview=s.Result; api.ApplyAuto(); largeOut=fullfile(temp,'large.png');
api.Export(largeOut); assert(isequal(imread(largeOut),uint8(255*preview)));
fprintf('PASS MATLAB auto goals, strength, preview, commit, undo/redo, draft and export.\n');
end
