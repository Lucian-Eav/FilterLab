function fig=FL_extensions_gui(varargin)
%FL_EXTENSIONS_GUI Standalone or embedded engineering experiment workspace.
root=fileparts(mfilename('fullpath')); if ~isdeployed, addpath(fullfile(root,'core')); end
theme=fl_photo_theme();
p=inputParser; p.addParameter('Parent',[]); p.addParameter('Visible','on');
p.addParameter('ControlsParent',[]); p.addParameter('Initial',1);
p.addParameter('ModuleChangedFcn',[]);
p.addParameter('OutputDir',''); p.parse(varargin{:});
visible=validatestring(p.Results.Visible,{'on','off'});
embedded=~isempty(p.Results.Parent);
if embedded
    fig=uipanel(p.Results.Parent,'BorderType','none','Tag','ExtensionsWorkspace','BackgroundColor',theme.Paper);
    host=ancestor(fig,'figure');
else
    fig=uifigure('Name','FilterLab · 信号与系统扩展应用','Position',[80 60 1320 840], ...
        'Visible','off','Tag','ExtensionsFigure','Color',theme.Paper);
    host=fig; fig.CloseRequestFcn=@(~,~)closeWindow();
end
fl_style_dark(fig);
keys={'MountainImage','MoireImage','DocumentImage','NaishuImage'};
optsKeys={'MoireOpts','DocumentOpts','MotionOpts','AllpassOpts'};
images=cell(1,4); results=cell(1,4); busy=false; report=''; output=char(p.Results.OutputDir);
sourceLabels=cell(1,4);
names={'摩尔纹与抗混叠','文档去横线去阴影','动态追焦与去模糊','全通相位置乱加密','四项实验指标与报告'};
viewNames={{'四倍抽样与 RGB 边缘','频谱定位与定向陷波'},{'横线滤波与对照','光照归一化与剖面'}, ...
    {'多方向运动模糊','方向增强与振铃'},{'全通系统响应','加密、解密与敏感度'}};
% Field, label, initial value, limits. Zero selects automatic line detection.
defs={{'Order','抗混叠阶数',6,[1 10]}; ...
    {'LinePeriod','行距 / px（0 自动）',0,[0 256];'Cutoff','背景截止频率 / Nyquist',.03,[.02 .04]}; ...
    {'Angle','去模糊方向 / °',30,[-180 180]}; ...
    {'Seed','密钥随机种子',3,[0 2^32-1];'NumPairs','每轴共轭极点对',14,[1 24]}};
panes=fl_extended_panes(fig,p.Results.ControlsParent,names,'Extensions',@setModule);
pages=panes.Pages; status=panes.Status; currentId=p.Results.Initial;
selectors=gobjects(1,4); drawings=gobjects(1,4); previewAxes=gobjects(1,4);
notes=gobjects(1,4); sources=gobjects(1,4); params=cell(1,4);
axesByModule=cell(1,4); renderedView=zeros(1,4); imageRole=[]; metrics=[];
btnAll=[]; btnFolder=[]; btnReport=[]; locked=cell(1,4); lastBusy=false;
status.Text='可直接运行内置样例，或打开自己的图像。';
actions=struct('RunAll',@runAll,'RunModule',@runModule,'SetImage',@setImage, ...
    'SetModule',@setModule,'DisplayModule',@displayModule,'SetView',@setView, ...
    'SetOutputDir',@setOutput,'OpenReport',@openReport, ...
    'GetDraft',@getDraft,'RestoreDraft',@restoreDraft);
