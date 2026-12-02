function [root,openButton] = FL_landing(parent,openPhoto,enterEditor,openTask)
%FL_LANDING Task-based starting page with direct access to the full catalog.
t = fl_photo_theme();
font = 'Microsoft YaHei UI';
[groups,tasks] = fl_task_catalog();
root = uipanel(parent,'BorderType','none','BackgroundColor',t.Paper,'Tag','PhotoStart');
root.Layout.Row = [1 2]; root.Layout.Column = 1; root.AutoResizeChildren='off';
page = uigridlayout(root,[4 1],'RowHeight',{204,30,36,'1x'}, ...
    'Padding',[20 12 20 8],'RowSpacing',10,'BackgroundColor',t.Paper);
hero = uigridlayout(page,[1 2],'ColumnWidth',{'1x','1.06x'}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',0,'BackgroundColor',t.Panel);
intro = uigridlayout(hero,[4 1],'RowHeight',{25,51,30,36}, ...
    'Padding',[24 16 10 12],'RowSpacing',6,'BackgroundColor',t.Panel);
caption=introLabel('FILTERLAB    /    3.4.1',1,15,t.AccentLight,'bold');
caption.FontName='Segoe UI Semibold';
heading=introLabel('图像工作室',2,37,t.Ink,'bold'); heading.Tag='PhotoStartTitle';
hint=introLabel('打开照片开始编辑，或继续上次保存的工作。',3,14,t.Muted,'normal');
hint.Tag='PhotoStartHint';
buttons=uigridlayout(intro,[1 3],'ColumnWidth',{118,118,'1x'}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',8,'BackgroundColor',t.Panel);
buttons.Layout.Row=4;
openButton=uibutton(buttons,'Text','打开照片…','Tag','PhotoOpen','FontName',font, ...
    'FontSize',14,'FontWeight','bold','FontColor',t.White,'BackgroundColor',t.Accent, ...
    'ButtonPushedFcn',@(~,~)openPhoto());
uibutton(buttons,'Text','继续草稿','Tag','HomeGoDrafts','FontName',font, ...
    'FontSize',14,'FontColor',t.Ink,'BackgroundColor',t.Button, ...
    'ButtonPushedFcn',@(~,~)openTask('Drafts'));
paths=fl_app_paths();
art=uiimage(hero,'ImageSource',fullfile(paths.Assets,'signal-atlas.png'),'ScaleMethod','fill', ...
    'BackgroundColor',t.Paper,'Tooltip','波形曲面与离散采样点','Tag','HomeSignalArt');
art.Layout.Column=2;
label=uilabel(page,'Text','选择要做的事','FontName',font,'FontSize',21, ...
    'FontWeight','bold','FontColor',t.Ink); label.Layout.Row=2;
bar=uigridlayout(page,[1 5],'ColumnWidth',{130,130,130,130,'1x'}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',7,'BackgroundColor',t.Paper);
bar.Layout.Row=3;
picks=gobjects(1,numel(groups)); views=gobjects(1,numel(groups));
stage=uigridlayout(page,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
stage.Layout.Row=4; selected=0; cardColumns=2;
for j=1:numel(groups)
    group=groups(j);
    picks(j)=uibutton(bar,'Text',group.Name,'Tag',['HomeGroup' group.Key],'FontName',font, ...
        'FontSize',14,'FontColor',t.Muted,'BackgroundColor',t.Button, ...
        'ButtonPushedFcn',@(~,~)selectGroup(group.Key));
    picks(j).Layout.Column=j;
end
setappdata(root,'FitLanding',@fit);
setappdata(root,'LandingActions',struct('SelectGroup',@selectGroup,'GetSelected',@getSelected));
selectGroup('make'); fit();
root.SizeChangedFcn=@(~,~)fit();
    function buildGroup(idx)
    group=groups(idx);
    groupTasks=tasks(strcmp({tasks.Group},group.Key));
    pane=uigridlayout(stage,[ceil(numel(groupTasks)/cardColumns) cardColumns],'Padding',[1 1 4 2], ...
        'ColumnWidth',repmat({'1x'},1,cardColumns),'RowHeight',repmat({71},1,ceil(numel(groupTasks)/cardColumns)), ...
        'ColumnSpacing',9,'RowSpacing',8,'Scrollable','on','BackgroundColor',t.Paper, ...
        'Visible','off','Tag',['HomeTasks' group.Key]);
    pane.Layout.Row=1; pane.Layout.Column=1; views(idx)=pane;
    groupCards=gobjects(1,numel(groupTasks));
    for k=1:numel(groupTasks)
        item=groupTasks(k);
        tile=uigridlayout(pane,[2 2],'RowHeight',{25,20},'ColumnWidth',{'1x',74}, ...
            'Padding',[14 8 10 7],'RowSpacing',3,'ColumnSpacing',4,'BackgroundColor',t.Panel);
        tile.Layout.Row=ceil(k/cardColumns); tile.Layout.Column=mod(k-1,cardColumns)+1; groupCards(k)=tile;
        label=uilabel(tile,'Text',item.Name,'FontName',font,'FontSize',16,'FontWeight','bold','FontColor',t.Ink);
        label.Layout.Row=1; label.Layout.Column=1;
        label=uilabel(tile,'Text',item.Description,'FontName',font,'FontSize',12,'FontColor',t.Muted);
        label.Layout.Row=2; label.Layout.Column=1; label.Tooltip=item.Description;
        action=uibutton(tile,'Text','进入  ›','Tag',['HomeGo' item.Key], ...
            'FontName',font,'FontSize',13,'FontColor',t.AccentLight,'BackgroundColor',t.Button, ...
            'Tooltip',item.Name,'ButtonPushedFcn',@(~,~)runItem(item.Key));
        action.Layout.Column=2; action.Layout.Row=[1 2];
        if strcmp(item.Key,'Editor'), action.Tag='PhotoEnterEditor'; end
    end
    setappdata(pane,'TaskCards',groupCards);
    end
    function label=introLabel(text,row,sz,col,bold)
        label=uilabel(intro,'Text',text,'FontName',font,'FontSize',sz,'FontColor',col,'FontWeight',bold);
        label.Layout.Row=row; label.Layout.Column=1;
    end
    function runItem(key)
        if strcmp(key,'Editor'), enterEditor(); else, openTask(key); end
    end
    function key=getSelected()
        key=groups(selected).Key;
    end
    function selectGroup(key)
        idx=find(strcmp({groups.Key},key),1); if isempty(idx), error('FilterLab:HomeGroup','未知任务类别：%s',key); end
        if idx==selected, return; end
        if ~isgraphics(views(idx)), buildGroup(idx); end
        if selected>0
            views(selected).Visible='off'; picks(selected).BackgroundColor=t.Button;
            picks(selected).FontColor=t.Muted; picks(selected).FontWeight='normal';
        end
        selected=idx; views(idx).Visible='on'; picks(idx).BackgroundColor=t.Accent;
        picks(idx).FontColor=t.White; picks(idx).FontWeight='bold';
    end
    function fit()
        width=root.Position(3); height=root.Position(4);
        if width<820, cols=1; else, cols=2; end
        if cols~=cardColumns
            for n=1:numel(views)
                if ~isgraphics(views(n)), continue; end
                cards=getappdata(views(n),'TaskCards');
                for m=1:numel(cards)
                    cards(m).Layout.Column=mod(m-1,cols)+1; cards(m).Layout.Row=ceil(m/cols);
                end
                views(n).ColumnWidth=repmat({'1x'},1,cols);
                views(n).RowHeight=repmat({71},1,ceil(numel(cards)/cols));
            end
            cardColumns=cols;
        end
        if width<650
            art.Visible='off'; hero.ColumnWidth={'1x',0};
            bar.ColumnWidth={'1x','1x','1x','1x',0}; page.Padding=[8 6 8 4];
        else
            art.Visible='on'; hero.ColumnWidth={'1x','1.06x'};
            bar.ColumnWidth={130,130,130,130,'1x'}; page.Padding=[20 12 20 8];
        end
        if height<570
            page.RowHeight={135,25,32,'1x'}; page.RowSpacing=6;
            intro.Padding=[14 5 8 5]; intro.RowHeight={18,34,22,30}; intro.RowSpacing=3;
            heading.FontSize=26; caption.FontSize=12;
        else
            page.RowHeight={204,30,36,'1x'}; page.RowSpacing=10;
            intro.Padding=[24 16 10 12]; intro.RowHeight={25,51,30,36}; intro.RowSpacing=6;
            heading.FontSize=37; caption.FontSize=15;
        end
    end
end
