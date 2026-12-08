function fl_jpeg_write(path,candidate)
% Write exactly the inspected stream. Match the photo editor's save-as policy.
[folder,~,ext]=fileparts(path);
if ~any(strcmpi(ext,{'.jpg','.jpeg'})), error('fl_jpeg_write:format','请选择 .jpg 或 .jpeg 扩展名。'); end
if isempty(folder), folder=pwd; end
if isfile(path), error('fl_jpeg_write:exists','请选择新的文件名，现有照片将保留。'); end
tmp=[tempname(folder) '.jpg']; cleanup=onCleanup(@()removeIfPresent(tmp)); %#ok<NASGU>
fid=fopen(tmp,'wb'); assert(fid~=-1,'无法创建导出文件。');
closeFile=onCleanup(@()fclose(fid));
written=fwrite(fid,candidate.Bytes,'uint8'); clear closeFile;
assert(written==candidate.ByteCount,'JPEG 导出未写完，请检查可用空间。');
[ok,msg]=movefile(tmp,path); assert(ok,'%s',msg);
end
function removeIfPresent(path)
if isfile(path), delete(path); end
end
