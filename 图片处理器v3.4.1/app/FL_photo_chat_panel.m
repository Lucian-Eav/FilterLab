function api=FL_photo_chat_panel(parent,t,getPhoto,previewAction,back,bridge)
paths=fl_app_paths();
chatDir=fullfile(paths.Assets,'chat');
if isempty(bridge), bridge=fullfile(chatDir,'chat.ps1'); end
grid=uigridlayout(parent,[7 1],'Padding',[3 4 4 4],'RowSpacing',6, ...
    'RowHeight',{40,'1x',35,27,52,32,25},'BackgroundColor',t.Panel,'Scrollable','on');
head=row(grid,{46,'1x',64}); thumb=uiimage(head,'ScaleMethod','fit','Tag','PhotoChatThumb');
titles=uigridlayout(head,[2 1],'Padding',[0 0 0 0],'RowHeight',{21,17},'RowSpacing',0,'BackgroundColor',t.Panel);
uilabel(titles,'Text','当前照片','FontColor',t.Ink,'FontWeight','bold','FontSize',15);
phase=uilabel(titles,'Text','本机对话','FontColor',t.Ink,'FontSize',11,'Tag','PhotoChatPhase');
button(head,'返回编辑','PhotoChatBack',back);
transcript=uitextarea(grid,'Editable','off','Tag','PhotoChatTranscript', ...
    'Placeholder','想了解这张照片，还是调整它？','BackgroundColor',[.075 .075 .075],'FontColor',t.Ink);
note=uilabel(grid,'Text','','Tag','PhotoChatStatus','WordWrap','on','FontColor',t.Muted);
examples={'这张照片的构图如何？','柔化细碎纹理，保留大轮廓。','减轻照片里重复的细条纹，尽量保留其他细节。'};
chips=row(grid,{'1x','1x','1x'});
quick=[button(chips,'看构图','PhotoChatComposition',@()fillPrompt(1)), ...
    button(chips,'柔化细纹','PhotoChatTexture',@()fillPrompt(2)), ...
    button(chips,'消除条纹','PhotoChatStripes',@()fillPrompt(3))];
prompt=uitextarea(grid,'Tag','PhotoChatPrompt','Placeholder','描述你想要的效果…', ...
    'BackgroundColor',[.075 .075 .075],'FontColor',t.Ink);
