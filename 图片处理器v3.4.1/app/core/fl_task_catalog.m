function [groups,tasks] = fl_task_catalog()
%FL_TASK_CATALOG Stable routes and user-facing descriptions for the home page.
groups = struct('Key',{'make','repair','photo','learn'}, ...
    'Name',{'制作与输出','修图与修复','摄影与特效','滤波与采样'});
rows = {
    'make','Beads','照片转拼豆图纸','生成带色号的图纸和各色用豆清单';
    'make','Scan','纸张透视扫描','拉正拍歪的纸面，导出扫描图片';
    'make','Thumbs','批量缩图与封面','一次导出多种尺寸的缩略图和封面';
    'make','Barrier','制作双图变画卡','把两张照片制成可打印的变画卡';
    'repair','Editor','照片编辑器','调整色彩、裁剪照片、去噪或绘制频域蒙版';
    'repair','AutoAdjust','自动调节','选定目标，预览调光、纸面阴影或屏摄条纹的处理效果';
    'repair','dehaze','给照片去雾','调节去雾强度，恢复画面对比度';
    'repair','moire','去除摩尔纹','定位周期干扰，对照原图检查纹理';
    'repair','document','清理纸面底纹','淡化横线与阴影，检查文字笔画';
    'repair','motion','减轻运动模糊','沿模糊方向增强边缘，比较不同强度';
    'photo','PhotoLooks','照片风格与智能推荐','用当前照片试风格，按画面推荐强度和曝光';
    'photo','burst','对齐并叠加连拍','将多张照片对齐，比较堆栈效果';
    'photo','sharpness','挑选清晰照片','按清晰度为同一组照片排序';
    'photo','optics','星芒与散景','改变光圈形状，观察点光源的变化';
    'photo','watermark','嵌入与检测水印','在频域嵌入标记并检测结果';
    'photo','allpass','图像相位置乱','用全通滤波打乱图像，再按密钥恢复';
    'learn','Spatial','空间域滤波实验室','比较平滑、边缘、锐化和自定义卷积';
    'learn','SpectrumLesson','从照片到频谱','用五步交互教程理解幅度、相位和低通';
    'learn','Stripes','条纹与混叠','改变采样步长，比较条纹和频谱';
    'learn','Photo','照片抗混叠','放大细节，对比直接抽样与抗混叠';
    'learn','Phase','多相拆图与重组','拆成 4 或 16 个相位，再逐像素重组';
    'learn','Course','课程六问与报告','完成六项滤波实验，导出图文报告';
    'learn','summary','扩展实验报告','查看摩尔纹、文档、去模糊和全通实验指标'};
tasks = cell2struct(rows,{'Group','Key','Name','Description'},2);
end
