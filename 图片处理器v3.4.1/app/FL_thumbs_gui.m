function panel = FL_thumbs_gui(parent)
%FL_THUMBS_GUI Batch thumbnails and covers, with pixel-accurate inspection.
if ~isdeployed, addpath(fullfile(fileparts(mfilename('fullpath')),'core')); end
t = fl_photo_theme();
if nargin==0 || isempty(parent)
    window = uifigure('Name','缩略图与封面','Position',[80 80 1100 680],'Color',t.Paper);
    fl_style_dark(window);
    parent = uigridlayout(window,[1 1],'Padding',[0 0 0 0]);
end
panel = uipanel(parent,'BorderType','none','BackgroundColor',t.Paper,'Tag','ThumbsWorkspace', ...
    'AutoResizeChildren','off');
g = uigridlayout(panel,[1 2],'ColumnWidth',{222,'1x'},'Padding',[8 8 8 8], ...
    'ColumnSpacing',8,'BackgroundColor',t.Paper);
spec = fl_thumb_presets();
form = uigridlayout(g,[13 1],'RowHeight',{25,30,28,26,30,26,30,26,49,25,25,34,'1x'}, ...
    'Padding',[12 10 12 10],'RowSpacing',5,'BackgroundColor',t.Panel,'Scrollable','on');
label(form,'素材队列',t.Ink,16,true);
tools = row(form,{'1x',65},t.Panel);
button(tools,'导入多张…',@()chooseFiles(),'ThumbsImport');
button(tools,'移除',@()removeSelected(),'ThumbsRemove');
queue = uidropdown(form,'Items',{'载入中'},'Tag','ThumbsQueue', ...
    'ValueChangedFcn',@(~,~)safe(@()select(queue.Value)));
styleInput(queue);
demoBtn = button(form,'加入细纹样例',@()loadDemo(),'ThumbsDemo');
demoBtn.Tooltip = '生成三块织物，用来观察布纹缩小时产生的摩尔纹。';
label(form,'预览规格',t.Ink,15,true);
preset = uidropdown(form,'Items',{spec.Label},'ItemsData',{spec.ID},'Value','thumb320', ...
    'Tag','ThumbsPreset','ValueChangedFcn',@(~,~)safe(@()setPreset(preset.Value)));
styleInput(preset);
explain = label(form,'',t.Muted,11,false);
label(form,'批量导出规格',t.Ink,15,true);
checks = uigridlayout(form,[2 2],'ColumnWidth',{'1x','1x'},'RowHeight',{22,22}, ...
    'Padding',[0 0 0 0],'RowSpacing',2,'ColumnSpacing',2,'BackgroundColor',t.Panel);
sizeChecks = gobjects(1,4);
short = {'缩略图 320','作品集 640','方形 800','横版 1200'};
for i=1:4
    sizeChecks(i) = checkbox(checks,short{i},ismember(i,[1 3]),['ThumbsCheck' spec(i).ID]);
    sizeChecks(i).Tooltip = spec(i).Label;
end
label(form,'文件格式',t.Muted,12,false);
formatsRow = row(form,{'1x','1x'},t.Panel);
png = checkbox(formatsRow,'PNG',true,'ThumbsPNG');
jpg = checkbox(formatsRow,'JPEG',false,'ThumbsJPEG');
exportBtn = button(form,'选择文件夹并导出…',@()chooseExport(),'ThumbsExport');
exportBtn.FontColor = t.White; exportBtn.BackgroundColor = t.Accent;
outcome = label(form,'',t.Muted,11,false);
outcome.WordWrap = 'on'; outcome.VerticalAlignment = 'top';
outcome.Tag = 'ThumbsExportStatus';

right = uigridlayout(g,[4 1],'RowHeight',{'1.4x',32,'1x',22}, ...
    'Padding',[0 0 0 0],'RowSpacing',7,'BackgroundColor',t.Paper);
overview = uigridlayout(right,[3 1],'RowHeight',{28,'1x',19},'Padding',[10 6 10 5], ...
    'RowSpacing',3,'BackgroundColor',t.Canvas);
header = row(overview,{'1x',124},t.Canvas);
title = label(header,'输出预览',t.Ink,15,true); title.Tag = 'ThumbsPreviewTitle';
zoom = uidropdown(header,'Items',{'100% 原始像素','适应窗口'},'ItemsData',{'native','fit'}, ...
    'Value','native','Tag','ThumbsZoom','ValueChangedFcn',@(~,~)paintView());
