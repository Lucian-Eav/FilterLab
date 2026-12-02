function fl_card_pdf(file,baseFile,sz,stripe,widthMM)
%FL_CARD_PDF Two A4 sheets with identical, unscaled card geometry.
% The base embeds the original lossless RGB PNG scanlines. The overlay is
% vector artwork, so the printer resolves the strip edges at its own DPI.
validateattributes(widthMM,{'numeric'},{'real','scalar','finite','>',0,'<=',180});
heightMM=widthMM*sz(1)/sz(2);
if heightMM>236+1e-8, error('FilterLab:CardHeight','此宽度超出 A4 纸，请将成品宽度调至 %.1f mm 以下。',236*sz(2)/sz(1)); end
pt=72/25.4; w=widthMM*pt; h=heightMM*pt;
x=(210*pt-w)/2; y=257*pt-h;
offset=zeros(1,8);
[fid,msg]=fopen(file,'wb'); if fid<0, error('FilterLab:CardPDF','%s',msg); end
guard=onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'%%PDF-1.4\n');
object(1,'<< /Type /Catalog /Pages 2 0 R /ViewerPreferences << /PrintScaling /None >> >>');
object(2,'<< /Type /Pages /Count 2 /Kids [3 0 R 4 0 R] >>');
for n=1:2
    object(2+n,sprintf(['<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.6f %.6f] ' ...
        '/Resources << /Font << /F 5 0 R >> /XObject << /Img 6 0 R >> >> /Contents %d 0 R >>'],210*pt,297*pt,6+n));
end
object(5,'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
pixels=pngScanlines(baseFile,sz);
stream(6,sprintf(['/Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB ' ...
    '/BitsPerComponent 8 /Interpolate false /Filter /FlateDecode /DecodeParms ' ...
    '<< /Predictor 15 /Colors 3 /BitsPerComponent 8 /Columns %d >> '],sz(2),sz(1),sz(2)),pixels);
base=sprintf('q %.8f 0 0 %.8f %.8f %.8f cm /Img Do Q\n',w,h,x,y);
% Keep the same phase as the full-size PNG, including the last partial strip.
left=stripe:2*stripe:sz(2)-1;
bars=[x+left*w/sz(2); repmat(y,size(left)); min(stripe,sz(2)-left)*w/sz(2); repmat(h,size(left))];
overlay=['0 g' newline sprintf('%.8f %.8f %.8f %.8f re f\n',bars)];
marks=trimMarks(x,y,w,h,pt);
ruleX=18*pt; ruleY=12*pt;
ruler=sprintf('0 G 0.65 w %.5f %.5f m %.5f %.5f l S\n',ruleX,ruleY,ruleX+50*pt,ruleY);
for i=0:10
    pos=ruleX+i*5*pt;
    ruler=[ruler sprintf('%.5f %.5f m %.5f %.5f l S\n',pos,ruleY,pos,ruleY+(1.6+1.4*(mod(i,2)==0))*pt)]; %#ok<AGROW>
end
heads={'01  /  BASE  -  PRINT ON PAPER','02  /  GRATING  -  PRINT ON TRANSPARENCY'};
art={base,overlay};
for n=1:2
    caption=sprintf(['BT /F 18 Tf %.4f %.4f Td (%s) Tj ET\n' ...
        'BT /F 10 Tf %.4f %.4f Td (A4  /  Print actual size 100%%  /  %.2f x %.2f mm  /  Slide %.3f mm) Tj ET\n'], ...
        18*pt,279*pt,heads{n},18*pt,270*pt,widthMM,heightMM,widthMM*stripe/sz(2));
    key=sprintf('BT /F 9 Tf %.4f %.4f Td (50 mm calibration) Tj ET\n',72*pt,ruleY);
    stream(6+n,'',uint8([caption art{n} marks ruler key]));
end
tail=ftell(fid);
fprintf(fid,'xref\n0 9\n0000000000 65535 f \n'); fprintf(fid,'%010d 00000 n \n',offset);
fprintf(fid,'trailer\n<< /Size 9 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n',tail);
[err,num]=ferror(fid); if num~=0, error('FilterLab:CardPDF','%s',err); end
    function object(id,txt)
        offset(id)=ftell(fid); fprintf(fid,'%d 0 obj\n%s\nendobj\n',id,txt);
    end
    function stream(id,dict,data)
        offset(id)=ftell(fid);
        fprintf(fid,'%d 0 obj\n<< %s/Length %d >>\nstream\n',id,dict,numel(data));
        fwrite(fid,data,'uint8'); fprintf(fid,'\nendstream\nendobj\n');
    end
end

function data=pngScanlines(path,sz)
% MATLAB's imwrite produced this non-interlaced 8-bit RGB input.
fid=fopen(path,'rb','ieee-be'); if fid<0, error('FilterLab:CardPNG','无法打开底图。'); end
guard=onCleanup(@()fclose(fid)); %#ok<NASGU>
fseek(fid,8,'bof'); blocks={};
while true
    len=fread(fid,1,'uint32'); tag=char(fread(fid,4,'*uint8')');
    if isempty(len), error('FilterLab:CardPNG','打印底图数据不完整。'); end
    switch tag
        case 'IHDR'
            dims=fread(fid,2,'uint32')'; flags=fread(fid,5,'uint8')';
            if ~isequal(dims,fliplr(sz)) || ~isequal(flags,[8 2 0 0 0])
                error('FilterLab:CardPNG','打印底图的尺寸或颜色格式异常。');
            end
        case 'IDAT'
            blocks{end+1}=fread(fid,len,'*uint8'); %#ok<AGROW>
        case 'IEND'
            break
        otherwise
            fseek(fid,len,'cof');
    end
    fseek(fid,4,'cof');
end
data=vertcat(blocks{:});
end

function cmd=trimMarks(x,y,w,h,pt)
cmd='0 G 0.45 w ';
for i=0:1
    for j=0:1
        a=x+i*w; b=y+j*h; dx=(2*i-1)*pt; dy=(2*j-1)*pt;
        cmd=[cmd sprintf('%.5f %.5f m %.5f %.5f l %.5f %.5f m %.5f %.5f l S\n', ...
            a+dx,b,a+3*dx,b,a,b+dy,a,b+3*dy)]; %#ok<AGROW>
    end
end
end
