function test_look_presets(nativeOutput)
% Optional cross-language check against C++ looks_regression <nativeOutput>.
project=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project,'app','core'));
names=fl_looks('names'); assert(numel(names)==21 && numel(unique(names))==21);
[x,y]=meshgrid(0:138,0:136);
src=single(cat(3,mod(3*x+y,256),mod(x+5*y,256),mod(floor(x/8)*19+floor(y/11)*17,256)))/255;
maxError=0;
for k=1:numel(names)
    assert(isequal(fl_looks('apply',src,k,0,.23),src));
    result=fl_looks('apply',src,k,81,.23);
    assert(all(isfinite(result),'all') && all(result>=0 & result<=1,'all'));
    if k==1, assert(isequal(result,src)); end
    if nargin && ~isempty(nativeOutput)
        native=imread(fullfile(nativeOutput,sprintf('%d.png',k-1)));
        perChannel=abs(double(native)-double(uint8(255*result)));
        maxError=max(maxError,max(perChannel,[],'all'));
        assert(maxError<=1,'FilterLab:StyleMismatch','%s exceeds one RGB level.',names{k});
    end
end
flat=fl_looks('recommend',ones(2,3,3,'single')*.4); assert(flat.Preset==1 && flat.EV==0);
for level=[96 97 158 159]
    patches=repmat(single([0 level level level 255])/255,[1 1 3]);
    boundary=fl_looks('recommend',patches);
    assert(abs(boundary.EV)<=.02,'A single luma code near the deadband caused a large exposure jump.');
end
bright=struct('Preset',4,'Subject','食物','Strength',99,'EV',.98,'P98',.96);
snow=struct('subject','雪山','profile','snow');
corrected=fl_looks('refine',bright,snow);
assert(corrected.Preset==21 && corrected.Strength==96 && corrected.EV==.98);
bright.P98=.95; corrected=fl_looks('refine',bright,snow); assert(corrected.EV==1);
coffee=fl_looks('refine',bright,struct('subject','咖啡','profile','coffee'));
assert(coffee.Preset==12 && coffee.Strength==100 && coffee.EV==bright.EV);
unknown=fl_looks('refine',bright,struct('subject','提琴','profile','other'));
assert(strcmp(unknown.Subject,'提琴') && isequal(rmfield(unknown,'Subject'),rmfield(bright,'Subject')));
assert(isequal(fl_looks('refine',flat,snow),flat));
if nargin, fprintf('Verified all %d thumbnails. Largest MATLAB/C++ RGB difference: %g of 255.\n',numel(names),maxError); end
end
