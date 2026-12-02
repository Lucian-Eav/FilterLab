function child = FL_beads_gui(parent)
%FL_BEADS_GUI Embedded photo-to-bead and cross-stitch pattern maker.
% a = getappdata(child,'BeadActions'); a.Load(path); a.SetROI([x y w h]);
% a.SetGrid(width,maxColors); a.Select(row,col); a.Recolor(row,col,code);
% a.SetDetail(true); a.Undo(); r = a.GetResult(); files = a.Export(folder).
appDir = fileparts(mfilename('fullpath'));
if ~isdeployed, addpath(fullfile(appDir,'core')); end
t = fl_photo_theme();
font = 'Microsoft YaHei UI'; p = fl_bead_palette();
src = []; result = []; selected = [1 1]; edits = zeros(0,3); detail = false;
child = uigridlayout(parent,[1 2],'Padding',[0 0 0 0],'ColumnSpacing',9, ...
    'ColumnWidth',{212,'1x'},'BackgroundColor',t.Paper,'Tag','BeadPanel');
try
    rail = grid(child,15,1,t.Panel); rail.Padding = [12 10 12 10]; rail.RowSpacing = 5;
    rail.RowHeight = {23,32,22,23,28,18,28,23,30,28,23,30,28,36,'1x'};
    rail.Scrollable = 'on';
    heading(rail,'照片与裁剪');
    photoButtons = grid(rail,1,2,t.Panel); photoButtons.ColumnWidth = {'1.2x','1x'};
    control(photoButtons,'打开照片…','BeadOpen',@chooseFile);
    control(photoButtons,'示例照片','BeadDemo',@demo);
    nameLabel = label(rail,'',12,t.Muted,'BeadSourceName');
    label(rail,'裁剪比例',13,t.Ink,'');
    cropItems = {'完整照片','人像 3∶4','方形 1∶1','横向 4∶3','自定范围'};
    cropBox = uidropdown(rail,'Items',cropItems,'FontName',font,'FontColor',t.Ink, ...
        'BackgroundColor',t.Input,'Tag','BeadCropPreset','ValueChangedFcn',@changeCrop);
    label(rail,'左、上、宽、高（原图像素）',12,t.Muted,'');
    cropField = uieditfield(rail,'text','Tag','BeadCropROI','FontName',font, ...
        'FontColor',t.Ink,'BackgroundColor',t.Input,'ValueChangedFcn',@readROI);
    heading(rail,'图纸设置');
    sizeBand = grid(rail,1,2,t.Panel);
    widthBox = spin(sizeBand,[8 160],40,'BeadWidth','图纸宽度，8–160 格',@changeGrid);
    colorBox = spin(sizeBand,[2 24],12,'BeadMaxColors','自动配色数量上限，2–24 色',@changeGrid);
    sizeLabels = grid(rail,1,2,t.Panel);
    label(sizeLabels,'图宽（格）',12,t.Muted,''); label(sizeLabels,'自动色数上限',12,t.Muted,'');
    heading(rail,'查看与编辑');
    viewBox = uidropdown(rail,'Items',{'整幅图纸','局部放大 · 12 格'},'ItemsData',[0 1], ...
        'FontName',font,'FontColor',t.Ink,'BackgroundColor',t.Input,'Tag','BeadDetail', ...
        'ValueChangedFcn',@(s,~)setDetail(logical(s.Value)));
    undoButton = control(rail,'撤销上次换色','BeadUndo',@undoEdit);
    exportButton = control(rail,'导出打印图纸…','BeadExport',@chooseFolder);
    exportButton.BackgroundColor = t.Accent; exportButton.FontColor = t.White;
    hint = label(rail,'更改裁剪或图纸设置会重新配色。',12,t.Muted,'');
    hint.WordWrap = 'on'; hint.VerticalAlignment = 'top';

    main = grid(child,4,1,t.Paper); main.RowHeight = {'1x',28,94,24}; main.RowSpacing = 5;
    compare = grid(main,2,2,t.Panel); compare.Padding = [8 5 8 6];
    compare.RowHeight = {26,'1x'}; compare.ColumnWidth = {'1x','1x'}; compare.ColumnSpacing = 8;
    aTitle = heading(compare,'裁剪原图'); aTitle.Layout.Row = 1; aTitle.Layout.Column = 1;
    bTitle = heading(compare,'拼豆预览'); bTitle.Layout.Row = 1; bTitle.Layout.Column = 2;
    [srcAx,srcImg,srcRing,srcHalo] = canvas(compare,1,'BeadSource');
    [outAx,outImg,outRing,outHalo] = canvas(compare,2,'BeadResult');
    statsBand = grid(main,1,2,t.Panel); statsBand.Padding = [8 1 8 1];
    stats = label(statsBand,'',13,t.Ink,'BeadStats');
    selectedLabel = label(statsBand,'',12,t.AccentLight,'BeadSelected');
    selectedLabel.HorizontalAlignment = 'right';
    paletteBand = grid(main,3,1,t.Panel); paletteBand.Padding = [8 4 8 5]; paletteBand.RowSpacing = 3;
    paletteBand.RowHeight = {21,'1x','1x'};
    label(paletteBand,'点击原图或预览选格，再点下方色号换色',12,t.Muted,'');
    swatches = gobjects(1,24);
    for band = 1:2
        buttons = grid(paletteBand,1,12,t.Panel); buttons.ColumnSpacing = 3;
        for k = 1:12
            code = (band-1)*12+k; rgb = double(p.RGB(code,:))/255;
            b = control(buttons,p.Code{code},['BeadSwatch' p.Code{code}], ...
                @()paintSelection(code));
            b.BackgroundColor = rgb; b.FontName = 'Consolas'; b.FontWeight = 'bold'; b.FontSize = 12;
            if dot(rgb,[.2126 .7152 .0722]) > .55, b.FontColor = [0 0 0]; else, b.FontColor = [1 1 1]; end
            swatches(code) = b;
        end
    end
    message = label(main,'',12,t.Muted,'BeadStatus');
    setappdata(child,'BeadActions',struct('Load',@loadFile,'Demo',@demo, ...
        'SetROI',@setROI,'SetGrid',@setGrid,'Select',@select,'SetDetail',@setDetail, ...
        'Recolor',@recolor,'Undo',@undoEdit,'GetResult',@getResult,'Export',@exportPattern, ...
        'GetDraft',@getDraft,'RestoreDraft',@restoreDraft));
    demo();
