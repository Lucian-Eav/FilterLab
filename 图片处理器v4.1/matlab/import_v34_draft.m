function [files,folder] = import_v34_draft(source,outParent,oldProject)
%IMPORT_V34_DRAFT Convert a FilterLab 3.4/3.4.1 session into native drafts.
% [files,folder] = import_v34_draft('...\FL34-....mat','D:\迁移')
% Optional third argument: original v3.4.1 project directory (contains app/core).
% Each tool uses its own input queue, so it receives a separate .fl40. Open
% these files in FilterLab 4.0. Read 迁移说明.txt for per-session details.
if nargin<1||isempty(source)
    [f,d]=uigetfile('*.mat','选择 FilterLab v3.4 草稿'); if isequal(f,0), files={};folder='';return;end
    source=fullfile(d,f);
end
if nargin<2||isempty(outParent), outParent=fileparts(char(source)); if isempty(outParent),outParent=pwd;end,end
if nargin<3||isempty(oldProject)
    oldProject=fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))),'图片处理器v3.4.1');
end
core=fullfile(oldProject,'app','core');
assert(isfile(fullfile(core,'fl_draft_store.m')), ...
    '请用第三个参数指定原 v3.4.1 工程目录，迁移使用其中的 MATLAB 解码和图像处理函数。');
before=path; restorePath=onCleanup(@()path(before)); %#ok<NASGU>
addpath(core);
session=fl_draft_store('read',char(source));
if ~isfolder(outParent),mkdir(outParent);end
[~,base]=fileparts(source);
folder=fullfile(outParent,[base '-v4']);n=1;
while isfolder(folder)||isfile(folder), n=n+1;folder=fullfile(outParent,sprintf('%s-v4-%d',base,n));end
[ok,msg]=mkdir(folder);assert(ok,'%s',msg);
[ok,data]=fileattrib(folder); assert(ok); folder=data.Name;
files={}; notes={['源草稿：' char(source)],['旧版活动页面：' session.Page], ...
    '每个 .fl40 是独立可编辑的 v4 工作区。窗口布局、缩放、光标和旧报告缓存不迁移。'};
if isfield(session,'Photo')
    d=session.Photo;
    guarded('照片',@()photo(d));
end
if isfield(session,'Sampling')
    names=fieldnames(session.Sampling.Pages);
    for i=1:numel(names),key=names{i};guarded(key,@()sampling(key,session.Sampling.Pages.(key)));end
    notes{end+1}=['采样工作区旧版活动工具：' session.Sampling.Active];
end
if isfield(session,'Spatial')
    d=session.Spatial;guarded('空间滤波',@()spatial(d));
    if isfield(d,'Course')&&~isempty(d.Course),guarded('课程六问',@()course(d.Course));end
end
if isfield(session,'Extended')
    families=session.Extended.Families;
    if ~isempty(families{1})
        d=families{1}; for i=1:4,guarded(sprintf('扩展实验 %d',i),@()ext(d,i));end
    end
    if ~isempty(families{2})
        d=families{2}; for i=1:4
            if d.Mounted(i)||~isempty(d.Inputs{i}),guarded(sprintf('摄影工具 %d',i),@()freq(d,i));end
        end
    end
    if ~isempty(families{3})
        d=families{3};guarded('去雾',@()emit('ext_dehaze',{d.Image},struct('strength',d.Strength)));
    end
        notes{end+1}=['扩展工作区旧版活动工具：' session.Extended.Selected];
        notes{end+1}='扩展实验按 v4 算法重新计算，保留可对应的参数。旧版去摩尔纹的抗混叠阶数、文档背景截止频率和光学色散选项在 v4 没有对应控件。';
