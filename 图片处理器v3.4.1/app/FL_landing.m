function [root,openButton] = FL_landing(parent,openPhoto,enterEditor,openTask)
%FL_LANDING Start a photo or choose a tool from the task directory.
t=fl_photo_theme(); font='Microsoft YaHei UI'; rowColor=[18 18 18]/255;
[groups,tasks]=fl_task_catalog();
root=uipanel(parent,'BorderType','none','BackgroundColor',t.Paper,'Tag','PhotoStart');
root.Layout.Row=[1 2]; root.Layout.Column=1; root.AutoResizeChildren='off';
page=grid(root,[3 1]); page.RowHeight={138,1,'1x'}; page.RowSpacing=14;
intro=grid(page,[2 3]); intro.ColumnWidth={146,134,'1x'}; intro.RowHeight={'1x',42}; intro.ColumnSpacing=10;
heading=caption(intro,'图像工作室',29); heading.FontWeight='bold'; heading.Tag='PhotoStartTitle';
heading.Layout.Row=1; heading.Layout.Column=[1 2];
openButton=action(intro,'打开照片…','PhotoOpen',openPhoto); openButton.Layout.Row=2; openButton.Layout.Column=1;
openButton.BackgroundColor=t.Accent; openButton.FontWeight='bold';
draft=action(intro,'继续草稿','HomeGoDrafts',@()openTask('Drafts')); draft.Layout.Row=2; draft.Layout.Column=2;
paths=fl_app_paths(); art=uiimage(intro,'ImageSource',fullfile(paths.Assets,'signal-atlas.png'), ...
    'ScaleMethod','fit','BackgroundColor',t.Paper,'Tag','HomeSignalArt'); art.Layout.Row=[1 2]; art.Layout.Column=3;
uipanel(page,'BorderType','none','BackgroundColor',[.18 .18 .18]);
directory=grid(page,[2 2]); directory.RowHeight={34,'1x'}; directory.ColumnWidth={162,'1x'}; directory.ColumnSpacing=32;
navTitle=caption(directory,'工具分类',14); navTitle.Layout.Row=1; navTitle.Layout.Column=1;
listTitle=caption(directory,groups(1).Name,20); listTitle.FontWeight='bold'; listTitle.Layout.Row=1; listTitle.Layout.Column=2;
navigation=grid(directory,[4 1]); navigation.Layout.Row=2; navigation.Layout.Column=1;
navigation.RowHeight={40,40,40,40}; navigation.RowSpacing=7;
stage=grid(directory,[1 1]); stage.Layout.Row=2; stage.Layout.Column=2;
views=gobjects(1,numel(groups)); picks=gobjects(1,numel(groups)); selected=0;
for j=1:numel(groups)
    key=groups(j).Key; picks(j)=action(navigation,groups(j).Name,['HomeGroup' key],@()selectGroup(key));
    picks(j).Layout.Row=j; picks(j).Layout.Column=1;
end
selectGroup(groups(1).Key); setappdata(root,'FitLanding',@fit);
setappdata(root,'LandingActions',struct('SelectGroup',@selectGroup,'GetSelected',@getSelected));
fit(); root.SizeChangedFcn=@(~,~)fit();
    function g=grid(p,dims)
        g=uigridlayout(p,dims,'Padding',[0 0 0 0],'ColumnSpacing',0,'RowSpacing',0,'BackgroundColor',t.Paper);
    end
    function h=caption(p,s,sz)
        h=uilabel(p,'Text',s,'FontName',font,'FontSize',sz,'FontColor',t.Ink);
    end
    function h=action(p,s,tag,cb)
        h=uibutton(p,'Text',s,'FontName',font,'FontSize',14,'FontColor',t.White,'BackgroundColor',t.Button, ...
            'Tag',tag,'ButtonPushedFcn',@(~,~)cb());
    end
    function runItem(key)
        if strcmp(key,'Editor'), enterEditor(); else, openTask(key); end
    end
    function key=getSelected()
        key=groups(selected).Key;
    end
    function selectGroup(key)
        idx=find(strcmp({groups.Key},key),1); assert(~isempty(idx),'未知任务分类');
        if selected==idx, return; end
        if ~isgraphics(views(idx))
            items=tasks(strcmp({tasks.Group},key)); pane=grid(stage,[numel(items) 1]); pane.Layout.Row=1; pane.Layout.Column=1;
            pane.Scrollable='on'; pane.RowSpacing=4; pane.RowHeight=repmat({48},1,numel(items)); pane.Tag=['HomeTasks' key];
            for m=1:numel(items)
                item=items(m); tag=['HomeGo' item.Key]; if strcmp(item.Key,'Editor'), tag='PhotoEnterEditor'; end
                b=action(pane,['   ' item.Name],tag,@()runItem(item.Key)); b.Layout.Row=m;
                b.HorizontalAlignment='left'; b.FontSize=16; b.BackgroundColor=rowColor; b.Tooltip=item.Description;
            end
            views(idx)=pane;
        end
        if selected>0, views(selected).Visible='off'; picks(selected).BackgroundColor=rowColor; picks(selected).FontWeight='normal'; end
        if selected==0, for k=1:numel(picks), picks(k).BackgroundColor=rowColor; end, end
        selected=idx; views(idx).Visible='on'; picks(idx).BackgroundColor=t.Accent; picks(idx).FontWeight='bold'; listTitle.Text=groups(idx).Name;
    end
    function fit()
        width=root.Position(3); height=root.Position(4); slim=width<720;
        gutter=max(16,round((width-1100)/2)); page.Padding=[gutter 12 gutter 12];
        if slim
            art.Visible='off'; directory.ColumnWidth={'1x'}; directory.RowHeight={36,34,'1x'};
            navTitle.Visible='off'; navigation.Layout.Row=1; navigation.Layout.Column=1;
            listTitle.Layout.Row=2; listTitle.Layout.Column=1; stage.Layout.Row=3; stage.Layout.Column=1;
            navigation.ColumnWidth=repmat({'1x'},1,4); navigation.ColumnSpacing=4; navigation.RowHeight={'1x'};
            for k=1:4, picks(k).Layout.Row=1; picks(k).Layout.Column=k; end
        else
            art.Visible='on'; directory.ColumnWidth={162,'1x'}; directory.RowHeight={34,'1x'};
            navTitle.Visible='on'; navigation.Layout.Row=2; navigation.Layout.Column=1;
            listTitle.Layout.Row=1; listTitle.Layout.Column=2; stage.Layout.Row=2; stage.Layout.Column=2;
            navigation.RowHeight={40,40,40,40}; navigation.ColumnWidth={'1x'};
            for k=1:4, picks(k).Layout.Column=1; picks(k).Layout.Row=k; end
        end
        if slim || height<600, page.RowHeight={96,1,'1x'}; else, page.RowHeight={138,1,'1x'}; end
    end
end
