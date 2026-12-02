function panel = FL_dehaze_gui(varargin)
%FL_DEHAZE_GUI Embedded before/after photo view with adjustable dehazing.
base = fileparts(mfilename('fullpath'));
if ~isdeployed, addpath(fullfile(base,'core')); end
p = inputParser;
addParameter(p,'Parent',[]);
addParameter(p,'ControlsParent',[]);
addParameter(p,'Visible','on');
parse(p,varargin{:});
t = fl_photo_theme();
paths = fl_app_paths();
if isempty(p.Results.Parent)
    panel = uifigure('Name','FilterLab · 图片去雾','Position',[80 80 1180 730], ...
        'Color',t.Paper,'Visible','off','Tag','DehazeWorkspace');
    fl_style_dark(panel);
    window = panel;
else
    panel = uipanel(p.Results.Parent,'BorderType','none','BackgroundColor',t.Paper, ...
        'Visible','off','Tag','DehazeWorkspace');
    window = ancestor(panel,'figure');
end
if isempty(p.Results.ControlsParent)
    outer = uigridlayout(panel,[1 2],'ColumnWidth',{220,'1x'},'Padding',[10 10 10 10], ...
        'ColumnSpacing',10,'BackgroundColor',t.Paper);
    sideHost = outer;
    resultHost = outer;
else
    sideHost = p.Results.ControlsParent;
    resultHost = panel;
end

strength = .85;
fullImage = [];
preview = [];
previewModel = [];
sourceName = '';
busy = false;
previewEdge = 720;

sidebar = uigridlayout(sideHost,[8 1],'RowHeight',{23,32,32,22,32,44,'1x',36}, ...
    'Padding',[12 10 12 10],'RowSpacing',7,'BackgroundColor',t.Panel,'Scrollable','on', ...
    'Tag','DehazeControls');
textLabel(sidebar,'实验图像',t.AccentLight,14,'bold');
sample = uidropdown(sidebar,'Items',{'选择内置样图…','山脊 · 合成雾','山脊 · 实拍山雾'}, ...
    'ItemsData',{'choose','demo','mountain'},'FontName','Microsoft YaHei UI', ...
    'FontColor',t.Ink,'BackgroundColor',t.Input,'Tag','DehazeSample', ...
    'ValueChangedFcn',@(~,~)uiCall(@selectSample));
button(sidebar,'打开照片…',@(~,~)uiCall(@chooseImage),'DehazeOpen');
strengthLabel = textLabel(sidebar,'去雾强度',t.AccentLight,14,'bold');
strengthField = uieditfield(sidebar,'numeric','Limits',[0 100],'Value',100*strength, ...
    'ValueDisplayFormat','%.0f %%','Tooltip','0% 保留输入图像，100% 应用完整去雾估计。', ...
    'FontName','Microsoft YaHei UI','BackgroundColor',t.Input,'FontColor',t.Ink, ...
    'Tag','DehazeStrength','ValueChangedFcn',@(~,~)uiCall(@()setStrength(strengthField.Value/100)));
slider = uislider(sidebar,'Limits',[0 100],'Value',100*strength,'MajorTicks',[0 50 100], ...
    'MajorTickLabels',{'0%','50%','100%'},'MinorTicks',[],'FontColor',t.Muted, ...
    'Tag','DehazeSlider','ValueChangedFcn',@(~,~)uiCall(@()setStrength(slider.Value/100)));
strengthLabel.Tooltip = '调整滑块或输入百分比';
saveButton = button(sidebar,'导出全尺寸 PNG…',@(~,~)uiCall(@chooseExport),'DehazeExport');
saveButton.Layout.Row = 8;
saveButton.BackgroundColor = t.Accent;
saveButton.FontColor = t.White;
if ~isempty(p.Results.ControlsParent)
    panel.DeleteFcn = @(~,~)removeSidebar(sidebar);
end

