function win=FL_jpeg_dialog(X,source,visible,chosenPath,maxBytes)
% A candidate is an immutable snapshot of the encoded file shown on screen.
if nargin<4, chosenPath=''; end
if nargin<5, maxBytes=500*1024; end
t=fl_photo_theme();
win=uifigure('Name','按大小导出 JPEG','Visible','off','Color',t.Panel,'Tag','PhotoBudgetDialog','Position',[150 110 680 590]);
g=uigridlayout(win,[4 1],'RowHeight',{35,'1x',32,35},'Padding',[14 14 14 14],'BackgroundColor',t.Panel);
bar=uigridlayout(g,[1 4],'ColumnWidth',{'fit',85,'1x',96},'Padding',[0 0 0 0],'BackgroundColor',t.Panel);
uilabel(bar,'Text','上限 / KiB','FontColor',t.Ink);
limit=uieditfield(bar,'numeric','Limits',[.001 1e7],'Value',maxBytes/1024,'Tag','PhotoJPEGKiB', ...
    'Tooltip','1 KiB = 1024 字节','ValueChangedFcn',@(~,~)invalidate());
resize=uicheckbox(bar,'Text','必要时缩小尺寸','Value',true,'FontColor',t.Ink,'ValueChangedFcn',@(~,~)invalidate());
previewBtn=uibutton(bar,'Text','计算预览','ButtonPushedFcn',@(~,~)preview());
photo=uiimage(g,'ScaleMethod','fit','Tag','PhotoJPEGCandidate');
note=uilabel(g,'Text','','FontColor',t.Ink,'Tag','PhotoJPEGDetails');
saveBtn=uibutton(g,'Text','保存此 JPEG…','Enable','off','ButtonPushedFcn',@(~,~)write());
candidate=[]; win.Visible=visible; preview();
    function invalidate()
        candidate=[]; photo.ImageSource=''; saveBtn.Enable='off'; note.Text='上限已修改，请重新计算预览。';
    end
    function preview()
        invalidate(); note.Text='正在编码并测量文件…'; previewBtn.Enable='off'; drawnow nocallbacks;
        try
            candidate=fl_jpeg_budget(X,max(1,floor(limit.Value*1024)),resize.Value);
            photo.ImageSource=uint8(255*fl_photo_resize(single(candidate.Preview)/255,900));
            note.Text=sprintf('%d / %d 字节  ·  %.1f KiB  ·  %d × %d 像素  ·  JPEG 质量 %d', ...
                candidate.ByteCount,candidate.Limit,candidate.ByteCount/1024,candidate.Width,candidate.Height,candidate.Quality);
            saveBtn.Enable='on';
        catch ex
            note.Text=ex.message;
        end
        previewBtn.Enable='on';
    end
    function write()
        destination=chosenPath;
        if isempty(destination)
            [folder,name]=fileparts(source);
            [chosen,location]=uiputfile({'*.jpg','JPEG'},'保存已预览的 JPEG',fullfile(folder,[name '_edited.jpg']));
            if isequal(chosen,0), return; end
            destination=fullfile(location,chosen);
        end
        try, fl_jpeg_write(destination,candidate); delete(win);
        catch ex, note.Text=ex.message; chosenPath=''; end
    end
end
