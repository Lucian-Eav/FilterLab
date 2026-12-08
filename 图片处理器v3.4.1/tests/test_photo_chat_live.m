function test_photo_chat_live(photo,expectedWords,screenshot)
% Optional: run the installed production model through the style inspector.
% test_photo_chat_live('...\chelsea.jpg', ["猫","cat"])
project=fileparts(fileparts(mfilename('fullpath')));
if nargin<1, photo=fullfile(fileparts(project),'图片处理器v4.1','tests','scene','chelsea.jpg'); end
if nargin<2, expectedWords=["猫","cat","貓"]; end
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
fig=FL_photo('Visible','off','File',photo); clean=onCleanup(@()delete(fig)); %#ok<NASGU>
editor=getappdata(fig,'PhotoActions'); editor.OpenLooks();
state=@()getappdata(fig,'PhotoState'); initial=state(); original=editor.CopyPixels();
click('PhotoLookChat');
reply=ask('这张照片里最突出的是哪种动物？请用一句话描述它。');
fprintf('Real discussion: %s\n',reply);
assert(any(contains(lower(reply),lower(expectedWords))),'FilterLab:ChatSubject','未识别预期主体：%s',reply);
discussionOnly=strcmp(findall(fig,'Tag','PhotoChatPreview').Enable,'off');
reply=ask('请给刚才的主体试用银盐黑白风格。请给出可预览的非零强度和曝光参数。');
fprintf('Real editing suggestion: %s\n',reply);
assert(strcmp(findall(fig,'Tag','PhotoChatPreview').Enable,'on'),'模型未给出可预览的建议。');
if nargin>=3 && ~isempty(screenshot)
    fig.Visible='on'; drawnow; exportapp(fig,screenshot);
end
after=state(); assert(after.HistoryIndex==initial.HistoryIndex && isequal(after.AutoPending,initial.AutoPending));
click('PhotoChatPreview'); after=state();
assert(after.HistoryIndex==initial.HistoryIndex && strcmp(after.AutoPending.Goal,'look'));
fprintf('Real preview: preset=%d (bridge index), strength=%.0f, ev=%+.2f\n', ...
    after.AutoPending.Preset-1,after.AutoPending.Strength,after.AutoPending.EV);
assert(~isequal(original,editor.CopyPixels()),'预览未改变照片效果。');
click('PhotoLookApply'); assert(state().HistoryIndex==initial.HistoryIndex+1);
editor.Undo(); assert(isequal(original,editor.CopyPixels()));
assert(discussionOnly,'FilterLab:ChatIntent','模型给单纯的照片描述附加了风格预览。');
editor.Open(fullfile(fileparts(project),'图片处理器v4.1','examples','moire','input.png'));
% Keep the initial preview while asking a question, then reset it explicitly.
previewed=editor.CopyPixels(); click('PhotoEditorChat'); ask('为什么会有条纹？');
assert(strcmp(findall(fig,'Tag','PhotoChatPreview').Enable,'off') && isequal(previewed,editor.CopyPixels()));
click('PhotoChatBack'); editor.Undo(); base=editor.CopyPixels();
for check={"提亮暗部，强度 60%","减轻这张屏摄照片的条纹","柔化细碎纹理，保留大轮廓。","让细节更清楚，整体明暗保持不变。"}
    click('PhotoEditorChat'); ask(check{1}); click('PhotoChatPreview'); step=state().AutoPending;
    if startsWith(check{1},"提亮"), assert(strcmp(step.Goal,'shadows') && step.Strength==60);
    elseif startsWith(check{1},"减轻"), assert(strcmp(step.Goal,'stripes'));
    elseif startsWith(check{1},"柔化"), assert(strcmp(step.Goal,'freqsoft'));
    else, assert(strcmp(step.Goal,'freqdetail')); end
    edited=editor.CopyPixels();
    expected=fl_auto_adjust(base,step.Goal,step.Strength);
    assert(isequal(edited,expected) && ~isequal(base,edited),'Repair did not alter the expected pixels.');
    click('PhotoAutoApply'); editor.Undo(); assert(isequal(editor.CopyPixels(),base));
    fprintf('Verified %s at %d%%, apply and undo.\n',step.Goal,step.Strength);
end
click('PhotoEditorChat'); ask('帮我做频域滤波');
assert(strcmp(findall(fig,'Tag','PhotoChatPreview').Enable,'off'));
ask('导出成不超过 50 KB 的 JPEG');
assert(strcmp(findall(fig,'Tag','PhotoChatPreview').Enable,'off') && isempty(findall(groot,'Tag','PhotoBudgetDialog')));
fprintf('PASS MATLAB production local model, two-turn GUI conversation, preview, apply and undo.\n');
    function click(tag)
        control=findall(fig,'Tag',tag); assert(isscalar(control) && strcmp(control.Enable,'on'),tag);
        control.ButtonPushedFcn(control,[]);
    end
    function answer=ask(question)
        transcript=findall(fig,'Tag','PhotoChatTranscript'); input=findall(fig,'Tag','PhotoChatPrompt');
        input.Value={char(question)}; click('PhotoChatSend');
        sendButton=findall(fig,'Tag','PhotoChatSend'); start=tic;
        while strcmp(sendButton.Enable,'off') && toc(start)<370, pause(.25); drawnow; end
        fullText=join(string(transcript.Value(:)),newline);
        lines=string(transcript.Value(:)); indices=find(lines=="看图助手：");
        assert(strcmp(sendButton.Enable,'on') && ~isempty(indices) && ~contains(fullText,'未收到回复：'), ...
            'FilterLab:ChatLive','看图请求未完成：%s',fullText);
        answer=strtrim(join(lines(indices(end)+1:end),newline));
    end
end