catch err
    delete(child); rethrow(err);
end

    function g = grid(host,nr,nc,bg)
        g = uigridlayout(host,[nr nc],'Padding',[0 0 0 0],'RowSpacing',4,'ColumnSpacing',5,'BackgroundColor',bg);
    end
    function l = label(host,text,sz,fg,tag)
        l = uilabel(host,'Text',text,'FontName',font,'FontSize',sz,'FontColor',fg,'Tag',tag);
    end
    function l = heading(host,text)
        l = label(host,text,15,t.AccentLight,''); l.FontWeight = 'bold';
    end
    function b = control(host,text,tag,fn)
        b = uibutton(host,'Text',text,'Tag',tag,'FontName',font,'FontColor',t.Ink, ...
            'BackgroundColor',t.Input,'ButtonPushedFcn',@(~,~)guard(fn));
    end
    function b = spin(host,limits,value,tag,tip,fn)
        b = uispinner(host,'Limits',limits,'Value',value,'Step',1,'RoundFractionalValues','on', ...
            'Tag',tag,'Tooltip',tip,'FontName',font,'FontColor',t.Ink,'BackgroundColor',t.Input, ...
            'ValueChangedFcn',fn);
    end
    function [ax,im,ring,halo] = canvas(host,col,tag)
        mat = grid(host,1,1,t.Canvas); mat.Layout.Row = 2; mat.Layout.Column = col;
        ax = uiaxes(mat,'Color',t.Canvas,'Tag',[tag 'Axes']);
        ax.Toolbar.Visible = 'off'; disableDefaultInteractivity(ax);
        ax.Visible = 'off'; ax.YDir = 'reverse'; ax.DataAspectRatio = [1 1 1];
        ax.PositionConstraint = 'innerposition'; ax.LooseInset = [0 0 0 0];
        im = image('Parent',ax,'CData',zeros(2,2,3,'uint8'),'HitTest','on', ...
            'PickableParts','all','ButtonDownFcn',@locate,'Tag',[tag 'Image']);
        im.Interpolation = 'nearest';
        halo = rectangle('Parent',ax,'Position',[.5 .5 1 1],'EdgeColor',[.12 .05 .19], ...
            'LineWidth',3,'HitTest','off','PickableParts','none');
        ring = rectangle('Parent',ax,'Position',[.5 .5 1 1],'EdgeColor',[1 .9 .59], ...
            'LineWidth',1.2,'HitTest','off','PickableParts','none','Tag',[tag 'Selection']);
    end
    function guard(fn)
        try
            fn();
        catch err
            message.Text = err.message; message.Tooltip = err.message;
            if ~isempty(result)
                widthBox.Value = result.Width; colorBox.Value = result.MaxColors;
                cropField.Value = sprintf('%d  %d  %d  %d',result.ROI);
            end
        end
    end
    function chooseFile()
        [file,folder] = uigetfile({'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff','照片（JPEG / PNG / BMP / TIFF）'},'选择照片');
        if ~isequal(file,0), loadFile(fullfile(folder,file)); end
    end
    function loadFile(path)
        [photo,meta] = fl_photo_load(path);
        [~,file,ext] = fileparts(path); install(photo,[file ext],meta.Source);
    end
    function demo()
        path = fullfile(appDir,'assets','welcome-mountain.jpg');
        photo = fl_photo_load(path); install(photo,'山间薄雾','内置照片 · 山间薄雾');
    end
    function install(photo,name,tip)
        full = [1 1 size(photo,2) size(photo,1)];
        crop = full; preset = cropItems{1};
        if round(widthBox.Value*full(4)/full(3))>320
            crop = centered(full(3:4),3/4); preset = cropItems{2};
        end
        next = fl_bead_pattern(photo,crop,widthBox.Value,colorBox.Value);
        src = photo; cropBox.Value = preset;
        nameLabel.Text = sprintf('%s · %d × %d px',name,full(3),full(4)); nameLabel.Tooltip = tip;
        apply(next); message.Text = '导出包含可打印的逐格编号图、用量清单和成品预览。';
    end
    function crop = centered(dims,ratio)
        w = max(1,min(dims(1),round(dims(2)*ratio)));
        h = max(1,min(dims(2),round(dims(1)/ratio)));
        crop = [1+floor((dims-[w h])/2),w,h];
    end
    function changeCrop(s,event)
        if strcmp(s.Value,cropItems{5})
            focus(cropField); return
        end
        dims = [size(src,2) size(src,1)];
        switch s.Value
            case cropItems{1}, roi = [1 1 dims];
            case cropItems{2}, roi = centered(dims,3/4);
            case cropItems{3}, roi = centered(dims,1);
            otherwise, roi = centered(dims,4/3);
        end
        preset = s.Value;
        try
            setROI(roi); cropBox.Value = preset;
        catch err
            s.Value = event.PreviousValue; message.Text = err.message;
        end
    end
    function readROI(s,~)
        values = str2double(regexp(strtrim(s.Value),'[\s,，;；]+','split'));
        guard(@()setROI(values));
    end
    function setROI(roi)
        if ~isequal(result.ROI,roi)
            next = fl_bead_pattern(src,roi,result.Width,result.MaxColors);
            apply(next); cropBox.Value = cropItems{5};
        end
    end
    function changeGrid(~,~)
        guard(@()setGrid(widthBox.Value,colorBox.Value));
    end
    function setGrid(width,maxColors)
        if width==result.Width && maxColors==result.MaxColors, return; end
        apply(fl_bead_pattern(src,result.ROI,width,maxColors));
    end
    function apply(next)
        result = next; edits = zeros(0,3);
        selected = [ceil(next.Height/2),ceil(next.Width/2)];
        cropField.Value = sprintf('%d  %d  %d  %d',next.ROI);
        widthBox.Value = next.Width; colorBox.Value = next.MaxColors;
        drawImage(); describe();
    end
    function locate(im,event)
        xy = event.IntersectionPoint(1:2);
        if any(~isfinite(xy)), xy = im.Parent.CurrentPoint(1,1:2); end
        select(max(1,min(result.Height,round(xy(2)))),max(1,min(result.Width,round(xy(1)))));
    end
    function checkPosition(row,col)
        validateattributes(row,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',result.Height});
        validateattributes(col,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',result.Width});
    end
    function select(row,col)
        checkPosition(row,col); selected = double([row col]); drawImage();
    end
    function setDetail(enabled)
        validateattributes(enabled,{'logical','numeric'},{'scalar','binary'});
        detail = logical(enabled); viewBox.Value = double(detail); drawImage();
    end
    function recolor(row,col,code)
        checkPosition(row,col);
        if ischar(code) || isstring(code), code = str2double(code); end
        validateattributes(code,{'numeric'},{'scalar','real','finite','integer','>=',1,'<=',24});
        old = double(result.Index(row,col)); selected = double([row col]);
        if old~=code
            edits(end+1,:) = [row col old];
            replace(row,col,old,code);
            message.Text = sprintf('已将第 %d 行、第 %d 列改为 %s %s。',row,col,p.Code{code},p.Name{code});
        end
        drawImage(); describe();
    end
    function paintSelection(code)
        recolor(selected(1),selected(2),code);
    end
    function replace(row,col,old,new)
        result.Index(row,col) = uint8(new);
        result.Counts(old) = result.Counts(old)-1; result.Counts(new) = result.Counts(new)+1;
    end
    function undoEdit()
        if isempty(edits), return; end
        last = edits(end,:); edits(end,:) = []; selected = last(1:2);
        replace(last(1),last(2),double(result.Index(last(1),last(2))),last(3));
        drawImage(); describe(); message.Text = sprintf('已撤销第 %d 行、第 %d 列的换色。',last(1),last(2));
    end
    function r = getResult()
        r = result; r.Selected = selected; r.Detail = detail;
    end
    function d = getDraft()
        % Store the source pixels so a draft remains useful after its input
        % photo is moved or deleted. The result keeps all manual edits.
        d = struct('Version',1,'Source',src,'SourceName',nameLabel.Text, ...
            'CropPreset',cropBox.Value,'Result',result,'Selected',selected,'Detail',detail,'Edits',edits);
    end
    function restoreDraft(d)
        if ~isstruct(d) || ~isfield(d,'Source') || ~isfield(d,'Result')
            error('FL:Draft:Beads','拼豆草稿格式无效。');
        end
        source = d.Source;
        if ~(isfloat(source) && isreal(source) && ndims(source)==3 && size(source,3)==3 && ...
                ~isempty(source) && all(isfinite(source(:))) && min(source(:))>=0 && max(source(:))<=1)
            error('FL:Draft:Beads','拼豆草稿的源照片无效。');
        end
        saved = d.Result;
        next = fl_bead_pattern(source,saved.ROI,saved.Width,saved.MaxColors);
        validateattributes(saved.Index,{'uint8'},{'size',[next.Height next.Width],'>=',1,'<=',24});
        validateattributes(d.Selected,{'numeric'},{'size',[1 2],'integer','positive'});
        validateattributes(d.Edits,{'numeric'},{'2d','ncols',3,'integer','positive'});
        if any(d.Selected>[next.Height next.Width]) || any(d.Edits(:,1)>next.Height) || ...
                any(d.Edits(:,2)>next.Width) || any(d.Edits(:,3)>24) || ~any(strcmp(d.CropPreset,cropItems))
            error('FL:Draft:Beads','拼豆草稿的格子或色号无效。');
        end
        validateattributes(d.Detail,{'logical','numeric'},{'scalar','binary'});
        next.Index = saved.Index;
        next.Counts = accumarray(double(next.Index(:)),1,[24 1]);
        src = source; result = next; selected = double(d.Selected);
        detail = logical(d.Detail); edits = double(d.Edits);
        viewBox.Value = double(detail); cropBox.Value = d.CropPreset;
        cropField.Value = sprintf('%d  %d  %d  %d',result.ROI);
        widthBox.Value = result.Width; colorBox.Value = result.MaxColors;
        nameLabel.Text = char(d.SourceName); nameLabel.Tooltip = nameLabel.Text;
        drawImage(); describe();
        message.Text = '已恢复拼豆草稿，可继续改色或撤销。';
    end
    function describe()
        stats.Text = sprintf('%d 列 × %d 行　·　%d 格　·　%d 色',result.Width,result.Height,numel(result.Index),nnz(result.Counts));
        undoButton.Enable = matlab.lang.OnOffSwitchState(~isempty(edits));
        for id = 1:24
            swatches(id).Tooltip = sprintf('%s %s  %s · 当前 %d 格',p.Code{id},p.Name{id},p.Hex{id},result.Counts(id));
        end
    end
    function drawImage()
        roi = result.ROI; w = result.Width; h = result.Height;
        if detail
            cw = min(w,12); ch = min(h,12);
            x = max(1,min(w-cw+1,selected(2)-floor(cw/2)));
            y = max(1,min(h-ch+1,selected(1)-floor(ch/2)));
        else
            x = 1; y = 1; cw = w; ch = h;
        end
        xlim = [x-.5,x+cw-.5]; ylim = [y-.5,y+ch-.5];
        % Retrieve the matching native source region, including fractional
        % edge cells; define source pixel centres in grid coordinates.
        sx = [floor((x-1)*roi(3)/w)+1,ceil((x+cw-1)*roi(3)/w)];
        sy = [floor((y-1)*roi(4)/h)+1,ceil((y+ch-1)*roi(4)/h)];
        skip = max(1,ceil(max([diff(sx) diff(sy)])/1200));
        xs = sx(1):skip:sx(2); ys = sy(1):skip:sy(2);
        sourcePixels = src(roi(2)+ys-1,roi(1)+xs-1,:);
        coordinatesX = .5+(xs([1 end])-.5)*w/roi(3);
        coordinatesY = .5+(ys([1 end])-.5)*h/roi(4);
        % A singleton image axis occupies one axes unit in MATLAB. Split
        % its source pixel into two equal display samples to retain its true extent.
        if isscalar(xs)
            sourcePixels = sourcePixels(:,[1 1],:);
            coordinatesX = coordinatesX+[-.25 .25]*w/roi(3);
        end
        if isscalar(ys)
            sourcePixels = sourcePixels([1 1],:,:);
            coordinatesY = coordinatesY+[-.25 .25]*h/roi(4);
        end
        srcImg.CData = sourcePixels;
        srcImg.XData = coordinatesX; srcImg.YData = coordinatesY;
        values = double(result.Index(y:y+ch-1,x:x+cw-1));
        % Expand into pixel blocks; single-row/column crops still cover a full cell.
        output = reshape(p.RGB(values(:),:),ch,cw,3);
        scale = 2+6*double(detail);
        blocks = repelem(output,scale,scale,1);
        if detail
            blocks(1:scale:end,:,:) = uint8(.6*double(blocks(1:scale:end,:,:)));
            blocks(:,1:scale:end,:) = uint8(.6*double(blocks(:,1:scale:end,:)));
        end
        outImg.CData = blocks;
        outImg.XData = xlim+[.5 -.5]/scale; outImg.YData = ylim+[.5 -.5]/scale;
        srcAx.XLim = xlim; srcAx.YLim = ylim; outAx.XLim = xlim; outAx.YLim = ylim;
        position = [selected(2)-.5 selected(1)-.5 1 1];
        srcHalo.Position = position; srcRing.Position = position;
        outHalo.Position = position; outRing.Position = position;
        id = result.Index(selected(1),selected(2));
        selectedLabel.Text = sprintf('行 %d · 列 %d　 %s %s',selected(1),selected(2),p.Code{id},p.Name{id});
    end
    function files = exportPattern(folder)
        files = fl_bead_export(result,folder);
        message.Text = ['已导出到 ' files.Folder]; message.Tooltip = message.Text;
    end
    function chooseFolder()
        folder = uigetdir(pwd,'选择导出目录（将创建独立子目录）');
        if ~isequal(folder,0), exportPattern(folder); end
    end
end
