function panes = fl_extended_panes(workspace,controlsParent,names,tag,onSelect)
%FL_EXTENDED_PANES Keep each tool's controls and results mounted when switching.
t = fl_photo_theme();
if isempty(controlsParent)
    body = uigridlayout(workspace,[1 2],'ColumnWidth',{248,'1x'}, ...
        'Padding',[14 12 14 12],'BackgroundColor',t.Paper);
    rail = uigridlayout(body,[3 1],'RowHeight',{24,32,'1x'}, ...
        'Padding',[12 12 12 12],'BackgroundColor',t.Panel);
    uilabel(rail,'Text','处理工具','FontColor',t.AccentLight,'FontWeight','bold');
    choice = uidropdown(rail,'Items',names,'ItemsData',1:numel(names), ...
        'BackgroundColor',t.Input,'FontColor',t.Ink, ...
        'ValueChangedFcn',@(s,~)onSelect(s.Value));
    controlsParent = stack(rail,t.Panel);
    outputParent = stack(body,t.Paper);
else
    choice = [];
    outputParent = workspace;
end
result = uigridlayout(outputParent,[2 1],'RowHeight',{'1x',24}, ...
    'RowSpacing',3,'Padding',[0 0 0 0],'BackgroundColor',t.Paper);
viewer = stack(result,t.Paper);
status = uilabel(result,'Text','','FontColor',t.Muted,'Tag',[tag 'Status']);
side = gobjects(1,numel(names)); pages = gobjects(1,numel(names));
for k = 1:numel(names)
    side(k) = stack(controlsParent,t.Panel);
    side(k).Visible = 'off';
    side(k).Layout.Row = 1; side(k).Layout.Column = 1;
    pages(k) = stack(viewer,t.Paper);
    pages(k).Visible = 'off';
    pages(k).Layout.Row = 1; pages(k).Layout.Column = 1;
end
panes = struct('Side',side,'Pages',pages,'Status',status,'Select',@select);

    function select(id)
        set(side,'Visible','off'); set(pages,'Visible','off');
        side(id).Visible = 'on'; pages(id).Visible = 'on';
        if ~isempty(choice), choice.Value = id; end
    end
end

function grid = stack(parent,color)
grid = uigridlayout(parent,[1 1],'Padding',[0 0 0 0],'BackgroundColor',color);
end
