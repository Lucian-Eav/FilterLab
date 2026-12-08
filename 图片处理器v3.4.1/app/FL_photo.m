function fig = FL_photo(varargin)
%FL_PHOTO  自然照片工作区，MATLAB R2020b+，无需附加工具箱。
% FL_photo; FL_photo('File','photo.jpg'); FL_photo('Visible','off');
% 使用原图/处理后/分割对比；100% 模式可拖动、滚轮或方向按钮平移。
% 预览最长边 1200；100% 和导出从原尺寸重新处理，参数不叠加到旧结果。
% 自动化接口：getappdata(fig,'PhotoActions')；状态：getappdata(fig,'PhotoState')。
startupClock=tic;
if ~isdeployed
    core=fullfile(fileparts(mfilename('fullpath')),'core');
    if ~strcmp(which('fl_photo_spec'),fullfile(core,'fl_photo_spec.m')), addpath(core); end
end
opt=struct('Visible','on','File','','ChatBridge','','SubjectBridge','');
if mod(nargin,2), error('FL_photo:args','请使用名称和值成对的选项。'); end
for k=1:2:nargin
    key=char(varargin{k});
    if ~isfield(opt,key), error('FL_photo:option','未知选项：%s',key); end
    opt.(key)=varargin{k+1};
end
theme=fl_photo_theme();
C=struct('bg',theme.Paper,'panel',theme.Panel,'text',theme.Ink, ...
    'muted',theme.Muted,'input',theme.Input);
ST=struct('Original',[],'Working',[],'Preview',[],'PreviewResult',[],'FullResult',[], ...
    'Result',[],'Spec',fl_photo_spec(),'Source','','Meta',struct(),'OutputMeta',struct(), ...
    'ViewMode','split','Zoom','fit','Split',.5,'Center',[1 1],'FullValid',false,'Busy',false, ...
    'Geometry',{{}},'CropActive',false,'CropRect',[],'CropRatio',0, ...
    'HistoryLabels',{{}},'HistoryIndex',0,'CanUndo',false,'CanRedo',false, ...
    'PreviewStages',struct(),'FullStages',struct(),'Info',struct(), ...
    'Creative',fl_creative_spec(),'Tool','none','ShowMask',false,'Spectrum',[]);
controls=struct(); dragStart=[]; dragCenter=[]; history={}; historyIndex=0;
cropDrag=struct(); cropReturn=struct(); strokePoints=[]; strokeActive=false; spatialPanel=[];
spectrumBase=[]; % Unmarked spectrum thumbnail depends only on the working geometry.
fig=uifigure('Name','FilterLab 4.2 · 图像工作室','Position',[90 70 1320 860], ...
    'Color',C.bg,'Visible','off','Tag','PhotoFigure');
fig.AutoResizeChildren='off';
fl_style_dark(fig);
lessonFigure=[];
fig.CloseRequestFcn=@(~,~)closeApp();
fig.DeleteFcn=@(~,~)closeChildren();
shell=uigridlayout(fig,[2 1],'RowHeight',{'1x',38},'RowSpacing',0,'Padding',[0 0 0 0],'BackgroundColor',C.bg);
workspaceTabs=uitabgroup(shell,'Tag','FilterLabWorkspaces');
homePage=uitab(workspaceTabs,'Title','首页','Tag','StudioHome','BackgroundColor',C.bg);
photoPage=uitab(workspaceTabs,'Title','照片与创意编辑','Tag','PhotoWorkspace','BackgroundColor',C.bg);
spatialPage=uitab(workspaceTabs,'Title','空间域滤波实验室','Tag','SpatialPage','BackgroundColor',C.bg);
extendedPage=uitab(workspaceTabs,'Title','扩展图像处理功能','Tag','ExtendedPage','BackgroundColor',C.bg);
extendedPanel=[];
samplingPage=uitab(workspaceTabs,'Title','空间采样','Tag','SamplingPage','BackgroundColor',C.bg);
fl_style_dark(workspaceTabs);
samplingPanel=[];
footer=uigridlayout(shell,[1 3],'ColumnWidth',{'1x',104,116},'Padding',[12 3 12 3],'BackgroundColor',theme.Panel);
draftNotice=uilabel(footer,'Text','','FontColor',C.muted,'Tag','DraftNotice');
saveButton=uibutton(footer,'Text','临时保存','Tag','SaveStudioDraft','BackgroundColor',theme.Button,'FontColor',C.text, ...
    'Tooltip','保存已打开的工作区和照片，快捷键 Ctrl+S','ButtonPushedFcn',@(~,~)uiRun(@saveFromButton));
uibutton(footer,'Text','打开草稿…','Tag','OpenStudioDraft','BackgroundColor',theme.Button,'FontColor',C.text, ...
    'ButtonPushedFcn',@(~,~)uiRun(@browseDrafts));
workspaceTabs.SelectionChangedFcn=@(~,~)workspaceChanged();
layout=uigridlayout(photoPage,[3 1],'RowHeight',{66,'1x',42},'Padding',[16 12 16 10], ...
    'RowSpacing',10,'BackgroundColor',C.bg);
% The landing only needs its real open callback and the workspace tabs.
openBtn=[]; resetBtn=[]; sourceLabel=[]; savePresetBtn=[]; loadPresetBtn=[]; exportBtn=[]; spatialBtn=[];
% Variables shared by the on-demand editor and its sibling callbacks.
editorReady=false; landing=[];
autoGoal=[]; autoStrength=[]; autoApply=[]; autoNumber=[];
autoFull=[]; autoSmall=[]; ST.AutoPending=[];
lookUI=[]; advice=[]; lookPreset=1; queue={}; queueIndex=0;
measuredAdvice=[]; subjectJob=[]; subjectTimer=[]; subjectKey=''; followsAdvice=false;
subjectCache=containers.Map('KeyType','char','ValueType','any');
ST.QueueIndex=0; ST.QueueCount=0; ST.LookAdvice=[];
undoBtn=[]; redoBtn=[]; cropQuickBtn=[]; historyLabel=[]; restoreBtn=[];
lessonViewButton=[]; splitLabel=[];
viewDrop=[]; zoomDrop=[]; splitSlider=[]; splitText=[]; ax=[]; img=[]; divider=[];
cropShades=[]; cropFrame=[]; cropHandles=[]; maskOverlay=[]; focusGuide=[];
brushTrail=[]; brushRing=[]; welcome=[]; leftBtn=[]; rightBtn=[]; upBtn=[]; downBtn=[];
viewHint=[]; sizeLabel=[]; toolDrop=[]; toolStack=[]; toolPages=struct(); activePage='';
chatPane=[]; chatUI=[]; chatButton=[];
chrome=struct(); layoutClass='';
callbacks=struct('Change',@(key,value)uiRun(@()creativeChange(key,value)), ...
    'Tool',@(tool)uiRun(@()setTool(tool)),'Mask',@(op)uiRun(@()maskOperation(op)), ...
    'ViewPhoto',@()uiRun(@()setView('result')),'ModeChanged',@()updateBrushUI(), ...
    'FrequencyClear',@()uiRun(@clearFrequency),'SpectrumLesson',@()uiRun(@openLesson),'Palette',C);
creativeUI=struct('Controls',struct(),'Buttons',gobjects(0),'Tabs',gobjects(0));
loadedTools={}; cropRatios=[0 -1 1 4/3 3/2 16/9 3/4 2/3 9/16];
noiseLabel=gobjects(0); ratioDrop=gobjects(0); cropFields=gobjects(0); cropSizeLabel=gobjects(0);
cropBtn=gobjects(0); rotateLeftBtn=gobjects(0); rotateRightBtn=gobjects(0);
flipHBtn=gobjects(0); flipVBtn=gobjects(0); applyCropBtn=gobjects(0); cancelCropBtn=gobjects(0);
perf=struct('ShellSeconds',NaN,'EditorReady',false,'EditorBuildSeconds',NaN, ...
    'LastOpenSeconds',NaN,'LastDecodeSeconds',NaN,'LastPreviewSeconds',NaN);
homeLayout=uigridlayout(homePage,[2 1],'RowHeight',{'1x',1},'Padding',[0 0 0 0], ...
    'RowSpacing',0,'BackgroundColor',C.bg);
[landing,openBtn]=FL_landing(homeLayout,@()uiRun(@openDialog), ...
    @()uiRun(@enterEditor),@(task)uiRun(@()openHomeTask(task)));
status=label(layout,'准备就绪 · 打开 JPEG、PNG、TIFF 或 BMP',C.muted,12,'PhotoStatus');
fig.SizeChangedFcn=@(~,~)refreshViewport();
status.Layout.Row=3;
fig.WindowKeyPressFcn=@(~,e)uiRun(@()keyPress(e));
actions=struct('Open',@openSingle,'SetSpec',@setSpec,'SetView',@setView,'SetZoom',@setZoom, ...
    'SetSplit',@setSplit,'Pan',@panPixels,'Reset',@reset,'Export',@exportTo, ...
    'SavePreset',@savePreset,'LoadPreset',@loadPreset,'Undo',@undo,'Redo',@redo, ...
    'Rotate',@rotatePhoto,'Flip',@flipPhoto,'Crop',@cropPhoto,'RestoreGeometry',@restoreGeometry, ...
    'BeginCrop',@beginCrop,'SetCropRect',@setCropRect,'SetCropRatio',@setCropRatio, ...
    'ApplyCrop',@applyCrop,'CancelCrop',@cancelCrop,'OpenSpatial',@openSpatial,'OpenAssignment',@openAssignment, ...
    'OpenExtended',@openExtended,'OpenExtensions',@openExtensions,'OpenFreqTools',@openFreqTools, ...
    'OpenDehaze',@openDehaze,'OpenBarrier',@openBarrier,'OpenSampling',@openSampling, ...
    'SetCreative',@setCreative,'SetTool',@setTool,'MaskOperation',@maskOperation, ...
    'PaintMask',@paintMask,'PaintFrequency',@paintFrequency,'SetFocus',@setFocus,'EnterEditor',@enterEditor,'OpenSpectrumLesson',@openLesson);
actions.OpenHomeTask=@openHomeTask; actions.SaveDraft=@saveDraft; actions.LoadDraft=@loadDraft;
actions.PreviewAuto=@previewAuto; actions.ApplyAuto=@applyAuto;
actions.OpenLooks=@openLooks; actions.PreviewLook=@previewLook; actions.RecommendLook=@recommendLook;
actions.OpenQueue=@openQueue; actions.MoveQueue=@moveQueue; actions.PastePixels=@pastePixels;
actions.CopyPixels=@currentOutput; actions.PasteClipboard=@pasteClipboard; actions.CopyClipboard=@copyClipboard;
actions.JPEGPreview=@jpegPreview; actions.OpenJPEG=@openJPEG;
actions.ListDrafts=@()fl_draft_store('list');
setappdata(fig,'StudioRestore',@restoreSession);
setappdata(fig,'PhotoActions',actions); publish(); updateEnabled();
directFileOpen=~isempty(opt.File);
if ~directFileOpen, fig.Visible=opt.Visible; end
perf.ShellSeconds=toc(startupClock); setappdata(fig,'PhotoPerformance',perf);
if ~isempty(opt.File)
    % Assemble the populated window before its first visible paint.
    try
        openSingle(char(opt.File));
        directFileOpen=false;
        fig.Visible=opt.Visible;
    catch ex
        delete(fig); rethrow(ex);
    end