end
notes{end+1}=sprintf('已写出 %d 份 .fl40。',numel(files));
fid=fopen(fullfile(folder,'迁移说明.txt'),'wt','n','UTF-8');assert(fid>=0);
closer=onCleanup(@()fclose(fid));fprintf(fid,'%s\n',notes{:});clear closer
if isempty(files),error('没有成功转换的页面。详见 %s',fullfile(folder,'迁移说明.txt'));end
fprintf('已生成 %d 份草稿：%s\n',numel(files),folder);

    function guarded(label,action)
        try, action();
        catch err
            notes{end+1}=[label ' 未迁移：' err.message];
            warning('FilterLab:PartialMigration','%s',notes{end});
        end
    end
    function emit(id,images,vals,varargin)
        spec=opts(id,vals);spec.images=images;
        if ~isempty(varargin)
            more=varargin{1};keys=fieldnames(more);
            for k=1:numel(keys),spec.(keys{k})=more.(keys{k});end
        end
        dest=fullfile(folder,[spec.label '.fl40']);writeWorkspace(dest,spec);
        files{end+1}=dest; notes{end+1}=['已迁移：' spec.label '.fl40'];
    end
    function photo(d)
        % Replay old geometry, masks and local effects before quantizing.
        % The rendered history can be undone immediately after opening.
        history=d.History;index=d.HistoryIndex;
        extra=struct('label','photo_finished','undo',{{}},'redo',{{}});
        for k=max(1,index-16):index-1,extra.undo{end+1}={renderPhoto(d.Original,history{k})};end
        for k=min(numel(history),index+16):-1:index+1,extra.redo{end+1}={renderPhoto(d.Original,history{k})};end
        emit('photo_color',{renderPhoto(d.Original,d)},struct(),extra);
        s=d.Spec;c=d.Creative;
        colors=mapFields(s,{'Exposure','Contrast','Shadows','Highlights','Saturation','Vibrance','Temperature','Tint','AutoWB'}, ...
            {'exposure','contrast','shadows','highlights','saturation','vibrance','temperature','tint','autoWB'});
        wb=mapFields(colors,{'autoWB','temperature','tint'},{'autoWB','temperature','tint'});
        wb.red=s.WB(1);wb.green=s.WB(2);wb.blue=s.WB(3);
        denoise=mapFields(s,{'LumaDenoise','ColorDenoise','Detail','AutoNoise'},{'luma','chroma','detail','autoNoise'});
        detail=mapFields(s,{'SharpenAmount','SharpenRadius','SharpenThreshold','FineDetail','Clarity','LocalContrast','HaloSuppression','AutoNoise'}, ...
            {'amount','radius','threshold','fine','clarity','local','halo','autoNoise'});
        tilt=struct('cx',c.TiltCenter(1),'cy',c.TiltCenter(2),'angle',c.TiltAngle,'width',c.TiltWidth,'feather',c.TiltFeather,'blur',c.TiltBlur);
        settings=struct('photo_color',opts('photo_color',colors),'photo_wb',opts('photo_wb',wb), ...
            'photo_denoise',opts('photo_denoise',denoise),'photo_detail',opts('photo_detail',detail),'photo_tilt',opts('photo_tilt',tilt));
        emit('photo_color',{fl_photo_geometry(d.Original,d.Geometry)},colors,struct('label','photo_editable','settings',settings));
        emit('photo_color',{d.Original},struct(),struct('label','photo_original'));
        notes{end+1}='photo_finished 保存旧版合成及最多各 16 步撤销／重做。photo_editable 保存几何变换后的输入及调色、白平衡、降噪、细节、移轴参数。复杂蒙版和复合效果已渲染。';
    end
    function sampling(key,d)
        presets={'thumb320','thumb640','square800','wide1200'};
        switch key
            case 'Beads'
                p=d.Result;roi=p.ROI;
                im=d.Source(roi(2)+(0:roi(4)-1),roi(1)+(0:roi(3)-1),:);
                % Migrated sources use RGB8. Recompute on those exact
                % pixels and record differences from the saved final grid.
                ref=fl_bead_pattern(double(rgb8(im))/255,[1 1 roi(3:4)],p.Width,p.MaxColors);
                [rr,cc]=find(ref.Index~=p.Index);
                ix=sub2ind(size(p.Index),rr,cc);
                marks=reshape([rr,cc,double(p.Index(ix))].',1,[]);
                emit('beads',{im},struct('width',p.Width,'colors',p.MaxColors),struct('kernel',marks));
                notes{end+1}='拼豆沿用旧选区、色号和人工补色。';
            case 'Scan'
                pts=normalized(d.Corners,d.Source);
                format=find(strcmp(d.Format,{'original','a4portrait','a4landscape'}))-1;
                emit('scan',{d.Source},struct('format',format,'edge',d.LongEdge,'shadow',d.Shadow),struct('points',pts));
            case 'Thumbs'
                active=d.Active;indices=[active setdiff(1:numel(d.Assets),active,'stable')];
                im=arrayfun(@(j)fl_thumb_source(d.Assets(j)),indices,'UniformOutput',false);
                preset=find(strcmp(d.Preset,presets))-1;
                mask=sum(2.^(find(ismember(presets,d.OutputIDs))-1));
                formats=lower(string(d.Formats));jpeg=any(ismember(formats,["jpg","jpeg"]));png=any(formats=="png");
                emit('thumbs',im,struct('preset',preset,'mask',mask,'format',double(jpeg)+double(jpeg&&png)));
            case 'Barrier'
                emit('card',{d.SourceA,d.SourceB},struct('stripe',d.FrameWidth,'offset',d.Offset,...
                    'mm',d.WidthMM,'view',strcmp(d.Mode,'base')));
            case 'Stripes'
                emit('stripes',{},struct('power',log2(d.Step),'a',d.Frequencies(1),'b',d.Frequencies(2)));
            case 'Photo'
                roi=d.ROI;points=normalized([roi(1:2); roi(1:2)+roi(3:4)-1],d.Source);
                emit('photo_sampling',{d.Source},struct('step',d.Step),struct('points',points));
            case 'Phase'
                if strcmp(d.View,'joined'),view=17;else,view=0;end
                emit('phase',{d.Source},struct('rounds',d.Rounds,'view',view));
            otherwise
                notes{end+1}=['未知采样页：' key];
        end
    end
    function spatial(d)
        op=d.Options;
        vals=mapFields(op,{'Size','Sigma','Angle','Threshold','Amount'},{'size','sigma','angle','threshold','amount'});
        if isfield(op,'Boundary'), names={'replicate','symmetric','zero'};k=find(strcmpi(op.Boundary,names));if ~isempty(k),vals.boundary=k-1;end,end
        filter=char(d.Filter);
        if strcmp(filter,'threshold'),filter='edge';end
        id=['spatial_' filter];
        extra=struct();if isfield(op,'Kernel'),extra.kernel=reshape(op.Kernel.',1,[]);end
        emit(id,{d.Image},vals,extra);
    end
    function course(d)
        x=d.Data.x;xn=d.Data.xn; %#ok<NASGU>
        mat=fullfile(folder,'course_data.mat'); save(mat,'x','xn','-v7');
        emit('course',{},struct('question',d.Question),struct('course',mat));
        notes{end+1}='课程 x / xn 矩阵已随同导出。移动目录后可重新选择 course_data.mat。';
    end
    function ext(d,i)
        ids={'ext_moire','ext_document','ext_motion','ext_allpass'};
        kind={'screen_moire','notebook','mountain','naishu'};
        % The earlier app shares a four-role source pool. Every module may
        % use the same source in another role.
        srcIndices=[2 3 1 4]; im=fl_ext_samples(kind{i},d.Images{srcIndices(i)});
        vals=mapFields(d.Options{i},{'LinePeriod','Angle','Seed','NumPairs'},{'period','angle','seed','pairs'});
        if isfield(vals,'seed')&&vals.seed>1e6
            notes{end+1}='旧全通种子超出 v4 上限，已折入 0–1000000。旧版密文应继续通过旧版解密。';
            vals.seed=mod(vals.seed,1000001);
        end
        if isfield(vals,'period')&&vals.period>100
            notes{end+1}='文档横线周期超出 v4 手动上限，已改用自动检测。';vals.period=0;
        end
        emit(ids{i},{im},vals);
    end
    function freq(d,i)
        ids={'ext_burst','ext_sharpness','ext_watermark','ext_optics'};
        im=d.Inputs{i};if isempty(im),im=fl_ft_samples(d.Samples{i},[],512);end
        if ~iscell(im),im={im};end
        op=d.Options{i};vals=struct();extra=struct();
        switch i
            case 1
                vals=mapFields(op,{'RefIndex','AutoCrop'},{'reference','crop'});
                vals.mode=choice(op.Mode,{'mean','median','trimmed'},1);
            case 3
                vals.strength=op.Strength;extra.text=op.Text;
                if strcmp(op.Mode,'icon')
                    vals.template=1+strcmp(op.Icon,'plus');
                    if ~ismember(op.Icon,{'heart','plus'}),notes{end+1}='旧水印图标已映射为心形。';end
                elseif strcmp(op.Mode,'image')&&isfield(op,'PatternImage')
                    im{end+1}=resolveImage(op.PatternImage);vals.template=3;
                end
            case 4
                vals=mapFields(op,{'Threshold','Intensity'},{'threshold','intensity'});
                vals.mode=strcmp(op.Effect,'bokeh');
                if vals.mode,radius=op.Size;else,radius=floor(op.Size/2);end
                vals.radius=max(3,min(64,radius));
                vals.angle=mod(op.RotationDeg+180,360)-180;
                shapes={'hex6','oct8','pent5','ring','heart','custom','hexagon','star','cross4'};
                selected=choice(op.Aperture,shapes,0);mapped=[0 1 2 3 4 5 0 5 5];
                vals.shape=mapped(selected+1);
                if selected==5,im{end+1}=resolveImage(op.CustomAperture);
                elseif selected>=7
                    [xx,yy]=meshgrid(linspace(-1,1,257));
                    if selected==7
                        theta=-pi/2+pi*(0:9)/5;
                        radii=repmat([.91 .38],1,5);
                        im{end+1}=inpolygon(xx,yy,radii.*cos(theta),radii.*sin(theta));
                    else
                        im{end+1}=max(abs(xx),abs(yy))<=.70;
                    end
                end
        end
        emit(ids{i},im,vals,extra);
    end
end
function state=opts(id,values)
state=struct('id',id,'label',id,'values',values,'points',[],'kernel',[],'text','', ...
    'images',{{}},'course','','settings',struct(),'undo',{{}},'redo',{{}});
end
function out=renderPhoto(original,stage)
working=fl_photo_geometry(original,stage.Geometry);
ctx=struct('OriginalSize',size(original),'Geometry',{stage.Geometry});
out=rgb8(fl_photo_pipeline(working,stage.Spec,stage.Creative,ctx));
end
function x=resolveImage(x)
if ischar(x)||isstring(x),x=fl_photo_load(x);end
end
function n=choice(s,names,fallback)
k=find(strcmpi(s,names),1);if isempty(k),n=fallback;else,n=k-1;end
end
function vals=mapFields(source,old,new)
vals=struct();
for j=1:numel(old)
    if isfield(source,old{j}) && isscalar(source.(old{j})),vals.(new{j})=source.(old{j});end
end
end
function pts=normalized(xy,img)
pts=reshape(((double(xy)-1)./max(1,[size(img,2)-1,size(img,1)-1])).',1,[]);
end
function img=rgb8(img)
if islogical(img),img=uint8(img)*255;
elseif isa(img,'uint16'),img=uint8(double(img)/257);
elseif ~isa(img,'uint8')
    assert(isfloat(img)&&isreal(img)&&all(isfinite(img(:))),'无效的输入像素');
    img=uint8(255*img);
end
if ismatrix(img),img=repmat(img,1,1,3);end
assert(ndims(img)==3&&size(img,3)==3&&~isempty(img),'需要 RGB 或灰度照片');
end
function writeWorkspace(path,s)
pending=[path '.partial'];fid=fopen(pending,'wb','ieee-le');
assert(fid>=0,'无法创建目标文件');
try
    write(uint8('FL40WS04'),'uint8');text(s.id);text(s.course);images(s.images);
    settings=s.settings;if ~isfield(settings,s.id),settings.(s.id)=s;end
    keys=fieldnames(settings);u32(numel(keys));
    for i=1:numel(keys)
        key=keys{i};cfg=settings.(key);text(key);params=fieldnames(cfg.values);
        u32(numel(params));
        for j=1:numel(params)
            val=cfg.values.(params{j});assert(isscalar(val)&&isfinite(val),'无效的草稿参数');
            text(params{j});write(double(val),'double');
        end
        numbers(cfg.points);numbers(cfg.kernel);text(cfg.text);
    end
    for stack={s.undo,s.redo}
        list=stack{1};u32(numel(list));for j=1:numel(list),images(list{j});end
    end
    assert(fclose(fid)==0,'草稿写入失败');fid=-1;
    [ok,msg]=movefile(pending,path);assert(ok,'%s',msg);
catch err
    if fid>=0,fclose(fid);end
    if isfile(pending),delete(pending);end
    rethrow(err);
end
    function write(data,precision)
        count=fwrite(fid,data,precision);assert(count==numel(data),'磁盘写入不完整');
    end
    function u32(n),write(uint32(n),'uint32');end
    function text(t)
        bytes=unicode2native(char(t),'UTF-8');u32(numel(bytes));write(bytes,'uint8');
    end
    function numbers(v)
        assert(numel(v)<=200000&&all(isfinite(v(:))),'点或系数数量超限');u32(numel(v));write(double(v),'double');
    end
    function images(list)
        assert(numel(list)<=512,'图片队列过长');u32(numel(list));
        for k=1:numel(list)
            img=rgb8(list{k});u32(size(img,2));u32(size(img,1));
            write(permute(img,[3 2 1]),'uint8');
        end
    end
end
