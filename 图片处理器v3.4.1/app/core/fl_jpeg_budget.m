function out=fl_jpeg_budget(X,maxBytes,allowResize)
% Encode real JPEG candidates, retain the selected stream and decode its preview.
validateattributes(maxBytes,{'numeric'},{'scalar','finite','positive','integer'});
if nargin<3, allowResize=false; end
file=[tempname '.jpg']; cleanup=onCleanup(@()removeIfPresent(file)); %#ok<NASGU>
working=single(X); edge=max(size(X,1),size(X,2));
while true
    pixels=uint8(255*working);
    count=encode(1);
    if count<=maxBytes, break; end
    if ~allowResize || edge==1
        error('fl_jpeg_budget:tooSmall','当前尺寸使用最低 JPEG 质量也需要 %d 字节。请提高上限或允许缩小尺寸。',count);
    end
    edge=max(1,min(edge-1,floor(edge*max(.35,min(.9,.95*sqrt(maxBytes/count))))));
    working=fl_photo_resize(working,edge);
end
quality=1; low=2; high=100;
while low<=high
    q=floor((low+high)/2);
    if encode(q)<=maxBytes, quality=q; low=q+1; else, high=q-1; end
end
count=encode(quality);
fid=fopen(file,'rb'); fcloseOnExit=onCleanup(@()fclose(fid)); %#ok<NASGU>
bytes=fread(fid,Inf,'*uint8'); clear fcloseOnExit
assert(numel(bytes)==count && count<=maxBytes);
out=struct('Bytes',bytes,'ByteCount',count,'Limit',maxBytes,'Width',size(working,2), ...
    'Height',size(working,1),'Quality',quality,'Preview',imread(file));
    function n=encode(q)
        imwrite(pixels,file,'jpg','Quality',q);
        f=dir(file); n=f.bytes;
    end
end
function removeIfPresent(file)
if isfile(file), delete(file); end
end
