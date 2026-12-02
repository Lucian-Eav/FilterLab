function files = fl_bead_export(result,folder)
%FL_BEAD_EXPORT Write a printable chart, materials list and pixel preview.
% Each call reserves a new directory. On failure remove only its own files.
if ~isfolder(folder), error('fl_bead_export:Folder','请选择一个已有目录。'); end
stamp = char(datetime('now','Format','yyyyMMdd-HHmmss'));
while true
    [~,suffix] = fileparts(tempname(folder));
    dest = fullfile(folder,['拼豆图纸-' stamp '-' suffix(end-5:end)]);
    [ok,msg,id] = mkdir(dest);
    if ok && isempty(id), break; end
    if ~contains(id,'DirectoryExists'), error('fl_bead_export:Create','无法建立导出目录：%s',msg); end
end
files = struct('Folder',dest,'HTML',fullfile(dest,'pattern.html'), ...
    'CSV',fullfile(dest,'materials.csv'),'Preview',fullfile(dest,'preview.png'));
try
    palette = result.Palette;
    index = result.Index;
    preview = reshape(palette.RGB(double(index(:)),:),[size(index,1),size(index,2),3]);
    factor = max(2,min(24,floor(1200/max(size(index)))));
    imwrite(repelem(preview,factor,factor,1),files.Preview);
    writeMaterials(files.CSV,result);
    writePattern(files.HTML,result);
catch err
    paths = {files.Preview,files.CSV,files.HTML};
    for k = 1:numel(paths)
        if isfile(paths{k}), delete(paths{k}); end
    end
    rmdir(dest);
    rethrow(err);
end
end

function writeMaterials(path,r)
fid = openText(path);
closeFile = onCleanup(@()fclose(fid));
fwrite(fid,[239 187 191],'uint8'); % UTF-8 BOM for Excel.
fprintf(fid,'色号,颜色,sRGB,数量\r\n');
for id = find(r.Counts(:)>0)'
    fprintf(fid,'%s,%s,%s,%d\r\n',r.Palette.Code{id},r.Palette.Name{id},r.Palette.Hex{id},r.Counts(id));
end
end

function writePattern(path,r)
fid = openText(path);
closeFile = onCleanup(@()fclose(fid));
p = r.Palette;
fprintf(fid,'%s\n', ...
    '<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>拼豆与十字绣图纸</title><style>', ...
    '@page{size:A4 portrait;margin:10mm}*{box-sizing:border-box}body{margin:0;background:#eeebf1;color:#23202d;font:10pt/1.4 "Microsoft YaHei","Noto Sans CJK SC",sans-serif}', ...
    'section{width:190mm;background:white;padding:7mm;margin:6mm auto}h1,h2{margin:0 0 2mm}h1{font-size:21pt}h2{font-size:15pt}p{margin:1mm 0 3mm}.byline{color:#674c85;font-size:9pt}.cover img{display:block;width:100%;height:58mm;object-fit:contain;image-rendering:pixelated;margin:3mm 0;background:#f5f3f6}', ...
    '.legend{display:grid;grid-template-columns:1fr 1fr;column-gap:6mm}.entry{display:flex;align-items:center;gap:2mm;min-height:6mm;border-bottom:1px solid #ddd}.entry i{width:4mm;height:4mm;border:1px solid #777}.entry span{margin-left:auto}.entry small{color:#555}', ...
    'table{border-collapse:collapse;table-layout:fixed;font:8pt/1.1 Consolas,"Courier New",monospace}td,th{width:6.3mm;height:6.3mm;text-align:center;border:.2mm solid #aaa;padding:0;color:#16121a}th{font-size:7pt;border:0;font-weight:bold}td:nth-child(5n+1){border-right:.45mm solid #62596b}tr:nth-child(5n+1) td{border-bottom:.45mm solid #62596b}.sheet{overflow-x:auto}footer{font-size:8pt;color:#5e5965;margin-top:4mm}', ...
    '@media print{body{background:white}section{width:auto;margin:0;padding:0;break-after:page}section:last-child{break-after:auto}.sheet{overflow:visible}.entry i,td{print-color-adjust:exact;-webkit-print-color-adjust:exact}}', ...
    '</style></head><body><section class="cover"><div class="byline">FilterLab · 手作图纸</div><h1>拼豆与十字绣图纸</h1>');
tilesX = ceil(r.Width/24); tilesY = ceil(r.Height/32);
fprintf(fid,'<p>%d 列 × %d 行　·　%d 格　·　%d 色　·　%d 张分区图</p>\n', ...
    r.Width,r.Height,numel(r.Index),nnz(r.Counts),tilesX*tilesY);
fprintf(fid,'%s\n','<img src="preview.png" alt="成品配色预览"><h2>材料清单</h2>', ...
    '<p>每格对应一颗拼豆或一针全十字。01–24 为本软件色号，可按色样和 sRGB 选购材料。</p><div class="legend">');
for id = find(r.Counts(:)>0)'
    fprintf(fid,'<div class="entry"><i style="background:%s"></i><b>%s</b> %s <small>%s</small><span>%d 格</span></div>\n', ...
        p.Hex{id},p.Code{id},p.Name{id},p.Hex{id},r.Counts(id));
end
fprintf(fid,'%s\n','</div><footer>打印选择 A4 纵向、实际大小，关闭浏览器页眉页脚。图纸从左上角开始，行向下、列向右。分区之间没有重复格。黑白打印时可直接读色号。</footer></section>');
cellMarkup = cell(size(p.Code));
for id = 1:numel(cellMarkup)
    tint = round(.40*double(p.RGB(id,:))+.60*255);
    cellMarkup{id} = sprintf('<td style="background:#%02X%02X%02X">%s</td>',tint,p.Code{id});
end
for tileY = 1:tilesY
    rows = (tileY-1)*32+1:min(tileY*32,r.Height);
    for tileX = 1:tilesX
        cols = (tileX-1)*24+1:min(tileX*24,r.Width);
        fprintf(fid,'<section class="sheet"><div class="byline">FilterLab · 分区图 %d / %d</div>', ...
            (tileY-1)*tilesX+tileX,tilesX*tilesY);
        fprintf(fid,'<h2>第 %d–%d 行，第 %d–%d 列</h2><p>方格内为色号，边缘数字为全图行列坐标。</p><table><tr><th></th>', ...
            rows(1),rows(end),cols(1),cols(end));
        fprintf(fid,'<th scope="col">%d</th>',cols);
        fprintf(fid,'</tr>\n');
        for row = rows
            fprintf(fid,'<tr><th scope="row">%d</th>%s</tr>\n',row, ...
                [cellMarkup{double(r.Index(row,cols))}]);
        end
        fprintf(fid,'</table><footer>分区位置：从顶部数第 %d 块，从左边数第 %d 块。</footer></section>\n',tileY,tileX);
    end
end
fprintf(fid,'</body></html>\n');
end

function fid = openText(path)
[fid,msg] = fopen(path,'w','n','UTF-8');
if fid<0, error('fl_bead_export:Write','无法写入文件：%s',msg); end
end
