function test_photo_chat()
% Exercise the real Windows process/JSON/image protocol through the style UI.
project=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project,'app'),fullfile(project,'app','core'));
folder=tempname; mkdir(folder); clean=onCleanup(@()rmdir(folder,'s')); %#ok<NASGU>
bridge=fullfile(folder,'有空格的 chat.ps1');
copyfile(fullfile(project,'tests','fixtures','photo_chat_bridge.ps1'),bridge);
[x,y]=meshgrid(0:939,0:349);
photo=uint8(cat(3,mod(x+y,256),mod(y*2,256),mod(x,256)));
first=fullfile(folder,'第一张.png'); second=fullfile(folder,'第二张.png');
imwrite(photo,first); imwrite(255-photo,second);
fig=FL_photo('Visible','off','ChatBridge',bridge,'SubjectBridge',fullfile(folder,'absent.ps1')); closeFig=onCleanup(@()closeIfValid(fig)); %#ok<NASGU>
editor=getappdata(fig,'PhotoActions'); state=@()getappdata(fig,'PhotoState');
editor.OpenQueue({first,second}); editor.Rotate(1);
editor.PreviewLook(4,53.7,.21); expected=uint8(255*fl_photo_resize(editor.CopyPixels(),896));
before=state(); visit('PhotoLookChat');
assert(~isempty(handle('PhotoChatThumb').ImageSource) && strcmp(handle('PhotoChatPreview').Visible,'off'));
visit('PhotoChatComposition'); visit('PhotoChatTexture');
assert(isequal(string(handle('PhotoChatPrompt').Value),"柔化细碎纹理，保留大轮廓。"));
handlePrompt=handle('PhotoChatPrompt'); handlePrompt.Value={'自己的问题'};
visit('PhotoChatStripes');
assert(isequal(string(handlePrompt.Value(:)),["自己的问题";"减轻照片里重复的细条纹，尽量保留其他细节。"]));
ask('第一问：画面如何？'); waitUntil(@()strcmp(handle('PhotoChatSend').Enable,'on'));
assert(contains(text(),'Seen: 第一问：画面如何？'),text());
assert(isequal(imread(fullfile(folder,'captured.png')),expected));
captured=request(); assert(isempty(captured.history) && captured.preset==3 && captured.strength==54 && captured.ev==.21);
assert(strcmp(handle('PhotoChatPreview').Enable,'off')); after=state();
assert(isequal(before.AutoPending,after.AutoPending) && before.HistoryIndex==after.HistoryIndex);

visit('PhotoChatBack'); visit('PhotoLookChat'); ask('preview');
waitUntil(@()strcmp(handle('PhotoChatSend').Enable,'on'));
captured=request(); assert(numel(captured.history)==2 && strcmp(captured.history(1).role,'user') ...
    && strcmp(captured.history(1).content,'第一问：画面如何？') && strcmp(captured.history(2).role,'assistant'));
assert(strcmp(handle('PhotoChatPreview').Enable,'on') && strcmp(handle('PhotoChatPreview').Visible,'on'));
assert(strcmp(handle('PhotoChatPhase').Text,'建议已就绪')); assert(isequal(state().AutoPending,before.AutoPending));
visit('PhotoChatPreview'); after=state();
assert(after.AutoPending.Preset==21 && after.AutoPending.Strength==61 && after.AutoPending.EV==-.29);
assert(after.HistoryIndex==before.HistoryIndex && isequal(after.Geometry,before.Geometry));
visit('PhotoLookApply'); assert(state().HistoryIndex==before.HistoryIndex+1);
editor.Undo(); after=state(); assert(after.HistoryIndex==before.HistoryIndex && isequal(after.Geometry,before.Geometry));

visit('PhotoLookChat'); ask('fail'); waitUntil(@()strcmp(handle('PhotoChatSend').Enable,'on'));
assert(contains(text(),'Local model unavailable') && strcmp(handle('PhotoChatPrompt').Value{1},'fail'));
assert(~isfolder(fileread(fullfile(folder,'job-path.txt'))));
ask('out-of-range'); waitUntil(@()strcmp(handle('PhotoChatSend').Enable,'on'));
assert(contains(text(),'未收到回复') && strcmp(handle('PhotoChatPreview').Enable,'off'));
ask('slow'); waitUntil(@()hasInput('slow')); assert(strcmp(handle('PhotoChatCancel').Enable,'on'));
assert(strcmp(handle('PhotoChatCancel').Visible,'on') && strcmp(handle('PhotoChatSend').Visible,'off'));
visit('PhotoChatCancel'); assert(~isfolder(fileread(fullfile(folder,'job-path.txt'))));
assert(strcmp(handle('PhotoChatPrompt').Value{1},'slow'));
delete(fullfile(folder,'captured.json'));
ask('slow'); waitUntil(@()hasInput('slow')); visit('PhotoChatBack'); visit('PhotoLookNext');
assert(state().QueueIndex==2 && ~isfolder(fileread(fullfile(folder,'job-path.txt'))));
visit('PhotoLookChat'); assert(strlength(strtrim(text()))==0); ask('第二张');
waitUntil(@()strcmp(handle('PhotoChatSend').Enable,'on'));
captured=request(); assert(isempty(captured.history) && contains(text(),'Seen: 第二张'));
visit('PhotoChatClear'); assert(strlength(strtrim(text()))==0);
ask('slow'); waitUntil(@()hasInput('slow')); delete(fig);
assert(~isfolder(fileread(fullfile(folder,'job-path.txt'))));
assert(isempty(timerfindall('Tag','FilterLabPhotoChat')));
fprintf('PASS MATLAB photo chat: displayed pixels, UTF-8, same-photo history, explicit preview/undo, cancellation, switch, errors, cleanup.\n');

    function control=handle(tag)
        control=findall(fig,'Tag',tag); assert(isscalar(control),tag);
    end
    function visit(tag)
        control=handle(tag); assert(strcmp(control.Enable,'on'),tag);
        control.ButtonPushedFcn(control,[]);
    end
    function ask(q)
        field=handle('PhotoChatPrompt'); field.Value={q}; visit('PhotoChatSend');
    end
    function s=text()
        s=join(string(handle('PhotoChatTranscript').Value(:)),newline);
    end
    function r=request()
        r=jsondecode(fileread(fullfile(folder,'captured.json'),'Encoding','UTF-8'));
    end
    function yes=hasInput(q)
        try, yes=strcmp(request().prompt,q) && isfile(fullfile(folder,'job-path.txt'));
        catch, yes=false; end
    end
    function waitUntil(fn)
        started=tic;
        while ~fn() && toc(started)<20, pause(.12); drawnow; end
        assert(fn(),'FilterLab:ChatTestWait','Timeout: %s / %s',handle('PhotoChatStatus').Text,text());
    end
end
function closeIfValid(fig)
if isgraphics(fig), delete(fig); end
end
