function test_subject_looks_live()
% Run with the optional local vision model installed. Only the photo pixels
% reach the production bridge, including when two unrelated files are renamed.
project=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
photos=fullfile(fileparts(project),'图片处理器v4.1','tests','scene');
folder=tempname; mkdir(folder); clean=onCleanup(@()rmdir(folder,'s')); %#ok<NASGU>
a=fullfile(folder,'1.jpg'); b=fullfile(folder,'2.jpg');
copyfile(fullfile(photos,'coffee.jpg'),a); copyfile(fullfile(photos,'chelsea.jpg'),b);
fig=FL_photo('Visible','off'); closeFig=onCleanup(@()delete(fig)); %#ok<NASGU>
editor=getappdata(fig,'PhotoActions'); state=@()getappdata(fig,'PhotoState');
editor.OpenQueue({a,b}); waitFor('咖啡',12);
s=state(); assert(s.AutoPending.Preset==12 && s.HistoryIndex==1);
base=fl_photo_pipeline(s.Original,s.Spec,s.Creative);
assert(isequal(editor.CopyPixels(),fl_looks('apply',base,12,s.LookAdvice.Strength,s.LookAdvice.EV)));
fprintf('Coffee: %s, %s, %d%%, %+.2f EV\n',s.LookAdvice.Subject,presetName(12),s.LookAdvice.Strength,s.LookAdvice.EV);

editor.MoveQueue(1); editor.PreviewLook(21,37,-.23); waitFor('猫',19);
s=state(); assert(s.AutoPending.Preset==21 && s.AutoPending.Strength==37 && s.AutoPending.EV==-.23);
fprintf('Cat: %s, %s, %d%%, %+.2f EV; manual preview preserved.\n', ...
    s.LookAdvice.Subject,presetName(19),s.LookAdvice.Strength,s.LookAdvice.EV);
editor.RecommendLook(); s=state(); assert(s.AutoPending.Preset==19 && s.HistoryIndex==1);
editor.MoveQueue(-1); s=state(); assert(contains(s.LookAdvice.Subject,'咖啡') && s.LookAdvice.Preset==12);
assert(isempty(timerfindall('Tag','FilterLabPhotoSubject')),'Subject inference repeated for the cached photo.');
fprintf('PASS MATLAB live automatic subject, recipe, manual preview, repeated photo and undo history.\n');

    function waitFor(word,index)
        t=tic;
        while toc(t)<95
            drawnow; s=state();
            if contains(s.LookAdvice.Subject,word) && s.LookAdvice.Preset==index, return; end
            pause(.15);
        end
        error('FilterLab:SubjectLive','Expected %s / %s; got %s / %s.', ...
            word,presetName(index),s.LookAdvice.Subject,presetName(s.LookAdvice.Preset));
    end
end
function name=presetName(index)
names=fl_looks('names'); name=names{index};
end
