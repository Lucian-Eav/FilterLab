function panel = FL_scan_gui(parent)
%FL_SCAN_GUI Rectify a document photo by dragging four paper corners.
base = fileparts(mfilename('fullpath'));
if ~isdeployed, addpath(fullfile(base,'core')); end
t = fl_photo_theme();
if nargin<1 || isempty(parent)
    panel = uifigure('Name','手机照片转扫描件','Position',[70 70 1120 760], ...
        'Color',t.Paper,'Tag','ScanWorkspace');
    fl_style_dark(panel);
    window = panel;
else
    panel = uipanel(parent,'BorderType','none','BackgroundColor',t.Paper,'Tag','ScanWorkspace');
    window = ancestor(panel,'figure');
end

photo = []; corners = []; seed = []; sourceName = '';
format = 'a4portrait'; longEdge = 0; shadow = true;
probe = [.42 .315]; G = []; light = []; previewSize = [];
dragIndex = 0; prior = struct(); dragTick = tic;
layout = uigridlayout(panel,[5 1],'RowHeight',{42,42,'1x',115,21}, ...
    'RowSpacing',7,'Padding',[10 8 10 5],'BackgroundColor',t.Paper);
bar = uigridlayout(layout,[1 4],'ColumnWidth',{'1x',96,105,125}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',8,'BackgroundColor',t.Paper);
label(bar,'手机照片转扫描件',t.Ink,20,'bold');
button(bar,'内置样图',@loadSample,'ScanDemo');
button(bar,'打开照片…',@choosePhoto,'ScanOpen');
saveButton = button(bar,'导出扫描件…',@chooseExport,'ScanExport');
saveButton.BackgroundColor = t.Accent; saveButton.FontColor = t.White;
settings = uigridlayout(layout,[1 7],'ColumnWidth',{45,135,61,147,110,'1x',90}, ...
    'ColumnSpacing',6,'Padding',[10 5 8 5],'BackgroundColor',t.Panel);
label(settings,'纸型',t.Muted,12,'normal');
paperMenu = menu(settings,{'原稿比例（估算）','A4 纵向','A4 横向'}, ...
    {'original','a4portrait','a4landscape'},format,@setFormat,'ScanFormat');
label(settings,'导出长边',t.Muted,12,'normal');
edgeMenu = menu(settings,{'按原图区估算','1600 像素','2480 像素','3508 像素'}, ...
    [0 1600 2480 3508],longEdge,@setLongEdge,'ScanLongEdge');
shadowBox = uicheckbox(settings,'Text','校正纸面阴影','Value',shadow, ...
    'FontName','Microsoft YaHei UI','FontColor',t.Ink,'Tag','ScanShadow', ...
    'ValueChangedFcn',@(s,~)uiCall(@()setShadow(s.Value)));
reset = button(settings,'重置四角',@resetCorners,'ScanReset');
reset.Layout.Column = 7;

views = uigridlayout(layout,[1 2],'ColumnWidth',{'1x','1x'},'Padding',[0 0 0 0], ...
    'ColumnSpacing',8,'BackgroundColor',t.Paper);
[srcAx,srcIm,srcCaption] = imageCard(views,'照片 · 拖动四角','ScanInput');
[outAx,outIm,outCaption] = imageCard(views,'扫描预览 · 点击查看细字','ScanOutput');
srcIm.ButtonDownFcn = @(~,~)selectInputPoint();
outIm.ButtonDownFcn = @(~,~)selectOutputPoint();
mint = [.45 .98 .78]; gold = [1 .72 .23];
border = line(srcAx,nan,nan,'LineWidth',2,'Color',mint,'HitTest','off','PickableParts','none');
roiIn = line(srcAx,nan,nan,'Color',gold,'LineWidth',1.7,'HitTest','off','PickableParts','none');
roiOut = line(outAx,nan,nan,'Color',gold,'LineWidth',1.7,'HitTest','off','PickableParts','none');
handles = gobjects(4,1); numbers = gobjects(4,1);
for j = 1:4
    handles(j) = line(srcAx,nan,nan,'LineStyle','none','Marker','o', ...
        'MarkerSize',15,'MarkerFaceColor',mint,'MarkerEdgeColor',[.08 .18 .15], ...
        'LineWidth',1.2,'Tag',sprintf('ScanCorner%d',j),'ButtonDownFcn',@(~,~)startDrag(j));
    numbers(j) = text(srcAx,1,1,num2str(j),'Clipping','off','HitTest','off', ...
        'PickableParts','none','FontSize',9,'FontWeight','bold','Color',[.06 .14 .12], ...
        'HorizontalAlignment','center','VerticalAlignment','middle');
end
detail = uigridlayout(layout,[1 2],'ColumnWidth',{'1x','1x'},'ColumnSpacing',8, ...
    'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
[rawAx,rawIm] = detailCard(detail,'照片细节','ScanRawDetail');
[fineAx,fineIm] = detailCard(detail,'扫描细节 · 同一位置','ScanFineDetail');
status = label(layout,'',t.Muted,12,'normal'); status.Tag = 'ScanStatus';
actions = struct('LoadSample',@loadSample,'LoadFile',@loadFile,'SetImage',@setImage, ...
    'SetCorners',@setCorners,'SetFormat',@setFormat,'SetLongEdge',@setLongEdge, ...
    'SetShadow',@setShadow,'SetProbe',@setProbe,'Export',@exportFile, ...
    'GetDraft',@getDraft,'RestoreDraft',@restoreDraft);
setappdata(panel,'ScanActions',actions);
panel.DeleteFcn = @(~,~)stopDrag();
loadSample();

    function b = button(host,caption,action,tag)
        b = uibutton(host,'Text',caption,'Tag',tag,'FontName','Microsoft YaHei UI', ...
            'FontColor',t.Ink,'BackgroundColor',t.Input,'ButtonPushedFcn',@(~,~)uiCall(action));
    end
    function handle = menu(host,items,values,current,action,tag)
        handle = uidropdown(host,'Items',items,'ItemsData',values,'Value',current,'Tag',tag, ...
            'FontName','Microsoft YaHei UI','FontColor',t.Ink,'BackgroundColor',t.Input, ...
            'ValueChangedFcn',@(s,~)uiCall(@()action(s.Value)));
    end
    function [ax,im,caption] = imageCard(host,title,tag)
        card = uigridlayout(host,[3 1],'RowHeight',{22,'1x',20},'Padding',[8 6 8 4], ...
            'RowSpacing',2,'BackgroundColor',t.Canvas);
        label(card,title,t.Ink,14,'bold');
        [ax,im] = newAxes(card,tag);
        caption = label(card,'',t.Muted,11,'normal');
    end
    function [ax,im] = detailCard(host,title,tag)
        card = uigridlayout(host,[2 1],'RowHeight',{21,'1x'},'Padding',[8 4 8 4], ...
            'RowSpacing',1,'BackgroundColor',t.Panel);
        label(card,title,t.AccentLight,12,'bold');
        [ax,im] = newAxes(card,tag);
    end
    function [ax,im] = newAxes(host,tag)
        ax = uiaxes(host,'Tag',[tag 'Axes'],'Color',t.Canvas,'Visible','off', ...
            'PositionConstraint','innerposition');
        im = image(ax,'CData',zeros(2,2,3,'single'),'Tag',[tag 'Image']);
        ax.YDir = 'reverse'; ax.DataAspectRatio = [1 1 1];
        ax.XTick = []; ax.YTick = []; ax.LooseInset = [0 0 0 0];
        ax.Toolbar.Visible = 'off'; ax.Visible = 'off'; ax.Interactions = [];
    end
    function loadSample()
        paths = fl_app_paths();
        x = fl_photo_load(fullfile(paths.Assets,'scan-demo.jpg'));
        accept(x,[386 88;1075 185;1021 987;191 872],'采样与频谱 · 模拟拍照');
    end
    function choosePhoto()
        [file,folder] = uigetfile({'*.jpg;*.jpeg;*.png;*.tif;*.tiff;*.bmp','照片（JPEG、PNG、TIFF、BMP）'},'打开纸张照片');
        if ~isequal(file,0), loadFile(fullfile(folder,file)); end
    end
    function loadFile(file)
        x = fl_photo_load(file);
        [~,name,ext] = fileparts(file);
        accept(x,defaultCorners(x),[name ext]);
    end
    function setImage(x,points)
        if nargin<2, points = defaultCorners(x); end
        accept(x,points,'传入图像');
    end
    function accept(x,points,name)
        if isa(x,'uint8') || isa(x,'uint16')
            x = single(x)/single(intmax(class(x)));
        elseif isa(x,'double') || isa(x,'single') || islogical(x)
            x = single(x);
        else
            error('FL:Scan:Image','请输入 RGB 或灰度照片。');
        end
        if issparse(x) || ~isreal(x) || ndims(x)>3 || ~ismember(size(x,3),[1 3]) ...
                || min(size(x,1),size(x,2))<2 || any(~isfinite(x(:))) || min(x(:))<0 || max(x(:))>1
            error('FL:Scan:Image','照片必须为有效的 [0,1] 灰度或 RGB 图像，宽高均至少为 2。');
        end
        geo = fl_scan_geometry(points,[size(x,1),size(x,2)],format,longEdge);
        % Limit only the displayed photo; warp and detail always read the original.
        if size(x,3)==1
            shown = fl_photo_resize(repmat(x,1,1,3),900);
        else
            shown = fl_photo_resize(x,900);
        end
        stopDrag(); photo = x; seed = double(points); corners = seed; sourceName = char(name);
        probe = [.42 .315];
        show(srcIm,srcAx,shown,[size(x,1),size(x,2)]);
        srcCaption.Text = sprintf('%s  ·  %d × %d',sourceName,size(x,2),size(x,1));
        srcCaption.Tooltip = srcCaption.Text;
        render(geo);
    end
    function setCorners(points)
        geo = fl_scan_geometry(points,[size(photo,1),size(photo,2)],format,longEdge);
        corners = geo.Corners;
        render(geo);
    end
    function resetCorners()
        setCorners(seed);
    end
    function setFormat(value)
        geo = fl_scan_geometry(corners,[size(photo,1),size(photo,2)],value,longEdge);
        format = geo.Format; paperMenu.Value = format;
        render(geo);
    end
    function setLongEdge(value)
        geo = fl_scan_geometry(corners,[size(photo,1),size(photo,2)],format,value);
        longEdge = double(value);
        syncLongEdge(); render(geo);
    end
    function syncLongEdge()
        if ~ismember(longEdge,edgeMenu.ItemsData)
            list = edgeMenu.Items;
            data = edgeMenu.ItemsData;
            edgeMenu.ItemsData = [];
            edgeMenu.Items = [list,{sprintf('%d 像素',longEdge)}];
            edgeMenu.ItemsData = [data,longEdge];
        end
        edgeMenu.Value = longEdge;
    end
    function setShadow(value)
        validateattributes(value,{'logical','numeric'},{'real','finite','scalar'});
        if ~ismember(value,[0 1]), error('FL:Scan:Shadow','阴影开关须为 0 或 1。'); end
        shadow = logical(value); shadowBox.Value = shadow;
        render(G);
    end
    function render(geo)
        G = geo;
        if shadow, light = fl_scan_light(photo,G); else, light = []; end
        previewSize = max(2,round(G.OutputSize*min(1,650/max(G.OutputSize))));
        small = fl_scan_warp(photo,G,linspace(0,1,previewSize(2)),linspace(0,1,previewSize(1)),light);
        show(outIm,outAx,small,previewSize);
        loop = [1 2 3 4 1];
        set(border,'XData',corners(loop,1),'YData',corners(loop,2));
        for i=1:4
            set(handles(i),'XData',corners(i,1),'YData',corners(i,2));
            numbers(i).Position = [corners(i,:) 0];
        end
        formatName = paperMenu.Items{strcmp(paperMenu.ItemsData,format)};
        outCaption.Text = sprintf('%s  ·  导出 %d × %d',formatName,G.OutputSize(2),G.OutputSize(1));
        status.Text = '从左上角起顺时针拖动 1–4，单击任一页内位置查看同一处细字。';
        drawProbe();
    end
    function setProbe(point)
        validateattributes(point,{'numeric'},{'real','finite','vector','numel',2,'>=',0,'<=',1});
        probe = double(point(:).'); drawProbe();
    end
    function drawProbe()
        % Use source-derived dimensions so changing the export size does not
        % change the physical piece of paper being inspected.
        sides = hypot(diff(corners([1:4 1],1)),diff(corners([1:4 1],2)));
        extent = min([.95 .95],[175 45]./max(1,[mean(sides([1 3])),mean(sides([2 4]))]));
        low = max(0,min(1-extent,probe-extent/2)); high = low+extent;
        uu = [low(1),high(1),high(1),low(1),low(1)];
        vv = [low(2),low(2),high(2),high(2),low(2)];
        pts = G.H*[uu;vv;ones(1,5)]; pts = pts(1:2,:)./pts(3,:);
        set(roiIn,'XData',pts(1,:),'YData',pts(2,:));
        set(roiOut,'XData',1+uu*(previewSize(2)-1),'YData',1+vv*(previewSize(1)-1));
        xBounds = max(1,min(size(photo,2),[floor(min(pts(1,:))),ceil(max(pts(1,:)))]));
        yBounds = max(1,min(size(photo,1),[floor(min(pts(2,:))),ceil(max(pts(2,:)))]));
        % Keep even very large source ROIs cheap to draw.
        xs = round(linspace(xBounds(1),xBounds(2),min(400,diff(xBounds)+1)));
        ys = round(linspace(yBounds(1),yBounds(2),min(180,diff(yBounds)+1)));
        raw = photo(ys,xs,:);
        show(rawIm,rawAx,raw,[diff(yBounds)+1,diff(xBounds)+1]);
        detailWidth = 252;
        detailHeight = max(2,round(detailWidth*extent(2)/extent(1)*G.OutputSize(1)/G.OutputSize(2)));
        detailHeight = min(220,detailHeight);
        fine = fl_scan_warp(photo,G,linspace(low(1),high(1),detailWidth),linspace(low(2),high(2),detailHeight),light);
        show(fineIm,fineAx,fine,[detailHeight,detailWidth]);
        setappdata(panel,'ScanState',struct('SourceName',sourceName,'SourceSize',[size(photo,1),size(photo,2)], ...
            'Corners',corners,'OutputSize',G.OutputSize,'PreviewSize',previewSize,'Format',format, ...
            'LongEdge',longEdge,'Shadow',shadow,'Probe',probe));
    end
    function selectInputPoint()
        point = G.H\[srcAx.CurrentPoint(1,1:2),1].';
        uv = point(1:2).'/point(3);
        if all(uv>=0 & uv<=1), setProbe(uv); end
    end
    function selectOutputPoint()
        pixel = outAx.CurrentPoint(1,1:2);
        setProbe(max(0,min(1,(pixel-1)./(fliplr(previewSize)-1))));
    end
    function startDrag(index)
        stopDrag();
        dragIndex = index;
        prior = struct('Motion',window.WindowButtonMotionFcn,'Up',window.WindowButtonUpFcn,'Pointer',window.Pointer);
        window.Pointer = 'crosshair'; window.WindowButtonMotionFcn = @(~,~)dragToPointer(false);
        window.WindowButtonUpFcn = @(~,~)releaseCorner();
        dragTick = tic;
    end
    function dragToPointer(force)
        if dragIndex==0 || (~force && toc(dragTick)<.06), return; end
        proposed = corners;
        xy = srcAx.CurrentPoint(1,1:2);
        proposed(dragIndex,:) = max([1 1],min([size(photo,2),size(photo,1)],xy));
        if isequal(corners,proposed), return; end
        try
            setCorners(proposed);
        catch ex
            status.Text = ex.message;
        end
        dragTick = tic;
    end
    function releaseCorner()
        dragToPointer(true);
        stopDrag();
    end
    function stopDrag()
        if dragIndex~=0 && isgraphics(window) && ~strcmp(window.BeingDeleted,'on')
            window.WindowButtonMotionFcn = prior.Motion;
            window.WindowButtonUpFcn = prior.Up;
            window.Pointer = prior.Pointer;
        end
        dragIndex = 0;
    end
    function chooseExport()
        [file,folder] = uiputfile({'*.png','扫描件 PNG'},'导出扫描件','纸张扫描.png');
        if ~isequal(file,0), exportFile(fullfile(folder,file)); end
    end
    function file = exportFile(file)
        file = char(file); [folder,~,ext] = fileparts(file);
        if ~strcmpi(ext,'.png'), error('FL:Scan:Format','导出文件须使用 .png 扩展名。'); end
        if isempty(folder), folder = pwd; file = fullfile(folder,file); end
        if ~isfolder(folder), error('FL:Scan:Folder','导出目录不存在。'); end
        status.Text = sprintf('正在生成 %d × %d 扫描件…',G.OutputSize(2),G.OutputSize(1));
        drawnow nocallbacks;
        original = fl_scan_warp(photo,G,[],[],light);
        temp = [tempname(folder) '.png'];
        cleanup = onCleanup(@()removeTemp(temp)); %#ok<NASGU>
        imwrite(uint8(round(255*original)),temp,'png');
        [ok,msg] = movefile(temp,file,'f');
        if ~ok, error('FL:Scan:Write','无法保存扫描件：%s',msg); end
        status.Text = sprintf('已导出 %d × %d 扫描件  ·  %s',G.OutputSize(2),G.OutputSize(1),file);
    end
    function d = getDraft()
        d = struct('Version',1,'Source',photo,'Name',sourceName,'Corners',corners, ...
            'Seed',seed,'Format',format,'LongEdge',longEdge,'Shadow',shadow,'Probe',probe);
    end
    function restoreDraft(d)
        dims = [size(d.Source,1) size(d.Source,2)];
        fl_scan_geometry(d.Seed,dims,d.Format,d.LongEdge);
        fl_scan_geometry(d.Corners,dims,d.Format,d.LongEdge);
        validateattributes(d.Probe,{'numeric'},{'size',[1 2],'real','finite','>=',0,'<=',1});
        validateattributes(d.Shadow,{'logical','numeric'},{'scalar','binary'});
        format = d.Format; longEdge = d.LongEdge; shadow = logical(d.Shadow);
        accept(d.Source,d.Corners,d.Name);
        seed = d.Seed; paperMenu.Value = format; shadowBox.Value = shadow;
        syncLongEdge(); setProbe(d.Probe);
    end
    function uiCall(action)
        try
            action();
        catch ex
            status.Text = ex.message;
            if strcmp(window.Visible,'on'), uialert(window,ex.message,'手机照片转扫描件'); end
        end
    end
end

function p = defaultCorners(x)
[h,w,~] = size(x);
left = 1+.06*(w-1); right = w-.06*(w-1);
top = 1+.06*(h-1); bottom = h-.06*(h-1);
if w<=3, left = 1; right = w; end
if h<=3, top = 1; bottom = h; end
p = [left top;right top;right bottom;left bottom];
end

function out = label(parent,str,color,sz,weight)
out = uilabel(parent,'Text',str,'FontName','Microsoft YaHei UI','FontSize',sz, ...
    'FontWeight',weight,'FontColor',color);
end

function show(im,ax,x,shape)
if ismatrix(x), x = repmat(x,1,1,3); end
set(im,'CData',x,'XData',[1 shape(2)],'YData',[1 shape(1)]);
ax.XLim = [.5 shape(2)+.5]; ax.YLim = [.5 shape(1)+.5];
end

function removeTemp(file)
if isfile(file), delete(file); end
end