right = uigridlayout(resultHost,[3 1],'RowHeight',{'1x',82,26},'RowSpacing',8, ...
    'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
images = uigridlayout(right,[1 2],'ColumnWidth',{'1x','1x'},'ColumnSpacing',8, ...
    'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
[inputImage,inputAxes,inputCaption] = imageView(images,'去雾前','DehazeInput');
[outputImage,outputAxes,outputCaption] = imageView(images,'去雾后','DehazeOutput');
details = uigridlayout(right,[2 2],'RowHeight',{22,'1x'},'ColumnWidth',{'1x','1x'}, ...
    'Padding',[12 7 12 5],'RowSpacing',2,'ColumnSpacing',12,'BackgroundColor',t.Panel);
textLabel(details,'成像模型',t.AccentLight,13,'bold');
textLabel(details,'当前估计',t.AccentLight,13,'bold');
formula = textLabel(details,'I = J·t + A·(1−t)，t 越小，雾层越浓。',t.Ink,12,'normal');
formula.WordWrap = 'on';
formula.Tooltip = 'I 为输入，J 为恢复图像，t 为透射率，A 为大气光。';
estimate = textLabel(details,'',t.Ink,12,'normal');
estimate.WordWrap = 'on';
estimate.Tag = 'DehazeEstimate';
status = textLabel(right,'',t.Muted,12,'normal');
status.Tag = 'DehazeStatus';
setappdata(panel,'DehazeActions',struct('SetImage',@setImage,'SetStrength',@setStrength, ...
    'Export',@exportFile,'LoadSample',@loadSample,'GetDraft',@getDraft,'RestoreDraft',@restoreDraft));
loadSample('demo');
panel.Visible = p.Results.Visible;

    function [im,ax,caption] = imageView(parent,title,tag)
        card = uigridlayout(parent,[3 1],'RowHeight',{25,'1x',22},'RowSpacing',2, ...
            'Padding',[9 8 9 6],'BackgroundColor',t.Canvas);
        textLabel(card,title,t.Ink,15,'bold');
        ax = uiaxes(card,'Tag',[tag 'Axes'],'Color',t.Canvas,'Visible','off');
        ax.Interactions = [];
        im = image(ax,'CData',zeros(2,2,3,'single'),'Tag',[tag 'Image']);
        ax.Toolbar.Visible = 'off';
        ax.Visible = 'off';
        ax.YDir = 'reverse';
        ax.DataAspectRatio = [1 1 1];
        caption = textLabel(card,'',t.Muted,12,'normal');
        caption.Tag = [tag 'Caption'];
    end
    function h = button(parent,title,callback,tag)
        h = uibutton(parent,'Text',title,'ButtonPushedFcn',callback,'Tag',tag, ...
            'FontName','Microsoft YaHei UI','FontColor',t.Ink,'BackgroundColor',t.Button);
    end
    function selectSample()
        id = sample.Value;
        sample.Value = 'choose';
        if ~strcmp(id,'choose'), loadSample(id); end
    end
    function loadSample(id)
        id = validatestring(id,{'demo','mountain'});
        X = fl_photo_load(fullfile(paths.Assets,'welcome-mountain.jpg'));
        if strcmp(id,'demo')
            % The distant top is hazier than the nearby bottom of the frame.
            [x,y] = meshgrid(single(linspace(0,1,size(X,2))),single(linspace(0,1,size(X,1))));
            trans = .37 + .23*y + .07*x;
            X = X.*trans + reshape(single([.91 .94 .98]),1,1,3).*(1-trans);
            name = '山脊 · 合成雾';
        else
            name = '山脊 · 实拍山雾';
        end
        accept(X,name);
    end
    function chooseImage()
        [file,folder] = uigetfile({'*.jpg;*.jpeg;*.png;*.tif;*.tiff;*.bmp','照片（JPEG、PNG、TIFF 或 BMP）'},'选择去雾照片');
        if isequal(file,0), return; end
        X = fl_photo_load(fullfile(folder,file));
        accept(X,file);
    end
    function setImage(X)
        accept(X,'传入图像');
    end
    function accept(X,name)
        X = fl_dehaze(X,0);
        if max(size(X,1),size(X,2)) <= previewEdge
            small = X;
        elseif ismatrix(X)
            small = fl_photo_resize(repmat(X,1,1,3),previewEdge);
            small = small(:,:,1);
        else
            small = fl_photo_resize(X,previewEdge);
        end
        [result,info,previewModel] = fl_dehaze_preview(small,strength,[]);
        fullImage = X;
        preview = small;
        sourceName = name;
        show(inputImage,inputAxes,small);
        inputCaption.Text = sprintf('%s · %d × %d',name,size(X,2),size(X,1));
        inputCaption.Tooltip = inputCaption.Text;
        refresh(result,info);
    end
    function setStrength(value)
        [result,info,previewModel] = fl_dehaze_preview(preview,value,previewModel);
        strength = double(value);
        strengthField.Value = 100*strength;
        slider.Value = 100*strength;
        refresh(result,info);
    end
    function d=getDraft()
        d=struct('Schema','FilterLab.Dehaze.1','Image',fullImage,'SourceName',sourceName,'Strength',strength);
    end
    function restoreDraft(d)
        assert(strcmp(d.Schema,'FilterLab.Dehaze.1'),'去雾草稿版本不兼容。');
        accept(d.Image,d.SourceName); setStrength(d.Strength);
    end
    function refresh(result,info)
        show(outputImage,outputAxes,result);
        outputCaption.Text = sprintf('去雾强度 %.0f%% · %d × %d 预览',100*strength,size(result,2),size(result,1));
        if info.Applied
            estimate.Text = sprintf('大气光 %s    平均透射率 %.2f', ...
                strtrim(sprintf('%.2f ',info.Airlight)),info.MeanTransmission);
        elseif strcmp(info.Reason,'lowSignal')
            estimate.Text = '亮度或对比度较低，保留原图。';
        else
            estimate.Text = '强度为 0%，显示原图。';
        end
        status.Text = sprintf('导出时使用 %d × %d 原图计算。',size(fullImage,2),size(fullImage,1));
        setappdata(panel,'DehazeState',struct('SourceName',sourceName,'SourceSize',size(fullImage), ...
            'PreviewSize',size(preview),'Strength',strength,'Info',info));
    end
    function chooseExport()
        [file,folder] = uiputfile({'*.png','PNG 图像'},'导出去雾结果','图片去雾.png');
        if ~isequal(file,0), exportFile(fullfile(folder,file)); end
    end
    function path = exportFile(path)
        path = char(path);
        [folder,~,ext] = fileparts(path);
        if ~strcmpi(ext,'.png'), error('FL:Dehaze:Format','请选择 PNG 文件名。'); end
        if isempty(folder), folder = pwd; path = fullfile(folder,path); end
        if ~isfolder(folder), error('FL:Dehaze:Folder','导出目录不存在。'); end
        if isfile(path), error('FL:Dehaze:Exists','文件已存在，请选择新的文件名。'); end
        if busy, error('FL:Dehaze:Busy','正在导出，请等待完成。'); end
        busy = true;
        saveButton.Enable = 'off';
        unwind = onCleanup(@finishExport); %#ok<NASGU>
        status.Text = '正在原图上计算并写入 PNG…'; drawnow nocallbacks;
        out = fl_dehaze(fullImage,strength);
        temp = [tempname(folder) '.png'];
        cleanup = onCleanup(@()removeTemp(temp)); %#ok<NASGU>
        imwrite(uint8(round(255*out)),temp,'png');
        [ok,msg] = movefile(temp,path);
        if ~ok, error('FL:Dehaze:Write','写入 PNG 失败：%s',msg); end
        status.Text = sprintf('已导出 %d × %d PNG · %s',size(out,2),size(out,1),path);
    end
    function finishExport()
        busy = false;
        if isvalid(saveButton), saveButton.Enable = 'on'; end
    end
    function uiCall(f)
        try
            f();
        catch ex
            status.Text = ex.message;
            if strcmp(window.Visible,'on'), uialert(window,ex.message,'图片去雾'); end
        end
    end
end

function h = textLabel(parent,text,color,fontSize,weight)
h = uilabel(parent,'Text',text,'FontColor',color,'FontSize',fontSize, ...
    'FontName','Microsoft YaHei UI','FontWeight',weight);
end

function show(img,ax,X)
if ismatrix(X), X = repmat(X,1,1,3); end
[h,w,~] = size(X);
img.CData = X;
img.XData = [1 w]; img.YData = [1 h];
ax.XLim = [0.5 w+0.5]; ax.YLim = [0.5 h+0.5];
end

function removeTemp(file)
if isfile(file), delete(file); end
end

function removeSidebar(sidebar)
if isvalid(sidebar), delete(sidebar); end
end
