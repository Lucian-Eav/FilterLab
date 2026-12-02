function FilterLabApp(varargin)
%FILTERLABAPP Windows standalone entry point; accepts a photo or --self-test.
if ~isdeployed, addpath(fullfile(fileparts(mfilename('fullpath')),'core')); end
if nargin > 1, error('FilterLab:Arguments','请传入一张照片的路径，或使用 --self-test。'); end
if nargin == 0
    fig = FL_photo();
elseif strcmp(varargin{1},'--self-test')
    folder = getenv('FILTERLAB_TEST_OUTPUT');
    if isempty(folder), folder = tempname(); end
    smokeTest(folder); return
else
    filename = char(varargin{1});
    assert(isfile(filename),'FilterLab:FileNotFound','找不到照片：%s',filename);
    fig = FL_photo('File',filename);
end
waitfor(fig);
openStudios=findall(groot,'Type','figure','Tag','PhotoFigure');
while ~isempty(openStudios)
    waitfor(openStudios(1)); openStudios=findall(groot,'Type','figure','Tag','PhotoFigure');
end
end
function smokeTest(folder)
if exist(folder,'dir')==7
    items=dir(folder); assert(numel(items)<=2,'Test output folder must be empty.');
else
    [ok,msg]=mkdir(folder); assert(ok,msg);
end
p=fl_app_paths();
assert(exist(p.Sample,'file')==2,'Bundled sample data missing.');
plates={'signal-atlas.png'};
for k=1:numel(plates)
    info=imfinfo(fullfile(p.Assets,plates{k})); assert(info.Width>0 && info.Height>0);
end
rng(7); X=single(.2+.6*rand(80,120,3)); input=fullfile(folder,'input.png'); imwrite(X,input);
if isdeployed
    defaultFolder=fl_draft_store('folder');
    writeText(fullfile(folder,'default-draft-folder.txt'),defaultFolder);
end
previousProject=getenv('FILTERLAB_PROJECT_DIR'); setenv('FILTERLAB_PROJECT_DIR',folder);
restoreFolder=onCleanup(@()setenv('FILTERLAB_PROJECT_DIR',previousProject)); %#ok<NASGU>
% Capture the live desktop surface, including the layout of the landing art.
fig=FL_photo('Visible','on'); done=onCleanup(@()delete(fig)); %#ok<NASGU>
assert(isscalar(findall(fig,'Tag','HomeSignalArt')) && isempty(findall(fig,'Tag','HomeMountain')));
drawnow; exportapp(fig,fullfile(folder,'studio-home.png'));
tabs=findall(fig,'Tag','FilterLabWorkspaces');
assert(numel(tabs.Children)==5 && isequal({tabs.Children.Title}, ...
    {'首页','照片与创意编辑','空间域滤波实验室','扩展图像处理功能','空间采样'}));
api=getappdata(fig,'PhotoActions'); api.Open(input);
api.SetSpec(struct('Exposure',.2,'FineDetail',.1));
api.SetCreative(struct('TiltEnable',true,'TiltBlur',4));
api.SetZoom('100'); api.Export(fullfile(folder,'photo-export.png'));
A=imread(fullfile(folder,'photo-export.png')); assert(isequal(size(A),[80 120 3]));
api.Undo(); api.Redo();
sampled=fl_photo_samples(X,[1 1 120 80],4);
assert(isequal(sampled.Direct,X(1:4:end,1:4:end,:)));
assert(isequal(size(sampled.Lowpass),[20 30 3]) && all(isfinite(sampled.Lowpass(:))));
assert(isequal(fl_phase_join(fl_phase_split(A,2)),A));
lab=api.OpenSpatial(); spatial=getappdata(lab,'SpatialActions');
assert(isempty(findall(fig,'Tag','AssignmentPage')) && isscalar(findall(fig,'Tag','SpatialPage')));
spatial.SetImage(X);
spatial.SetFilter('custom',struct('Kernel',[0 0 0;0 1 0;0 0 0]));
spatial.Export(fullfile(folder,'spatial-export.png'));
assert(isequal(imread(fullfile(folder,'spatial-export.png')),uint8(255*X)));
spatial.SetFilter('sobel'); drawnow;
exportapp(fig,fullfile(folder,'packaged-workspace.png'));
extended=api.OpenExtended('dehaze');
tools=getappdata(extended,'ExtendedActions');
dehaze=getappdata(tools.OpenDehaze(),'DehazeActions');
drawnow; exportapp(fig,fullfile(folder,'extended-dehaze.png'));
dehaze.SetImage(X); dehaze.SetStrength(.7);
dehazedFile=fullfile(folder,'dehaze-export.png');
dehaze.Export(dehazedFile);
assert(isequal(imread(dehazedFile),uint8(255*fl_dehaze(X,.7))));
for id={'moire','document','motion','allpass','burst','sharpness','watermark','optics'}
    tools.Select(id{1});
    s=getappdata(extended,'ExtendedState'); assert(strcmp(s.Selected,id{1}));
