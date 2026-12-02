function panel = FL_extended_gui(varargin)
%FL_EXTENDED_GUI A single workspace for restoration, photography and watermark tools.
root = fileparts(mfilename('fullpath'));
if ~isdeployed, addpath(fullfile(root,'core')); end
p = inputParser;
addParameter(p,'Parent',[]); addParameter(p,'Visible','on'); addParameter(p,'Initial','moire');
parse(p,varargin{:});
t = fl_photo_theme();
if isempty(p.Results.Parent)
    panel = uifigure('Name','扩展图像处理功能','Tag','ExtendedWorkspace', ...
        'Color',t.Paper,'Position',[80 70 1240 780],'Visible','off');
    panel.CloseRequestFcn = @(~,~)closeWindow();
else
    panel = uipanel(p.Results.Parent,'BorderType','none','BackgroundColor',t.Paper, ...
        'Tag','ExtendedWorkspace','Visible','off');
end
fl_style_dark(panel);
groups = {'图像修复与增强','多帧与光学摄影','水印与图像加密','实验记录'};
ids = {'moire','document','motion','allpass','burst','sharpness','watermark','optics','dehaze','summary'};
names = {'摩尔纹与抗混叠','文档去横线与阴影','动态追焦与去模糊','全通相位置乱加密', ...
    '连拍对齐与堆栈','连拍清晰度排序','频域隐形水印','光学星芒与散景','图像去雾','四项实验指标与报告'};
groupOf = [1 1 1 3 2 2 3 2 1 4];
familyOf = [1 1 1 1 2 2 2 2 3 1];
moduleOf = [1 2 3 4 1 2 3 4 1 5];
active = 0; previous = 1;
views = gobjects(1,3); railSlots = gobjects(1,3); resultSlots = gobjects(1,3);
frame = uigridlayout(panel,[2 1],'RowHeight',{46,'1x'},'RowSpacing',10, ...
    'Padding',[16 12 16 10],'BackgroundColor',t.Paper);
