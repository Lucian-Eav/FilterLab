function u=FL_look_panel(parent,t,cb)
% Actual photo thumbnails share the editor's style preview callback.
names=fl_looks('names'); count=numel(names); cols=3; rows=ceil(count/cols);
frame=uigridlayout(parent,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Panel);
host=uipanel(frame,'BorderType','none','BackgroundColor',t.Panel,'AutoResizeChildren','off');
stack=uigridlayout(host,[1 1],'Padding',[0 0 0 0],'BackgroundColor',t.Panel);
g=uigridlayout(stack,[9 1],'Padding',[2 3 5 3],'RowSpacing',4, ...
    'RowHeight',{24,26,32,24,32,28,180,28,28},'BackgroundColor',t.Panel,'Scrollable','on');
g.Layout.Row=1; g.Layout.Column=1;
u.Queue=uilabel(g,'Text','当前照片','Tag','PhotoLookQueue','FontColor',t.Muted);
nav=row(g,3); u.Back=btn(nav,'上一张','PhotoLookBack',cb.Back);
u.Next=btn(nav,'下一张','PhotoLookNext',cb.Next);
u.More=btn(nav,'加入照片…','PhotoLookAdd',cb.Add);
u.Chat=btn(g,'与这张照片对话…','PhotoLookChat',cb.Chat);
u.Subject=uilabel(g,'Text','打开照片以识别主题','Tag','PhotoLookSubject','FontColor',t.Ink,'FontWeight','bold');
u.Recommend=btn(g,'使用推荐参数','PhotoLookRecommend',cb.Recommend);
fields=row(g,4); fields.ColumnWidth={'fit','1x','fit','1x'};
uilabel(fields,'Text','强度 %','FontColor',t.Ink);
u.Strength=uieditfield(fields,'numeric','Limits',[0 100],'Value',75,'Tag','PhotoLookStrength', ...
    'ValueDisplayFormat','%.0f','ValueChangedFcn',@(~,~)cb.Adjust());
uilabel(fields,'Text','曝光 EV','FontColor',t.Ink);
u.EV=uieditfield(fields,'numeric','Limits',[-1 1],'Tag','PhotoLookEV','ValueDisplayFormat','%+.2f', ...
    'ValueChangedFcn',@(~,~)cb.Adjust());
tiles=uigridlayout(g,[rows cols],'RowHeight',repmat({72},1,rows),'ColumnWidth',repmat({'1x'},1,cols), ...
    'Padding',[0 0 4 0],'RowSpacing',4,'ColumnSpacing',4,'BackgroundColor',t.Panel, ...
    'Scrollable','on','Tag','PhotoLookGallery');
u.Pictures=gobjects(1,count); u.Captions=gobjects(1,count);
for k=1:count
    tile=uigridlayout(tiles,[2 1],'RowHeight',{'1x',21},'Padding',[1 1 1 1], ...
        'RowSpacing',1,'BackgroundColor',t.Button);
    u.Pictures(k)=uiimage(tile,'ScaleMethod','fit','Tag',sprintf('PhotoLookThumb%d',k), ...
        'Tooltip',names{k},'ImageClickedFcn',@(~,~)cb.Pick(k));
    u.Captions(k)=btn(tile,names{k},sprintf('PhotoLookPreset%d',k),@()cb.Pick(k));
    u.Captions(k).FontSize=11;
end
u.Apply=btn(g,'应用风格','PhotoLookApply',cb.Apply);
clip=row(g,2); u.Copy=btn(clip,'复制图片','PhotoLookCopy',cb.Copy);
u.Paste=btn(clip,'粘贴图片','PhotoLookPaste',cb.Paste);
host.SizeChangedFcn=@(~,~)fit(); fit();
    function fit()
        wh=host.Position(3:4);
        g.RowHeight{7}=max(144,floor(wh(2))-258);
        next=max(2,min(6,floor((wh(1)-18)/90)));
        if next==cols, return; end
        cols=next; rows=ceil(count/cols);
        for n=1:count
            cellPanel=u.Pictures(n).Parent;
            cellPanel.Layout.Row=ceil(n/cols); cellPanel.Layout.Column=1+mod(n-1,cols);
        end
        tiles.RowHeight=repmat({72},1,rows);
        tiles.ColumnWidth=repmat({'1x'},1,cols);
    end
    function h=btn(where,text,tag,fn)
        h=uibutton(where,'Text',text,'Tag',tag,'FontColor',t.Ink,'BackgroundColor',t.Button, ...
            'ButtonPushedFcn',@(~,~)fn());
    end
    function h=row(where,n)
        h=uigridlayout(where,[1 n],'Padding',[0 0 0 0],'ColumnSpacing',4,'BackgroundColor',t.Panel);
    end
end
