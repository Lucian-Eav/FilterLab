function test_scene_native()
% Verify base MATLAB can classify real photos without invoking a Windows EXE.
project=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project,'app','core'));
fixtures=fullfile(fileparts(project),'图片处理器v4.1','tests','scene');
photos={'chelsea','coffee','eiffel','everest'};
expected={'animal','food','city','nature'};
for i=1:numel(photos)
    [subject,prob]=fl_scene_native(imread(fullfile(fixtures,[photos{i} '.jpg'])));
    assert(strcmp(subject,expected{i}),'Unexpected subject for %s: %s',photos{i},subject);
    assert(numel(prob)==1000 && abs(sum(prob)-1)<1e-5);
end
assert(strcmp(fl_scene_native(ones(260,260,3,'single')),'unknown'));
fprintf('Base MATLAB classified all four scene photos and rejected a blank image.\n');
end
