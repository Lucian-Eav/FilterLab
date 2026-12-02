function panel = FL_spatial_gui(varargin)
%FL_SPATIAL_GUI Interactive spatial filtering of original photos and test patterns.
base = fileparts(mfilename('fullpath'));
if ~isdeployed, addpath(fullfile(base,'core')); end
p = inputParser;
addParameter(p,'Parent',[]);
addParameter(p,'Visible','on');
parse(p,varargin{:});
theme = fl_photo_theme();
paths = fl_app_paths();
if isempty(p.Results.Parent)
    panel = uifigure('Name','FilterLab · 空间域滤波实验室','Position',[80 80 1240 780], ...
        'Color',theme.Paper,'Tag','SpatialWorkspace','Visible','off');
    window = panel;
else
    panel = uipanel(p.Results.Parent,'BorderType','none','BackgroundColor',theme.Paper, ...
        'Tag','SpatialWorkspace','Visible','off');
    window = ancestor(panel,'figure');
end

categories = {'平滑与去噪','边缘检测','锐化与方向','自定义卷积','形态学'};
kinds = {'mean','gaussian','median','sobel','prewitt','laplacian','edge', ...
    'sharpen','directional','custom','erode','dilate','open','close'};
names = {'均值滤波','高斯滤波','中值滤波','Sobel 梯度','Prewitt 梯度','Laplacian 二阶差分','阈值边缘', ...
    '拉普拉斯锐化','方向梯度','自定义卷积核','腐蚀','膨胀','开运算','闭运算'};
groups = [1 1 1 2 2 2 2 3 3 4 5 5 5 5];
kind = 'sobel';
options = struct('Size',3,'Sigma',1,'Amount',1,'Angle',0,'Threshold',0.2, ...
    'Kernel',[0 0 0;0 1 0;0 0 0],'Boundary','replicate');
fullImage = [];
preview = [];
sourceName = '';
course = [];
busy = false;
viewName = 'lab';
previewEdge = 640;

frame = uigridlayout(panel,[2 1],'RowHeight',{48,'1x'},'RowSpacing',10, ...
    'Padding',[16 12 16 10],'BackgroundColor',theme.Paper);
header = uigridlayout(frame,[1 2],'ColumnWidth',{'1x',155},'Padding',[0 0 0 0], ...
    'BackgroundColor',theme.Paper);
heading = label(header,'空间域滤波实验室',theme.Ink,24);
heading.FontWeight = 'bold';
courseButton = button(header,'课程六问与报告  ›',@(~,~)uiCall(@toggleCourse),'SpatialCourse');

lab = uigridlayout(frame,[2 2],'RowHeight',{'1x',26},'ColumnWidth',{240,'1x'}, ...
    'RowSpacing',5,'ColumnSpacing',12,'Padding',[0 0 0 0],'BackgroundColor',theme.Paper);
lab.Layout.Row = 2;
lab.Layout.Column = 1;
courseHost = uigridlayout(frame,[1 1],'Padding',[0 0 0 0],'Visible','off', ...
    'BackgroundColor',theme.Paper);
courseHost.Layout.Row = 2;
courseHost.Layout.Column = 1;

sidebar = uigridlayout(lab,[11 1],'RowHeight',{22,32,32,27,32,32,'fit',27,32,'1x',38}, ...
    'RowSpacing',7,'Padding',[14 14 14 14],'BackgroundColor',theme.Panel,'Scrollable','on');
section(sidebar,'实验图像');
sample = dropdown(sidebar,{'载入内置样图…','山脊照片','单点脉冲','方向条纹','含噪几何图形'}, ...
    {'choose','mountain','impulse','stripes','noise'},'SpatialSample');
sample.ValueChangedFcn = @(~,~)uiCall(@selectSample);
button(sidebar,'打开照片…',@(~,~)uiCall(@choosePhoto),'SpatialOpen');
section(sidebar,'滤波方法');
groupChoice = dropdown(sidebar,categories,1:numel(categories),'SpatialGroup');
groupChoice.ValueChangedFcn = @(~,~)uiCall(@chooseGroup);
method = dropdown(sidebar,names,kinds,'SpatialFilter');
method.ValueChangedFcn = @(~,~)uiCall(@()setFilter(method.Value));
paramGrid = uigridlayout(sidebar,[6 2],'ColumnWidth',{82,'1x'}, ...
    'RowHeight',{0,0,0,0,0,0},'Padding',[0 0 0 0],'RowSpacing',0, ...
    'ColumnSpacing',4,'BackgroundColor',theme.Panel);
