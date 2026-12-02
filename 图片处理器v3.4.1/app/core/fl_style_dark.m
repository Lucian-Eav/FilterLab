function fl_style_dark(root)
%FL_STYLE_DARK Apply the studio palette to UI chrome without recoloring data.
t = fl_photo_theme();
host = ancestor(root,'figure','toplevel');
if isa(root,'matlab.ui.Figure'), host = root; end
if ~isempty(host) && isprop(host,'Theme') && ~strcmpi(host.Theme.BaseColorStyle,'dark')
    theme(host,'dark');
end
nodes = findall(root);
for k = 1:numel(nodes)
    obj = nodes(k);
    switch obj.Type
        case {'figure','uifigure'}
            obj.Color = t.Paper;
        case {'uigridlayout','uipanel'}
            obj.BackgroundColor = t.Panel;
            if isprop(obj,'ForegroundColor'), obj.ForegroundColor = t.Ink; end
        case 'uitab'
            obj.BackgroundColor = t.Paper;
            if isprop(obj,'ForegroundColor'), obj.ForegroundColor = t.Ink; end
            if isprop(obj,'FontColor'), obj.FontColor = t.Ink; end
        case 'uitabgroup'
            if isprop(obj,'BackgroundColor'), obj.BackgroundColor = t.Paper; end
            if isprop(obj,'FontColor'), obj.FontColor = t.White; end
        case 'uitable'
            obj.BackgroundColor = [t.Panel; t.Input];
            obj.ForegroundColor = t.Ink;
        case {'uidropdown','uieditfield','uinumericeditfield','uitextarea','uispinner','uilistbox'}
            obj.BackgroundColor = t.Input;
            obj.FontColor = t.Ink;
        case {'uibutton','uistatebutton'}
            if ~isequal(obj.BackgroundColor,t.Accent), obj.BackgroundColor = t.Button; end
            obj.FontColor = t.White;
        case {'uilabel','uicheckbox','uiradiobutton','uislider'}
            obj.FontColor = t.Ink;
        case {'axes','uiaxes'}
            obj.Color = t.Canvas;
            obj.XColor = t.Muted;
            obj.YColor = t.Muted;
            obj.Title.Color = t.Ink;
            obj.XLabel.Color = t.Muted;
            obj.YLabel.Color = t.Muted;
            obj.GridColor = t.Muted;
        case 'legend'
            obj.Color = t.Panel;
            obj.TextColor = t.Ink;
            obj.EdgeColor = t.Rule;
    end
end
end
