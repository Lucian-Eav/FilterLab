function [root,openButton,enterButton] = FL_landing(parent,openPhoto,enterEditor,openTask)
%FL_LANDING Two entry points into the photo studio and its experiment directory.
t = fl_photo_theme();
ink = t.Ink; paper = t.Paper; secondary = t.Muted;
root = uipanel(parent,'BorderType','none','BackgroundColor',paper,'Tag','PhotoStart');
root.AutoResizeChildren='off';
root.Layout.Row = [1 2];
stack = uigridlayout(root,[1 1],'Padding',[0 0 0 0],'BackgroundColor',paper);
home = uigridlayout(stack,[1 2],'ColumnWidth',{'1.05x','1x'},'Padding',[0 0 0 0], ...
    'ColumnSpacing',0,'BackgroundColor',paper);
home.Layout.Row = 1; home.Layout.Column = 1;
intro = uigridlayout(home,[8 1],'RowHeight',{'1x',28,72,54,46,40,28,'1x'}, ...
    'RowSpacing',6,'Padding',[42 18 20 18],'BackgroundColor',paper);
intro.Layout.Column=1;
placeLabel(intro,'FilterLab   /   v3.3',2,18,t.AccentLight,'bold');
title = placeLabel(intro,'图像工作室',3,40,ink,'bold'); title.Tag='PhotoStartTitle';
hint = placeLabel(intro,'编辑照片、制作拼豆图纸，或把拍下的讲义拉正。',4,15,secondary,'normal'); hint.Tag='PhotoStartHint'; hint.WordWrap='on';
commands = uigridlayout(intro,[1 3],'ColumnWidth',{132,132,'1x'},'Padding',[0 0 0 0], ...
    'ColumnSpacing',8,'BackgroundColor',paper); commands.Layout.Row=5;
openButton = uibutton(commands,'Text','打开照片…','Tag','PhotoOpen','FontSize',15,'FontWeight','bold', ...
    'FontColor',t.White,'BackgroundColor',t.Accent,'ButtonPushedFcn',@(~,~)openPhoto());
uibutton(commands,'Text','浏览工具与实验','Tag','PhotoBrowseExperiments','FontSize',15,'FontColor',ink, ...
    'BackgroundColor',t.Input,'ButtonPushedFcn',@(~,~)showDirectory());
links = uigridlayout(intro,[1 2],'ColumnWidth',{132,'1x'},'Padding',[0 3 0 3],'BackgroundColor',paper); links.Layout.Row=6;
enterButton = uibutton(links,'Text','进入空白编辑器','Tag','PhotoEnterEditor','FontSize',12, ...
    'FontColor',secondary,'BackgroundColor',paper,'ButtonPushedFcn',@(~,~)enterEditor());
paths = fl_app_paths(); assets = paths.Assets;
plate = uigridlayout(home,[4 1],'RowHeight',{'1x',22,102,20},'RowSpacing',5, ...
    'Padding',[16 14 16 14],'BackgroundColor',t.Canvas); plate.Layout.Column=2;
hero = uiimage(plate,'ImageSource',fullfile(assets,'ridge-overview.jpg'), ...
    'ScaleMethod','fit','Tag','HomeMountain'); hero.Layout.Row=1;
caption=placeLabel(plate,'山脊取样   /   图中方框为同一处山脊',2,13,t.White,'bold');
strip=uigridlayout(plate,[2 3],'RowHeight',{'1x',20},'ColumnWidth',{'1x','1x','1x'}, ...
    'Padding',[0 0 0 0],'RowSpacing',3,'ColumnSpacing',10,'BackgroundColor',t.Canvas);
strip.Layout.Row=[3 4];
files={'ridge-original.png','ridge-spectrum.png','ridge-lowpass.png'};
names={'原图局部','亮度频谱','低通后纹理'};
for n=1:3
    chip=uiimage(strip,'ImageSource',fullfile(assets,files{n}),'ScaleMethod','fit','Tag',sprintf('HomePlate%d',n));
    chip.Layout.Row=1; chip.Layout.Column=n;
    note=placeLabel(strip,names{n},2,12,t.White,'normal'); note.Layout.Column=n; note.HorizontalAlignment='center';