paramLabels = gobjects(5,1);
controls = gobjects(5,1);
optionNames = {'Size','Sigma','Amount','Angle','Threshold'};
captions = {'窗口大小','标准差 σ','锐化强度','方向角 (°)','幅值阈值'};
for j = 1:numel(captions)
    paramLabels(j) = label(paramGrid,captions{j},theme.Muted,13);
    if j == 1
        controls(j) = dropdown(paramGrid,{'3 × 3','5 × 5','7 × 7'},[3 5 7],'SpatialSize');
    else
        controls(j) = uieditfield(paramGrid,'numeric','Value',options.(optionNames{j}), ...
            'FontColor',theme.Ink,'BackgroundColor',theme.Input,'Tag',['Spatial' optionNames{j}]);
    end
    paramLabels(j).Layout.Row = j; paramLabels(j).Layout.Column = 1;
    controls(j).Layout.Row = j; controls(j).Layout.Column = 2;
    controls(j).ValueChangedFcn = @(~,~)uiCall(@()changeParameter(j));
end
kernelEditor = uitextarea(paramGrid,'Value',matrixText(options.Kernel), ...
    'Tooltip','每行是一行系数。也可用分号分隔行，空格或逗号分隔数值。', ...
    'BackgroundColor',theme.Input,'FontColor',theme.Ink,'FontName','Consolas', ...
    'Tag','SpatialCustomKernel','ValueChangedFcn',@(~,~)uiCall(@editKernel));
kernelEditor.Layout.Row = 6;
kernelEditor.Layout.Column = [1 2];
section(sidebar,'边界处理');
boundary = dropdown(sidebar,{'复制边界像素','镜像对称延拓','用零填充'}, ...
    {'replicate','symmetric','zero'},'SpatialBoundary');
boundary.ValueChangedFcn = @(~,~)uiCall(@()setFilter(kind,struct('Boundary',boundary.Value)));
saveButton = button(sidebar,'导出全尺寸 PNG…',@(~,~)uiCall(@chooseExport),'SpatialExport');
saveButton.Layout.Row = 11;
saveButton.BackgroundColor = theme.Accent;
saveButton.FontColor = theme.White;

right = uigridlayout(lab,[2 1],'RowHeight',{'1x',164},'RowSpacing',10, ...
    'Padding',[0 0 0 0],'BackgroundColor',theme.Paper);
right.Layout.Row = 1; right.Layout.Column = 2;
images = uigridlayout(right,[1 2],'ColumnWidth',{'1x','1x'},'ColumnSpacing',8, ...
    'Padding',[0 0 0 0],'BackgroundColor',theme.Paper);
[inputHandle,inputAxes,inputCaption] = imageView(images,'输入原图','SpatialInput');
[outputHandle,outputAxes,outputCaption] = imageView(images,'滤波结果','SpatialOutput');
notes = uigridlayout(right,[2 2],'RowHeight',{24,'1x'},'ColumnWidth',{'1x','1x'}, ...
    'ColumnSpacing',18,'RowSpacing',4,'Padding',[14 8 14 8],'BackgroundColor',theme.Panel);
section(notes,'运算与边界');
kernelTitle = section(notes,'卷积核');
explanation = label(notes,'',theme.Ink,13);
explanation.WordWrap = 'on'; explanation.VerticalAlignment = 'top';
explanation.Tag = 'SpatialExplanation';
kernelText = uitextarea(notes,'Editable','off','BackgroundColor',theme.Panel, ...
    'FontColor',theme.Ink,'FontName','Microsoft YaHei UI','FontSize',12,'Tag','SpatialKernelPreview');
status = label(lab,'',theme.Muted,12);
status.Layout.Row = 2; status.Layout.Column = [1 2]; status.Tag = 'SpatialStatus';
actions = struct('SetImage',@setImage,'SetFilter',@setFilter,'Export',@exportFile, ...
    'OpenCourse',@openCourse,'OpenLab',@openLab,'GetDraft',@getDraft,'RestoreDraft',@restoreDraft);
