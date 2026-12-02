function fl_extended_axes(ax)
%FL_EXTENDED_AXES Apply studio colours after MATLAB plotting resets the axes.
t = fl_photo_theme();
ax.Color = t.Canvas;
ax.XColor = t.Muted; ax.YColor = t.Muted;
ax.GridColor = t.Rule; ax.GridAlpha = .6;
ax.Title.Color = t.Ink; ax.XLabel.Color = t.Muted; ax.YLabel.Color = t.Muted;
if ~isempty(ax.Legend)
    ax.Legend.Color = t.Panel; ax.Legend.TextColor = t.Ink;
    ax.Legend.EdgeColor = t.Rule;
end
if ~isempty(ax.Toolbar), ax.Toolbar.Visible = 'off'; end
end