displayModule(currentId);
setappdata(fig,'ExtensionsActions',actions);
if embedded, setappdata(host,'ExtensionsActions',actions); end
if ~embedded, fig.Visible=visible; end

    function selected()
        id=current(); panes.Select(id);
        if id==5
            if isempty(metrics)
                rail=uigridlayout(panes.Side(5),[5 1],'RowHeight',{24,34,34,34,'1x'}, ...
                    'Padding',[0 7 0 0],'BackgroundColor',theme.Panel);
                section(rail,'报告导出');
                btnFolder=button(rail,'选择导出目录…',@chooseOutput,false);
                btnAll=button(rail,'运行四项实验并导出',@runAll,true); btnAll.Tag='ExtensionsRunAll';
                btnReport=button(rail,'打开已导出报告',@openReport,false);
                overview=uigridlayout(pages(5),[4 1],'BackgroundColor',theme.Panel, ...
                    'RowHeight',{24,150,24,'1x'},'Padding',[12 10 12 10]);
                section(overview,'实验评价维度');
                guide=fl_ext_catalog(1:4);
                overviewTable=uitable(overview,'Data',table2cell(guide),'ColumnName',{'模块','核心对比维度','关键定量评价指标','课程核心知识点'}, ...
                    'ColumnWidth',{50,'auto','auto','auto'},'Tag','ExtensionsOverview');
                section(overview,'当前实测指标');
                metrics=uitable(overview,'ColumnName',{'模块','实测指标','数值','单位'},'ColumnWidth',{55,230,120,100},'Tag','ExtensionsMetrics');
                for tab=[overviewTable metrics]
                    tab.BackgroundColor=[theme.Panel;theme.Input]; tab.ForegroundColor=theme.Ink; tab.RowName={};
                end
                updateMetrics();
            end
        else
            mount(id); showModule(id);
        end
        refresh();
    end
    function mount(idx)
        if isgraphics(drawings(idx)), return; end
        def=defs{idx};
        heights={21,30,29,30,30,22}; heights=[heights,repmat({46},1,size(def,1)),{22,30,36,'1x'}];
        controls=uigridlayout(panes.Side(idx),[numel(heights) 1],'BackgroundColor',theme.Panel, ...
            'RowHeight',heights,'Scrollable','on','Padding',[0 6 2 2],'RowSpacing',5);
        section(controls,'实验图像');
        if idx==1
            imageRole=uidropdown(controls,'Items',{'正演输入 · 山脉','逆向输入 · 拍屏'},'ItemsData',[1 2], ...
                'FontColor',theme.Ink,'BackgroundColor',theme.Input,'ValueChangedFcn',@(~,~)changeRole());
        else
            controls.RowHeight{2}=0;
        end
        sources(idx)=uilabel(controls,'Text','','FontColor',theme.Muted,'WordWrap','on');
        sources(idx).Layout.Row=3;
        h=button(controls,'打开图像…',@chooseImage,false); h.Layout.Row=4;
        h=button(controls,'载入内置基准图',@()setImage(keys{sourceRole(idx)},'synthetic'),false); h.Layout.Row=5;
        h=section(controls,'实验参数'); h.Layout.Row=6;
        fields=gobjects(1,size(def,1));
        for j=1:size(def,1)
            fieldBox=uigridlayout(controls,[2 1],'BackgroundColor',theme.Panel,'RowHeight',{18,25},'Padding',[0 0 0 0],'RowSpacing',1);
            fieldBox.Layout.Row=j+6;
            uilabel(fieldBox,'Text',def{j,2},'FontColor',theme.Ink);
            fields(j)=uieditfield(fieldBox,'numeric','Value',def{j,3},'Limits',def{j,4}, ...
                'FontColor',theme.Ink,'BackgroundColor',theme.Input, ...
                'Tag',['Extensions' def{j,1}],'ValueChangedFcn',@(~,~)invalidate(idx));
            if ismember(def{j,1},{'Order','NumPairs','Seed'}), fields(j).RoundFractionalValues='on'; end
        end
        params{idx}=fields;
        tail=6+size(def,1);
        h=section(controls,'结果视图'); h.Layout.Row=tail+1;
        selectors(idx)=uidropdown(controls,'Items',viewNames{idx},'ItemsData',1:2, ...
            'FontColor',theme.Ink,'BackgroundColor',theme.Input,'ValueChangedFcn',@(~,~)showModule(idx));
        selectors(idx).Layout.Row=tail+2;
        runButton=button(controls,'运行当前实验',@()runModule(idx),true);
        runButton.Tag='ExtensionsRunModule'; runButton.Layout.Row=tail+3;
        view=uigridlayout(pages(idx),[2 1],'BackgroundColor',theme.Paper, ...
            'RowHeight',{'1x',112},'Padding',[0 0 0 0],'RowSpacing',8);
        drawings(idx)=uigridlayout(view,[1 1],'BackgroundColor',theme.Canvas,'Padding',[6 6 6 6]);
        card=uigridlayout(view,[2 1],'RowHeight',{21,'1x'},'Padding',[12 7 12 8], ...
            'RowSpacing',3,'BackgroundColor',theme.Panel);
        section(card,'实验结论与指标');
        notes(idx)=uitextarea(card,'Editable','off','FontColor',theme.Ink,'BackgroundColor',theme.Panel, ...
            'Value',{'运行当前实验后可查看定量指标。'});
        locked{idx}=findall(controls,'-property','Enable');
        if busy, set(locked{idx},'Enable','off'); end
        updateSources();
    end
    function h=section(parent,text)
        h=uilabel(parent,'Text',text,'FontWeight','bold','FontSize',13,'FontColor',theme.AccentLight);
    end
    function h=button(parent,text,callback,primary)
        h=uibutton(parent,'Text',text,'FontColor',theme.Ink,'BackgroundColor',theme.Button, ...
            'ButtonPushedFcn',@(~,~)safe(callback));
        if primary, h.BackgroundColor=theme.Accent; h.FontColor=theme.White; end
    end

    function out=runAll(folder)
        if nargin<1, folder=output; end
        out=execute(1:4,true,folder);
    end
    function out=runModule(id)
        if nargin<1, id=current(); end
        checkModule(id); out=execute(id,false,'');
    end
    function out=execute(ids,export,folder)
        checkIdle(); busy=true;
        guard=onCleanup(@finish); %#ok<NASGU>
        status.Text='正在计算实验…'; refresh(); drawnow;
        args={'Modules',ids,'Export',export,'OutputDir',folder};
        for n=1:4
            opts=struct; spec=defs{n}; handles=params{n};
            for a=1:size(spec,1)
                key=spec{a,1}; value=spec{a,3};
                if ~isempty(handles), value=handles(a).Value; end
                if strcmp(key,'LinePeriod') && value==0, continue; end
                opts.(key)=value;
            end
            args=[args,{keys{n},images{n},optsKeys{n},opts}]; %#ok<AGROW>
        end
        out=FL_extensions(args{:});
        results(ids)=out.Results(ids);
        renderedView(ids)=0;
        if ismember(current(),ids), showModule(current()); end
        updateMetrics();
        if export
            report=fullfile(out.OutputDir,'report.html');
            status.Text=['已导出 · ' out.OutputDir];
        else
            status.Text=['已完成 · ' names{ids}];
        end
    end
    function finish()
        if isvalid(fig), busy=false; refresh(); end
    end
    function showModule(id)
        area=drawings(id); m=results{id};
        if ~isgraphics(area), return; end
        if isempty(m)
            if ~isempty(axesByModule{id})
                delete(axesByModule{id}); axesByModule{id}=[];
            end
            if ~isgraphics(previewAxes(id)), showInput(id); end
            notes(id).Value={'运行当前实验后可查看定量指标。'};
            return;
        end
        if isgraphics(previewAxes(id)), delete(previewAxes(id)); end
        v=selectors(id).Value; if renderedView(id)==v, return; end
        view=m.Views(v); count=numel(view.Panels);
        cols=min(3,ceil(sqrt(count))); rows=ceil(count/cols);
        area.RowHeight=repmat({'1x'},1,rows); area.ColumnWidth=repmat({'1x'},1,cols);
        handles=axesByModule{id};
        if isempty(handles), handles=gobjects(1,0); end
        if numel(handles)>count, delete(handles(count+1:end)); handles=handles(1:count); end
        for q=1:count
            if q>numel(handles), handles(q)=uiaxes(area); end
            ax=handles(q); ax.Layout.Row=ceil(q/cols); ax.Layout.Column=1+mod(q-1,cols);
            if ~isempty(ax.Legend), delete(ax.Legend); end
            cla(ax,'reset');
            fl_ext_draw_panel(ax,view.Panels{q});
            fl_extended_axes(ax);
        end
        axesByModule{id}=handles; renderedView(id)=v;
        t=m.Metrics; lines=cell(height(t)+2,1); lines(1:2)={char(m.Conclusion);''};
        for q=1:height(t), lines{q+2}=sprintf('%s  %.6g %s',t.Metric{q},t.Value(q),t.Unit{q}); end
        notes(id).Value=lines;
    end
    function printRole=sourceRole(id)
        role=1;
        if ~isempty(imageRole) && isgraphics(imageRole), role=imageRole.Value; end
        roles=[role 3 1 4]; printRole=roles(id);
    end
    function showInput(id)
        if ~isgraphics(drawings(id)) || ~isempty(results{id}), return; end
        kinds={'mountain','screen_moire','notebook','naishu'}; role=sourceRole(id);
        X=fl_ext_samples(kinds{role},images{role});
        area=drawings(id); area.RowHeight={'1x'}; area.ColumnWidth={'1x'};
        if ~isgraphics(previewAxes(id)), previewAxes(id)=uiaxes(area); end
        fl_ext_draw_panel(previewAxes(id),struct('Kind','image','Data',X,'Title','当前实验输入'));
        fl_extended_axes(previewAxes(id));
    end
    function changeRole()
        updateSources(); showInput(1);
    end
    function updateMetrics()
        if isempty(metrics), return; end
        rows=cell(0,4);
        for n=1:4
            if ~isempty(results{n})
                t=results{n}.Metrics;
                rows=[rows;num2cell(repmat(n,height(t),1)),table2cell(t)]; %#ok<AGROW>
            end
        end
        metrics.Data=rows;
    end
    function invalidate(ids)
        checkIdle(); report=''; results(ids)=repmat({[]},1,numel(ids));
        renderedView(ids)=0;
        for n=ids, showModule(n); end
        updateMetrics(); status.Text='输入或参数已更改，运行模块可更新指标。'; refresh();
    end
    function setImage(key,value)
        checkIdle();
        n=find(strcmpi(key,keys),1);
        if isempty(n), error('FL_extensions_gui:image','请选择 MountainImage、MoireImage、DocumentImage 或 NaishuImage。'); end
        kinds={'mountain','screen_moire','notebook','naishu'};
        [pixels,metadata]=fl_ext_samples(kinds{n},value);
        sourceLabels{n}='';
        if ischar(value)||isstring(value)
            if metadata.Synthetic
                value='synthetic';
            else
                sourceLabels{n}=metadata.Source; value=pixels;
            end
        end
        images{n}=value; affected={[1 3],1,2,4};
        for j=affected{n}
            if isgraphics(previewAxes(j)), delete(previewAxes(j)); end
        end
        updateSources(); invalidate(affected{n});
    end
    function updateSources()
        for n=find(isgraphics(sources))
            role=sourceRole(n); value=images{role};
            if ~isempty(sourceLabels{role}), label=sourceLabels{role};
            elseif isempty(value), label='自动发现照片或使用内置基准';
            elseif (ischar(value)||isstring(value)) && strcmpi(value,'synthetic'), label='内置合成基准图';
            elseif ischar(value)||isstring(value), label=char(value);
            else, label=sprintf('数值输入 · %d × %d',size(value,2),size(value,1)); end
            sources(n).Text=label; sources(n).Tooltip=label;
        end
    end
    function chooseImage()
        id=current(); checkModule(id);
        [name,path]=uigetfile({'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff;*.mat','照片或 MAT 图像'},'选择实验输入图');
        if ~isequal(name,0), setImage(keys{sourceRole(id)},fullfile(path,name)); end
    end
    function chooseOutput()
        path=uigetdir(pwd,'选择空的报告导出目录');
        if ~isequal(path,0), setOutput(path); end
    end
    function setOutput(path)
        checkIdle(); output=char(path); status.Text=['下次导出 · ' output]; refresh();
    end
    function d=getDraft()
        checkIdle();
        d=struct('Schema','FilterLab.ExtendedTools.1','SelectedModule',current(), ...
            'Images',{images},'SourceLabels',{sourceLabels},'Results',{results},'Options',{readAllOptions()}, ...
            'OutputDir',output,'Report',report,'ImageRole',readRole());
        d.Views=ones(1,4);
        for n=find(isgraphics(selectors)), d.Views(n)=selectors(n).Value; end
    end
    function restoreDraft(d)
        checkIdle();
        assert(strcmp(d.Schema,'FilterLab.ExtendedTools.1'),'扩展实验草稿版本不兼容。');
        images=d.Images; sourceLabels=d.SourceLabels; results=d.Results;
        output=d.OutputDir; report=d.Report; renderedView(:)=0;
        delete(previewAxes(isgraphics(previewAxes)));
        for n=1:4
            if isempty(d.Options{n}) && ~isgraphics(drawings(n)), continue; end
            mount(n); spec=defs{n};
            for q=1:size(spec,1)
                val=spec{q,3};
                if ~isempty(d.Options{n}), val=d.Options{n}.(spec{q,1}); end
                params{n}(q).Value=val;
            end
            selectors(n).Value=d.Views(n);
        end
        if isgraphics(imageRole), imageRole.Value=d.ImageRole; end
        updateSources(); updateMetrics(); displayModule(d.SelectedModule);
    end
    function out=readAllOptions()
        out=cell(1,4);
        for n=1:4
            if ~isempty(params{n})
                spec=defs{n}; out{n}=struct();
                for q=1:size(spec,1), out{n}.(spec{q,1})=params{n}(q).Value; end
            end
        end
    end
    function role=readRole()
        if isempty(imageRole) || ~isgraphics(imageRole), role=1; else, role=imageRole.Value; end
    end
    function openReport()
        if isfile(report), web(report,'-browser'); end
    end
    function id=current()
        id=currentId;
    end
    function setModule(id)
        if ~isempty(p.Results.ModuleChangedFcn), p.Results.ModuleChangedFcn(id);
        else, displayModule(id); end
    end
    function displayModule(id)
        validateattributes(id,{'numeric'},{'scalar','integer','>=',1,'<=',5});
        currentId=id; selected();
    end
    function setView(id,v)
        checkModule(id); validateattributes(v,{'numeric'},{'scalar','integer','>=',1,'<=',2});
        mount(id); selectors(id).Value=v; showModule(id);
    end
    function refresh()
        if ~isempty(btnAll)
            set([btnAll btnFolder],'Enable',onoff(~busy));
            btnReport.Enable=onoff(~busy && ~isempty(report) && isfile(report));
        end
        if busy~=lastBusy
            for n=find(isgraphics(drawings)), set(locked{n},'Enable',onoff(~busy)); end
            lastBusy=busy;
        end
        st=struct('Busy',busy,'SelectedModule',current(),'Results',{results},'Images',{images},'OutputDir',output,'Report',report);
        setappdata(fig,'ExtensionsState',st);
        if embedded, setappdata(host,'ExtensionsState',st); end
    end
    function safe(fn)
        try, fn(); catch ex
            status.Text=ex.message;
            if strcmp(host.Visible,'on'), uialert(host,ex.message,'扩展应用实验'); end
        end
    end
    function checkIdle()
        if busy, error('FL_extensions_gui:busy','实验正在运行。'); end
    end
    function closeWindow()
        if ~busy, delete(fig); end
    end
end
function checkModule(id)
validateattributes(id,{'numeric'},{'scalar','integer','>=',1,'<=',4});
end
function s=onoff(tf)
if tf, s='on'; else, s='off'; end
end