end
directory=[];
window=ancestor(root,'figure');
setappdata(root,'FitLanding',@fit);
root.SizeChangedFcn=@(~,~)fit();
fit();
    function showDirectory()
        if isempty(directory) || ~isvalid(directory)
            directory=uigridlayout(stack,[3 1],'RowHeight',{44,36,'1x'},'RowSpacing',6, ...
                'Padding',[26 16 26 16],'BackgroundColor',paper,'Tag','PhotoExperimentDirectory');
            directory.Layout.Row=1; directory.Layout.Column=1;
            head=uigridlayout(directory,[1 2],'ColumnWidth',{'1x',110},'Padding',[0 0 0 0],'BackgroundColor',paper);
            placeLabel(head,'工具与实验',1,28,ink,'bold');
            uibutton(head,'Text','返回首页','Tag','HomeDirectoryBack','FontColor',ink, ...
                'BackgroundColor',t.Input,'ButtonPushedFcn',@(~,~)back());
            placeLabel(directory,'选择要制作的成品或要观察的现象。',2,14,secondary,'normal');
            list=uigridlayout(directory,[12 2],'ColumnWidth',{'1.4x','1x'},'RowHeight',repmat({46},1,12), ...
                'Padding',[8 8 8 8],'RowSpacing',7,'ColumnSpacing',12,'BackgroundColor',t.Panel);
            list.Layout.Row=3; list.Scrollable='on';
            names={'用照片制作拼豆图纸','拉正拍歪的讲义或试卷','批量导出缩略图与封面','打印双图变画卡','比较邻域滤波与边缘变化','运行课程六问并导出报告','给照片去雾','去除摩尔纹或文档底纹','叠加连拍、比较清晰度','把照片拆成 4 或 16 张','比较照片细纹的抽样效果','找出条纹里的混叠'};
            topics={'空间采样','空间采样','空间采样','空间采样','空间域滤波实验室','空间域滤波实验室','扩展图像处理功能','扩展图像处理功能','扩展图像处理功能','空间采样','空间采样','空间采样'};
            keys={'Beads','Scan','Thumbs','Barrier','Spatial','Course','Dehaze','Extensions','FreqTools','Phase','Photo','Stripes'};
            for k=1:numel(keys)
                id=keys{k}; b=uibutton(list,'Text',names{k},'FontSize',14,'FontColor',t.AccentLight,'FontWeight','bold', ...
                    'BackgroundColor',t.Input,'Tag',['HomeGo' id],'ButtonPushedFcn',@(~,~)openTask(id));
                b.Layout.Row=k; b.Layout.Column=1;
                txt=placeLabel(list,topics{k},k,13,secondary,'normal'); txt.Layout.Column=2;
            end
        end
        home.Visible='off'; directory.Visible='on';
    end
    function back()
        directory.Visible='off'; home.Visible='on';
    end
    function fit()
        if window.Position(3)<800
            home.RowHeight={'1x',160}; home.ColumnWidth={'1x'};
            intro.Layout.Row=1; intro.Layout.Column=1; intro.Padding=[22 6 18 6];
            intro.RowHeight={'1x',22,50,34,40,32,1,'1x'};
            plate.Layout.Row=2; plate.Layout.Column=1; hero.Visible='off';
            caption.Text='山脊取样'; plate.RowHeight={0,18,'1x',20}; plate.Padding=[12 4 12 4];
            if window.Position(4)<440, plate.Visible='off'; home.RowHeight={'1x',0}; else, plate.Visible='on'; end
        else
            home.ColumnWidth={'1.05x','1x'}; plate.Layout.Column=2; plate.Layout.Row=1;
            home.RowHeight={'1x'}; intro.Padding=[42 18 20 18];
            intro.RowHeight={'1x',28,72,54,46,40,28,'1x'};
            plate.Visible='on'; hero.Visible='on'; caption.Text='山脊取样   /   图中方框为同一处山脊';
            plate.RowHeight={'1x',22,102,20}; plate.Padding=[16 14 16 14];
        end
    end
end
function txt=placeLabel(parent,text,row,size,color,weight)
txt=uilabel(parent,'Text',text,'FontSize',size,'FontColor',color,'FontWeight',weight);
txt.Layout.Row=row; txt.Layout.Column=1;
end