setappdata(panel,'SpatialActions',actions);
loadSample('mountain');
panel.Visible = p.Results.Visible;

    function h = label(parent,text,color,fontSize)
        h = uilabel(parent,'Text',text,'FontColor',color,'FontSize',fontSize,'FontName','Microsoft YaHei UI');
    end
    function h = section(parent,text)
        h = label(parent,text,theme.AccentLight,14); h.FontWeight = 'bold';
    end
    function h = dropdown(parent,items,data,tag)
        h = uidropdown(parent,'Items',items,'ItemsData',data,'FontColor',theme.Ink, ...
            'BackgroundColor',theme.Input,'FontName','Microsoft YaHei UI','Tag',tag);
    end
    function h = button(parent,text,callback,tag)
        h = uibutton(parent,'Text',text,'ButtonPushedFcn',callback,'FontColor',theme.Ink, ...
            'BackgroundColor',theme.Button,'FontName','Microsoft YaHei UI','Tag',tag);
    end
    function [img,ax,caption] = imageView(parent,text,tag)
        card = uigridlayout(parent,[3 1],'RowHeight',{26,'1x',23},'RowSpacing',2, ...
            'Padding',[9 8 9 6],'BackgroundColor',theme.Canvas);
        label(card,text,theme.Ink,16);
        ax = uiaxes(card,'Tag',[tag 'Axes'],'Color',theme.Canvas,'Visible','off');
        ax.Toolbar.Visible = 'off'; ax.Interactions = []; ax.YDir = 'reverse';
        ax.DataAspectRatio = [1 1 1]; ax.XTick = []; ax.YTick = [];
        img = image(ax,'CData',zeros(2,2,3,'single'),'Tag',[tag 'Image']);
        ax.Visible = 'off'; ax.Toolbar.Visible = 'off';
        caption = label(card,'',theme.Muted,12); caption.Tag = [tag 'Caption'];
    end
    function selectSample()
        id = sample.Value;
        sample.Value = 'choose';
        if ~strcmp(id,'choose'), loadSample(id); end
    end
    function loadSample(id)
        switch id
            case 'mountain'
                X = fl_photo_load(fullfile(paths.Assets,'welcome-mountain.jpg')); name = '山脊照片';
            case 'impulse'
                X = zeros(65,99,'single'); X(33,50) = 1; name = '单点脉冲';
            case 'stripes'
                [x,y] = meshgrid(0:319,0:223);
                phase = x;
                phase(x>=160 & y<112) = y(x>=160 & y<112);
                phase(x<160 & y>=112) = x(x<160 & y>=112) + y(x<160 & y>=112);
                phase(x>=160 & y>=112) = x(x>=160 & y>=112) - y(x>=160 & y>=112);
                X = single(0.5 + 0.4*cos(2*pi*phase/12)); name = '方向条纹';
            case 'noise'
                [x,y] = meshgrid(1:320,1:224);
                X = single(0.12*ones(size(x)));
                X(x>24 & x<145 & y>50 & y<180) = 0.8;
                X((x-225).^2+(y-113).^2<58^2) = 0.65;
                stream = RandStream('mt19937ar','Seed',31);
                dots = rand(stream,size(X)); X(dots<0.035) = 0; X(dots>0.965) = 1;
                name = '含噪几何图形';
        end
        acceptImage(X,name);
    end
    function choosePhoto()
        [file,folder] = uigetfile({'*.jpg;*.jpeg;*.png;*.tif;*.tiff;*.bmp','JPEG、PNG、TIFF 或 BMP'},'选择实验照片');
        if isequal(file,0), return; end
        acceptImage(fl_photo_load(fullfile(folder,file)),file);
    end
    function setImage(X)
        acceptImage(X,'传入图像');
    end
    function acceptImage(X,name)
        if ~(ismatrix(X) || (ndims(X)==3 && size(X,3)==3)) || isempty(X) || ~isreal(X)
            error('FL_spatial_gui:image','请选择非空的灰度或 RGB 图像。');
        end
        if isa(X,'uint8') || isa(X,'uint16')
            X = single(X)/single(intmax(class(X)));
        elseif islogical(X) || isa(X,'single') || isa(X,'double')
            if any(~isfinite(X(:))) || any(X(:)<0 | X(:)>1)
                error('FL_spatial_gui:range','浮点图像必须为 [0,1] 内的有限数值。');
            end
            X = single(X);
        else
            error('FL_spatial_gui:type','支持浮点、逻辑、uint8 和 uint16 图像。');
        end
        if ismatrix(X) && max(size(X))<=previewEdge
            small = X;
        elseif ismatrix(X)
            rgbSmall = fl_photo_resize(repmat(X,1,1,3),previewEdge); small = rgbSmall(:,:,1);
        else
            small = fl_photo_resize(X,previewEdge);
        end
        [result,info] = fl_spatial_filter(small,kind,options);
        fullImage = X; preview = small; sourceName = name;
        showPixels(inputHandle,inputAxes,small);
        inputCaption.Text = sprintf('%s · 原尺寸 %d × %d',name,size(X,2),size(X,1));
        inputCaption.Tooltip = inputCaption.Text;
        refresh(result,info); openLab();
    end
    function chooseGroup()
        first = find(groups == groupChoice.Value,1);
        setFilter(kinds{first});
    end
    function changeParameter(idx)
        setFilter(kind,struct(optionNames{idx},controls(idx).Value));
    end
    function editKernel()
        K = readMatrix(kernelEditor.Value);
        setFilter('custom',struct('Kernel',K));
    end
    function setFilter(nextKind,changes)
        if nargin < 2, changes = struct(); end
        nextKind = validatestring(nextKind,kinds);
        if ~isstruct(changes) || ~isscalar(changes)
            error('FL_spatial_gui:options','参数需要使用标量结构体。');
        end
        next = options;
        fields = fieldnames(changes);
        for n = 1:numel(fields)
            key = fields{n};
            if ~isfield(next,key), error('FL_spatial_gui:option','未识别参数 %s。',key); end
            % Validate saved parameters even when the selected filter hides them.
            switch key
                case 'Size'
                    if ~isnumeric(changes.Size) || ~isscalar(changes.Size) || ~ismember(changes.Size,[3 5 7])
                        error('FL_spatial_gui:size','窗口大小可选 3、5 或 7。');
                    end
                case 'Sigma'
                    validateattributes(changes.Sigma,{'numeric'},{'scalar','real','finite','positive'});
                case 'Amount'
                    validateattributes(changes.Amount,{'numeric'},{'scalar','real','finite','nonnegative','<=',realmax/8});
                case 'Angle'
                    validateattributes(changes.Angle,{'numeric'},{'scalar','real','finite'});
                case 'Threshold'
                    validateattributes(changes.Threshold,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
                case 'Kernel'
                    validateattributes(changes.Kernel,{'numeric'},{'2d','nonempty','real','nonsparse','finite'});
                    if any(mod(size(changes.Kernel),2)==0)
                        error('FL_spatial_gui:kernel','卷积核的行数和列数均需为奇数。');
                    end
            end
            next.(key) = changes.(key);
        end
        [result,info] = fl_spatial_filter(preview,nextKind,next);
        options = next; kind = nextKind;
        refresh(result,info);
    end
    function syncControls()
        idx = find(strcmp(kinds,kind),1);
        groupChoice.Value = groups(idx);
        members = groups == groups(idx);
        if ~isequal(method.ItemsData,kinds(members))
            method.ItemsData = {}; method.Items = names(members); method.ItemsData = kinds(members);
        end
        method.Value = kind; boundary.Value = char(options.Boundary);
        show = [ismember(kind,{'mean','gaussian','median','erode','dilate','open','close'}), ...
            strcmp(kind,'gaussian'),strcmp(kind,'sharpen'),strcmp(kind,'directional'),strcmp(kind,'edge')];
        heights = repmat({0},1,6);
        for n = 1:5
            controls(n).Value = options.(optionNames{n});
            if show(n), visible = 'on'; heights{n} = 34; else, visible = 'off'; end
            paramLabels(n).Visible = visible; controls(n).Visible = visible;
        end
        if strcmp(kind,'custom')
            kernelEditor.Visible = 'on'; heights{6} = 92;
            kernelEditor.Value = matrixText(options.Kernel,17);
        else
            kernelEditor.Visible = 'off';
        end
        paramGrid.RowHeight = heights;
        sidebar.RowHeight{7} = sum([heights{:}]);
    end
    function refresh(result,info)
        syncControls();
        showPixels(outputHandle,outputAxes,result);
        if ismatrix(result), channels = '灰度'; else, channels = 'RGB'; end
        outputCaption.Text = sprintf('%s · %d × %d 预览',channels,size(result,2),size(result,1));
        boundaryNote = struct('replicate','越界位置取最近的边缘像素。', ...
            'symmetric','边缘像素两侧镜像延拓。','zero','图像外的像素取零。');
        explanation.Text = sprintf('%s\n\n%s',char(info.Description),boundaryNote.(char(options.Boundary)));
        if ~isempty(info.Kernel)
            K = info.Kernel;
            kernelTitle.Text = sprintf('实际卷积核 · %d × %d',size(K,1),size(K,2));
            kernelTitle.Tooltip = '系数显示四位有效数字。';
            kernelText.Value = matrixText(K);
            kernelText.FontName = 'Consolas';
        else
            kernelTitle.Text = '邻域运算';
            kernelTitle.Tooltip = '';
            kernelText.FontName = 'Microsoft YaHei UI';
            switch kind
                case {'sobel','prewitt','edge'}
                    if strcmp(kind,'prewitt'), w = [1 1 1]; else, w = [1 2 1]; end
                    K = w(:) * [1 0 -1];
                    kernelTitle.Text = sprintf('水平 / 垂直梯度核 · 各除以 %d',sum(w));
                    kernelText.FontName = 'Consolas';
                    kernelText.Value = {'   Gx               Gy'; ...
                        sprintf('%3d %3d %3d    %3d %3d %3d',[K(1,:),K(:,1)']); ...
                        sprintf('%3d %3d %3d    %3d %3d %3d',[K(2,:),K(:,2)']); ...
                        sprintf('%3d %3d %3d    %3d %3d %3d',[K(3,:),K(:,3)'])};
                case 'median'
                    kernelText.Value = {sprintf('将 %d × %d 窗口内的像素排序，取中间值。',options.Size,options.Size)};
                case {'erode','dilate','open','close'}
                    kernelText.Value = {sprintf('使用 %d × %d 方形结构元素。',options.Size,options.Size)};
                otherwise
                    kernelText.Value = {char(info.Description)};
            end
        end
        if size(preview,1) < size(fullImage,1) || size(preview,2) < size(fullImage,2)
            hint = '预览使用缩小图，窗口按预览像素计算。';
        else
            hint = '预览按原图像素计算。';
        end
        status.Text = sprintf('%s 导出时在 %d × %d 原图上重新计算。',hint,size(fullImage,2),size(fullImage,1));
        publish();
    end
    function showPixels(img,ax,X)
        if ismatrix(X), X = repmat(X,1,1,3); end
        [h,w,~] = size(X);
        img.CData = single(X); img.XData = [1 w]; img.YData = [1 h];
        ax.XLim = [0.5 w+0.5]; ax.YLim = [0.5 h+0.5];
        ax.YDir = 'reverse'; ax.DataAspectRatio = [1 1 1];
    end
    function chooseExport()
        [file,folder] = uiputfile({'*.png','PNG 图像'},'导出完整分辨率滤波结果',['空间滤波-' kind '.png']);
        if ~isequal(file,0), exportFile(fullfile(folder,file)); end
    end
    function savedPath = exportFile(path)
        path = char(path); [folder,~,ext] = fileparts(path);
        if ~strcmpi(ext,'.png'), error('FL_spatial_gui:format','文件名应以 .png 结尾。'); end
        if isempty(folder), folder = pwd; path = fullfile(folder,path); end
        if isfile(path), error('FL_spatial_gui:exists','文件已存在，请选择新的文件名。'); end
        if busy, error('FL_spatial_gui:busy','正在导出，请等待完成。'); end
        busy = true; saveButton.Enable = 'off'; publish();
        try
            status.Text = '正在原图上计算并写入 PNG…'; drawnow nocallbacks;
            Y = fl_spatial_filter(fullImage,kind,options);
            writePNG(Y,path,folder);
        catch ex
            finishExport();
            rethrow(ex);
        end
        savedPath = path;
        status.Text = sprintf('已导出 %d × %d PNG · %s',size(Y,2),size(Y,1),path);
        finishExport();
    end
    function finishExport()
        if isvalid(panel), busy = false; saveButton.Enable = 'on'; publish(); end
    end
    function toggleCourse()
        if strcmp(viewName,'lab'), openCourse(); else, openLab(); end
    end
    function child = openCourse()
        if isempty(course) || ~isvalid(course), course = FL_assignment_gui('Parent',courseHost); end
        lab.Visible = 'off'; courseHost.Visible = 'on'; viewName = 'course';
        heading.Text = '课程六问与报告'; courseButton.Text = '‹  返回空间滤波'; child = course;
        publish();
    end
    function child = openLab()
        courseHost.Visible = 'off'; lab.Visible = 'on'; viewName = 'lab';
        heading.Text = '空间域滤波实验室'; courseButton.Text = '课程六问与报告  ›';
        child = panel; publish();
    end
    function publish()
        setappdata(panel,'SpatialState',struct('SourceName',sourceName,'SourceSize',size(fullImage), ...
            'PreviewSize',size(preview),'Filter',kind,'Options',options,'View',viewName,'Busy',busy));
    end
    function d=getDraft()
        d=struct('Schema','FilterLab.SpatialLab.1','Image',fullImage,'SourceName',sourceName, ...
            'Filter',kind,'Options',options,'View',viewName,'Course',[]);
        if ~isempty(course) && isvalid(course)
            api=getappdata(course,'AssignmentActions'); d.Course=api.GetDraft();
        end
    end
    function restoreDraft(d)
        assert(strcmp(d.Schema,'FilterLab.SpatialLab.1'),'空间滤波草稿版本不兼容。');
        setFilter(d.Filter,d.Options); acceptImage(d.Image,d.SourceName);
        if ~isempty(d.Course)
            child=openCourse(); api=getappdata(child,'AssignmentActions'); api.RestoreDraft(d.Course);
        end
        if strcmp(d.View,'lab'), openLab(); end
    end
    function uiCall(f)
        try
            f();
        catch ex
            syncControls(); status.Text = ex.message;
            if strcmp(window.Visible,'on'), uialert(window,ex.message,'空间域滤波实验室'); end
        end
    end
end

function lines = matrixText(K,precision)
if nargin<2, precision = 4; end
fmt = ['%.' num2str(precision) 'g  '];
lines = cell(size(K,1),1);
for row = 1:size(K,1), lines{row} = strtrim(sprintf(fmt,K(row,:))); end
end

function K = readMatrix(lines)
text = strtrim(strjoin(cellstr(string(lines)),newline));
if startsWith(text,'[') && endsWith(text,']'), text = strtrim(text(2:end-1)); end
rows = regexp(text,'[;\r\n]+','split');
parsed = cell(numel(rows),1);
for row = 1:numel(rows)
    tokens = regexp(strtrim(rows{row}),'[,\s]+','split');
    parsed{row} = str2double(tokens);
    if ~isreal(parsed{row}) || any(~isfinite(parsed{row})) || numel(parsed{row})~=numel(parsed{1})
        error('FL_spatial_gui:kernel','每行应有相同个数的有限实数。用空格或逗号分列，换行或分号分行。');
    end
end
K = vertcat(parsed{:});
if any(mod(size(K),2)==0), error('FL_spatial_gui:kernel','卷积核的行数和列数均需为奇数。'); end
end

function deleteTemp(file)
if isfile(file), delete(file); end
end

function writePNG(Y,path,folder)
tmp = [tempname(folder) '.png'];
cleanFile = onCleanup(@()deleteTemp(tmp));
imwrite(uint8(round(255*Y)),tmp,'png');
[ok,msg] = movefile(tmp,path);
if ~ok, error('FL_spatial_gui:write','无法写入图像：%s',msg); end
end