prompt.ValueChangingFcn=@(src,e)set(src,'UserData',e.Value);
prompt.ValueChangedFcn=@(src,~)set(src,'UserData',[]);
buttons=row(grid,{'1x',68});
previewButton=button(buttons,'预览建议','PhotoChatPreview',@preview);
sendButton=button(buttons,'发送','PhotoChatSend',@send); sendButton.BackgroundColor=t.Accent;
cancelButton=button(buttons,'停止','PhotoChatCancel',@cancel); cancelButton.Layout.Row=1; cancelButton.Layout.Column=2;
buttons.RowHeight={32};
foot=row(grid,{'1x',66,66});
clearButton=button(foot,'清空对话','PhotoChatClear',@reset); clearButton.Layout.Column=2;
installButton=button(foot,'安装模型','PhotoChatSetup',@setup); installButton.Layout.Column=3;
history={}; suggestion=[]; job=[]; poller=[]; pending=''; seen=[]; seenSettings=[];
api=struct('Reset',@reset,'Close',@release,'RefreshPhoto',@refreshPhoto,'Send',@sendKeyboard);
reset();

    function g=row(where,widths)
        g=uigridlayout(where,[1 numel(widths)],'ColumnWidth',widths,'Padding',[0 0 0 0], ...
            'ColumnSpacing',5,'RowSpacing',0,'BackgroundColor',t.Panel);
    end
    function refreshPhoto()
        pixels=getPhoto(); thumb.ImageSource=uint8(255*fl_photo_resize(pixels,96));
    end
    function fillPrompt(index)
        if ~isempty(job), return; end
        draft=strtrim(join(string(prompt.Value(:)),newline));
        if strlength(draft)==0 || any(strcmp(draft,examples)), draft=""; else, draft=draft+newline; end
        value=draft+string(examples{index});
        if strlength(value)<=2000, prompt.Value=splitlines(value); prompt.UserData=[]; end
        if strcmp(ancestor(prompt,'figure').Visible,'on'), focus(prompt); end
    end
    function h=button(where,caption,tag,fn)
        h=uibutton(where,'Text',caption,'Tag',tag,'FontColor',t.Ink,'BackgroundColor',t.Button, ...
            'ButtonPushedFcn',@(~,~)fn());
    end
    function reset()
        release(); history={}; pending=''; suggestion=[]; seen=[]; seenSettings=[]; prompt.Value={''}; prompt.UserData=[];
        transcript.Value={''}; hidePreview(); previewButton.Text='预览建议';
        ready(); note.Text='选择下方问题可编辑，Ctrl+Enter 发送。';
    end
    function hidePreview()
        previewButton.Enable='off'; previewButton.Visible='off';
    end
    function ready()
        sendButton.Enable='on'; sendButton.Visible='on'; cancelButton.Enable='off'; cancelButton.Visible='off';
        prompt.Editable='on'; set(quick,'Enable','on'); phase.Text='本机对话';
    end
    function sendKeyboard()
        if ~isempty(prompt.UserData), prompt.Value=prompt.UserData; end
        send();
    end
    function send()
        if ~isempty(job), return; end
        question=strtrim(char(join(string(prompt.Value(:)),newline)));
        if isempty(question), note.Text='请先输入想问的问题。'; return; end
        if numel(question)>2000, note.Text='请将问题缩短至 2000 个字符以内。'; return; end
        try
            [pixels,request]=getPhoto();
            thumb.ImageSource=uint8(255*fl_photo_resize(pixels,96));
            seen=pixels; seenSettings=request;
            request.prompt=question; request.history=history(max(1,end-5):end);
            job=fl_photo_chat_job('start',bridge,pixels,request);
            pending=question; suggestion=[]; hidePreview(); previewButton.Text='预览建议';
            sendButton.Enable='off'; sendButton.Visible='off'; cancelButton.Enable='on'; cancelButton.Visible='on';
            prompt.Editable='off'; set(quick,'Enable','off'); prompt.Value={''}; prompt.UserData=[]; phase.Text='正在看图 · 0 秒';
            showMessages(); note.Text='可以继续查看照片，或停止本次请求。';
            poller=timer('ExecutionMode','fixedSpacing','Period',0.35,'StartDelay',0.15, ...
                'Tag','FilterLabPhotoChat','TimerFcn',@(src,~)poll(src));
            start(poller);
        catch ex
            failed(ex.message);
        end
    end
    function poll(src)
        if isempty(job) || ~isequal(src,poller), return; end
        try
            result=fl_photo_chat_job('poll',job);
            if isempty(result), phase.Text=sprintf('正在看图 · %d 秒',floor(toc(job.Started))); return; end
            release(); ready();
            history(end+1:end+2)={struct('role','user','content',pending), ...
                struct('role','assistant','content',result.reply)};
            pending=''; showMessages();
            if ~strcmp(result.action,'discuss')
                suggestion=result;
                switch result.action
                    case 'preview'
                        labels=fl_looks('names');
                        previewButton.Text=sprintf('预览%s · %d%% · %+.2f EV',labels{result.preset+1},result.strength,result.ev);
                    otherwise
                        names=struct('natural','自然调光','shadows','提亮暗部','paper','淡化纸面阴影','stripes','减轻屏摄条纹','freqsoft','频域柔化细纹','freqdetail','频域细节增强');
                        previewButton.Text=sprintf('预览%s · %d%%',names.(result.action),result.strength);
                end
                previewButton.Enable='on'; previewButton.Visible='on'; phase.Text='建议已就绪';
                note.Text='新预览从最近应用的照片计算，替换尚未应用的效果。';
            else
                seen=[]; seenSettings=[];
                note.Text='可以继续追问。';
            end
        catch ex
            failed(ex.message);
        end
    end
    function showMessages()
        lines={};
        for k=1:numel(history)
            if strcmp(history{k}.role,'user'), speaker='我'; else, speaker='看图助手'; end
            lines=[lines; {[speaker '：']}; cellstr(splitlines(string(history{k}.content))); {''}]; %#ok<AGROW>
        end
        if ~isempty(pending)
            lines=[lines; {'我：'}; cellstr(splitlines(string(pending)))];
        end
        if isempty(lines), lines={''}; end
        transcript.Value=lines;
        scroll(transcript,'bottom');
    end
    function failed(message)
        release(); ready(); phase.Text='需要重试';
        if ~isempty(pending), prompt.Value=cellstr(splitlines(string(pending))); end
        pending=''; showMessages();
        % The full error stays selectable even when the inspector is narrow.
        transcript.Value=[cellstr(string(transcript.Value(:))); {'未收到回复：'}; cellstr(splitlines(string(message)))];
        scroll(transcript,'bottom'); note.Text='可以修改问题后重试，首次使用请点「安装模型」。';
    end
    function cancel()
        if isempty(job), return; end
        release(); ready(); prompt.Value=cellstr(splitlines(string(pending))); pending='';
        showMessages(); note.Text='已取消等待，可以修改问题后重发。';
    end
    function release()
        if ~isempty(poller)
            old=poller; poller=[]; stop(old); delete(old);
        end
        if ~isempty(job)
            oldJob=job; job=[]; fl_photo_chat_job('close',oldJob);
        end
    end
    function preview()
        if isempty(suggestion), return; end
        try
            [current,settings]=getPhoto();
            if ~isequal(seen,current) || ~isequal(seenSettings,settings)
                suggestion=[]; hidePreview(); phase.Text='画面已改变'; note.Text='请根据当前画面重新提问。'; return
            end
            previewAction(suggestion); back(); suggestion=[]; seen=[]; seenSettings=[]; hidePreview();
            phase.Text='本机对话'; note.Text='可继续询问当前效果。';
        catch ex, note.Text=ex.message; end
    end
    function setup()
        try
            installer=fullfile(chatDir,'安装本地看图模型.cmd');
            if ~isfile(installer), error('FilterLab:ChatSetup','随包缺少模型安装程序，请重新解压完整应用。'); end
            winopen(installer); note.Text='请在安装窗口完成下载，安装结束后即可发送问题。';
        catch ex, note.Text=ex.message; end
    end
end
