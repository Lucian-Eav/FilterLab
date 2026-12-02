function out = fl_draft_store(action,varargin)
% Keep editable, versioned snapshots in the user's project, outside the CTF.
switch action
    case 'folder'
        out = locate(false);
    case 'choose'
        out = locate(true);
    case 'list'
        folder = locate(false);
        out = struct('Path',{},'Label',{});
        if isempty(folder) || ~isfolder(folder), return; end
        items = dir(fullfile(folder,'FL34-*.mat'));
        [~,ix] = sort(string({items.name}),'descend');
        for k = ix
            path = fullfile(folder,items(k).name);
            try
                stored = load(path,'header');
                display = sprintf('%s    %s',stored.header.Time,stored.header.Title);
            catch
                display = ['无法读取    ' items(k).name];
            end
            out(end+1) = struct('Path',path,'Label',display); %#ok<AGROW>
        end
    case 'save'
        folder = locate(false);
        if isempty(folder), error('FilterLab:NoProject','请先选择项目文件夹。'); end
        if ~isfolder(folder)
            [ok,msg] = mkdir(folder); assert(ok,'FilterLab:DraftDirectory','%s',msg);
        end
        stamp = datetime('now');
        header = struct('Schema',1,'App','FilterLab','Title',char(varargin{1}), ...
            'Time',char(string(stamp,'yyyy-MM-dd HH:mm:ss')));
        session = varargin{2}; %#ok<NASGU>
        [~,uniqueName] = fileparts(tempname(folder));
        out = fullfile(folder,['FL34-' char(string(stamp,'yyyyMMdd-HHmmss-SSS')) '-' uniqueName '.mat']);
        pending = [out '.partial'];
        cleanup = onCleanup(@()discard(pending)); %#ok<NASGU>
        save(pending,'header','session','-v7.3');
        [ok,msg] = movefile(pending,out);
        assert(ok,'FilterLab:DraftWrite','无法完成草稿保存：%s',msg);
    case 'read'
        path = varargin{1};
        file = load(path,'header','session');
        assert(isfield(file,'header') && isfield(file,'session') && ...
            isfield(file.header,'Schema') && isequal(file.header.Schema,1) && ...
            isfield(file.header,'App') && strcmp(file.header.App,'FilterLab') && ...
            isstruct(file.session) && isfield(file.session,'Page'), ...
            'FilterLab:DraftFormat','无法识别此临时保存文件。');
        out = file.session;
    otherwise
        error('FilterLab:DraftCommand','未知草稿操作。');
end
end

function folder = locate(choose)
project = getenv('FILTERLAB_PROJECT_DIR');
if isempty(project) && ~isdeployed
    project = fileparts(fileparts(fileparts(mfilename('fullpath'))));
elseif isempty(project)
    % The local standalone can be linked to its source project with this sidecar.
    exe = char(System.Diagnostics.Process.GetCurrentProcess().MainModule.FileName);
    link = fullfile(fileparts(exe),'FilterLab-project.txt');
    explicit = isfile(link);
    if explicit
        project = strtrim(fileread(link));
    else
        project = getpref('FilterLab34','ProjectFolder','');
    end
    if ~isfolder(project), project = ''; end
    if choose && (~explicit || isempty(project))
        picked = uigetdir(project,'选择 FilterLab 项目文件夹，草稿将写入其“临时保存”子目录');
        if isequal(picked,0), folder=''; return; end
        project = picked; setpref('FilterLab34','ProjectFolder',project);
    end
end
if isempty(project), folder=''; else, folder=fullfile(project,'临时保存'); end
end

function discard(path)
if isfile(path), delete(path); end
end
