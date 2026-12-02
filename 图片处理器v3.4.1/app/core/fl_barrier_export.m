function paths = fl_barrier_export(R, folder, widthMM)
%FL_BARRIER_EXPORT Publish a full-resolution base and zero-offset RGBA overlay.
if ~isstruct(R) || ~isscalar(R) || ~all(isfield(R,{'Base','Size','Width'}))
    error('fl_barrier_export:result','请先生成栅栏底图。');
end
base = R.Base;
[h,width,channels] = size(base);
if ~isa(base,'uint8') || isempty(base) || ndims(base)~=3 || channels~=3 || ...
        ~isequal(R.Size,[h width])
    error('fl_barrier_export:base','底图的尺寸或像素格式无效。');
end
blocked = fl_barrier_columns(width,R.Width,0);
if nargin<3, widthMM=min(120,236*width/h); end
if ~((ischar(folder) && isrow(folder)) || (isstring(folder) && isscalar(folder) && ~ismissing(folder))) || strlength(folder)==0
    error('fl_barrier_export:folder','请选择有效的导出目录。');
end
folder = char(folder);
if ~isfolder(folder)
    [ok,msg] = mkdir(folder);
    if ~ok, error('fl_barrier_export:mkdir','%s',msg); end
end
[ok,attr] = fileattrib(folder);
if ~ok, error('fl_barrier_export:folder','无法读取导出目录。'); end
folder = attr.Name;
[~,token] = fileparts(tempname(folder));
output = fullfile(folder,['barrier_' token]);
stage = fullfile(folder,['.barrier-writing_' token]);
[ok,msg,id] = mkdir(stage);
if ~ok || ~isempty(id), error('fl_barrier_export:stage','无法创建独立的暂存目录。%s',msg); end
guard = onCleanup(@() removeStage(stage)); %#ok<NASGU>
imwrite(base,fullfile(stage,'base.png'),'png');
alpha = repmat(uint8(blocked).*uint8(255),h,1);
imwrite(zeros(h,width,3,'uint8'),fullfile(stage,'grating.png'),'png','Alpha',alpha);
fl_card_pdf(fullfile(stage,'card-a4.pdf'),fullfile(stage,'base.png'),[h width],R.Width,widthMM);
info=fullfile(stage,'打印说明.txt');
[fid,msg]=fopen(info,'w','n','UTF-8'); if fid<0, error('fl_barrier_export:guide','%s',msg); end
closer=onCleanup(@()fclose(fid));
fprintf(fid,['双图变画卡 · FilterLab\n\n打开 card-a4.pdf，两页选择 A4、实际大小（100%%），关闭适合页面和双面打印。\n' ...
    '第一页印在白纸上，第二页印在适配打印机的透明胶片上。打印两页后分别用直尺量校准线，长度应为 50 mm。\n' ...
    '沿角标裁底图。透明片可留边便于握持。先按角标对齐，再把透明片水平向右移动 %.3f mm，从 A 切换到 B。\n' ...
    '成品尺寸 %.2f × %.2f mm。base.png 和 grating.png 是同尺寸的原始底图与透明栅栏。\n'], ...
    widthMM*R.Width/width,widthMM,widthMM*h/width);
clear closer;
% Both files are closed before publishing the directory. Omitting
% REPLACE_EXISTING preserves previous packages even on a name collision.
java.nio.file.Files.move(java.io.File(stage).toPath(),java.io.File(output).toPath(), ...
    javaArray('java.nio.file.CopyOption',0));
paths = struct('Base',fullfile(output,'base.png'),'Grating',fullfile(output,'grating.png'), ...
    'PDF',fullfile(output,'card-a4.pdf'),'Guide',fullfile(output,'打印说明.txt'));
end

function removeStage(stage)
if isfolder(stage), rmdir(stage,'s'); end
end
