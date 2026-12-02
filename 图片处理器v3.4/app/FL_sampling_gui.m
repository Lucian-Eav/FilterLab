function panel = FL_sampling_gui(varargin)
%FL_SAMPLING_GUI Spatial sampling lab. Mount each experiment once.
keys = {'Beads','Scan','Thumbs','Barrier','Stripes','Photo','Phase'};
names = {'照片转拼豆图纸','纸张透视扫描','批量缩图与封面','制作双图变画卡','条纹与混叠','照片抗混叠','多相拆图与重组'};
tips = {'裁取照片、选择横向格数，可逐格改色并打印带色号的图纸。', ...
    '把四个角对准纸边，检查拉正后的文字并导出扫描图。', ...
    '比较细纹的缩小效果，一次导出多张照片的缩略图和封面。', ...
    '交错两幅图像，按实际尺寸打印底图和透明栅栏。', ...
    '改变条纹频率或采样步长，对照波形、采样点与频谱。', ...
    '在原图上框选区域，比较直接抽样和先低通再抽样的结果。', ...
    '选择子图查看取样位置，或切换到重建图核对原始像素。'};
p = inputParser;
p.addParameter('Parent',[]);
p.addParameter('Visible','on');
p.addParameter('Initial','Beads',@(name)any(strcmp(name,keys)));
p.parse(varargin{:});
if ~isdeployed, addpath(fullfile(fileparts(mfilename('fullpath')),'core')); end
t = fl_photo_theme(); font = 'Microsoft YaHei UI';
if isempty(p.Results.Parent)
    panel = uifigure('Name','FilterLab · 空间采样','Position',[80 80 1240 780], ...
        'Color',t.Paper,'AutoResizeChildren','off','Visible','off','Tag','SamplingPanel');
    if isprop(panel,'Theme'), theme(panel,'dark'); end
else
    panel = uipanel(p.Results.Parent,'BorderType','none','BackgroundColor',t.Paper, ...
        'AutoResizeChildren','off','Visible','off','Tag','SamplingPanel');
end
try
    shell = uigridlayout(panel,[3 1],'RowHeight',{46,76,'1x'},'RowSpacing',0, ...
        'Padding',[16 12 16 10],'BackgroundColor',t.Paper);
    heading = uilabel(shell,'Text','空间采样','FontName',font,'FontSize',24, ...
        'FontWeight','bold','FontColor',t.Ink);
    heading.VerticalAlignment = 'top';
    head = uigridlayout(shell,[1 2],'ColumnWidth',{224,'1x'},'ColumnSpacing',12, ...
        'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
    nav = uigridlayout(head,[2 1],'RowHeight',{20,32},'RowSpacing',6, ...
        'Padding',[14 6 14 10],'BackgroundColor',t.Panel);
    uilabel(nav,'Text','选择采样工具','FontName',font,'FontSize',14,'FontWeight','bold','FontColor',t.AccentLight);
    picker = uidropdown(nav,'Items',names,'ItemsData',keys,'Value',p.Results.Initial, ...
        'BackgroundColor',t.Input,'FontColor',t.Ink,'FontName',font,'Tag','SamplingExperiments', ...
        'ValueChangedFcn',@(src,~)show(src.Value));
    caption = uigridlayout(head,[2 1],'RowHeight',{28,25},'RowSpacing',1, ...
        'Padding',[0 8 0 6],'BackgroundColor',t.Paper);
    titleText = uilabel(caption,'FontName',font,'FontSize',19,'FontWeight','bold','FontColor',t.Ink);
    hint = uilabel(caption,'FontName',font,'FontSize',13,'FontColor',t.Muted);
    stage = uigridlayout(shell,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
    pages = gobjects(1,numel(keys)); views = gobjects(size(pages));
    tags = {'SamplingBeadsTab','SamplingScanTab','SamplingThumbsTab','SamplingBarrierTab', ...
        'SamplingStripeTab','SamplingPhotoTab','SamplingPhaseTab'};
    actions = struct('ShowStripes',@()show('Stripes'),'ShowPhoto',@()show('Photo'), ...
        'ShowPhase',@()show('Phase'),'ShowBarrier',@()show('Barrier'),'OpenBarrier',@()show('Barrier'), ...
        'ShowBeads',@()show('Beads'),'ShowScan',@()show('Scan'),'ShowThumbs',@()show('Thumbs'), ...
        'GetDraft',@getDraft,'RestoreDraft',@restoreDraft);
    setappdata(panel,'SamplingActions',actions);
    show(p.Results.Initial);
    panel.SizeChangedFcn = @(~,~)resizeRail();
    panel.Visible = p.Results.Visible;
catch err
    delete(panel); rethrow(err);
end

    function child = show(key)
        i = find(strcmp(keys,key),1);
        if ~isgraphics(pages(i))
            page = uigridlayout(stage,[1 1],'Padding',[0 0 0 0], ...
                'Visible','off','BackgroundColor',t.Paper,'Tag',tags{i});
            page.Layout.Row = 1; page.Layout.Column = 1;
            try
                switch key
                    case 'Beads', child = FL_beads_gui(page);
                    case 'Scan', child = FL_scan_gui(page);
                    case 'Thumbs', child = FL_thumbs_gui(page);
                    case 'Stripes', child = FL_sampling_stripes(page);
                    case 'Photo', child = FL_sampling_photo(page);
                    case 'Phase', child = FL_phase_gui(page);
                    case 'Barrier', child = FL_barrier_gui('Parent',page,'OpenSampling',@()show('Stripes'));
                end
            catch err
                delete(page); rethrow(err);
            end
            pages(i) = page; views(i) = child;
        end
        child = views(i);
        set(pages(isgraphics(pages)),'Visible','off');
        pages(i).Visible = 'on'; picker.Value = key;
        titleText.Text = names{i}; hint.Text = tips{i}; hint.Tooltip = tips{i};
        resizeRail();
    end
    function data = getDraft()
        data = struct('Active',picker.Value,'Pages',struct());
        for i = find(isgraphics(views))
            a = getActions(i); data.Pages.(keys{i}) = a.GetDraft();
        end
    end
    function restoreDraft(data)
        present = fieldnames(data.Pages);
        for k = 1:numel(present)
            id = present{k}; show(id); a = getActions(find(strcmp(keys,id),1));
            a.RestoreDraft(data.Pages.(id));
        end
        show(data.Active);
    end
    function a = getActions(index)
        apiNames = {'BeadActions','ScanActions','ThumbsActions','BarrierActions', ...
            'StripesActions','SamplingPhotoActions','PhaseActions'};
        a = getappdata(views(index),apiNames{index});
    end
    function resizeRail()
        wide = panel.Position(3)>=940;
        rail = 186 + 38*wide;
        head.ColumnWidth = {rail,'1x'};
        bodies = findall(stage,'Tag','SamplingToolBody');
        for j = 1:numel(bodies), bodies(j).ColumnWidth = {rail,'1x'}; end
    end
end
