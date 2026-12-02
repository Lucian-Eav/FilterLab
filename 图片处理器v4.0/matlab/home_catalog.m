function home_catalog
% Retain the accepted v3.4.1 homepage labels, groups and ordering.
root=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(fileparts(root),'图片处理器v3.4.1','app','core'));
[groups,tasks]=fl_task_catalog();
routes={'beads','scan','thumbs','card','photo_color','ext_dehaze','ext_moire', ...
    'ext_document','ext_motion','ext_burst','ext_sharpness','ext_optics', ...
    'ext_watermark','ext_allpass','spatial_mean','lesson_1','stripes', ...
    'photo_sampling','phase','course','ext_report'};
assert(numel(routes)==numel(tasks));
fid=fopen(fullfile(root,'src','home_catalog.inc'),'w','n','UTF-8');
closeFile=onCleanup(@()fclose(fid)); %#ok<NASGU>
for i=1:numel(tasks)
   group=find(strcmp(tasks(i).Group,{groups.Key}),1)-1;
   fprintf(fid,'{%d,L"%s",L"%s",L"%s"},\n',group,routes{i},tasks(i).Name,tasks(i).Description);
end
end