styleInput(zoom);
[hero,heroFrame] = pixelView(overview,'ThumbsPreview');
heroNote = label(overview,'',t.Muted,11,false);
analysisBar = row(right,{'1x',30,68,30,68},t.Paper);
label(analysisBar,'细纹局部比较 · 2×',t.AccentLight,14,true);
label(analysisBar,'横向',t.Muted,11,false);
xPos = makePos(analysisBar,'ThumbsROI_X');
label(analysisBar,'纵向',t.Muted,11,false);
yPos = makePos(analysisBar,'ThumbsROI_Y');
compare = row(right,{'1x','1x'},t.Paper);
[leftPatch,leftFrame] = patchView(compare,'直接抽样','ThumbsDirect');
[rightPatch,rightFrame] = patchView(compare,'抗混叠缩放','ThumbsFiltered');
note = label(right,'',t.Muted,11,false); note.Tag = 'ThumbsCropLabel';
assets = struct('Name',{},'Path',{},'Bytes',{});
active = 0; source = []; filtered = []; direct = []; rect = []; fullRect = [];
loadDemo();
for frame = [heroFrame,leftFrame,rightFrame]
    frame.SizeChangedFcn = @(~,~)paintView();
end
drawnow; paintView();
setappdata(panel,'ThumbsActions',struct('LoadDemo',@loadDemo,'ImportFiles',@importFiles, ...
    'Select',@select,'SetPreset',@setPreset,'SetOutputs',@setOutputs,'Export',@exportFiles, ...
    'SetROI',@setROI,'GetState',@state,'GetDraft',@getDraft,'RestoreDraft',@restoreDraft));

    function control = checkbox(container,text,value,tag)
        control = uicheckbox(container,'Text',text,'Value',value,'Tag',tag, ...
            'FontName','Microsoft YaHei UI','FontColor',t.Ink,'FontSize',12, ...
            'ValueChangedFcn',@(~,~)updateCount());
    end
    function h = button(container,text,callback,tag)
        h = uibutton(container,'Text',text,'Tag',tag,'ButtonPushedFcn',@(~,~)safe(callback));
        h.FontName = 'Microsoft YaHei UI'; h.FontColor = t.White; h.BackgroundColor = t.Button;
    end
    function [img,frame] = patchView(container,text,tag)
        box = uigridlayout(container,[2 1],'RowHeight',{21,'1x'},'Padding',[9 6 9 7], ...
            'RowSpacing',3,'BackgroundColor',t.Canvas);
        label(box,text,t.Ink,13,true);
        [img,frame] = pixelView(box,tag);
    end
    function [img,frame] = pixelView(container,tag)
        frame = uipanel(container,'BorderType','none','BackgroundColor',t.Canvas,'AutoResizeChildren','off');
        tile = uigridlayout(frame,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Canvas);
        img = uiimage(tile,'ScaleMethod','none','BackgroundColor',t.Canvas,'Tag',tag);
    end
    function pos = makePos(container,tag)
        pos = uispinner(container,'Limits',[0 100],'Value',50,'Step',5, ...
            'ValueDisplayFormat','%.0f%%','Tag',tag,'ValueChangedFcn',@(~,~)paintView());
        styleInput(pos);
    end
    function styleInput(h)
        h.FontName = 'Microsoft YaHei UI'; h.FontColor = t.Ink; h.BackgroundColor = t.Input;
    end
    function safe(action)
        try
            action();
        catch err
            outcome.Text = err.message;
            uialert(ancestor(panel,'figure'),err.message,'缩略图与封面');
        end
    end
    function chooseFiles()
        [names,folder] = uigetfile({'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff','图片（JPEG、PNG、BMP、TIFF）'}, ...
            '添加图片到素材队列','MultiSelect','on');
        if isequal(names,0), return; end
        importFiles(fullfile(folder,cellstr(string(names))));
    end
    function importFiles(paths)
        paths = cellstr(string(paths));
        if isempty(paths), return; end
        % Validate the whole addition before making it visible in the queue.
        additions = assets([]);
        firstImage = [];
        for j=1:numel(paths)
            [ok,attr] = fileattrib(paths{j});
            if ~ok, error('thumb:read','找不到素材：%s',paths{j}); end
            path = attr.Name;
            known = [{assets.Path},{additions.Path}];
            if ispc, duplicate = any(strcmpi(known,path));
            else, duplicate = any(strcmp(known,path)); end
            if duplicate, continue; end
            [~,name,ext] = fileparts(path);
            [fid,msg] = fopen(path,'rb');
            if fid<0, error('thumb:read','无法读取素材：%s',msg); end
            release = onCleanup(@()fclose(fid));
            bytes = fread(fid,Inf,'*uint8'); clear release
            asset = struct('Name',[name ext],'Path',path,'Bytes',bytes);
            if isempty(bytes), error('thumb:read','素材为空：%s',path); end
            if isempty(additions)
                firstImage = fl_thumb_source(asset);
            else
                fl_photo_load(path);
            end
            additions(end+1) = asset; %#ok<AGROW>
        end
        if isempty(additions), return; end
        if numel(assets)==1 && isempty(assets(1).Path), assets = assets([]); end
        first = numel(assets)+1;
        assets = [assets,additions];
        select(first,firstImage);
    end
    function loadDemo()
        id = find(cellfun(@isempty,{assets.Path}),1);
        if isempty(id)
            assets(end+1) = struct('Name','织物色卡','Path','','Bytes',uint8([]));
            id = numel(assets);
        end
        select(id);
    end
    function removeSelected()
        assets(active) = [];
        if isempty(assets), loadDemo(); else, select(min(active,numel(assets))); end
    end
    function select(id,next)
        validateattributes(id,{'numeric'},{'scalar','integer','>=',1,'<=',numel(assets)});
        a = assets(id);
        if nargin<2, next = fl_thumb_source(a); end
        active = id; source = next;
        queue.Items = arrayfun(@(j)sprintf('%d · %s',j,assets(j).Name),1:numel(assets),'UniformOutput',false);
        queue.ItemsData = 1:numel(assets); queue.Value = id;
        queue.Tooltip = a.Path;
        setPreset(preset.Value);
        updateCount();
    end
    function setPreset(id)
        [f,d] = fl_thumb_render(source,id);
        preset.Value = char(id); filtered = f; direct = d;
        sz = spec(strcmp({spec.ID},id));
        if sz.Height==0, explain.Text = '保留宽高比，按长边输出。';
        else, explain.Text = '居中裁切并填满封面。'; end
        title.Text = sprintf('输出预览  ·  %d × %d px',size(f,2),size(f,1));
        title.Tooltip = title.Text;
        paintView();
    end
    function setROI(x,y)
        validateattributes([x y],{'numeric'},{'vector','numel',2,'real','finite','>=',0,'<=',100});
        xPos.Value = x; yPos.Value = y; paintView();
    end
    function paintView()
        if isempty(filtered) || ~isvalid(hero), return; end
        w = size(filtered,2); h = size(filtered,1);
        if strcmp(zoom.Value,'native')
            vw = max(1,floor(heroFrame.InnerPosition(3))); vh = max(1,floor(heroFrame.InnerPosition(4)));
            fullRect = cropBounds(w,h,vw,vh,xPos.Value,yPos.Value);
            hero.ScaleMethod = 'none'; hero.ImageSource = extract(filtered,fullRect);
            showMode = '100% 原始像素';
            if fullRect(3)<w || fullRect(4)<h, showMode = [showMode ' · 移动横纵位置查看其余区域']; end
        else
            hero.ScaleMethod = 'scaledown'; hero.ImageSource = filtered;
            fullRect = [1 1 w h]; showMode = '适应窗口';
        end
        heroNote.Text = sprintf('%s  ·  原图 %d × %d  ·  %s', ...
            assets(active).Name,size(source,2),size(source,1),showMode);
        heroNote.Tooltip = heroNote.Text;
        % Both detail windows use one coordinate rectangle, replicated with an
        % integer scale so that display smoothing cannot change the comparison.
        a = leftFrame.InnerPosition; b = rightFrame.InnerPosition;
        vw = max(1,floor(min(a(3),b(3))/2)); vh = max(1,floor(min(a(4),b(4))/2));
        rect = cropBounds(w,h,vw,vh,xPos.Value,yPos.Value);
        leftPatch.ImageSource = repelem(extract(direct,rect),2,2,1);
        rightPatch.ImageSource = repelem(extract(filtered,rect),2,2,1);
        note.Text = sprintf('同一输出区域  ·  左上 (%d, %d)  ·  %d × %d 像素',rect);
    end
    function setOutputs(ids,fmts)
        ids = string(ids); fmts = lower(string(fmts));
        if ~all(ismember(ids,string({spec.ID}))) || ~all(ismember(fmts,["png","jpg"]))
            error('thumb:output','无效的导出规格或格式。');
        end
        for j=1:numel(spec), sizeChecks(j).Value = any(ids==spec(j).ID); end
        png.Value = any(fmts=="png"); jpg.Value = any(fmts=="jpg");
        updateCount();
    end
    function [ids,fmts] = outputSelection()
        ids = {spec([sizeChecks.Value]).ID};
        types = {'png','jpg'}; fmts = types([png.Value jpg.Value]);
    end
    function updateCount()
        [ids,fmts] = outputSelection();
        n = numel(assets)*numel(ids)*numel(fmts);
        exportBtn.Enable = matlab.lang.OnOffSwitchState(n>0);
        if n
            outcome.Text = sprintf('%d 张素材 × %d 种规格 × %d 种格式\n将生成 %d 个文件。', ...
                numel(assets),numel(ids),numel(fmts),n);
        else
            outcome.Text = '请至少选择一种规格和一种格式。';
        end
    end
    function chooseExport()
        folder = uigetdir(pwd,'选择批量导出目录');
        if ~isequal(folder,0), exportFiles(folder); end
    end
    function files = exportFiles(folder)
        [ids,fmts] = outputSelection();
        outcome.Text = '正在导出…'; drawnow nocallbacks;
        files = fl_thumb_export(assets,ids,fmts,folder);
        outcome.Text = sprintf('已导出 %d 个文件。',numel(files));
        outcome.Tooltip = char(folder);
    end
    function s = state()
        [ids,fmts] = outputSelection();
        s = struct('Assets',assets,'Selected',active,'Preset',preset.Value, ...
            'OutputIDs',{ids},'Formats',{fmts},'Size',[size(filtered,2) size(filtered,1)], ...
            'ROI',rect,'PreviewRect',fullRect);
    end
    function d = getDraft()
        [ids,fmts] = outputSelection();
        d = struct('Version',1,'Assets',assets,'Active',active,'Preset',preset.Value, ...
            'OutputIDs',{ids},'Formats',{fmts},'Zoom',zoom.Value,'Position',[xPos.Value yPos.Value]);
    end
    function restoreDraft(d)
        incoming = d.Assets;
        assert(isstruct(incoming) && ~isempty(incoming) && all(isfield(incoming,{'Name','Path','Bytes'})), ...
            'thumb:draft','缩图草稿缺少素材队列。');
        validateattributes(d.Active,{'numeric'},{'scalar','integer','>=',1,'<=',numel(incoming)});
        validateattributes(d.Position,{'numeric'},{'size',[1 2],'finite','>=',0,'<=',100});
        for j=1:numel(incoming)
            assert(isempty(incoming(j).Path) || (isa(incoming(j).Bytes,'uint8') && ~isempty(incoming(j).Bytes)), ...
                'thumb:draft','草稿中素材数据缺失：%s',incoming(j).Name);
        end
        assets = incoming; preset.Value = d.Preset; zoom.Value = d.Zoom;
        select(d.Active); setOutputs(d.OutputIDs,d.Formats); setROI(d.Position(1),d.Position(2));
    end
end

function q = row(parent,widths,color)
q = uigridlayout(parent,[1 numel(widths)],'ColumnWidth',widths,'Padding',[0 0 0 0], ...
    'ColumnSpacing',6,'BackgroundColor',color);
end
function h = label(parent,text,color,fontSize,strong)
h = uilabel(parent,'Text',text,'FontName','Microsoft YaHei UI','FontSize',fontSize,'FontColor',color);
if strong, h.FontWeight = 'bold'; end
end
function r = cropBounds(w,h,viewW,viewH,x,y)
rw = min(w,viewW); rh = min(h,viewH);
r = [1+round((w-rw)*x/100),1+round((h-rh)*y/100),rw,rh];
end
function out = extract(image,rect)
out = image(rect(2):rect(2)+rect(4)-1,rect(1):rect(1)+rect(3)-1,:);
end
