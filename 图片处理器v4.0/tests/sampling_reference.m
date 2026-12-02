function sampling_reference(folder)
% Compare native sampling_checks outputs with the actual v3.4.1 functions.
repo=fileparts(fileparts(fileparts(mfilename('fullpath'))));
old=path; cleanup=onCleanup(@()path(old)); %#ok<NASGU>
addpath(fullfile(repo,'图片处理器v3.4.1','app','core'));
a=imread(fullfile(folder,'source.png')); b=imread(fullfile(folder,'second.png'));
source=single(a)/255; w=size(a,2); h=size(a,1);
rect=round([.125 .125 .875 .875].*[w-1 h-1 w-1 h-1])+1;
r=fl_photo_samples(source,[rect(1:2),rect(3:4)-rect(1:2)+1],4);
compare('point.png',r.Direct,0); compare('aa.png',r.Lowpass,1);
corners=[.08 .12;.88 .04;.95 .94;.12 .87].*[w-1,h-1]+1;
g=fl_scan_geometry(corners,[h w],'a4portrait',195);
compare('scan.png',fl_scan_warp(source,g),1);
compare('scan-light.png',fl_scan_warp(source,g,[],[],fl_scan_light(source,g)),2);
r=fl_barrier_build(a,b,4); compare('base.png',r.Base,1);
[~,~,alpha]=imread(fullfile(folder,'透明光栅.png'));
assert(isequal(alpha,repmat(255*uint8(fl_barrier_columns(w,4,0)),h,1)));
p=fl_bead_pattern(source,[1 1 w h],47,8);
rendered=imread(fullfile(folder,'beads.png'));
factor=size(rendered,2)/p.Width;
swatches=reshape(p.Palette.RGB(double(p.Index(:)),:),p.Height,p.Width,3);
assert(isequal(rendered(1:factor:end,1:factor:end,:),swatches),'Palette differs');
compare('图片1_320x200.png',fl_thumb_render(a,'thumb320'),1);
compare('图片2_800x800.png',fl_thumb_render(b,'square800'),1);
fprintf('MATLAB cross-check passed, including palette IDs and every PNG alpha column.\n');
    function compare(file,ref,tolerance)
        if isfloat(ref), ref=uint8(255*ref); end
        observed=imread(fullfile(folder,file));
        assert(isequal(size(observed),size(ref)),'Dimensions differ in %s',file);
        err=max(abs(double(ref)-double(observed)),[],'all');
        fprintf('%s max difference %g / 255\n', file,err);
        assert(err<=tolerance,'Numerical difference in %s',file);
    end
end