end

    function child=openLesson()
        if ~isempty(lessonFigure) && isgraphics(lessonFigure,'figure') && isequal(getappdata(lessonFigure,'FilterLabPreview'),ST.Preview)
            figure(lessonFigure); child=lessonFigure; return;
        end
        % Open a read-only snapshot of the current composition, or use stripes.
        child=FL_spectrum_lesson(ST.Preview);
        closeLesson(); lessonFigure=child;
        setappdata(child,'FilterLabPreview',ST.Preview);
    end
    function closeLesson()
        if ~isempty(lessonFigure) && isgraphics(lessonFigure,'figure'), delete(lessonFigure); end
        lessonFigure=[];
    end
    function closeChildren()
        stopSubject();
        if ~isempty(chatUI), chatUI.Close(); end
        closeLesson();
    end
    function enterEditor()
        workspaceTabs.SelectedTab=photoPage;
        if editorReady, return; end
        beginBusy('正在创建照片编辑器…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        ensureEditor(); status.Text='编辑器已就绪 · 打开照片开始编辑';
    end
    function ensureEditor()
        if editorReady, return; end
        buildClock=tic; body=[]; header=[];
        try
            body=uigridlayout(layout,[1 2],'ColumnWidth',{'1x',326},'ColumnSpacing',12, ...
                'Padding',[0 0 0 0],'BackgroundColor',C.bg,'Visible','off','Tag','PhotoEditorBody');
            body.Layout.Row=2; body.Layout.Column=1;
            view=uigridlayout(body,[4 1],'RowHeight',{35,'1x',24,32},'Padding',[0 0 0 0], ...
                'RowSpacing',5,'BackgroundColor',C.bg);
            editBar=uigridlayout(view,[1 5],'ColumnWidth',{68,68,64,'1x',102}, ...
                'Padding',[0 0 0 0],'ColumnSpacing',5,'BackgroundColor',C.bg);
            editBar.Layout.Row=4;
            undoBtn=button(editBar,'↶ 撤销','PhotoUndo',@(~,~)uiRun(@undo)); undoBtn.Tooltip='Ctrl+Z';
            redoBtn=button(editBar,'↷ 重做','PhotoRedo',@(~,~)uiRun(@redo)); redoBtn.Tooltip='Ctrl+Y / Ctrl+Shift+Z';
            cropQuickBtn=button(editBar,'裁剪…','PhotoCropQuick',@(~,~)uiRun(@beginCrop));
            historyLabel=label(editBar,'打开照片开始编辑',C.muted,11,'PhotoHistory');
            restoreBtn=button(editBar,'恢复完整构图','PhotoRestoreGeometry',@(~,~)uiRun(@restoreGeometry));
            viewBar=uigridlayout(view,[1 5],'ColumnWidth',{132,106,57,'1x',52}, ...
                'Padding',[0 0 0 0],'ColumnSpacing',8,'BackgroundColor',C.bg);
            viewBar.Layout.Row=1;
            viewDrop=uidropdown(viewBar,'Items',{'分割对比','照片效果','原始照片','去噪残差','细节增量','亮度频谱'}, ...
                'ItemsData',{'split','result','original','removed','enhanced','spectrum'}, ...
                'Value','split','Tag','PhotoView','ValueChangedFcn',@(s,~)uiRun(@()setView(s.Value)), ...
                'BackgroundColor',C.input,'FontColor',C.text);
            zoomDrop=uidropdown(viewBar,'Items',{'适应窗口','100% 细节'},'ItemsData',{'fit','100'}, ...
                'Value','fit','Tag','PhotoZoom','ValueChangedFcn',@(s,~)uiRun(@()setZoom(s.Value)), ...
                'BackgroundColor',C.input,'FontColor',C.text);
            splitLabel=label(viewBar,'分界 / %',C.muted,11,'PhotoSplitLabel');
            splitSlider=uislider(viewBar,'Limits',[0 1],'Value',.5,'MajorTicks',[],'MinorTicks',[],'FontColor',theme.White, ...
                'Tag','PhotoSplit','ValueChangedFcn',@(s,~)setSplit(s.Value));
            splitText=fl_slider_pair(viewBar,splitSlider,'PhotoSplitValue',.01,'%.0f',100, ...
                'BackgroundColor',C.input,'FontColor',C.text);
            lessonViewButton=button(viewBar,'交互教程：从照片到频谱','PhotoViewSpectrumLesson',@(~,~)uiRun(@openLesson));
            lessonViewButton.Layout.Row=1; lessonViewButton.Layout.Column=[3 5]; lessonViewButton.Visible='off';
            viewBar.RowHeight={'1x'};
            canvas=uipanel(view,'BackgroundColor',theme.Canvas,'BorderType','none','Tag','PhotoCanvas');
            canvas.Layout.Row=2;
            canvasGrid=uigridlayout(canvas,[1 1],'Padding',[6 6 6 6],'BackgroundColor',theme.Canvas);
            ax=uiaxes(canvasGrid,'Tag','PhotoAxes','Color',theme.Canvas,'XTick',[],'YTick',[], ...
                'Box','off','XColor',theme.Canvas,'YColor',theme.Canvas);
            ax.Toolbar.Visible='off'; ax.Interactions=[]; ax.YDir='reverse';
            ax.DataAspectRatio=[1 1 1]; ax.PlotBoxAspectRatioMode='auto';
            ax.PositionConstraint='innerposition'; ax.LooseInset=[0 0 0 0];
            img=image(ax,'CData',zeros(2,2,3,'single'),'Tag','PhotoImage','Visible','off');
            img.ButtonDownFcn=@(~,~)startDrag();
            hold(ax,'on'); divider=line(ax,[1 1],[1 2],'Color',theme.White,'LineWidth',1,'Visible','off','HitTest','off');
            cropShades=gobjects(1,4);
            for k=1:4
                cropShades(k)=patch(ax,'XData',nan(1,4),'YData',nan(1,4),'FaceColor','k', ...
                    'FaceAlpha',.5,'EdgeColor','none','HitTest','off','Visible','off');
            end
            cropFrame=rectangle(ax,'Position',[1 1 1 1],'EdgeColor',theme.AccentLight,'LineWidth',1.5, ...
                'Visible','off','HitTest','off','Tag','PhotoCropFrame');
            cropHandles=plot(ax,nan(1,4),nan(1,4),'s','MarkerSize',8,'MarkerFaceColor',theme.AccentLight, ...
                'MarkerEdgeColor','w','LineStyle','none','Visible','off','HitTest','off');
            set([divider cropShades cropFrame cropHandles],'PickableParts','none');
            maskOverlay=image(ax,'CData',zeros(2,2,3,'single'),'AlphaData',0,'Visible','off','HitTest','off','PickableParts','none','Tag','PhotoMaskOverlay');
            focusGuide=plot(ax,nan,nan,'-','Color',theme.AccentLight,'LineWidth',1.5,'HitTest','off','PickableParts','none','Tag','PhotoFocusGuide');
            brushTrail=plot(ax,nan,nan,'-','Color',theme.AccentLight,'LineWidth',2,'HitTest','off','PickableParts','none','Tag','PhotoBrushTrail');
            brushRing=plot(ax,nan,nan,'-','Color',theme.AccentLight,'LineWidth',1,'HitTest','off','PickableParts','none','Tag','PhotoBrushRing');
            welcome=text(ax,1,1,{'打开一张照片','去噪 · 锐化 · 色彩 · 构图'},'Color',theme.White, ...
                'HorizontalAlignment','center','FontSize',17,'Tag','PhotoWelcome','HitTest','off');
            ax.XLim=[0 2]; ax.YLim=[0 2];
            nav=uigridlayout(view,[1 6],'ColumnWidth',{28,28,28,28,'1x',95}, ...
                'Padding',[0 0 0 0],'ColumnSpacing',4,'BackgroundColor',C.bg);
            nav.Layout.Row=3;
            leftBtn=button(nav,'←','PhotoPanLeft',@(~,~)panPixels(-160,0));
            rightBtn=button(nav,'→','PhotoPanRight',@(~,~)panPixels(160,0));
            upBtn=button(nav,'↑','PhotoPanUp',@(~,~)panPixels(0,-160));
            downBtn=button(nav,'↓','PhotoPanDown',@(~,~)panPixels(0,160));
            viewHint=label(nav,'左：原图    右：处理后',C.muted,11,'PhotoViewHint');
            sizeLabel=label(nav,'',C.muted,11,'PhotoSize'); sizeLabel.HorizontalAlignment='right';
            side=uigridlayout(body,[4 1],'RowHeight',{22,34,'1x',22},'Padding',[12 10 12 8], ...
                'RowSpacing',6,'BackgroundColor',C.panel,'Tag','PhotoInspector');
            side.Layout.Column=2; side.Layout.Row=1;
            inspectorTitle=label(side,'编辑工具',C.text,16,'PhotoInspectorTitle'); inspectorTitle.FontWeight='bold';
            items={'自动调节','照片风格  /  识别与推荐','基础调整  /  色彩校正','基础调整  /  去噪','基础调整  /  锐化与细节', ...
                '构图与局部  /  裁剪与旋转','构图与局部  /  局部蒙版', ...
                '创意滤镜  /  频域画笔','创意滤镜  /  微缩景观','创意滤镜  /  运动轨迹','创意滤镜  /  照片滤波器'};
            tags={'PhotoTabAuto','PhotoTabLooks','PhotoTabColor','PhotoTabDenoise','PhotoTabSharpen','PhotoTabEdit','PhotoTabMask', ...
                'PhotoTabFrequency','PhotoTabTilt','PhotoTabMotion','PhotoTabClassic'};
            toolBar=uigridlayout(side,[1 2],'ColumnWidth',{'1x',72},'Padding',[0 0 0 0],'ColumnSpacing',4,'BackgroundColor',C.panel);
            toolDrop=uidropdown(toolBar,'Items',items,'ItemsData',tags,'Value','PhotoTabAuto','Tag','PhotoToolSelect', ...
                'FontName','Microsoft YaHei UI','FontSize',13,'BackgroundColor',C.input,'FontColor',C.text, ...
                'ValueChangedFcn',@(s,~)uiRun(@()chooseInspector(s.Value)));
            chatButton=button(toolBar,'看图助手','PhotoEditorChat',@(~,~)uiRun(@openChat));
            toolStack=uigridlayout(side,[1 1],'Padding',[0 0 0 0],'BackgroundColor',C.panel,'Tag','PhotoToolPanels');
            selectToolTab('PhotoTabAuto');
            footer=label(side,'sRGB 工作空间   ·   原片保留',C.muted,11,'PhotoProfile');
            footer.Tooltip='P3 / Adobe RGB 请先转换为 sRGB。导出尺寸跟随裁剪与旋转结果。';
            fig.WindowButtonMotionFcn=@(~,~)dragPhoto(); fig.WindowButtonUpFcn=@(~,~)uiRun(@finishStroke);
            fig.WindowScrollWheelFcn=@(~,e)panPixels(0,60*e.VerticalScrollCount);
            header=uigridlayout(layout,[1 3],'ColumnWidth',{'1x',54,112},'RowSpacing',4, ...
                'Padding',[0 0 0 0],'ColumnSpacing',14,'BackgroundColor',C.bg,'Visible','off','Tag','PhotoEditorHeader');
            header.Layout.Row=1; header.Layout.Column=1;
            fileGroup=uigridlayout(header,[1 2],'ColumnWidth',{96,'1x'},'Padding',[0 0 0 0], ...
                'ColumnSpacing',12,'BackgroundColor',C.bg,'Tag','PhotoFileGroup');
            editorOpen=button(fileGroup,'打开照片…','PhotoOpen',@(~,~)uiRun(@openDialog));
            sourceLabel=label(fileGroup,'未打开照片',C.text,16,'PhotoSource'); sourceLabel.FontWeight='bold';
            menu=uicontextmenu(fig);
            aux=button(header,'···','PhotoSecondaryCommands',@(src,~)openEditorMenu(src,menu));
            aux.Tooltip='更多编辑操作'; aux.ContextMenu=menu;
            spatialBtn=uimenu(menu,'Text','发送到空间域滤波实验室','Tag','PhotoSpatial','MenuSelectedFcn',@(~,~)uiRun(@sendToSpatial));
            savePresetBtn=uimenu(menu,'Text','保存参数…','Tag','PhotoPresetSave','Separator','on','MenuSelectedFcn',@(~,~)uiRun(@savePresetDialog));
            loadPresetBtn=uimenu(menu,'Text','载入参数…','Tag','PhotoPresetLoad','MenuSelectedFcn',@(~,~)uiRun(@loadPresetDialog));
            resetBtn=uimenu(menu,'Text','重置全部','Tag','PhotoReset','Separator','on','MenuSelectedFcn',@(~,~)uiRun(@reset));
            exportBtn=button(header,'导出照片…','PhotoExport',@(~,~)uiRun(@exportDialog));
            exportBtn.BackgroundColor=theme.Accent; exportBtn.FontColor=theme.White; exportBtn.FontWeight='bold';
            chrome=struct('Head',header,'Body',body,'View',view,'Side',side,'ViewBar',viewBar, ...
                'EditBar',editBar,'Nav',nav,'FileGroup',fileGroup,'Aux',aux,'Footer',footer);
            viewDrop.Tooltip='切换照片、对比视图、细节检查或原始亮度频谱';
            leftBtn.Tooltip='100% 查看时向左平移'; rightBtn.Tooltip='100% 查看时向右平移';
            upBtn.Tooltip='100% 查看时向上平移'; downBtn.Tooltip='100% 查看时向下平移';
        catch ex
            if ~isempty(header)&&isgraphics(header), delete(header); end
            if ~isempty(body)&&isgraphics(body), delete(body); end
            loadedTools={}; controls=struct(); toolPages=struct(); activePage=''; chrome=struct(); layoutClass='';
            creativeUI=struct('Controls',struct(),'Buttons',gobjects(0),'Tabs',gobjects(0));
            rethrow(ex);
        end
        editorReady=true;
        openBtn=editorOpen;
        layout.RowHeight={44,'1x',22}; layout.RowSpacing=8;
        header.Visible='on'; body.Visible='on'; sizeEditor();
        perf.EditorReady=true; perf.EditorBuildSeconds=toc(buildClock);
        setappdata(fig,'PhotoPerformance',perf);
    end

    function h=label(parent,txt,color,sz,tag)
        h=uilabel(parent,'Text',txt,'FontColor',color,'FontSize',sz,'Tag',tag,'FontName','Microsoft YaHei UI');
    end
    function openEditorMenu(src,menu)
        pos=getpixelposition(src,true); open(menu,round(pos(1)),round(pos(2)));
    end
    function h=button(parent,txt,tag,cb)
        h=uibutton(parent,'Text',txt,'Tag',tag,'ButtonPushedFcn',cb, ...
            'BackgroundColor',theme.Button,'FontColor',C.text,'FontSize',12,'FontName','Microsoft YaHei UI');
    end
    function g=controlGrid(parent,n)
        g=uigridlayout(parent,[n 1],'RowHeight',repmat({25},1,n), ...
            'Padding',[2 4 5 2],'RowSpacing',4,'BackgroundColor',C.panel,'Scrollable','on');
    end
    function addFlag(g,key,txt,row)
        h=uicheckbox(g,'Text',txt,'Value',ST.Spec.(key),'FontColor',C.text,'FontSize',12, ...
            'Tag',['Photo_' key],'ValueChangedFcn',@(s,~)uiRun(@()change(key,s.Value)));
        h.Layout.Row=row; controls.(key)=h;
    end
    function addSlider(g,key,txt,lo,hi,row,fmt)
        lineGrid=uigridlayout(g,[1 2],'ColumnWidth',{'1x',64},'Padding',[0 0 0 0],'BackgroundColor',C.panel);
        lineGrid.Layout.Row=row;
        label(lineGrid,txt,C.text,12,['PhotoLabel_' key]);
        h=uislider(g,'Limits',[lo hi],'Value',ST.Spec.(key),'MajorTicks',[],'FontColor',theme.White, ...
            'MinorTicks',[],'Tag',['Photo_' key],'ValueChangedFcn',@(s,~)uiRun(@()change(key,s.Value)));
        decimals=sscanf(fmt(find(fmt=='.',1)+1:end),'%d',1);
        val=fl_slider_pair(lineGrid,h,['PhotoValue_' key],10^(-decimals),fmt,1, ...
            'BackgroundColor',C.input,'FontColor',C.text);
        h.Layout.Row=row+1; controls.(key)=h; controls.([key 'Number'])=val;
    end
    function built=buildToolTab(tag)
        built=~any(strcmp(loadedTools,tag));
        if ~built, return; end
        page=toolPages.(tag);
        switch char(tag)
            case 'PhotoTabAuto'
                g=controlGrid(page,8);
                autoGoal=uidropdown(g,'Items',{'自然调光','提亮暗部','淡化纸面阴影','减轻屏摄条纹','频域柔化细纹','频域细节增强'}, ...
                    'ItemsData',{'natural','shadows','paper','stripes','freqsoft','freqdetail'},'Tag','PhotoAutoGoal', ...
                    'BackgroundColor',C.input,'FontColor',C.text, ...
                    'ValueChangedFcn',@(~,~)uiRun(@previewAutoControls));
                label(g,'效果强度 (%)',C.text,12,'PhotoAutoStrengthLabel');
                autoStrength=uislider(g,'Limits',[0 100],'Value',100,'Tag','PhotoAutoStrength', ...
                    'MajorTicks',[],'MinorTicks',[],'FontColor',C.text, ...
                    'ValueChangedFcn',@(~,~)uiRun(@previewAutoControls));
                autoNumber=fl_slider_pair(g,autoStrength,'PhotoAutoNumber',1,'%.0f',1, ...
                    'BackgroundColor',C.input,'FontColor',C.text);
                autoApply=button(g,'应用到照片','PhotoAutoApply',@(~,~)uiRun(@applyAuto));
                button(g,'照片风格与智能推荐…','PhotoBrowseLooks',@(~,~)uiRun(@openLooks));
                button(g,'粘贴系统剪贴板图片','PhotoPasteImage',@(~,~)uiRun(@pasteClipboard));
            case 'PhotoTabLooks'
                cb=struct('Back',@()uiRun(@()moveQueue(-1)),'Next',@()uiRun(@()moveQueue(1)), ...
                    'Add',@()uiRun(@()openPhotoDialog(true)),'Recommend',@()uiRun(@recommendLook), ...
                    'Adjust',@()uiRun(@adjustLook),'Pick',@(k)uiRun(@()pickLook(k)),'Apply',@()uiRun(@applyAuto), ...
                    'Copy',@()uiRun(@copyClipboard),'Paste',@()uiRun(@pasteClipboard), ...
                    'Chat',@openChat);
                lookUI=FL_look_panel(page,theme,cb);
            case 'PhotoTabColor'
                cg=controlGrid(page,21); addFlag(cg,'ColorEnable','启用色彩校正',1);
                addFlag(cg,'AutoWB','自动白平衡（谨慎使用）',2);
                addSlider(cg,'Temperature','冷暖',-100,100,3,'%+.0f');
                addSlider(cg,'Tint','色调 · 绿 / 洋红',-100,100,5,'%+.0f');
                addSlider(cg,'Exposure','曝光 / EV',-3,3,7,'%+.2f');
                addSlider(cg,'Contrast','对比度',-1,1,9,'%+.2f');
                addSlider(cg,'Highlights','高光',-1,1,11,'%+.2f');
                addSlider(cg,'Shadows','阴影',-1,1,13,'%+.2f');
                addSlider(cg,'Vibrance','自然饱和度',-1,1,15,'%+.2f');
                addSlider(cg,'Saturation','饱和度',-1,1,17,'%+.2f');
                wbNote=label(cg,'自动白平衡找不到中性色时保持原色。',C.muted,11,'PhotoWBNote');
                wbNote.Layout.Row=[19 20]; wbNote.WordWrap='on';
            case 'PhotoTabDenoise'
                dg=controlGrid(page,15); addFlag(dg,'DenoiseEnable','启用保边去噪',1);
                addFlag(dg,'AutoNoise','自动估噪并联动锐化阈值',2);
                addSlider(dg,'LumaDenoise','亮度去噪（手动）',0,1,3,'%.2f');
                addSlider(dg,'ColorDenoise','色彩去噪（手动）',0,1,5,'%.2f');
                addSlider(dg,'Detail','细节保留',0,1,7,'%.2f');
                noiseLabel=label(dg,'打开照片后显示噪声估计',C.text,11,'PhotoNoiseEstimate');
                noiseLabel.Layout.Row=[9 11]; noiseLabel.WordWrap='on';
                note=label(dg,{'自动模式以原尺寸计算，可能稍慢。','估计来自低纹理区域，密集纹理可能误判。','去噪残差中若有清晰纹理，请改用手动。'},C.muted,11,'PhotoDenoiseNote');
                note.Layout.Row=[12 15]; note.WordWrap='on';
            case 'PhotoTabSharpen'
                sg=controlGrid(page,22); addFlag(sg,'SharpenEnable','启用亮度锐化与细节',1);
                addSlider(sg,'SharpenAmount','锐化强度',0,2,2,'%.2f');
                addSlider(sg,'SharpenRadius','半径 / 原图像素',.3,5,4,'%.2f');
                addSlider(sg,'SharpenThreshold','噪声阈值下限',0,.1,6,'%.3f');
                addSlider(sg,'FineDetail','细小纹理',-1,1,8,'%+.2f');
                addSlider(sg,'Clarity','结构清晰度',-1,1,10,'%+.2f');
                addSlider(sg,'LocalContrast','局部对比度',-1,1,12,'%+.2f');
                addSlider(sg,'HaloSuppression','光晕抑制',0,1,14,'%.2f');
                note=label(sg,{'负值柔化，正值增强；先从小幅度调整。','光晕抑制越高，边缘过冲越少。','细节增量：中灰为零变化，亮为增加，暗为减少。','请以 100% 视图判断最终细节。'},C.muted,11,'PhotoSharpenNote');
                note.Layout.Row=[16 22]; note.WordWrap='on';
            case 'PhotoTabEdit'
                eg=controlGrid(page,20);
                rotGrid=uigridlayout(eg,[1 2],'Padding',[0 0 0 0],'BackgroundColor',C.panel); rotGrid.Layout.Row=1;
                rotateLeftBtn=button(rotGrid,'左转 90°','PhotoRotateLeft',@(~,~)uiRun(@()rotatePhoto(1)));
                rotateRightBtn=button(rotGrid,'右转 90°','PhotoRotateRight',@(~,~)uiRun(@()rotatePhoto(-1)));
                flipGrid=uigridlayout(eg,[1 2],'Padding',[0 0 0 0],'BackgroundColor',C.panel); flipGrid.Layout.Row=3;
                flipHBtn=button(flipGrid,'水平翻转','PhotoFlipH',@(~,~)uiRun(@()flipPhoto('horizontal')));
                flipVBtn=button(flipGrid,'垂直翻转','PhotoFlipV',@(~,~)uiRun(@()flipPhoto('vertical')));
                h=label(eg,'裁剪比例',C.text,12,'PhotoCropRatioLabel'); h.Layout.Row=5;
                ratioDrop=uidropdown(eg,'Items',{'自由','当前比例','1 : 1','4 : 3','3 : 2','16 : 9','3 : 4','2 : 3','9 : 16'}, ...
                    'ItemsData',cropRatios,'Value',ST.CropRatio,'Tag','PhotoCropRatio', ...
                    'BackgroundColor',C.input,'FontColor',C.text,'ValueChangedFcn',@(s,~)uiRun(@()setCropRatio(s.Value)));
                ratioDrop.Layout.Row=6;
                cropBtn=button(eg,'开始裁剪','PhotoCropBegin',@(~,~)uiRun(@beginCrop)); cropBtn.Layout.Row=8;
                fieldsGrid=uigridlayout(eg,[2 4],'ColumnWidth',{24,'1x',24,'1x'},'Padding',[0 0 0 0], ...
                    'BackgroundColor',C.panel); fieldsGrid.Layout.Row=[10 11];
                cropFields=gobjects(1,4); names={'X','Y','宽','高'};
                for k=1:4
                    rr=ceil(k/2); cc=1+2*mod(k-1,2);
                    h=label(fieldsGrid,names{k},C.muted,11,['PhotoCropLabel' num2str(k)]); h.Layout.Row=rr; h.Layout.Column=cc;
                    cropFields(k)=uieditfield(fieldsGrid,'numeric','Value',1,'Limits',[1 Inf], ...
                        'RoundFractionalValues','on','ValueDisplayFormat','%.0f','Tag',['PhotoCropField' num2str(k)], ...
                        'BackgroundColor',C.input,'FontColor',C.text,'ValueChangedFcn',@(~,~)uiRun(@()cropFieldChanged(k)));
                    cropFields(k).Layout.Row=rr; cropFields(k).Layout.Column=cc+1;
                end
                cropSizeLabel=label(eg,'选区坐标以当前原尺寸照片为准',C.muted,11,'PhotoCropSize'); cropSizeLabel.Layout.Row=12;
                applyGrid=uigridlayout(eg,[1 2],'Padding',[0 0 0 0],'BackgroundColor',C.panel); applyGrid.Layout.Row=14;
                applyCropBtn=button(applyGrid,'应用裁剪','PhotoCropApply',@(~,~)uiRun(@applyCrop));
                applyCropBtn.BackgroundColor=theme.Accent; applyCropBtn.FontColor=theme.White;
                cancelCropBtn=button(applyGrid,'取消','PhotoCropCancel',@(~,~)uiRun(@cancelCrop));
                note=label(eg,{'拖动框内移动，拖动角点缩放。','在框外拖出新选区，也可输入精确尺寸。','Enter 应用 · Esc 取消','裁剪后仍可撤销，或恢复完整构图。'},C.muted,11,'PhotoCropNote');
                note.Layout.Row=[16 20]; note.WordWrap='on';
            otherwise
                creativeUI=fl_creative_controls(page,ST.Creative,callbacks,tag,creativeUI);
        end
        loadedTools{end+1}=char(tag);
    end
    function uiRun(f)
        try, f(); catch ex
            if isvalid(fig)
                status.Text=['操作未完成：' ex.message]; syncControls();
                if strcmp(fig.Visible,'on'), uialert(fig,ex.message,'无法完成操作'); end
            end
        end
    end
    function beginBusy(msg)
        if ST.Busy, error('FL_photo:busy','正在处理，请稍候。'); end
        ST.Busy=true; status.Text=msg; updateEnabled(); publish();
        if ~directFileOpen, drawnow; end
    end
    function finishBusy()
        if ~isvalid(fig), return; end
        ST.Busy=false; updateEnabled(); publish();
        if ~directFileOpen, drawnow limitrate; end
    end
    function loadFile(path,embedded,embeddedMeta)
        openClock=tic;
        workspaceTabs.SelectedTab=photoPage;
        beginBusy('正在读取与预览照片…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        decodeClock=tic;
        if nargin==1, [X,meta]=fl_photo_load(path); else, X=embedded; meta=embeddedMeta; end
        decodeSeconds=toc(decodeClock);
        ensureEditor(); previewClock=tic; spec=fl_photo_spec();
        creative=fl_creative_spec();
        [P,Q,full,ps,fs,info]=calculate(X,spec,false,creative,{},size(X));
        previewSeconds=toc(previewClock);
        stopSubject(); subjectKey=''; measuredAdvice=[];
        if ~isempty(chatUI), chatUI.Reset(); backFromChat(); end
        ST.Original=X; ST.Working=X; ST.Preview=P; ST.PreviewResult=Q; ST.FullResult=full;
        advice=[]; ST.LookAdvice=[]; lookPreset=1;
        ST.PreviewStages=ps; ST.FullStages=fs; ST.Info=info;
        ST.FullValid=~isempty(full); ST.Spec=spec; ST.Source=meta.Source; ST.Meta=meta; ST.OutputMeta=meta;
        ST.Creative=creative; ST.Tool='none'; ST.ShowMask=false; ST.Spectrum=[]; spectrumBase=[];
        ST.ViewMode='split'; viewDrop.Value='split';
        ST.Geometry={}; ST.CropActive=false; ST.CropRect=[]; ST.CropRatio=0;
        if ~isempty(ratioDrop), ratioDrop.Value=0; end
        cropDrag=struct(); cropReturn=struct(); stopDrag();
        clearAuto(); selectToolTab('PhotoTabAuto');
        autoGoal.Value='natural'; autoStrength.Value=100; autoNumber.Value=100;
        history={snapshot('打开照片')}; historyIndex=1;
        ST.Zoom='fit'; ST.Center=[(size(X,2)+1)/2 (size(X,1)+1)/2];
        [~,name,ext]=fileparts(path); sourceLabel.Text=[name ext]; sourceLabel.Tooltip=meta.Source;
        zoomDrop.Value='fit'; resetViewSliders(); syncControls(); render();
        status.Text=sprintf('已载入 %d × %d · 预览 %d × %d · %s',meta.Width,meta.Height,size(P,2),size(P,1),meta.ProfileNote);
        clear done; % Release Busy and restore enabled controls before timing the open.
        if nargin==1, previewAuto('natural',100); end
        if ~isgraphics(fig), return; end
        if strcmp(fig.Visible,'on'), drawnow nocallbacks; end
        perf.LastOpenSeconds=toc(openClock); perf.LastDecodeSeconds=decodeSeconds;
        perf.LastPreviewSeconds=previewSeconds; setappdata(fig,'PhotoPerformance',perf);
    end
    function change(key,value)
        next=ST.Spec; next.(key)=value; setSpec(next);
    end
    function setSpec(next)
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        applyState(fl_photo_spec(next),ST.Geometry,'调整照片参数',true);
    end
    function changed=applyState(next,geometry,name,record,creative)
        if nargin<5, creative=ST.Creative; end
        creative=fl_creative_spec(creative);
        if ~isempty(ST.AutoPending), clearAuto(); render(); end
        changed=~(isequal(next,ST.Spec)&&isequal(geometry,ST.Geometry)&&isequal(creative,ST.Creative));
        if ~changed, return; end
        changedGeometry=~isequal(geometry,ST.Geometry);
        freqKeys={'FrequencyEnable','FrequencyKeepDC','FrequencyStrokes'};
        if ~ST.Busy && ~isempty(ST.Working) && strcmp(ST.ViewMode,'spectrum') && ...
                ~changedGeometry && isequal(next,ST.Spec) && ...
                isequal(rmfield(creative,freqKeys),rmfield(ST.Creative,freqKeys))
            % The photo is not on screen. Commit the vectors and the matching
            % spectrum as one edit; render/ensureFull materialize pixels on demand.
            [shown,cache]=fl_frequency_brush_view(ST.Working,creative,spectrumBase);
            spectrumBase=cache; ST.Spectrum=shown; ST.Creative=creative;
            ST.PreviewResult=[]; ST.Result=[]; ST.FullResult=[]; ST.FullValid=false;
            ST.PreviewStages=struct(); ST.FullStages=struct(); ST.Info=struct();
            if record, recordSnapshot(name); end
            if isfield(creativeUI.Controls,'FrequencyEnable')
                creativeUI.Controls.FrequencyEnable.Value=creative.FrequencyEnable;
                creativeUI.Controls.FrequencyKeepDC.Value=creative.FrequencyKeepDC;
            end
            img.CData=shown;
            undoBtn.Enable=onoff(historyIndex>1); redoBtn.Enable=onoff(historyIndex<numel(history));
            historyLabel.Text=sprintf('%s · %d 步可撤销',history{historyIndex}.Label,historyIndex-1);
            status.Text=[name ' · 查看照片或导出时计算原尺寸效果'];
            publish(); drawnow limitrate nocallbacks;
            return;
        end
        beginBusy('正在应用编辑…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        changedSpectrum=changedGeometry||creative.FrequencyKeepDC~=ST.Creative.FrequencyKeepDC|| ...
            ~isequal(creative.FrequencyStrokes,ST.Creative.FrequencyStrokes);
        if ~isempty(ST.Original)
            if changedGeometry
                working=fl_photo_geometry(ST.Original,geometry); preview=[];
            else, working=ST.Working; preview=ST.Preview; end
            [preview,processed,full,ps,fs,info]=calculate(working,next,strcmp(ST.Zoom,'100')&&~changedGeometry,creative,geometry,size(ST.Original),preview);
            ST.Working=working; ST.Preview=preview; ST.PreviewResult=processed;
            ST.PreviewStages=ps; ST.FullStages=fs; ST.Info=info;
            ST.FullResult=full; ST.FullValid=~isempty(full);
            ST.OutputMeta=ST.Meta; ST.OutputMeta.Width=size(working,2); ST.OutputMeta.Height=size(working,1);
            if changedGeometry
                ST.Zoom='fit'; zoomDrop.Value='fit';
                ST.Center=[(size(working,2)+1)/2 (size(working,1)+1)/2];
            end
        end
        if changedGeometry, spectrumBase=[]; end
        if changedSpectrum, ST.Spectrum=[]; end
        ST.Spec=next; ST.Geometry=geometry; ST.Creative=creative; ST.CropActive=false; stopDrag();
        if record&&~isempty(ST.Original), recordSnapshot(name); end
        syncControls(); render();
        if strcmp(activePage,'PhotoTabLooks'), refreshLooks(); end
        status.Text=[name ' · Ctrl+Z 撤销 · 导出使用编辑后的完整分辨率'];
    end
    function recordSnapshot(name)
        history=history(1:historyIndex); history{end+1}=snapshot(name);
        if numel(history)>51, history=history(end-50:end); end
        historyIndex=numel(history);
    end
    function state=snapshot(name)
        state=struct('Spec',ST.Spec,'Geometry',{ST.Geometry},'Creative',ST.Creative,'Label',name);
    end
    function undo()
        if ~ST.Busy && ~isempty(ST.AutoPending), clearAuto(); render(); updateEnabled(); return; end
        if ST.Busy||ST.CropActive||historyIndex<=1, return; end
        target=historyIndex-1; state=history{target};
        applyState(state.Spec,state.Geometry,['撤销至：' state.Label],false,state.Creative);
        historyIndex=target; updateEnabled(); publish();
    end
    function redo()
        if ST.Busy||ST.CropActive||historyIndex>=numel(history), return; end
        target=historyIndex+1; state=history{target};
        applyState(state.Spec,state.Geometry,['重做：' state.Label],false,state.Creative);
        historyIndex=target; updateEnabled(); publish();
    end
    function reset()
        if ST.CropActive, cancelCrop(); end
        ST.Tool='none'; ST.ShowMask=false; stopDrag();
        if strcmp(ST.ViewMode,'spectrum'), ST.ViewMode='result'; viewDrop.Value='result'; end
        resetViewSliders();
        if ~applyState(fl_photo_spec(),{},'重置全部编辑',true,fl_creative_spec()), render(); end
    end
    function resetViewSliders()
        ST.Split=.5;
        if isempty(splitSlider), return; end
        splitSlider.Value=.5; splitText.Value=50;
        for name={'FrequencyRadius','FrequencyOpacity','MaskRadius','MaskOpacity'}
            if isfield(creativeUI,name{1})
                h=creativeUI.(name{1}); h.Value=getappdata(h,'InitialValue');
                set(getappdata(h,'NumberField'),'Value',h.Value);
            end
        end
    end
    function requirePhoto()
        if isempty(ST.Original), error('FL_photo:empty','请先打开照片。'); end
        if ST.Busy, error('FL_photo:busy','正在处理，请稍候。'); end
    end
    function geometryOperation(op,name)
        requirePhoto();
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        applyState(ST.Spec,[ST.Geometry {op}],name,true);
    end
    function rotatePhoto(turns)
        validateattributes(turns,{'numeric'},{'real','finite','scalar','integer'});
        requirePhoto(); if mod(turns,4)==0, return; end
        geometryOperation(struct('Type','rotate','Value',turns),'旋转照片');
    end
    function flipPhoto(direction)
        switch char(direction)
            case 'horizontal', kind='flip-h'; name='水平翻转';
            case 'vertical', kind='flip-v'; name='垂直翻转';
            otherwise, error('FL_photo:flip','翻转方向请选择 horizontal 或 vertical。');
        end
        geometryOperation(struct('Type',kind),name);
    end
    function cropPhoto(rect)
        requirePhoto(); validateCrop(rect);
        if isequal(double(rect(:)'),[1 1 size(ST.Working,2) size(ST.Working,1)])
            if ST.CropActive, cancelCrop(); end
            return;
        end
        applyState(ST.Spec,[ST.Geometry {struct('Type','crop','Value',double(rect(:)'))}],'裁剪照片',true);
    end
    function restoreGeometry()
        if ST.CropActive, cancelCrop(); end
        applyState(ST.Spec,{},'恢复完整构图',true);
    end
    function [p,q,full,ps,fs,info]=calculate(x,spec,needFull,creative,geometry,originalSize,p)
        context=struct('OriginalSize',originalSize,'Geometry',{geometry});
        if nargin<7||isempty(p), p=fl_photo_resize(x,1200); end
        full=[]; fs=struct();
        if needFull||spec.AutoNoise||creative.FrequencyEnable||~strcmp(creative.ClassicType,'off')||~isempty(creative.AutoSteps)
            [full,info,fs]=fl_photo_pipeline(x,spec,creative,context);
            [q,ps]=fullThumbnail(full,fs,p);
        else
            [q,info,ps]=fl_photo_pipeline(p,spec,creative,context);
            if isequal(size(p),size(x)), full=q; fs=ps; end
        end
    end
    function [q,ps]=fullThumbnail(full,fs,p)
        q=fl_photo_resize(full,1200);
        if isequal(size(p),size(full)), ps=fs; return; end
        denoiseCode=.5+.5*fs.DenoiseResidual;
        small=fl_photo_resize(cat(3,denoiseCode,.5+.5*fs.DetailResidual,denoiseCode),1200);
        ps=struct('DenoiseResidual',2*small(:,:,1)-1,'DetailResidual',2*small(:,:,2)-1);
    end
    function prepareBrushPhoto()
        if ST.FullValid
            [ST.PreviewResult,ST.PreviewStages]=fullThumbnail(ST.FullResult,ST.FullStages,ST.Preview);
        else
            [~,ST.PreviewResult,ST.FullResult,ST.PreviewStages,ST.FullStages,ST.Info]= ...
                calculate(ST.Working,ST.Spec,false,ST.Creative,ST.Geometry,size(ST.Original),ST.Preview);
            ST.FullValid=~isempty(ST.FullResult);
        end
    end
    function ensureFull()
        if ~ST.FullValid
            status.Text='正在计算完整分辨率照片…'; drawnow;
            [ST.FullResult,ST.Info,ST.FullStages]=fl_photo_pipeline(ST.Working,ST.Spec,ST.Creative,maskContext()); ST.FullValid=true;
        end
    end
    function child=selectSpatial()
        if isempty(spatialPanel)||~isvalid(spatialPanel)
            spatialPanel=mountWorkspace(@FL_spatial_gui,spatialPage);
        end
        workspaceTabs.SelectedTab=spatialPage; child=spatialPanel;
    end
    function child=openSpatial()
        child=selectSpatial();
        spatial=getappdata(child,'SpatialActions');
        spatial.OpenLab();
    end
    function sendToSpatial()
        child=openSpatial();
        if isempty(ST.Working), return; end
        % Use the committed edit, never a split view, overlay or spectrum.
        if ST.FullValid
            edited=ST.FullResult;
        else
            edited=fl_photo_pipeline(ST.Working,ST.Spec,ST.Creative,maskContext());
        end
        spatial=getappdata(child,'SpatialActions');
        spatial.SetImage(edited);
    end
    function child=openAssignment()
        % Older scripts can still open the six-question course directly.
        lab=selectSpatial();
        spatial=getappdata(lab,'SpatialActions');
        child=spatial.OpenCourse();
    end
    function child=openExtended(initial)
        if nargin==0, initial=''; end
        if isempty(extendedPanel)||~isvalid(extendedPanel)
            if isempty(initial), initial='moire'; end
            extendedPanel=mountWorkspace(@(key,parent)FL_extended_gui(key,parent,'Initial',initial),extendedPage);
        elseif ~isempty(initial)
            tools=getappdata(extendedPanel,'ExtendedActions');
            tools.Select(initial);
        end
        workspaceTabs.SelectedTab=extendedPage; child=extendedPanel;
    end
    function child=openExtensions()
        tools=getappdata(openExtended(),'ExtendedActions'); child=tools.OpenExtensions();
    end
    function child=openFreqTools()
        tools=getappdata(openExtended(),'ExtendedActions'); child=tools.OpenFreqTools();
    end
    function child=openDehaze()
        tools=getappdata(openExtended('dehaze'),'ExtendedActions'); child=tools.OpenDehaze();
    end
    function child=openBarrier()
        tools=getappdata(openSampling('Barrier'),'SamplingActions'); child=tools.OpenBarrier();
    end
    function openHomeTask(task)
        switch task
            case 'PhotoLooks', openLooks();
            case 'AutoAdjust'
                enterEditor(); chooseInspector('PhotoTabAuto');
            case 'Drafts', browseDrafts();
            case 'SpectrumLesson', openLesson();
            case {'moire','document','motion','allpass','burst','sharpness','watermark','optics','dehaze','summary'}
                openExtended(task);
            case 'Barrier', openBarrier();
            case 'Spatial', openSpatial();
            case 'Course', openAssignment();
            case 'Extensions', openExtended('moire');
            case 'FreqTools', openExtended('burst');
            case 'Dehaze', openDehaze();
            otherwise, openSampling(task);
        end
    end
    function saveFromButton()
        if isempty(fl_draft_store('folder')) && isempty(fl_draft_store('choose')), return; end
        saveDraft();
    end
    function path = saveDraft(title)
        assert(~ST.Busy,'FilterLab:DraftBusy','请等待当前照片处理完成。');
        assert(~isempty(ST.Original) || ~isempty(samplingPanel) || ~isempty(spatialPanel) || ~isempty(extendedPanel), ...
            'FilterLab:EmptyDraft','先打开一张照片，或进入工具开始制作，再临时保存。');
        saveButton.Enable='off';
        cleanButton=onCleanup(@()set(saveButton,'Enable','on')); %#ok<NASGU>
        session=struct('Page',workspaceTabs.SelectedTab.Tag);
        if ~isempty(ST.Original)
            fields={'Original','Meta','Spec','Creative','Geometry','ViewMode','Zoom','Center','Split', ...
                'Tool','ShowMask','CropActive','CropRect','CropRatio'};
            d=struct();
            for j=1:numel(fields), d.(fields{j})=ST.(fields{j}); end
            d.Page=activePage; d.History=history; d.HistoryIndex=historyIndex;
            d.AutoPending=ST.AutoPending;
            if numel(queue)>1
                d.Queue=queue; d.QueueIndex=queueIndex;
                % Current pixels and current history already live in d.
                d.Queue{queueIndex}.Pixels=[]; d.Queue{queueIndex}.Saved=[];
            end
            session.Photo=d;
        end
        modules={spatialPanel,'Spatial';extendedPanel,'Extended';samplingPanel,'Sampling'};
        for j=1:size(modules,1)
            panel=modules{j,1}; module=modules{j,2};
            if isempty(panel) || ~isgraphics(panel), continue; end
            other=getappdata(panel,[module 'Actions']); session.(module)=other.GetDraft();
        end
        if nargin==0 || isempty(title)
            title=workspaceTabs.SelectedTab.Title;
            if workspaceTabs.SelectedTab==photoPage && ~isempty(ST.Original)
                [~,title,ext]=fileparts(ST.Source); title=[title ext];
            elseif workspaceTabs.SelectedTab==samplingPage
                pick=findall(samplingPage,'Tag','SamplingExperiments');
                title=pick.Items{strcmp(pick.ItemsData,pick.Value)};
            end
        end
        path=fl_draft_store('save',title,session);
        draftNotice.Text=['已临时保存 · ' char(title)]; draftNotice.Tooltip=path;
    end
    function restored = loadDraft(path)
        data=fl_draft_store('read',path);
        % Restore offscreen first; a damaged draft cannot replace current edits.
        fresh=FL_photo('Visible','off','ChatBridge',opt.ChatBridge,'SubjectBridge',opt.SubjectBridge);
        target=getappdata(fresh,'StudioRestore');
        try
            target(data);
            set(fresh,'Visible',fig.Visible);
        catch ex
            delete(fresh); rethrow(ex);
        end
        restored=fresh;
        if ~editorReady && isempty(spatialPanel) && isempty(extendedPanel) && isempty(samplingPanel) && strcmp(fig.Visible,'on')
            delete(fig);
        end
    end
    function restoreSession(data)
        if isfield(data,'Photo')
            d=data.Photo; loadFile(d.Meta.Source,d.Original,d.Meta);
            queue={makeEntry(d.Meta.Source,d.Original,d.Meta)}; queueIndex=1;
            if isfield(d,'Queue')
                queue=d.Queue; queueIndex=d.QueueIndex;
                queue{queueIndex}=makeEntry(d.Meta.Source,d.Original,d.Meta);
            end
            applyState(d.Spec,d.Geometry,'恢复临时保存',false,d.Creative);
            if ~isempty(d.Page), selectToolTab(d.Page); end
            setSplit(d.Split); setView(d.ViewMode); setZoom(d.Zoom); ST.Center=d.Center;
            ST.Tool=d.Tool; ST.ShowMask=d.ShowMask; setCropRatio(d.CropRatio);
            if d.CropActive, beginCrop(); setCropRect(d.CropRect); end
            history=d.History; historyIndex=d.HistoryIndex; updateEnabled(); render(); publish();
            if strcmp(activePage,'PhotoTabLooks'), refreshLooks(); end
            if isfield(d,'AutoPending') && ~isempty(d.AutoPending)
                restorePending(d.AutoPending);
            elseif strcmp(activePage,'PhotoTabAuto') && ~isempty(ST.Creative.AutoSteps)
                step=ST.Creative.AutoSteps{end};
                if ~strcmp(step.Goal,'look')
                    autoGoal.Value=step.Goal; autoStrength.Value=step.Strength; autoNumber.Value=step.Strength;
                end
            end
        end
        if isfield(data,'Extended')
            other=getappdata(openExtended(),'ExtendedActions'); other.RestoreDraft(data.Extended);
        end
        if isfield(data,'Spatial')
            other=getappdata(selectSpatial(),'SpatialActions'); other.RestoreDraft(data.Spatial);
        end
        if isfield(data,'Sampling')
            other=getappdata(openSampling(data.Sampling.Active),'SamplingActions'); other.RestoreDraft(data.Sampling);
        end
        tab=findall(workspaceTabs,'Tag',data.Page); assert(isscalar(tab),'工作区信息无效。');
        workspaceTabs.SelectedTab=tab; workspaceChanged(); draftNotice.Text='草稿已恢复，可以继续编辑。';
    end
    function browseDrafts()
        folder=fl_draft_store('folder');
        if isempty(folder), folder=fl_draft_store('choose'); end
        if isempty(folder), return; end
        rows=fl_draft_store('list');
        if isempty(rows)
            uialert(fig,['还没有临时保存。打开工具后点击窗口底部的“临时保存”。' newline folder], ...
                '项目草稿','Icon','info'); return
        end
        picker=uifigure('Name','打开项目草稿','WindowStyle','modal','Position',[140 170 580 370], ...
            'Color',C.bg,'Tag','StudioDraftPicker');
        fl_style_dark(picker);
        grid=uigridlayout(picker,[4 1],'RowHeight',{34,28,'1x',36},'Padding',[18 16 18 16],'BackgroundColor',C.bg);
        heading=uilabel(grid,'Text','最近临时保存','FontSize',21,'FontWeight','bold','FontColor',C.text); %#ok<NASGU>
        uilabel(grid,'Text',folder,'Tooltip',folder,'FontColor',C.muted);
        files=uilistbox(grid,'Items',{rows.Label},'ItemsData',{rows.Path},'Value',rows(1).Path, ...
            'BackgroundColor',C.input,'FontColor',C.text,'Tag','StudioDraftList');
        uibutton(grid,'Text','打开选中的草稿','BackgroundColor',theme.Accent,'FontColor',theme.White, ...
            'ButtonPushedFcn',@(~,~)openSelected());
        function openSelected()
            picked=files.Value; delete(picker); uiRun(@()loadDraft(picked));
        end
    end
    function child=openSampling(varargin)
        if isempty(samplingPanel) || ~isvalid(samplingPanel)
            first='Beads';
            if ~isempty(varargin), first=varargin{1}; end
            samplingPanel=mountWorkspace(@(key,host)FL_sampling_gui(key,host,'Initial',first),samplingPage);
        elseif ~isempty(varargin)
            tools=getappdata(samplingPanel,'SamplingActions');
            tools.(['Show' varargin{1}])();
        end
        workspaceTabs.SelectedTab=samplingPage;
        child=samplingPanel;
    end
    function panel=mountWorkspace(builder,page)
        host=uigridlayout(page,[1 1],'Padding',[0 0 0 0],'BackgroundColor',C.bg);
        try, panel=builder('Parent',host); catch ex, delete(host); rethrow(ex); end
    end
    function workspaceChanged()
        if workspaceTabs.SelectedTab==spatialPage
            selectSpatial();
        elseif workspaceTabs.SelectedTab==extendedPage
            openExtended();
        elseif workspaceTabs.SelectedTab==samplingPage
            openSampling();
        elseif workspaceTabs.SelectedTab==photoPage && ~editorReady
            enterEditor();
        else
            refreshViewport();
        end
    end
    function context=maskContext()
        context=struct('OriginalSize',size(ST.Original),'Geometry',{ST.Geometry});
    end
    function selectToolTab(tag)
        tag=char(tag);
        if ~isempty(chatPane), chatPane.Visible='off'; end
        if ~isempty(ST.AutoPending)
            keep=strcmp(tag,'PhotoTabLooks') && strcmp(ST.AutoPending.Goal,'look') || ...
                strcmp(tag,'PhotoTabAuto') && ~strcmp(ST.AutoPending.Goal,'look');
            if ~keep, clearAuto(); render(); end
        end
        if ~isfield(toolPages,tag)
            p=uipanel(toolStack,'BorderType','none','BackgroundColor',C.panel,'Tag',tag,'Visible','off');
            p.Layout.Row=1; p.Layout.Column=1; toolStack.RowHeight={'1x'}; toolPages.(tag)=p;
            buildToolTab(tag); syncControls();
        end
        if ~isempty(activePage) && ~strcmp(tag,activePage), toolPages.(activePage).Visible='off'; end
        toolPages.(tag).Visible='on'; activePage=tag; toolDrop.Value=tag;
        if editorReady, updateEnabled(); updateBrushUI(); end
    end
    function chooseInspector(tag)
        if ST.Busy||ST.CropActive, toolDrop.Value=activePage; return; end
        selectToolTab(tag);
        if isempty(ST.Original), return; end
        if strcmp(tag,'PhotoTabFrequency')
            setTool('frequency');
        elseif ~strcmp(ST.Tool,'none') || strcmp(ST.ViewMode,'spectrum')
            setTool('none');
        end
        if strcmp(tag,'PhotoTabAuto'), previewAuto(autoGoal.Value,autoStrength.Value); end
        if strcmp(tag,'PhotoTabLooks'), refreshLooks(); end
    end
    function previewAuto(goal,strength)
        requirePhoto(); if ST.Busy || ST.CropActive, return; end
        goal=validatestring(goal,{'natural','shadows','paper','stripes','freqsoft','freqdetail'});
        selectToolTab('PhotoTabAuto');
        beginBusy('正在计算自动调节预览…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        % Meter regular fit previews on the thumbnail. Periodic interference
        % must be detected before resampling, at the original pixel spacing.
        candidate=[];
        if ST.FullValid || any(strcmp(goal,{'stripes','freqsoft','freqdetail'})) || strcmp(ST.Zoom,'100')
            ensureFull(); [candidate,note]=fl_auto_adjust(ST.FullResult,goal,strength);
            small=fl_photo_resize(candidate,1200);
        else
            if isempty(ST.PreviewResult), prepareBrushPhoto(); end
            [small,note]=fl_auto_adjust(ST.PreviewResult,goal,strength);
        end
        autoFull=candidate; autoSmall=small;
        ST.AutoPending=struct('Goal',goal,'Strength',strength);
        autoGoal.Value=goal; autoStrength.Value=strength; autoNumber.Value=strength;
        ST.Tool='none'; ST.ShowMask=false;
        if ~any(strcmp(ST.ViewMode,{'result','split'})), ST.ViewMode='split'; viewDrop.Value='split'; end
        render(); status.Text=note;
    end
    function previewAutoControls()
        previewAuto(autoGoal.Value,autoStrength.Value);
    end
    function clearAuto()
        ST.AutoPending=[]; autoFull=[]; autoSmall=[]; followsAdvice=false;
    end
    function openLooks()
        if ST.Busy || ST.CropActive, return; end
        enterEditor(); chooseInspector('PhotoTabLooks');
    end
    function [pixels,settings]=chatPhoto()
        requirePhoto();
        if ST.Busy || ST.CropActive, error('FL_photo:chatBusy','请先完成当前编辑。'); end
        if ~isempty(ST.AutoPending)
            pixels=autoSmall;
        else
            if isempty(ST.PreviewResult), prepareBrushPhoto(); end
            pixels=ST.PreviewResult;
        end
        settings=struct('preset',0,'strength',80,'ev',0);
        if ~isempty(ST.AutoPending) && strcmp(ST.AutoPending.Goal,'look')
            settings=struct('preset',lookPreset-1,'strength',round(lookUI.Strength.Value),'ev',lookUI.EV.Value);
        elseif ~isempty(ST.AutoPending)
            settings.repairGoal=ST.AutoPending.Goal;
            settings.repairSettings=struct('strength',round(ST.AutoPending.Strength));
        end
    end
    function openChat()
        requirePhoto();
        if isempty(chatUI)
            chatPane=uipanel(toolStack,'BorderType','none','BackgroundColor',C.panel,'Visible','off');
            chatPane.Layout.Row=1; chatPane.Layout.Column=1;
            chatUI=FL_photo_chat_panel(chatPane,theme,@chatPhoto,@previewChat,@backFromChat,opt.ChatBridge);
        end
        chatUI.RefreshPhoto();
        toolPages.(activePage).Visible='off'; chatPane.Visible='on';
    end
    function backFromChat()
        chatPane.Visible='off'; toolPages.(activePage).Visible='on';
    end
    function previewChat(suggestion)
        if ST.Busy || ST.CropActive, error('FL_photo:chatBusy','请先完成当前编辑。'); end
        switch suggestion.action
            case 'preview'
                previewLook(suggestion.preset+1,suggestion.strength,suggestion.ev);
            otherwise
                previewAuto(suggestion.action,suggestion.strength);
        end
    end
    function refreshLooks()
        if isempty(ST.Original), return; end
        if isempty(ST.PreviewResult), prepareBrushPhoto(); end
        meter=ST.PreviewResult;
        if isequal(ST.Spec,fl_photo_spec()) && isequal(ST.Creative,fl_creative_spec())
            % The default sharpening and denoising can shift median luma by a code value.
            meter=ST.Working;
        end
        measuredAdvice=fl_looks('recommend',meter,ST.PreviewResult);
        advice=measuredAdvice;
        if measuredAdvice.Preset~=1
            updateSubject();
        end
        showAdvice(); drawLookTiles(); updateEnabled(); publish();
    end
    function showAdvice()
        names=fl_looks('names');
        lookUI.Subject.Text=['识别主题 · ' char(advice.Subject)];
        if ~isempty(subjectJob), lookUI.Subject.Text=[lookUI.Subject.Text ' · 正在细分…']; end
        lookUI.Recommend.Text=sprintf('使用推荐 · %s  |  %.0f%%  %+.2f EV',names{advice.Preset},advice.Strength,advice.EV);
        if isempty(ST.AutoPending) || ~strcmp(ST.AutoPending.Goal,'look')
            lookPreset=1; lookUI.Strength.Value=advice.Strength; lookUI.EV.Value=advice.EV;
        end
    end
    function updateSubject()
        % Hash the actual input pixels so clipboard images and overwritten files are distinct.
        if isempty(subjectKey)
            pixels=fl_photo_resize(ST.Original,896);
            bytes=uint8(255*pixels);
            digest=java.security.MessageDigest.getInstance('SHA-256');
            digest.update(typecast(uint32(size(bytes)),'int8')); digest.update(typecast(bytes(:),'int8'));
            subjectKey=char(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
        end
        if isKey(subjectCache,subjectKey)
            fine=subjectCache(subjectKey);
            if fine.ok, advice=fl_looks('refine',measuredAdvice,fine); end
            return
        end
        if ~isempty(subjectJob), return; end
        bridge=opt.SubjectBridge;
        if isempty(bridge)
            paths=fl_app_paths(); bridge=fullfile(paths.Assets,'chat','analyze-photo.ps1');
        end
        if ~ispc || ~isfile(bridge), return; end
        try
            if ~exist('pixels','var'), pixels=fl_photo_resize(ST.Original,896); end
            subjectJob=fl_photo_chat_job('start',bridge,pixels);
            subjectTimer=timer('ExecutionMode','fixedSpacing','Period',.45,'StartDelay',.25, ...
                'Tag','FilterLabPhotoSubject','TimerFcn',@(src,~)pollSubject(src,subjectKey));
            start(subjectTimer);
        catch
            stopSubject(); subjectCache(subjectKey)=struct('ok',false);
        end
    end
    function pollSubject(src,key)
        if ~isequal(src,subjectTimer) || ~strcmp(key,subjectKey) || ST.Busy || ST.CropActive, return; end
        try
            fine=fl_photo_chat_job('pollSubject',subjectJob);
            if isempty(fine), return; end
        catch
            fine=struct('ok',false);
        end
        stopSubject(); subjectCache(key)=fine;
        if ~strcmp(activePage,'PhotoTabLooks'), return; end
        if fine.ok, advice=fl_looks('refine',measuredAdvice,fine); end
        showAdvice();
        if fine.ok && followsAdvice && ~isempty(ST.AutoPending)
            recommendLook();
        else
            if isempty(ST.AutoPending), drawLookTiles(); end
            publish();
        end
    end
    function stopSubject()
        if ~isempty(subjectTimer)
            old=subjectTimer; subjectTimer=[]; stop(old); delete(old);
        end
        if ~isempty(subjectJob)
            old=subjectJob; subjectJob=[]; fl_photo_chat_job('close',old);
        end
    end
    function drawLookTiles()
        thumb=fl_photo_resize(ST.PreviewResult,120);
        names=fl_looks('names');
        for k=1:numel(lookUI.Pictures)
            pixels=fl_looks('apply',thumb,k,lookUI.Strength.Value,lookUI.EV.Value);
            lookUI.Pictures(k).ImageSource=uint8(255*pixels);
            selected=k==lookPreset;
            if selected
                weight='bold'; col=theme.Accent; lookUI.Captions(k).Text=['✓ ' names{k}];
            else
                weight='normal'; col=theme.Button; lookUI.Captions(k).Text=names{k};
            end
            lookUI.Captions(k).FontWeight=weight; lookUI.Captions(k).BackgroundColor=col;
        end
    end
    function recommendLook()
        if isempty(advice), openLooks(); end
        requirePhoto(); previewLook(advice.Preset,advice.Strength,advice.EV,true);
    end
    function pickLook(preset)
        previewLook(preset,lookUI.Strength.Value,lookUI.EV.Value);
    end
    function adjustLook()
        pickLook(lookPreset);
    end
    function previewLook(preset,strength,ev,follow)
        requirePhoto(); if ST.Busy || ST.CropActive, return; end
        followsAdvice=nargin>3 && follow;
        selectToolTab('PhotoTabLooks');
        if isempty(advice), refreshLooks(); end
        step=struct('Goal','look','Preset',preset,'Strength',strength,'EV',ev, ...
            'MeterStrength',advice.Strength,'MeterEV',advice.EV);
        beginBusy('正在预览照片风格…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        if isempty(ST.PreviewResult), prepareBrushPhoto(); end
        if ST.FullValid || strcmp(ST.Zoom,'100')
            ensureFull(); candidate=fl_looks('apply',ST.FullResult,preset,strength,ev);
            small=fl_photo_resize(candidate,1200);
        else
            candidate=[]; small=fl_looks('apply',ST.PreviewResult,preset,strength,ev);
        end
        autoFull=candidate; autoSmall=small; ST.AutoPending=step;
        lookPreset=preset; lookUI.Strength.Value=strength; lookUI.EV.Value=ev;
        ST.Tool='none'; ST.ShowMask=false;
        if ~any(strcmp(ST.ViewMode,{'split','result'})), ST.ViewMode='result'; viewDrop.Value='result'; end
        drawLookTiles(); render(); names=fl_looks('names');
        status.Text=sprintf('风格预览 · %s · %.0f%% · %+.2f EV',names{preset},strength,ev);
    end
    function restorePending(step)
        if strcmp(step.Goal,'look'), previewLook(step.Preset,step.Strength,step.EV);
        else, previewAuto(step.Goal,step.Strength); end
    end
    function openSingle(path)
        loadFile(path);
        queue={makeEntry(ST.Source,[],[])}; queueIndex=1; updateEnabled(); publish();
    end
    function entry=makeEntry(path,pixels,meta)
        entry=struct('Path',char(path),'Pixels',pixels,'Meta',meta,'Saved',[]);
    end
    function openQueue(paths)
        paths=cellstr(paths);
        if isempty(paths), return; end
        entries=cellfun(@(p)makeEntry(p,[],[]),paths,'UniformOutput',false);
        readEntry(entries{1}); queue=reshape(entries,1,[]); queueIndex=1;
        openLooks(); recommendLook();
    end
    function appendPaths(paths)
        if isempty(queue), openQueue(paths); return; end
        entries=cellfun(@(p)makeEntry(p,[],[]),cellstr(paths),'UniformOutput',false);
        queue=[queue reshape(entries,1,[])]; updateEnabled(); publish();
    end
    function readEntry(entry)
        if isempty(entry.Pixels), [pixels,meta]=fl_photo_load(entry.Path);
        else, pixels=entry.Pixels; meta=entry.Meta; end
        loadFile(entry.Path,pixels,meta);
    end
    function moveQueue(offset)
        if ST.Busy || ST.CropActive, return; end
        target=queueIndex+offset;
        if target<1 || target>numel(queue) || target==queueIndex, return; end
        current=queue{queueIndex};
        current.Saved=struct('History',{history},'Index',historyIndex,'Pending',ST.AutoPending, ...
            'Page',activePage,'View',ST.ViewMode,'Split',ST.Split);
        queue{queueIndex}=current;
        recipe=ST.AutoPending;
        if isempty(recipe) && ~isempty(ST.Creative.AutoSteps), recipe=ST.Creative.AutoSteps{end}; end
        entry=queue{target}; readEntry(entry); queueIndex=target;
        if ~isempty(entry.Saved)
            saved=entry.Saved; item=saved.History{saved.Index};
            applyState(item.Spec,item.Geometry,'恢复此照片编辑',false,item.Creative);
            history=saved.History; historyIndex=saved.Index; selectToolTab(saved.Page);
            setSplit(saved.Split); setView(saved.View);
            if strcmp(saved.Page,'PhotoTabLooks'), refreshLooks(); end
            if ~isempty(saved.Pending), restorePending(saved.Pending); end
        elseif ~isempty(recipe) && ~strcmp(recipe.Goal,'look')
            previewAuto(recipe.Goal,recipe.Strength);
        else
            openLooks();
            if isempty(recipe), recommendLook();
            else
                strength=recipe.Strength; ev=recipe.EV;
                if isfield(recipe,'MeterStrength'), strength=strength+advice.Strength-recipe.MeterStrength; end
                if isfield(recipe,'MeterEV'), ev=ev+advice.EV-recipe.MeterEV; end
                previewLook(recipe.Preset,max(0,min(100,strength)),max(-1,min(1,ev)));
            end
        end
        updateEnabled(); publish();
    end
    function output=currentOutput()
        requirePhoto();
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        ensureAutoFull(); output=ST.FullResult;
        if ~isempty(ST.AutoPending), output=autoFull; end
    end
    function copyClipboard()
        fl_photo_clipboard('copy',currentOutput()); status.Text='已将当前全尺寸效果复制到系统剪贴板。';
    end
    function pasteClipboard()
        [pixels,paths]=fl_photo_clipboard('paste');
        if isempty(paths), pastePixels(pixels); return; end
        if isempty(queue), openQueue(paths); return; end
        oldCount=numel(queue); appendPaths(paths); moveQueue(oldCount+1-queueIndex);
    end
    function pastePixels(pixels)
        validateattributes(pixels,{'numeric'},{'nonempty','real','finite','>=',0,'<=',1});
        assert(size(pixels,3)==3,'请粘贴 RGB 照片。'); pixels=single(pixels);
        name=['剪贴板-' char(datetime('now','Format','HHmmssSSS')) '.png'];
        meta=struct('Source',name,'Width',size(pixels,2),'Height',size(pixels,1),'SourceClass','uint8', ...
            'Orientation',1,'OrientationApplied',false,'HadAlpha',false,'BitDepth',24, ...
            'ColorSpace','sRGB','ProfileNote','系统剪贴板 RGB');
        entry=makeEntry(name,pixels,meta);
        if isempty(queue)
            readEntry(entry); queue={entry}; queueIndex=1; openLooks(); recommendLook();
        else
            queue{end+1}=entry; moveQueue(numel(queue)-queueIndex);
        end
        updateEnabled(); publish();
    end
    function candidate=jpegPreview(maxBytes,allowResize)
        candidate=fl_jpeg_budget(currentOutput(),maxBytes,allowResize);
    end
    function win=openJPEG()
        win=FL_jpeg_dialog(currentOutput(),ST.Source,fig.Visible);
    end
    function ensureAutoFull()
        ensureFull();
        if ~isempty(ST.AutoPending) && isempty(autoFull)
            step=ST.AutoPending;
            if strcmp(step.Goal,'look'), autoFull=fl_looks('apply',ST.FullResult,step.Preset,step.Strength,step.EV);
            else, autoFull=fl_auto_adjust(ST.FullResult,step.Goal,step.Strength); end
            autoSmall=fl_photo_resize(autoFull,1200);
        end
    end
    function applyAuto()
        if isempty(ST.AutoPending)||ST.Busy||ST.CropActive, return; end
        beginBusy('正在应用自动调节…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        ensureAutoFull();
        if isequal(autoFull,ST.FullResult)
            clearAuto(); render(); updateEnabled(); status.Text='当前效果与原图一致。'; return
        end
        if strcmp(ST.AutoPending.Goal,'look')
            names=fl_looks('names'); name=['照片风格 · ' names{ST.AutoPending.Preset}];
        else
            name=['自动调节 · ' autoGoal.Items{strcmp(autoGoal.ItemsData,autoGoal.Value)}];
        end
        ST.Creative.AutoSteps{end+1}=ST.AutoPending;
        ST.FullResult=autoFull; ST.PreviewResult=autoSmall; clearAuto();
        recordSnapshot(name); render();
        if strcmp(activePage,'PhotoTabLooks'), refreshLooks(); end
        status.Text=[name ' · 已应用'];
    end
    function creativeChange(key,value)
        next=ST.Creative; next.(key)=value; setCreative(next);
    end
    function setCreative(next)
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        applyState(ST.Spec,ST.Geometry,'调整创意效果',true,fl_creative_spec(next));
    end
    function setTool(tool)
        requirePhoto(); tool=validatestring(tool,{'none','mask','frequency','tilt','motion'});
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        ST.Tool=tool; ST.ShowMask=strcmp(tool,'mask');
        switch tool
            case 'frequency', selectToolTab('PhotoTabFrequency'); mode='spectrum';
            case 'mask', selectToolTab('PhotoTabMask'); mode='result';
            case 'tilt', selectToolTab('PhotoTabTilt'); mode='result';
            case 'motion', selectToolTab('PhotoTabMotion'); mode='result';
            otherwise
                mode=ST.ViewMode; if strcmp(mode,'spectrum'), mode='result'; end
        end
        setView(mode);
        if strcmp(tool,'frequency'), status.Text='在频谱上拖动以绘制，松开保存一笔。点击「查看照片效果」更新照片。';
        elseif strcmp(tool,'none'), status.Text='已结束绘制 · Ctrl+Z 撤销上一笔';
        else, status.Text='拖动绘制或定位，松开应用 · Esc 结束工具 · Ctrl+Z 撤销'; end
    end
    function maskOperation(op)
        requirePhoto();
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        if strcmp(op,'show'), ST.ShowMask=~ST.ShowMask; render(); return; end
        next=ST.Creative; next.MaskEnable=true; next.MaskInvert=false; next.MaskStrokes={};
        switch op
            case 'clear', next.MaskBase=0;
            case 'fill', next.MaskBase=1;
            otherwise, error('FL_photo:mask','未知蒙版操作。');
        end
        applyState(ST.Spec,ST.Geometry,'修改局部蒙版',true,next);
    end
    function paintMask(points,radius,opacity,mode)
        requirePhoto(); validateattributes(points,{'numeric'},{'real','finite','2d','nonempty','ncols',2,'>=',0,'<=',1});
        [transform,sz]=fl_mask_transform(size(ST.Original),ST.Geometry);
        p=.5+double(points).*[sz(2) sz(1)]; p=[p ones(size(p,1),1)]/transform';
        p=(p(:,1:2)-.5)./[size(ST.Original,2) size(ST.Original,1)]; p=min(1,max(0,p));
        stroke=struct('Points',p,'Radius',radius*min(sz)/min(size(ST.Original,1),size(ST.Original,2)), ...
            'Opacity',opacity,'Mode',mode);
        next=ST.Creative; next.MaskEnable=true; next.MaskStrokes{end+1}=stroke;
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        applyState(ST.Spec,ST.Geometry,'局部蒙版笔触',true,fl_creative_spec(next));
    end
    function paintFrequency(points,radius,opacity,mode)
        requirePhoto(); stroke=struct('Points',points,'Radius',radius,'Opacity',opacity,'Mode',mode);
        next=ST.Creative; next.FrequencyEnable=true; next.FrequencyStrokes{end+1}=stroke;
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        applyState(ST.Spec,ST.Geometry,'频域画笔笔触',true,fl_creative_spec(next));
    end
    function clearFrequency()
        next=ST.Creative; next.FrequencyStrokes={}; setCreative(next);
    end
    function setFocus(tool,point)
        requirePhoto(); validateattributes(point,{'numeric'},{'real','finite','numel',2,'>=',0,'<=',1});
        next=ST.Creative;
        if strcmp(tool,'tilt'), next.TiltCenter=reshape(point,1,2); next.TiltEnable=true;
        elseif strcmp(tool,'motion'), next.MotionCenter=reshape(point,1,2); next.MotionEnable=true;
        else, error('FL_photo:focus','定位请选择 tilt 或 motion。'); end
        setCreative(next);
    end
    function wh=brushImageSize()
        if strcmp(ST.Tool,'frequency'), data=ST.Spectrum; else, data=ST.Result; end
        wh=[size(data,2) size(data,1)];
    end
    function point=toolPoint()
        q=ax.CurrentPoint; wh=brushImageSize();
        if strcmp(ST.Tool,'frequency')
            point=min(.5,max(-.5,(q(1,1:2)-floor(wh/2)-1)./wh));
        else
            point=min(1,max(0,(q(1,1:2)-.5)./wh));
        end
    end
    function showBrushTrail(firstFrame)
        persistent lastFrame angle
        if isempty(strokePoints)||~any(strcmp(ST.Tool,{'mask','frequency'})), return; end
        if ~firstFrame && ~isempty(lastFrame) && toc(lastFrame)<1/30, return; end
        lastFrame=tic;
        if isempty(angle), angle=linspace(0,2*pi,49); end
        wh=brushImageSize(); points=strokePoints;
        if firstFrame
            tint=theme.AccentLight;
            if strcmp(ST.Tool,'frequency') && strcmp(creativeUI.FrequencyMode.Value,'paint')
                tint=[1 .35 .3]; % Red indicates frequency suppression only.
            end
            brushTrail.Color=tint; brushRing.Color=tint;
        end
        if strcmp(ST.Tool,'frequency')
            center=floor(wh/2)+1; xy=center+points.*wh;
            % Wrap the conjugate partner at Nyquist. Break the line at the seam.
            partner=1+mod(center-points.*wh-1,wh);
            breaks=[false;any(abs(diff(partner,1,1))>wh/2,2)];
            partnerPath=partner; partnerPath(breaks,:)=NaN;
            trail=[xy;nan(1,2);partnerPath]; ends=[xy(end,:);partner(end,:)];
            radii=creativeUI.FrequencyRadius.Value*wh;
        else
            trail=.5+points.*wh; ends=trail(end,:);
            radii=creativeUI.MaskRadius.Value*min(wh)*[1 1];
        end
        circle=[radii(1)*cos(angle(:)) radii(2)*sin(angle(:))];
        ring=ends(1,:)+circle;
        if size(ends,1)>1, ring=[ring;nan(1,2);ends(2,:)+circle]; end
        set(brushTrail,'XData',trail(:,1),'YData',trail(:,2),'Visible','on');
        set(brushRing,'XData',ring(:,1),'YData',ring(:,2),'Visible','on');
        drawnow limitrate nocallbacks;
    end
    function finishStroke()
        if ~strokeActive
            if ~isempty(dragStart)||isfield(cropDrag,'Mode'), stopDrag(); end
            return;
        end
        q=toolPoint(); points=strokePoints;
        if ~isequal(q,points(end,:)), points(end+1,:)=q; end
        tool=ST.Tool; stopDrag();
        switch tool
            case 'mask', paintMask(points,creativeUI.MaskRadius.Value,creativeUI.MaskOpacity.Value,creativeUI.MaskMode.Value);
            case 'frequency', paintFrequency(points,creativeUI.FrequencyRadius.Value,creativeUI.FrequencyOpacity.Value,creativeUI.FrequencyMode.Value);
            case {'tilt','motion'}, setFocus(tool,points(end,:));
        end
    end
    function refreshCreativeOverlay(imageSize)
        maskOverlay.Visible='off'; focusGuide.Visible='off';
        if ST.CropActive||strcmp(ST.ViewMode,'spectrum'), return; end
        h=imageSize(1); w=imageSize(2);
        if ST.ShowMask
            config=ST.Creative; config.MaskEnable=true; M=fl_photo_mask(imageSize,config,maskContext());
            tint=reshape(single(theme.AccentLight),1,1,3);
            maskOverlay.CData=repmat(tint,h,w,1); maskOverlay.AlphaData=.35*M; maskOverlay.XData=[1 w]; maskOverlay.YData=[1 h]; maskOverlay.Visible='on';
        end
        if strcmp(ST.Tool,'tilt'), showFocusPoint(ST.Creative.TiltCenter);
        elseif strcmp(ST.Tool,'motion'), showFocusPoint(ST.Creative.MotionCenter); end
    end
    function showFocusPoint(point)
        h=size(img.CData,1); w=size(img.CData,2); center=.5+point.*[w h];
        if strcmp(ST.Tool,'tilt')
            direction=[cosd(ST.Creative.TiltAngle) sind(ST.Creative.TiltAngle)]*max(h,w);
            normal=[-sind(ST.Creative.TiltAngle) cosd(ST.Creative.TiltAngle)]*ST.Creative.TiltWidth*min(h,w)/2;
            xs=[-direction(1) direction(1) nan]; ys=[-direction(2) direction(2) nan];
            focusGuide.XData=center(1)+[xs-normal(1) xs xs+normal(1)];
            focusGuide.YData=center(2)+[ys-normal(2) ys ys+normal(2)];
        else
            r=.03*min(h,w); focusGuide.XData=center(1)+[-r r nan 0 0]; focusGuide.YData=center(2)+[0 0 nan -r r];
        end
        focusGuide.Visible='on';
    end
    function validateCrop(rect)
        validateattributes(rect,{'numeric'},{'real','finite','vector','numel',4,'integer','positive'});
        if rect(1)+rect(3)-1>size(ST.Working,2)||rect(2)+rect(4)-1>size(ST.Working,1)
            error('FL_photo:cropBounds','选区超出当前照片，请减小尺寸或调整位置。');
        end
    end
    function ratio=cropRatio()
        ratio=ST.CropRatio;
        if ratio==-1, ratio=size(ST.Working,2)/size(ST.Working,1); end
    end
    function beginCrop()
        requirePhoto(); if ST.CropActive, return; end
        ST.Tool='none'; ST.ShowMask=false; stopDrag();
        if strcmp(ST.ViewMode,'spectrum'), ST.ViewMode='result'; viewDrop.Value='result'; end
        cropReturn=struct('Zoom',ST.Zoom,'Center',ST.Center);
        ST.Zoom='fit'; zoomDrop.Value='fit'; ST.CropActive=true;
        selectToolTab('PhotoTabEdit'); resetCropBox(); updateEnabled(); render();
        fig.Pointer='crosshair'; status.Text='裁剪：拖动框内移动、角点缩放；Enter 应用，Esc 取消';
    end
    function resetCropBox()
        w=size(ST.Working,2); h=size(ST.Working,1);
        ratio=cropRatio(); cw=max(1,round(w*.8)); ch=max(1,round(h*.8));
        if ratio>0
            if cw/ch>ratio, cw=max(1,round(ch*ratio)); else, ch=max(1,round(cw/ratio)); end
        end
        ST.CropRect=[floor((w-cw)/2)+1 floor((h-ch)/2)+1 cw ch];
    end
    function setCropRatio(value)
        validateattributes(value,{'numeric'},{'real','finite','scalar'});
        if ~any(value==cropRatios), error('FL_photo:ratio','请选择列表中的裁剪比例。'); end
        ST.CropRatio=value;
        if ~isempty(ratioDrop), ratioDrop.Value=value; end
        if ST.CropActive, resetCropBox(); refreshCropOverlay(); end
        publish();
    end
    function setCropRect(rect)
        requirePhoto();
        if ~ST.CropActive, error('FL_photo:cropInactive','请先开始裁剪。'); end
        validateCrop(rect); r=cropRatio();
        if r>0&&abs(rect(3)-rect(4)*r)>max(1,r)
            error('FL_photo:cropRatio','选区尺寸不符合所选比例；任意尺寸请选择自由裁剪。');
        end
        ST.CropRect=double(rect(:)'); refreshCropOverlay(); publish();
    end
    function cropFieldChanged(index)
        if ~ST.CropActive, return; end
        rect=ST.CropRect; rect(index)=cropFields(index).Value;
        w=size(ST.Working,2); h=size(ST.Working,1); r=cropRatio();
        if index<=2
            rect(1)=max(1,min(w-rect(3)+1,rect(1))); rect(2)=max(1,min(h-rect(4)+1,rect(2)));
        else
            if r>0
                if index==3, rect(4)=max(1,round(rect(3)/r)); else, rect(3)=max(1,round(rect(4)*r)); end
                scale=min([1 w/rect(3) h/rect(4)]); rect(3:4)=max(1,round(rect(3:4)*scale));
            else
                rect(3)=min(w,rect(3)); rect(4)=min(h,rect(4));
            end
            rect(1)=min(rect(1),w-rect(3)+1); rect(2)=min(rect(2),h-rect(4)+1);
        end
        setCropRect(rect);
    end
    function applyCrop()
        if ~ST.CropActive, return; end
        cropPhoto(ST.CropRect);
    end
    function cancelCrop()
        if ~ST.CropActive||ST.Busy, return; end
        ST.CropActive=false; cropDrag=struct(); stopDrag();
        if ~isempty(fieldnames(cropReturn))
            ST.Zoom=cropReturn.Zoom; ST.Center=cropReturn.Center; zoomDrop.Value=ST.Zoom;
        end
        render(); updateEnabled(); publish(); status.Text='已取消裁剪 · 照片未改变';
    end
    function refreshCropOverlay()
        enabled=ST.CropActive&&~isempty(ST.Working);
        set(cropShades,'Visible',onoff(enabled)); cropFrame.Visible=onoff(enabled); cropHandles.Visible=onoff(enabled);
        if ~enabled, return; end
        rect=ST.CropRect; pw=size(ST.Preview,2); ph=size(ST.Preview,1);
        scale=[pw/size(ST.Working,2) ph/size(ST.Working,1)];
        edge=.5+(rect(1:2)-1).*scale; extent=rect(3:4).*scale;
        x=edge(1); y=edge(2); right=x+extent(1); bottom=y+extent(2);
        cropFrame.Position=[edge extent]; cropHandles.XData=[x right right x]; cropHandles.YData=[y y bottom bottom];
        boxes=[.5 .5 pw y-.5; .5 bottom pw ph+.5-bottom; .5 y x-.5 extent(2); right y pw+.5-right extent(2)];
        for j=1:4
            b=boxes(j,:); cropShades(j).XData=[b(1) b(1)+b(3) b(1)+b(3) b(1)];
            cropShades(j).YData=[b(2) b(2) b(2)+b(4) b(2)+b(4)];
            cropFields(j).Value=rect(j);
        end
        cropSizeLabel.Text=sprintf('输出 %d × %d 像素',rect(3),rect(4));
    end
    function point=cropPoint()
        q=ax.CurrentPoint; pw=size(ST.Preview,2); ph=size(ST.Preview,1);
        point=floor((q(1,1:2)-.5).*[size(ST.Working,2)/pw size(ST.Working,1)/ph])+1;
        point=min([size(ST.Working,2) size(ST.Working,1)],max([1 1],point));
    end
    function startCropDrag()
        p=cropPoint(); r=ST.CropRect;
        corners=[r(1) r(2);r(1)+r(3)-1 r(2);r(1)+r(3)-1 r(2)+r(4)-1;r(1) r(2)+r(4)-1];
        pos=ax.InnerPosition; tolerance=10*max(size(ST.Working,2)/max(1,pos(3)),size(ST.Working,1)/max(1,pos(4)));
        [distance,index]=min(sum((corners-p).^2,2));
        if distance<=tolerance^2
            cropDrag=struct('Mode','resize','Anchor',corners(mod(index+1,4)+1,:));
        elseif p(1)>=r(1)&&p(1)<r(1)+r(3)&&p(2)>=r(2)&&p(2)<r(2)+r(4)
            cropDrag=struct('Mode','move','Anchor',p,'Rect',r);
        else
            cropDrag=struct('Mode','resize','Anchor',p);
        end
    end
    function moveCropDrag()
        if ~isfield(cropDrag,'Mode'), return; end
        p=cropPoint(); w=size(ST.Working,2); h=size(ST.Working,1);
        if strcmp(cropDrag.Mode,'move')
            r=cropDrag.Rect; r(1:2)=r(1:2)+p-cropDrag.Anchor;
            r(1)=min(w-r(3)+1,max(1,r(1))); r(2)=min(h-r(4)+1,max(1,r(2)));
        else
            r=fl_photo_crop_rect([h w],cropDrag.Anchor,p,cropRatio());
        end
        ST.CropRect=r; refreshCropOverlay(); publish();
    end
    function keyPress(e)
        focused=fig.CurrentObject;
        if ~isempty(focused) && isprop(focused,'Tag') && any(strcmp(focused.Tag,{'PhotoChatPrompt','PhotoChatTranscript'}))
            if strcmp(focused.Tag,'PhotoChatPrompt') && any(strcmp(e.Key,{'return','enter'})) && ...
                    any(ismember(e.Modifier,{'control','command'})) && strcmp(chatPane.Visible,'on')
                chatUI.Send();
            end
            return;
        end
        if strcmp(e.Key,'s') && any(ismember(e.Modifier,{'control','command'}))
            uiRun(@saveFromButton); return
        end
        modKey=any(ismember(e.Modifier,{'control','command'}));
        if ~ST.Busy && modKey && strcmp(e.Key,'v') && (workspaceTabs.SelectedTab==homePage || workspaceTabs.SelectedTab==photoPage)
            if ~ST.CropActive && ~textFocused(), pasteClipboard(); end
            return
        end
        if ST.Busy||workspaceTabs.SelectedTab~=photoPage, return; end
        if strcmp(e.Key,'escape')&&~strcmp(ST.Tool,'none'), setTool('none'); return; end
        if ST.CropActive
            if strcmp(e.Key,'escape'), cancelCrop(); elseif strcmp(e.Key,'return'), applyCrop(); end
            return;
        end
        if any(strcmp(e.Modifier,'control'))||any(strcmp(e.Modifier,'command'))
            if strcmp(e.Key,'z')&&any(strcmp(e.Modifier,'shift')), redo();
            elseif strcmp(e.Key,'z'), undo();
            elseif strcmp(e.Key,'y'), redo();
            elseif strcmp(e.Key,'c') && ~textFocused() && ~isempty(ST.Original), copyClipboard(); end
        end
    end
    function tf=textFocused()
        h=fig.CurrentObject;
        tf=isa(h,'matlab.ui.control.NumericEditField') || isa(h,'matlab.ui.control.EditField') || isa(h,'matlab.ui.control.TextArea');
    end
    function setZoom(mode)
        mode=char(mode); if ~any(strcmp(mode,{'fit','100'})), error('FL_photo:zoom','未知缩放模式。'); end
        if isempty(ST.Original)||ST.CropActive||strcmp(ST.ViewMode,'spectrum'), return; end
        beginBusy('正在切换查看模式…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        if strcmp(mode,'100'), ensureAutoFull(); end
        ST.Zoom=mode; zoomDrop.Value=mode; render();
        if strcmp(mode,'100')
            status.Text='100% 原图像素 · 拖动照片、滚轮或方向按钮可查看其他区域';
        else
            status.Text='适应窗口 · 缩略预览；细节效果请切换 100% 检查';
        end
    end
    function setView(mode)
        mode=char(mode); if ~any(strcmp(mode,{'original','result','split','removed','enhanced','spectrum'})), error('FL_photo:view','未知对比方式。'); end
        if ST.Busy||ST.CropActive, return; end
        if any(strcmp(mode,{'removed','enhanced'}))&&~isempty(ST.Original)
            beginBusy('正在准备细节检查…'); done=onCleanup(@finishBusy); %#ok<NASGU>
            ensureAutoFull(); ST.Zoom='100'; zoomDrop.Value='100'; ST.Tool='none'; ST.ShowMask=false;
        end
        if ~editorReady, enterEditor(); end
        if strcmp(mode,'spectrum'), ST.Zoom='fit'; zoomDrop.Value='fit'; end
        if strcmp(ST.Tool,'frequency')&&~strcmp(mode,'spectrum'), ST.Tool='none'; end
        if strcmp(mode,'spectrum')&&~strcmp(ST.Tool,'frequency'), ST.Tool='none'; ST.ShowMask=false; end
        if strcmp(mode,'spectrum') && strcmp(activePage,'PhotoTabFrequency') && ~isempty(ST.Original)
            ST.Tool='frequency'; ST.ShowMask=false;
        end
        stopDrag(); ST.ViewMode=mode; viewDrop.Value=mode; updateEnabled(); render();
    end
    function setSplit(value)
        validateattributes(value,{'numeric'},{'scalar','finite','>=',0,'<=',1});
        if ST.Busy||ST.CropActive, return; end
        if ~editorReady, enterEditor(); end
        ST.Split=value; splitSlider.Value=value; splitText.Value=value*100; render();
    end
    function render()
        if isempty(ST.Original), publish(); return; end
        spectrumView=strcmp(ST.ViewMode,'spectrum')&&~ST.CropActive;
        if ~spectrumView && strcmp(ST.Zoom,'fit') && isempty(ST.PreviewResult)
            status.Text='正在生成当前笔触的照片预览…'; drawnow nocallbacks;
            prepareBrushPhoto(); status.Text='照片预览已更新';
        end
        if strcmp(ST.Zoom,'100'), A=ST.Working; B=ST.FullResult; else, A=ST.Preview; B=ST.PreviewResult; end
        if ~isempty(ST.AutoPending) && ~ST.CropActive
            if strcmp(ST.Zoom,'100'), A=ST.FullResult; B=autoFull;
            else, A=ST.PreviewResult; B=autoSmall; end
        end
        if spectrumView
            if isempty(ST.Spectrum), [ST.Spectrum,spectrumBase]=fl_frequency_brush_view(ST.Working,ST.Creative,spectrumBase); end
            img.CData=ST.Spectrum; img.XData=[1 size(ST.Spectrum,2)]; img.YData=[1 size(ST.Spectrum,1)]; img.Visible='on';
            ST.Result=B; welcome.Visible='off'; divider.Visible='off'; maskOverlay.Visible='off'; focusGuide.Visible='off';
            viewHint.Text='亮度频谱 · 中心为直流 · 红色为抑制区域';
            refreshCropOverlay(); refreshViewport(); publish(); return;
        end
        if ST.CropActive
            shown=B; viewHint.Text='拖动选框或角点 · Enter 应用 · Esc 取消';
        else
            switch ST.ViewMode
                case 'original', shown=A; viewHint.Text='处理前';
                case 'result', shown=B; viewHint.Text='处理后';
                case {'removed','enhanced'}
                    if strcmp(ST.Zoom,'100'), d=ST.FullStages; else, d=ST.PreviewStages; end
                    if strcmp(ST.ViewMode,'removed')
                        residual=d.DenoiseResidual; viewHint.Text='去噪前 − 去噪后 · 亮度差 ×4，中灰为零';
                    else
                        residual=d.DetailResidual; viewHint.Text='细节处理后 − 去噪后 · 亮度差 ×4，中灰为零';
                    end
                    shown=repmat(min(1,max(0,.5+4*residual)),1,1,3);
                otherwise
                    shown=B; cut=round(size(A,2)*ST.Split); shown(:,1:cut,:)=A(:,1:cut,:);
                    viewHint.Text='左：处理前    右：处理后';
            end
            if ~isempty(ST.Geometry), viewHint.Text=[viewHint.Text ' · 相同构图']; end
        end
        ST.Result=B; img.CData=shown; img.XData=[1 size(A,2)]; img.YData=[1 size(A,1)]; img.Visible='on';
        welcome.Visible='off';
        if strcmp(ST.ViewMode,'split')&&~ST.CropActive
            divider.XData=[1 1]*(.5+round(size(A,2)*ST.Split)); divider.YData=[.5 size(A,1)+.5]; divider.Visible='on';
        else, divider.Visible='off'; end
        sizeLabel.Text=sprintf('%d × %d',ST.OutputMeta.Width,ST.OutputMeta.Height);
        refreshCropOverlay(); refreshCreativeOverlay(size(A)); refreshViewport(); publish();
    end
    function sizeEditor()
        if ~editorReady||~isvalid(fig), return; end
        width=fig.Position(3);
        if width<760, band='stack'; elseif width<1100, band='compact'; else, band='wide'; end
        if strcmp(band,layoutClass), return; end
        layoutClass=band;
        if strcmp(band,'stack')
            chrome.Body.RowHeight={'3x','2x'};
            chrome.Side.Layout.Row=2; chrome.Side.Layout.Column=1; chrome.Body.ColumnWidth={'1x'};
            chrome.View.Layout.Row=1; chrome.View.Layout.Column=1;
            layout.RowHeight={40,'1x',22}; chrome.Head.RowHeight={'1x'};
            chrome.Head.ColumnWidth={'1x',42,96};
            chrome.Side.RowHeight={0,30,'1x',0}; chrome.Side.RowSpacing=2;
        else
            chrome.Side.Layout.Row=1; chrome.Side.Layout.Column=2;
            chrome.Body.RowHeight={'1x'}; chrome.Side.RowHeight={22,34,'1x',22}; chrome.Side.RowSpacing=6;
            layout.RowHeight={44,'1x',22};
            chrome.Aux.Layout.Column=2; chrome.Aux.Layout.Row=1;
            exportBtn.Layout.Column=3; exportBtn.Layout.Row=1; chrome.Head.RowHeight={'1x'};
            if strcmp(band,'wide')
                chrome.Body.ColumnWidth={'1x',326}; chrome.Head.ColumnWidth={'1x',54,112};
            else
                chrome.Body.ColumnWidth={'1x',274}; chrome.Head.ColumnWidth={'1x',42,96};
            end
        end
        if strcmp(band,'wide')
            chrome.FileGroup.ColumnWidth={96,'1x'};
            chrome.ViewBar.ColumnWidth={132,106,57,'1x',52}; chrome.EditBar.ColumnWidth={68,68,64,'1x',102};
        else
            chrome.FileGroup.ColumnWidth={80,'1x'};
            chrome.ViewBar.ColumnWidth={95,91,44,'1x',48}; chrome.EditBar.ColumnWidth={58,58,58,'1x',86};
        end
    end
    function refreshViewport()
        if ~isempty(landing) && isgraphics(landing)
            fitLanding=getappdata(landing,'FitLanding'); fitLanding();
        end
        sizeEditor();
        if ~isvalid(fig)||isempty(ST.Original), return; end
        if strcmp(ST.ViewMode,'spectrum')
            ax.XLim=[.5 size(img.CData,2)+.5]; ax.YLim=[.5 size(img.CData,1)+.5]; return;
        end
        if strcmp(ST.Zoom,'fit')
            ax.XLim=[.5 size(ST.Preview,2)+.5]; ax.YLim=[.5 size(ST.Preview,1)+.5];
        else
            drawnow limitrate;
            pos=ax.InnerPosition; vw=max(1,pos(3)); vh=max(1,pos(4));
            w=ST.OutputMeta.Width; h=ST.OutputMeta.Height;
            if w<=vw, ST.Center(1)=(w+1)/2; else, ST.Center(1)=min(w+.5-vw/2,max(.5+vw/2,ST.Center(1))); end
            if h<=vh, ST.Center(2)=(h+1)/2; else, ST.Center(2)=min(h+.5-vh/2,max(.5+vh/2,ST.Center(2))); end
            ax.XLim=ST.Center(1)+[-vw vw]/2; ax.YLim=ST.Center(2)+[-vh vh]/2;
        end
    end
    function panPixels(dx,dy)
        if workspaceTabs.SelectedTab~=photoPage||ST.Busy||ST.CropActive||~strcmp(ST.Tool,'none')||~strcmp(ST.Zoom,'100')||isempty(ST.Original), return; end
        ST.Center=ST.Center+[dx dy]; refreshViewport(); publish();
    end
    function startDrag()
        if ST.Busy, return; end
        if ST.CropActive, startCropDrag(); return; end
        if ~strcmp(ST.Tool,'none')
            strokeActive=true; strokePoints=toolPoint(); fig.Pointer='crosshair'; showBrushTrail(true); return;
        end
        if ~strcmp(ST.Zoom,'100'), return; end
        dragStart=fig.CurrentPoint; dragCenter=ST.Center; fig.Pointer='fleur';
    end
    function dragPhoto()
        if ST.Busy, return; end
        if ST.CropActive, moveCropDrag(); return; end
        if strokeActive
            q=toolPoint();
            if norm(q-strokePoints(end,:))>.001
                strokePoints(end+1,:)=q;
                if any(strcmp(ST.Tool,{'tilt','motion'})), showFocusPoint(q); else, showBrushTrail(false); end
            end
            return;
        end
        if isempty(dragStart), return; end
        movement=fig.CurrentPoint-dragStart;
        ST.Center=dragCenter+[-movement(1) movement(2)]; refreshViewport(); publish();
    end
    function stopDrag()
        dragStart=[]; cropDrag=struct(); strokePoints=[]; strokeActive=false;
        if editorReady, brushTrail.Visible='off'; brushRing.Visible='off'; end
        if isvalid(fig)
            if ST.CropActive||~strcmp(ST.Tool,'none'), fig.Pointer='crosshair'; else, fig.Pointer='arrow'; end
        end
    end
    function exportTo(path)
        if isempty(ST.Original), error('FL_photo:empty','请先打开照片。'); end
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪再导出。'); end
        beginBusy('正在准备完整分辨率导出…'); done=onCleanup(@finishBusy); %#ok<NASGU>
        ensureAutoFull(); output=ST.FullResult;
        if ~isempty(ST.AutoPending), output=autoFull; end
        fl_photo_save(path,output,ST.OutputMeta,'Quality',95,'BitDepth',8);
        status.Text=sprintf('已导出 %d × %d 像素：%s',ST.OutputMeta.Width,ST.OutputMeta.Height,path);
    end
    function openDialog()
        openPhotoDialog(false);
    end
    function openPhotoDialog(append)
        [name,folder]=uigetfile({'*.jpg;*.jpeg;*.png;*.tif;*.tiff;*.bmp','照片文件'},'打开照片（可多选）','MultiSelect','on');
        if isequal(name,0), return; end
        paths=fullfile(folder,cellstr(name));
        if append, appendPaths(paths);
        elseif numel(paths)==1 && ~strcmp(activePage,'PhotoTabLooks'), openSingle(paths{1});
        else, openQueue(paths); end
    end
    function exportDialog()
        [~,name]=fileparts(ST.Source);
        [file,folder,choice]=uiputfile({'*.png','PNG 无损照片';'*.jpg','JPEG 照片';'*.tif','TIFF 照片'; ...
            '*.jpg;*.jpeg','JPEG 按文件大小导出（含预览）'}, ...
            '另存为新照片',fullfile(fileparts(ST.Source),[name '_edited.png']));
        if isequal(file,0), return; end
        if choice==4
            FL_jpeg_dialog(currentOutput(),ST.Source,fig.Visible,fullfile(folder,file));
            return
        end
        exportTo(fullfile(folder,file));
    end
    function savePreset(path)
        Spec=ST.Spec; Creative=ST.Creative; Creative.MaskStrokes={}; Creative.MaskEnable=false; Creative.MaskInvert=false; Creative.MaskBase=0;
        Format='FilterLabPhoto-v1'; %#ok<NASGU>
        save(path,'Spec','Creative','Format'); status.Text=['已保存参数：' path];
    end
    function loadPreset(path)
        data=load(path);
        if ~isfield(data,'Spec')||~isfield(data,'Format')||~strcmp(data.Format,'FilterLabPhoto-v1')
            error('FL_photo:preset','请选择 FilterLab 照片版保存的参数文件。');
        end
        if ST.CropActive, error('FL_photo:cropActive','请先应用或取消裁剪。'); end
        creative=fl_creative_spec();
        if isfield(data,'Creative'), creative=fl_creative_spec(data.Creative); end
        % Parameter presets do not replace this photo's spatial mask.
        for key={'MaskStrokes','MaskEnable','MaskBase','MaskInvert','MaskSoftness','MaskTarget'}, creative.(key{1})=ST.Creative.(key{1}); end
        applyState(fl_photo_spec(data.Spec),ST.Geometry,'载入参数预设',true,creative);
    end
    function savePresetDialog()
        [file,folder]=uiputfile('*.mat','保存照片参数','photo-preset.mat');
        if ~isequal(file,0), savePreset(fullfile(folder,file)); end
    end
    function loadPresetDialog()
        [file,folder]=uigetfile('*.mat','载入照片参数');
        if ~isequal(file,0), loadPreset(fullfile(folder,file)); end
    end
    function syncControls()
        keys=fieldnames(ST.Spec);
        for i=1:numel(keys)
            key=keys{i}; if ~isfield(controls,key), continue; end
            controls.(key).Value=ST.Spec.(key);
            if isfield(controls,[key 'Number']), controls.([key 'Number']).Value=ST.Spec.(key); end
        end
        syncCreativeControls();
    end
    function syncCreativeControls()
        keys=fieldnames(creativeUI.Controls);
        for j=1:numel(keys)
            key=keys{j}; h=creativeUI.Controls.(key); h.Value=ST.Creative.(key);
            if isappdata(h,'NumberField'), set(getappdata(h,'NumberField'),'Value',h.Value); end
        end
    end
    function updateEnabled()
        available=~ST.Busy; hasPhoto=~isempty(ST.Original); editing=available&&~ST.CropActive;
        if ~isempty(openBtn), openBtn.Enable=onoff(editing); end
        if ~editorReady
            enterBtn=findobj(landing,'Tag','PhotoEnterEditor');
            if ~isempty(enterBtn), enterBtn.Enable=onoff(editing); end
            return;
        end
        loadPresetBtn.Enable=onoff(editing); savePresetBtn.Enable=onoff(editing);
        resetBtn.Enable=onoff(editing); exportBtn.Enable=onoff(editing&&hasPhoto);
        spatialBtn.Enable=onoff(available);
        viewDrop.Enable=onoff(editing&&hasPhoto); zoomDrop.Enable=onoff(editing&&hasPhoto);
        spectrumView=strcmp(ST.ViewMode,'spectrum');
        splitLabel.Visible=onoff(~spectrumView); splitText.Visible=splitLabel.Visible;
        splitSlider.Visible=onoff(~spectrumView);
        lessonViewButton.Visible=onoff(spectrumView); lessonViewButton.Enable=onoff(available);
        if isfield(creativeUI,'LessonButton'), creativeUI.LessonButton.Enable=onoff(available); end
        splitSlider.Enable=onoff(editing&&hasPhoto&&strcmp(ST.ViewMode,'split')); splitText.Enable=splitSlider.Enable;
        undoBtn.Enable=onoff(editing&&historyIndex>1); redoBtn.Enable=onoff(editing&&historyIndex<numel(history));
        restoreBtn.Enable=onoff(editing&&hasPhoto&&~isempty(ST.Geometry));
        set([cropQuickBtn cropBtn rotateLeftBtn rotateRightBtn flipHBtn flipVBtn],'Enable',onoff(editing&&hasPhoto));
        if ~isempty(ratioDrop), ratioDrop.Enable=onoff(available&&hasPhoto); end
        set([applyCropBtn cancelCropBtn],'Enable',onoff(available&&ST.CropActive));
        set(cropFields,'Enable',onoff(available&&ST.CropActive));
        % Keep the committing pair focusable throughout its synchronous render.
        % Disabling and re-enabling it would blur the thumb after a single key.
        activeSlider=[]; activeField=[];
        if ST.Busy && isappdata(fig,'FlCommittingSlider')
            activeSlider=getappdata(fig,'FlCommittingSlider'); activeField=getappdata(activeSlider,'NumberField');
        end
        keys=fieldnames(controls);
        for i=1:numel(keys)
            h=controls.(keys{i});
            if ~isequal(h,activeSlider) && ~isequal(h,activeField) && isprop(h,'Enable'), h.Enable=onoff(editing); end
        end
        toolDrop.Enable=onoff(editing);
        chatButton.Enable=onoff(editing&&hasPhoto);
        if ~isempty(autoApply)
            autoApply.Enable=onoff(editing&&hasPhoto&&~isempty(ST.AutoPending)&&~strcmp(ST.AutoPending.Goal,'look'));
            autoGoal.Enable=onoff(editing&&hasPhoto);
            if ~isequal(autoStrength,activeSlider)
                autoNumber.Enable=autoGoal.Enable; autoStrength.Enable=autoGoal.Enable;
            end
            if editing&&~isempty(ST.AutoPending), undoBtn.Enable='on'; end
        end
        if ~isempty(lookUI)
            lookUI.Back.Enable=onoff(editing && queueIndex>1);
            lookUI.Next.Enable=onoff(editing && queueIndex<numel(queue));
            lookUI.Add.Enable=onoff(editing); lookUI.Paste.Enable=onoff(editing);
            lookUI.Queue.Text=sprintf('照片 %d / %d',queueIndex,numel(queue));
            for h=[lookUI.Copy lookUI.Recommend lookUI.Chat], h.Enable=onoff(editing&&hasPhoto); end
            lookUI.Apply.Enable=onoff(editing && ~isempty(ST.AutoPending) && strcmp(ST.AutoPending.Goal,'look'));
        end
        keys=fieldnames(creativeUI.Controls);
        for j=1:numel(keys)
            h=creativeUI.Controls.(keys{j}); if isequal(h,activeSlider), continue; end
            h.Enable=onoff(editing);
            if isappdata(h,'NumberField'), set(getappdata(h,'NumberField'),'Enable',h.Enable); end
        end
        for name={'FrequencyRadius','FrequencyOpacity','MaskRadius','MaskOpacity'}
            if isfield(creativeUI,name{1})
                h=creativeUI.(name{1}); h.Enable=onoff(editing); set(getappdata(h,'NumberField'),'Enable',h.Enable);
            end
        end
        set(creativeUI.Buttons,'Enable',onoff(editing&&hasPhoto));
        zoomDrop.Enable=onoff(editing&&hasPhoto&&~strcmp(ST.ViewMode,'spectrum'));
        if isfield(controls,'LumaDenoise')
            for noiseKey={'LumaDenoise','ColorDenoise'}
                h=controls.(noiseKey{1}); if isequal(h,activeSlider), continue; end
                h.Enable=onoff(editing&&~ST.Spec.AutoNoise); controls.([noiseKey{1} 'Number']).Enable=h.Enable;
            end
        end
        enablePan=onoff(editing&&hasPhoto&&strcmp(ST.Zoom,'100'));
        panButtons=[leftBtn rightBtn upBtn downBtn]; set(panButtons,'Enable',enablePan);
        showPan=hasPhoto&&strcmp(ST.Zoom,'100')&&~spectrumView;
        set(panButtons,'Visible',onoff(showPan));
        if showPan, chrome.Nav.ColumnWidth={28,28,28,28,'1x',95};
        else, chrome.Nav.ColumnWidth={0,0,0,0,'1x',95}; end
        if historyIndex>0
            historyLabel.Text=sprintf('%s · %d 步可撤销',history{historyIndex}.Label,historyIndex-1);
        else, historyLabel.Text='打开照片开始编辑'; end
    end
    function v=onoff(flag)
        if flag, v='on'; else, v='off'; end
    end
    function updateBrushUI()
        if ~isfield(creativeUI,'FrequencyStatus'), return; end
        n=numel(ST.Creative.FrequencyStrokes); hasPhoto=~isempty(ST.Original);
        if ~hasPhoto, phase='请先打开照片';
        elseif isempty(ST.PreviewResult)&&~ST.FullValid, phase='照片效果待更新';
        else, phase='照片效果已更新'; end
        statusText=sprintf('%d 笔 · %s',n,phase);
        if ~strcmp(creativeUI.FrequencyStatus.Text,statusText), creativeUI.FrequencyStatus.Text=statusText; end
        if ~hasPhoto, hint='可以先打开下方教程，练习观察频谱。';
        elseif ~strcmp(ST.ViewMode,'spectrum'), hint='选择「绘制频谱」继续修改笔触。';
        elseif strcmp(creativeUI.FrequencyMode.Value,'erase'), hint='在红色区域拖动，恢复相应的频率。';
        else, hint='在亮点或纹理上拖动，松开抑制该频率。'; end
        if ~strcmp(creativeUI.BrushHint.Text,hint), creativeUI.BrushHint.Text=hint; end
        buttons=[creativeUI.SpectrumButton creativeUI.PhotoButton];
        names={'绘制频谱','查看照片效果'}; modes={'spectrum','result'};
        for i=1:2
            caption=names{i}; bg=theme.Button; fg=C.text; weight='normal';
            if hasPhoto && strcmp(ST.ViewMode,modes{i})
                caption=['✓  ' caption]; bg=theme.Accent; fg=theme.White; weight='bold';
            end
            if ~strcmp(buttons(i).Text,caption)
                set(buttons(i),'Text',caption,'BackgroundColor',bg,'FontColor',fg,'FontWeight',weight);
            end
        end
        creativeUI.ClearButton.Enable=onoff(~ST.Busy && ~ST.CropActive && n>0 && hasPhoto);
    end
    function publish()
        updateBrushUI();
        ST.QueueIndex=queueIndex; ST.QueueCount=numel(queue); ST.LookAdvice=advice;
        ST.HistoryIndex=historyIndex; ST.HistoryLabels=cellfun(@(s)s.Label,history,'UniformOutput',false);
        ST.CanUndo=historyIndex>1; ST.CanRedo=historyIndex<numel(history);
        if ~isempty(noiseLabel)&&isfield(ST.Info,'Noise')
            n=ST.Info.Noise;
            noiseLabel.Text=sprintf('亮度噪声估计 ≈ %.2f / 255（可信度：%s）\n有效亮度 / 色彩去噪：%.2f / %.2f\n有效锐化阈值：%.3f', ...
                n.SigmaLuma*255,n.Confidence,ST.Info.EffectiveLumaDenoise,ST.Info.EffectiveColorDenoise,ST.Info.EffectiveThreshold);
        end
        if isvalid(fig), setappdata(fig,'PhotoState',ST); end
    end
    function closeApp()
        if ST.Busy, status.Text='正在处理，请等待完成后关闭窗口。'; return; end
        if ~isempty(spatialPanel)&&isvalid(spatialPanel)
            other=getappdata(spatialPanel,'SpatialState'); if other.Busy, return; end
            course=findall(spatialPanel,'Tag','AssignmentWorkspace');
            if ~isempty(course)
                other=getappdata(course,'AssignmentState'); if other.Busy, return; end
            end
        end
        if ~isempty(extendedPanel)&&isvalid(extendedPanel)
            for name={'Extensions','FreqTools','Dehaze'}
                view=findall(extendedPanel,'Tag',[name{1} 'Workspace']);
                if isempty(view), continue; end
                other=getappdata(view,[name{1} 'State']);
                if isstruct(other) && isfield(other,'Busy') && other.Busy, return; end
            end
        end
        delete(fig);
    end
end
