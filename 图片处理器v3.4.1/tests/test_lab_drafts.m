function test_lab_drafts()
% Close the window and remove imported files before restoring each draft.
project=fileparts(fileparts(mfilename('fullpath')));
app=fullfile(project,'app'); addpath(app,fullfile(app,'core'));
scratch=tempname; mkdir(scratch); cleanup=onCleanup(@()rmdir(scratch,'s')); %#ok<NASGU>
existingFigures=findall(groot,'Type','figure');
figs=onCleanup(@()delete(setdiff(findall(groot,'Type','figure'),existingFigures))); %#ok<NASGU>
input=fullfile(scratch,'photo.png'); pixels=uint8(randi([0 255],[48 81 3]));
imwrite(pixels,input); file=fullfile(scratch,'snapshot.mat');

host=uifigure('Visible','off'); stage=uigridlayout(host);
sa=getappdata(FL_sampling_stripes(stage),'StripesActions');
sa.SetFrequencies([17 28]); sa.SetStep(2); stripes=sa.GetDraft();
pa=getappdata(FL_sampling_photo(stage),'SamplingPhotoActions');
pa.Load(input); pa.SetROI([3 3 60 38]); pa.SetStep(3); pa.SetView(2,[13 8]);
sampling=pa.GetDraft(); before=pa.GetResult();
ph=getappdata(FL_phase_gui(stage),'PhaseActions');
ph.Load(input); ph.SetRounds(2); ph.SelectPhase(3,2); ph.ShowJoined(); phase=ph.GetDraft();
save(file,'stripes','sampling','phase'); delete(host); delete(input);
saved=load(file);
host=uifigure('Visible','off'); stage=uigridlayout(host);
sa=getappdata(FL_sampling_stripes(stage),'StripesActions'); sa.RestoreDraft(saved.stripes); assert(isequal(sa.GetDraft(),stripes));
pa=getappdata(FL_sampling_photo(stage),'SamplingPhotoActions'); pa.RestoreDraft(saved.sampling);
assert(isequal(before.Lowpass,pa.GetResult().Lowpass) && isequal(sampling,pa.GetDraft()));
ph=getappdata(FL_phase_gui(stage),'PhaseActions'); ph.RestoreDraft(saved.phase);
assert(isequal(fl_phase_join(ph.GetState()),pixels) && isequal(ph.GetDraft(),phase)); delete(host);
fprintf('PASS sampling: same input after source removal, selected ROI, zoom, phase and joined pixels.\n');

host=FL_spatial_gui('Visible','off'); api=getappdata(host,'SpatialActions');
api.SetImage(pixels); api.SetFilter('custom',struct('Kernel',[0 0 0;1 0 0;0 0 0],'Boundary','symmetric'));
preview1=fullfile(scratch,'before.png'); api.Export(preview1);
course=api.OpenCourse(); lesson=getappdata(course,'AssignmentActions');
source=fullfile(scratch,'course.mat'); x=rand(22,37); xn=x+.02*rand(size(x)); save(source,'x','xn');
lesson.SetDataFile(source); report=fullfile(scratch,'report'); output=lesson.Run(report); lesson.SetQuestion(4);
spatial=api.GetDraft(); save(file,'spatial'); delete(host); delete(source);
rmdir(report,'s'); saved=load(file); host=FL_spatial_gui('Visible','off');
api=getappdata(host,'SpatialActions'); api.RestoreDraft(saved.spatial);
st=getappdata(host,'SpatialState'); assert(strcmp(st.View,'course'));
course=api.OpenCourse(); lesson=getappdata(course,'AssignmentActions'); lesson.SetQuestion(6);
assert(isequal(findall(course,'Tag','AssignmentAnswer').Value,{output.Answers{6}}));
out=lesson.Run(fullfile(scratch,'rerun')); assert(isequal(out.X,x));
api.OpenLab(); preview2=fullfile(scratch,'after.png'); api.Export(preview2);
assert(isequal(imread(preview1),imread(preview2))); delete(host);
fprintf('PASS spatial and course: equal custom filter pixels, recovered question after report removal, reran from embedded dataset.\n');

imwrite(pixels,input); host=FL_extended_gui('Visible','off'); api=getappdata(host,'ExtendedActions');
ea=getappdata(api.OpenExtensions(),'ExtensionsActions'); ea.SetImage('MountainImage',input);
api.Select('motion'); angle=findall(host,'Tag','ExtensionsAngle'); angle.Value=45;
ea.SetView(3,2); ea.RunModule(3);
freqpage=api.OpenFreqTools(); fa=getappdata(freqpage,'FreqToolsActions');
api.Select('optics'); fa.SetInput(4,input); fa.SetOptions(4,struct('Effect','bokeh','Aperture','heart','Size',9));
fx=fa.RunModule(4); da=getappdata(api.OpenDehaze(),'DehazeActions'); da.SetImage(pixels); da.SetStrength(.42);
api.Select('summary'); draft=api.GetDraft(); save(file,'draft'); delete(host); delete(input);
saved=load(file); host=FL_extended_gui('Visible','off'); api=getappdata(host,'ExtendedActions');
api.RestoreDraft(saved.draft); check=api.GetDraft(); assert(strcmp(check.Selected,'summary') && strcmp(check.Previous,'dehaze'));
assert(isequal(check.Families{1}.Images{1},saved.draft.Families{1}.Images{1}));
assert(check.Families{1}.Options{3}.Angle==45 && check.Families{1}.Views(3)==2);
da=getappdata(api.OpenDehaze(),'DehazeActions'); q=da.GetDraft(); assert(q.Strength==.42);
restoredDehaze=fullfile(scratch,'restored-dehaze.png');
da.Export(restoredDehaze); assert(isequal(imread(restoredDehaze),uint8(255*fl_dehaze(pixels,.42))));
fa=getappdata(api.OpenFreqTools(),'FreqToolsActions'); fr=fa.RunModule(4); assert(isequal(fr.Output,fx.Output));
caught=''; try, fa.Export(4,input); catch e, caught=e.identifier; end
assert(strcmp(caught,'fl_photo_save:original') && ~isfile(input),'源照片路径的覆盖保护丢失。');
ea=getappdata(api.OpenExtensions(),'ExtensionsActions'); er=ea.RunModule(3); assert(~isempty(er.Results{3}));
delete(host); fprintf('PASS extensions: restored module, embedded optics and motion source, exact edited outputs and dehaze.\n');
end
