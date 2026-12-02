function files = fl_thumb_export(assets,presets,formats,folder)
%FL_THUMB_EXPORT Write every asset/preset/format. Never reuse a filename.
% Assets have Name and Path. An empty Path identifies the woven test image.
spec = fl_thumb_presets();
presets = unique(cellstr(string(presets)),'stable');
formats = unique(lower(string(formats)),'stable');
if isempty(assets) || isempty(presets) || isempty(formats) || ...
        ~all(ismember(presets,{spec.ID})) || ~all(ismember(formats,["png","jpg"]))
    error('thumb:outputs','请选择素材、至少一种规格和一种文件格式。');
end
if ~isfolder(folder), error('thumb:folder','导出目录不存在。'); end
files = {};
try
    for i=1:numel(assets)
        if isempty(assets(i).Path)
            X = fl_thumb_demo();
        else
            X = fl_photo_load(assets(i).Path);
        end
        [~,stem] = fileparts(assets(i).Name);
        for k=1:numel(presets)
            rgb = fl_thumb_render(X,presets{k});
            name = sprintf('%s_%s_%dx%d',stem,presets{k},size(rgb,2),size(rgb,1));
            for j=1:numel(formats)
                files{end+1,1} = writeNew(rgb,folder,name,char(formats(j))); %#ok<AGROW>
            end
        end
    end
catch err
    % Remove only the files claimed by this run so a retry is predictable.
    for i=1:numel(files), if isfile(files{i}), delete(files{i}); end, end
    rethrow(err);
end
end

function target = writeNew(rgb,folder,stem,fmt)
temp = [tempname(folder) '.' fmt];
cleanup = onCleanup(@()discard(temp)); %#ok<NASGU>
if strcmp(fmt,'jpg')
    imwrite(rgb,temp,'jpg','Quality',92);
else
    imwrite(rgb,temp,'png');
end
serial = 1;
while true
    suffix = '';
    if serial>1, suffix = sprintf('_%02d',serial); end
    target = fullfile(folder,[stem suffix '.' fmt]);
    if java.io.File(target).createNewFile(), break; end
    serial = serial+1;
end
try
    [ok,msg] = movefile(temp,target,'f');
    if ~ok, error('thumb:write','保存失败：%s',msg); end
catch err
    discard(target);
    rethrow(err);
end
end

function discard(file)
if isfile(file), delete(file); end
end
