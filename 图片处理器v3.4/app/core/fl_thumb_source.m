function image = fl_thumb_source(asset)
% Read the imported photo, preserving the original encoded pixels and EXIF in a draft.
if isfield(asset,'Bytes') && ~isempty(asset.Bytes)
    [~,~,ext] = fileparts(asset.Name);
    if ~any(strcmpi(ext,{'.jpeg','.jpg','.png','.bmp','.tif','.tiff'}))
        error('thumb:draft','不支持的素材格式。');
    end
    path = [tempname() ext];
    cleanup = onCleanup(@()discard(path)); %#ok<NASGU>
    [fid,msg] = fopen(path,'wb');
    if fid<0, error('thumb:temp','无法读取临时素材：%s',msg); end
    closeFile = onCleanup(@()fclose(fid));
    if fwrite(fid,asset.Bytes,'uint8') ~= numel(asset.Bytes)
        error('thumb:temp','临时素材写入不完整。');
    end
    clear closeFile
    image = fl_photo_load(path);
elseif isempty(asset.Path)
    image = fl_thumb_demo();
else
    image = fl_photo_load(asset.Path);
end
end
function discard(path)
if isfile(path), delete(path); end
end