end
sampling=api.OpenSampling('Phase'); sa=getappdata(sampling,'SamplingActions');
phase=getappdata(sa.ShowPhase(),'PhaseActions'); phase.Load(input); phase.SetRounds(2);
assert(isequal(fl_phase_join(phase.GetState()),imread(input)));
sa.ShowPhoto(); sa.ShowStripes();
bead=getappdata(sa.ShowBeads(),'BeadActions');
bead.SetGrid(32,12); br=bead.GetResult(); code=mod(double(br.Index(1,1)),24)+1;
bead.Recolor(1,1,code); br=bead.GetResult();
assert(br.Index(1,1)==code && sum(br.Counts)==numel(br.Index));
pattern=bead.Export(folder); assert(isfile(pattern.HTML) && isfile(pattern.CSV) && isfile(pattern.Preview));
scanPanel=sa.ShowScan(); scan=getappdata(scanPanel,'ScanActions');
scan.SetFormat('a4portrait'); scan.SetLongEdge(640);
scanFile=fullfile(folder,'scan-page.png'); scan.Export(scanFile);
info=imfinfo(scanFile); assert(info.Height==640 && abs(info.Width/info.Height-210/297)<.003);
thumb=getappdata(sa.ShowThumbs(),'ThumbsActions');
thumb.ImportFiles({input,fullfile(folder,'photo-export.png')});
thumb.SetOutputs({'thumb320','square800'},{'png'});
files=thumb.Export(folder); assert(numel(files)==4 && all(cellfun(@isfile,files)));
for k=1:numel(files)
    info=imfinfo(files{k});
    if contains(files{k},'square800'), assert(info.Width==800 && info.Height==800); end
end
barrier=getappdata(api.OpenBarrier(),'BarrierActions'); pair=barrier.Export(folder);
[~,~,alpha]=imread(pair.Grating); assert(isfile(pair.Base) && any(alpha(:)==0) && any(alpha(:)~=0));
assert(isfile(pair.PDF) && isfile(pair.Guide));
drawnow; exportapp(fig,fullfile(folder,'sampling-barrier.png'));
assert(isequal(api.OpenExtended(),extended));
s=getappdata(extended,'ExtendedState'); assert(strcmp(s.Selected,'optics'));
api.OpenSpatial();
panel=spatial.OpenCourse(); actions=getappdata(panel,'AssignmentActions');
R=actions.Run();
assert(numel(R.Answers)==6&&exist(fullfile(R.OutputDir,'report.html'),'file')==2);
assert(strcmp(fileparts(R.OutputDir),p.Output),'Default report output path was not used.');
for k=1:6, actions.SetQuestion(k); end
api.OpenHomeTask('Beads');
saved=api.SaveDraft('编译态验证'); list=api.ListDrafts(); assert(strcmp(saved,list(1).Path));
assert(strcmp(fileparts(saved),fullfile(folder,'临时保存')));
restored=api.LoadDraft(saved); cleanupRestored=onCleanup(@()delete(restored)); %#ok<NASGU>
api2=getappdata(restored,'PhotoActions');
rTabs=findall(restored,'Tag','FilterLabWorkspaces'); assert(strcmp(rTabs.SelectedTab.Tag,'SamplingPage'));
rPhoto=getappdata(restored,'PhotoState'); assert(isequal(rPhoto.Spec.Exposure,.2) && rPhoto.CanUndo);
api2.Export(fullfile(folder,'photo-restored.png')); assert(isequal(A,imread(fullfile(folder,'photo-restored.png'))));
sa2=getappdata(api2.OpenSampling(),'SamplingActions'); b2=getappdata(sa2.ShowBeads(),'BeadActions');
br2=b2.GetResult(); assert(isequal(br.Index,br2.Index)); b2.Undo(); br2=b2.GetResult(); assert(br2.Index(1,1)~=code);
drawnow; exportapp(restored,fullfile(folder,'restored-draft.png'));
results=struct('Version',version,'Deployed',isdeployed,'Packaged',p.Packaged, ...
    'Root',p.Root,'Sample',p.Sample,'DefaultOutput',p.Output,'PhotoSize',size(A), ...
    'SpatialIdentity',true,'Questions',numel(R.Answers));
save(fullfile(folder,'smoke-results.mat'),'results');
writeText(fullfile(folder,'report-path.txt'),fullfile(R.OutputDir,'report.html'));
writeText(fullfile(folder,'PASS.txt'),sprintf('FILTERLAB_EXE_SMOKE_PASS\nAppVersion=3.4.1\nWorkspaces=5\nExtendedTools=9\nDehaze=1\nBarrier=1\nBeadPattern=1\nPaperScan=1\nBatchThumbs=1\nPrintCard=1\nHomeAssets=1\nDraftRestore=1\nSampling=1\nPolyphase=1\nSpatialIdentity=1\nMATLAB=%s\nDeployed=%d\nPackaged=%d\nSample=%s\nDefaultOutput=%s\n',version,isdeployed,p.Packaged,p.Sample,p.Output));
fprintf('FILTERLAB_EXE_SMOKE_PASS OUTPUT=%s\n',folder);
end
function writeText(path,text)
[f,msg]=fopen(path,'w','n','UTF-8'); assert(f~=-1,msg);
done=onCleanup(@()fclose(f)); %#ok<NASGU>
fprintf(f,'%s',text);
end
