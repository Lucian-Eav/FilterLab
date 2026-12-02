function export_extension_reference()
% Regenerate the frozen v3.4.1 default experiments for the standalone report.
% Requires the adjacent v3.4.1 source tree. The Windows application reads the
% exported files directly and needs no MATLAB installation.
here=fileparts(fileparts(mfilename('fullpath')));
old=fullfile(fileparts(here),'图片处理器v3.4.1','app');
dest=fullfile(here,'assets','extension-reference');
if ~exist(dest,'dir'),mkdir(dest);end
addpath(old,fullfile(old,'core'));
R=FL_extensions('Export',false,'Visible','off');
inputs=R.Inputs; options=R.Options; %#ok<NASGU>
save(fullfile(dest,'inputs.mat'),'inputs','options','-v7');
M=R.Results;
photos={M{1}.Moire.Input,M{2}.Input,M{3}.BlurInput,M{4}.Original};
legacy={M{1}.Moire.Output,M{2}.Normalized,M{3}.Restored{3},M{4}.EncVis};
imwrite(M{1}.Sampling.Reference,fullfile(dest,'sampling_reference.png'));
imwrite(R.Inputs.mountain.Image,fullfile(dest,'mountain.png'));
if isfield(R.Inputs.screen_moire.Meta,'Clean')
    imwrite(R.Inputs.screen_moire.Meta.Clean,fullfile(dest,'moire_clean.png'));
end
for id=1:4
    prefix=fullfile(dest,sprintf('module%d_',id));
    imwrite(min(1,max(0,photos{id})),[prefix 'input.png']);
    imwrite(min(1,max(0,legacy{id})),[prefix 'result.png']);
    writetable(M{id}.Metrics,[prefix 'metrics.tsv'],'Delimiter','\t','FileType','text','Encoding','UTF-8');
    curveFile=fopen([prefix 'curves.tsv'],'w','n','UTF-8');
    guard=onCleanup(@()fclose(curveFile));
    fprintf(curveFile,'view\tplot\ttrace\tx_unit\ty_unit\tx\ty\n');
    for view=1:2
        v=M{id}.Views(view);
        for j=1:numel(v.Panels)
            p=v.Panels{j};
            if strcmp(p.Kind,'line')
                x=p.X;if isempty(x),x=(1:size(p.Data,1))';end
                for k=1:size(p.Data,2)
                    label=sprintf('series%d',k);
                    if k<=numel(p.Labels),label=p.Labels{k};end
                    for u=1:size(p.Data,1)
                        fprintf(curveFile,'%d\t%s\t%s\t%s\t%s\t%.16g\t%.16g\n', ...
                            view,p.Title,label,p.XLabel,p.YLabel,x(u),p.Data(u,k));
                    end
                end
            end
        end
        figureHandle=fl_ext_figure(v,'off');
        closeFigure=onCleanup(@()close(figureHandle));
        exportgraphics(figureHandle,[prefix sprintf('view%d.png',view)],'Resolution',112);
        clear closeFigure
    end
    clear guard
end
writetable(M{3}.Sweep,fullfile(dest,'motion_sweep.tsv'),'Delimiter','\t','FileType','text','Encoding','UTF-8');
fid=fopen(fullfile(dest,'motion_fir.tsv'),'w','n','UTF-8'); finish=onCleanup(@()fclose(fid));
for level=1:5
    coefficients=M{3}.Filters{level};
    if isstruct(coefficients),coefficients=coefficients.B;end
    fprintf(fid,'%d',level);fprintf(fid,'\t%.17g',coefficients);fprintf(fid,'\n');
end
clear finish
fid=fopen(fullfile(dest,'sources.tsv'),'w','n','UTF-8');finish=onCleanup(@()fclose(fid));
fprintf(fid,'kind\tsource\theight\twidth\n');
for key=fieldnames(inputs)'
    sample=inputs.(key{1}); [~,name,ext]=fileparts(sample.Meta.Source);
    if sample.Meta.Synthetic,source=sample.Meta.Source;else,source=[name ext];end
    fprintf(fid,'%s\t%s\t%d\t%d\n',key{1},source,size(sample.Image,1),size(sample.Image,2));
end
end