header = uigridlayout(frame,[1 2],'ColumnWidth',{'1x',155}, ...
    'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
uilabel(header,'Text','扩展图像处理功能','FontName','Microsoft YaHei UI', ...
    'FontWeight','bold','FontSize',24,'FontColor',t.Ink);
reportButton = uibutton(header,'Text','实验指标与报告  ›','Tag','ExtendedSummary', ...
    'BackgroundColor',t.Button,'FontColor',t.Ink,'ButtonPushedFcn',@(~,~)toggleSummary());
body = uigridlayout(frame,[1 2],'ColumnWidth',{244,'1x'}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',12,'BackgroundColor',t.Paper);
rail = uigridlayout(body,[5 1],'RowHeight',{20,32,20,32,'1x'},'RowSpacing',7, ...
    'Padding',[12 12 12 10],'BackgroundColor',t.Panel);
section(rail,'处理类别'); category = choice(rail,groups,1:numel(groups),'ExtendedCategory');
section(rail,'处理工具'); method = choice(rail,names,ids,'ExtendedMethod');
category.ValueChangedFcn = @(s,~)select(ids{find(groupOf==s.Value,1)});
method.ValueChangedFcn = @(s,~)select(s.Value);
controlStack = uigridlayout(rail,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Panel);
resultStack = uigridlayout(body,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
for k = 1:3
    railSlots(k) = slot(controlStack,t.Panel);
    resultSlots(k) = slot(resultStack,t.Paper);
end
actions = struct('Select',@select,'OpenExtensions',@()openFamily(1), ...
    'OpenFreqTools',@()openFamily(2),'OpenDehaze',@()openFamily(3), ...
    'GetDraft',@getDraft,'RestoreDraft',@restoreDraft);
setappdata(panel,'ExtendedActions',actions);
select(p.Results.Initial);
panel.Visible = validatestring(p.Results.Visible,{'on','off'});

    function select(id)
        id = validatestring(id,ids);
        idx = find(strcmp(ids,id),1);
        family = familyOf(idx);
        if idx ~= numel(ids), previous = idx; end
        if ~isgraphics(views(family))
            args = {'Parent',resultSlots(family),'ControlsParent',railSlots(family)};
            switch family
                case 1
                    legacyIds = ids([1:4 10]);
                    views(1) = FL_extensions_gui(args{:},'Initial',moduleOf(idx), ...
                        'ModuleChangedFcn',@(n)select(legacyIds{n}));
                case 2
                    legacyIds = ids(5:8);
                    views(2) = FL_freqtools_gui(args{:},'Initial',moduleOf(idx), ...
                        'ModuleChangedFcn',@(n)select(legacyIds{n}));
                case 3
                    views(3) = FL_dehaze_gui(args{:});
            end
        end
        if family == 1
            a = getappdata(views(1),'ExtensionsActions'); a.DisplayModule(moduleOf(idx));
        elseif family == 2
            a = getappdata(views(2),'FreqToolsActions'); a.DisplayModule(moduleOf(idx));
        end
        set(railSlots,'Visible','off'); set(resultSlots,'Visible','off');
        railSlots(family).Visible = 'on'; resultSlots(family).Visible = 'on';
        category.Value = groupOf(idx);
        mask = groupOf == category.Value;
        method.ItemsData = {}; method.Items = names(mask); method.ItemsData = ids(mask); method.Value = id;
        active = idx;
        if idx == numel(ids), reportButton.Text = '‹  返回处理工具';
        else, reportButton.Text = '实验指标与报告  ›'; end
        setappdata(panel,'ExtendedState',struct('Selected',id,'Category',groups{groupOf(idx)}));
    end
    function view = openFamily(family)
        if active==0 || familyOf(active)~=family || (family==1 && active==numel(ids))
            select(ids{find(familyOf==family,1)});
        end
        view = views(family);
    end
    function toggleSummary()
        if active==numel(ids), select(ids{previous}); else, select('summary'); end
    end
    function d = getDraft()
        families = cell(1,3);
        actionKeys = {'ExtensionsActions','FreqToolsActions','DehazeActions'};
        for j=find(isgraphics(views))
            api=getappdata(views(j),actionKeys{j});
            families{j}=api.GetDraft();
        end
        d=struct('Schema','FilterLab.Extended.1','Selected',ids{active}, ...
            'Previous',ids{previous},'Families',{families});
    end
    function restoreDraft(d)
        assert(strcmp(d.Schema,'FilterLab.Extended.1'),'扩展工具草稿版本不兼容。');
        actionKeys = {'ExtensionsActions','FreqToolsActions','DehazeActions'};
        for j=find(~cellfun(@isempty,d.Families))
            child=openFamily(j);
            api=getappdata(child,actionKeys{j});
            api.RestoreDraft(d.Families{j});
        end
        select(d.Previous); select(d.Selected);
    end
    function closeWindow()
        stateKeys = {'ExtensionsState','FreqToolsState','DehazeState'};
        for j=1:numel(views)
            if isgraphics(views(j))
                state = getappdata(views(j),stateKeys{j});
                if isstruct(state) && isfield(state,'Busy') && state.Busy, return; end
            end
        end
        delete(panel);
    end
    function section(parent,text)
        uilabel(parent,'Text',text,'FontName','Microsoft YaHei UI', ...
            'FontWeight','bold','FontSize',13,'FontColor',t.AccentLight);
    end
    function d = choice(parent,items,data,tag)
        d = uidropdown(parent,'Items',items,'ItemsData',data,'Tag',tag, ...
            'FontName','Microsoft YaHei UI','BackgroundColor',t.Input,'FontColor',t.Ink);
    end
    function g = slot(parent,color)
        g = uigridlayout(parent,[1 1],'Padding',[0 0 0 0],'Visible','off','BackgroundColor',color);
        g.Layout.Row = 1; g.Layout.Column = 1;
    end
end
