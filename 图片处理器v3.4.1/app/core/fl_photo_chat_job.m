function result=fl_photo_chat_job(action,varargin)
% Run the Windows bridge outside MATLAB. Its shared inference server has
% an independent lifetime; cancellation ends only this request process.
result=[];
switch action
    case 'start'
        result=startJob(varargin{:});
    case {'poll','pollSubject'}
        job=varargin{1};
        if ~job.Process.HasExited
            if strcmp(action,'pollSubject') && toc(job.Started)>90
                error('FilterLab:SubjectTimeout','主体识别超时。');
            end
            if toc(job.Started)>360, error('FilterLab:ChatTimeout','本地模型等待超时，请稍后再试。'); end
            return
        end
        if ~isfile(job.Response)
            error('FilterLab:ChatExit','本地看图服务退出且未返回回复（代码 %d）。',job.Process.ExitCode);
        end
        data=fileread(job.Response,'Encoding','UTF-8');
        if ~isempty(data) && data(1)==char(65279), data(1)=[]; end
        result=jsondecode(data);
        if strcmp(action,'pollSubject')
            valid=isstruct(result) && isscalar(result) && all(isfield(result,{'ok','subject','profile'})) ...
                && isequal(result.ok,true) && ischar(result.subject) && isrow(result.subject) ...
                && strlength(strtrim(result.subject))>0 && strlength(result.subject)<=32 ...
                && isempty(regexp(result.subject,'[\x00-\x1f\x7f]','once')) && ischar(result.profile) ...
                && ~isempty(regexp(result.profile,'^[a-z]{1,24}$','once'));
            if ~valid, result=struct('ok',false); end
            return
        end
        if ~isstruct(result) || ~isscalar(result) || ~all(isfield(result,{'ok','reply'})) || ...
                ~islogical(result.ok) || ~isscalar(result.ok) || ~ischar(result.reply) || isempty(strtrim(result.reply))
            error('FilterLab:ChatResponse','本地看图服务返回了无法读取的回复。');
        end
        if ~result.ok, error('FilterLab:ChatError','%s',result.reply); end
        repairs={'natural','shadows','paper','stripes','freqsoft','freqdetail'};
        if ~isfield(result,'action') || ~ischar(result.action) || ~any(strcmp(result.action,[{'discuss','preview'},repairs]))
            error('FilterLab:ChatResponse','本地看图服务返回了未知的操作。');
        end
        if strcmp(result.action,'preview')
            if ~all(isfield(result,{'preset','strength','ev'}))
                error('FilterLab:ChatResponse','本地看图服务未返回完整的预览参数。');
            end
            validateattributes(result.preset,{'numeric'},{'scalar','integer','>=',0,'<',numel(fl_looks('names'))});
            validateattributes(result.strength,{'numeric'},{'scalar','integer','>=',0,'<=',100});
            validateattributes(result.ev,{'numeric'},{'scalar','real','finite','>=',-1,'<=',1});
        elseif any(strcmp(result.action,repairs))
            validateattributes(result.strength,{'numeric'},{'scalar','real','integer','>=',0,'<=',100});
        end
    case 'close'
        closeJob(varargin{1});
    otherwise
        error('FilterLab:ChatAction','未知的本地看图操作。');
end
end

function job=startJob(bridge,pixels,request)
if ~ispc || ~isfile(bridge)
    error('FilterLab:ChatBridge','需要 Windows 及完整应用中的 assets/chat/chat.ps1 才能与照片对话。');
end
folder=tempname; [ok,message]=mkdir(folder);
if ~ok, error('FilterLab:ChatTemp','%s',message); end
job=struct('Folder',folder,'Process',[],'Started',tic,'Response',fullfile(folder,'response.json'));
try
    imagePath=fullfile(folder,'photo.png'); requestPath=fullfile(folder,'request.json');
    imwrite(uint8(255*fl_photo_resize(pixels,896)),imagePath);
    % All arguments are paths; user text travels exclusively in UTF-8 JSON.
    startInfo=System.Diagnostics.ProcessStartInfo();
    startInfo.FileName=fullfile(getenv('SystemRoot'),'System32','WindowsPowerShell','v1.0','powershell.exe');
    startInfo.Arguments=sprintf('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%s" -Image "%s" -Response "%s"', ...
        bridge,imagePath,job.Response);
    if nargin>=3
        writeRequest(requestPath,request);
        startInfo.Arguments=[char(startInfo.Arguments) ' -Request "' requestPath '"'];
    end
    startInfo.UseShellExecute=false; startInfo.CreateNoWindow=true;
    job.Process=System.Diagnostics.Process.Start(startInfo);
catch ex
    closeJob(job); rethrow(ex);
end
end

function writeRequest(path,request)
[fid,message]=fopen(path,'wb');
if fid<0, error('FilterLab:ChatWrite','%s',message); end
guard=onCleanup(@()fclose(fid)); %#ok<NASGU>
bytes=unicode2native(jsonencode(request),'UTF-8');
if fwrite(fid,bytes,'uint8')~=numel(bytes), error('FilterLab:ChatWrite','无法完整写入本地看图请求。'); end
end

function closeJob(job)
if ~isempty(job.Process)
    try
        if ~job.Process.HasExited, job.Process.Kill(); job.Process.WaitForExit(1000); end
    catch
        % A request may exit between HasExited and Kill.
    end
    job.Process.Dispose();
end
if isfolder(job.Folder)
    % This directory was created with tempname exclusively for this request.
    [ok,message]=rmdir(job.Folder,'s');
    if ~ok, warning('FilterLab:ChatCleanup','无法清理看图临时文件：%s',message); end
end
end
