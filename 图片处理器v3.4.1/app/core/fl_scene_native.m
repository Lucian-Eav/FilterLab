function [code, scores] = fl_scene_native(image)
%FL_SCENE_NATIVE Run the bundled SqueezeNet 1.1 on a CPU using base MATLAB.
% Reads the same ONNX parameters as Windows ML. No toolbox or network needed.
code = 'unknown';
scores = [];
if isempty(image) || min(size(image,1),size(image,2)) < 24, return; end
if size(image,3)==1, image=repmat(image,[1 1 3]); end
if ndims(image)~=3 || size(image,3)~=3, return; end
persistent layers groups
if isempty(layers)
    paths = fl_app_paths();
    model = fullfile(paths.Assets,'vision','squeezenet1.1-7.onnx');
    if ~isfile(model), return; end
    layers = readLayers(model);
    groups = classGroups();
end
if isinteger(image)
    image = single(image)/single(intmax(class(image)));
else
    image = min(1,max(0,single(image)));
end
height = size(image,1); width = size(image,2);
scale = min(height,width)/256;
x = min(width,max(1,(width-224*scale)/2 + ((0:223)+.5)*scale + .5));
y = min(height,max(1,(height-224*scale)/2 + ((0:223)'+.5)*scale + .5));
x0=floor(x); x1=min(width,x0+1); fx=single(x-x0);
y0=floor(y); y1=min(height,y0+1); fy=single(y-y0);
upper = (1-fx).*image(y0,x0,:)+fx.*image(y0,x1,:);
lower = (1-fx).*image(y1,x0,:)+fx.*image(y1,x1,:);
crop=(1-fy).*upper+fy.*lower;
meanRGB=reshape(single([.485 .456 .406]),1,1,3);
stdRGB=reshape(single([.229 .224 .225]),1,1,3);
features=maxPool(convRelu((crop-meanRGB)./stdRGB,layers(1),2,0));
for block=1:8
    first=2+(block-1)*3;
    squeezed=convRelu(features,layers(first),1,0);
    features=cat(3,convRelu(squeezed,layers(first+1),1,0), ...
                   convRelu(squeezed,layers(first+2),1,1));
    if block==2 || block==4, features=maxPool(features); end
end
logits=reshape(mean(convRelu(features,layers(end),1,0),[1 2]),[],1);
scores=exp(logits-max(logits));
scores=scores/sum(scores);
[peak,idx]=max(scores);
category=groups(idx);
if category && peak>=.10 && sum(scores(groups==category))>=.43
    names={'animal','food','city','nature','portrait'};
    code=names{category};
end
end

function output = convRelu(input,layer,stride,pad)
[h,w,inChannels]=size(input);
k=layer.size;
if pad
    padded=zeros(h+2*pad,w+2*pad,inChannels,'single');
    padded(pad+(1:h),pad+(1:w),:)=input;
    input=padded;
end
ys=1:stride:size(input,1)-k+1;
xs=1:stride:size(input,2)-k+1;
pixels=numel(ys)*numel(xs);
if k==1
    patches=reshape(input,pixels,inChannels);
else
    patches=zeros(pixels,inChannels*k*k,'single');
    for dy=0:k-1
        for dx=0:k-1
            cols=(dy*k+dx)*inChannels+(1:inChannels);
            patches(:,cols)=reshape(input(ys+dy,xs+dx,:),pixels,inChannels);
        end
    end
end
output=reshape(max(single(0),patches*layer.weights+layer.bias),numel(ys),numel(xs),[]);
end

function result=maxPool(input)
ys=1:2:size(input,1)-2;
xs=1:2:size(input,2)-2;
result=input(ys,xs,:);
for dy=0:2
    for dx=0:2, result=max(result,input(ys+dy,xs+dx,:)); end
end
end

function groups=classGroups()
% Indices below follow the zero-based ImageNet synset order in scene_model.cpp.
groups=zeros(1000,1,'uint8');
groups((0:397)+1)=1;
groups([504 509 766 809 924:957 959:969]+1)=2;
groups([407 415 424 436 442 454 466 467 468 483 497 498 511 538 547 ...
    555 562 569 582 609 624 627 654 656 663 668 682 698 704 705 717 727 ...
    734 743 779 788 817 820 821 829 832 839 858 860 864 865 867 873 874 ...
    888 900 919 920]+1)=3;
groups([815 958 970 972:980 984:998]+1)=4;
groups((981:983)+1)=5;
end

function layers=readLayers(model)
% In this fixed ONNX graph, each initializer is a named float32 tensor.
% Reshape OIHW bytes to [input channel + kernel offset, output channel] once.
fid=fopen(model,'rb');
if fid<0, error('FilterLab:SceneModel','无法读取本地识图模型。'); end
cleaner=onCleanup(@() fclose(fid)); %#ok<NASGU>
bytes=fread(fid,inf,'*uint8');
modelFields=fieldsOf(bytes,1,numel(bytes));
graph=modelFields(find(modelFields(:,1)==7,1),:);
graphFields=fieldsOf(bytes,graph(3),graph(4));
initializers=graphFields(graphFields(:,1)==5,:);
layers=repmat(struct('weights',[],'bias',[],'size',0),1,26);
[~,~,endian]=computer;
for i=1:size(initializers,1)
    tensor=fieldsOf(bytes,initializers(i,3),initializers(i,4));
    field=tensor(tensor(:,1)==8,:);
    name=char(bytes(field(3):field(4))');
    parts=regexp(name,'^squeezenet0_conv(\d+)_(weight|bias)$','tokens','once');
    if isempty(parts), continue; end
    index=str2double(parts{1})+1;
    field=tensor(tensor(:,1)==4 | tensor(:,1)==9,:);
    values=typecast(bytes(field(3):field(4)),'single');
    if endian=='B', values=swapbytes(values); end
    if strcmp(parts{2},'bias')
        layers(index).bias=values(:)';
    else
        dims=tensor(tensor(:,1)==1,5)';
        k=dims(3);
        weights=permute(reshape(values,k,k,dims(2),dims(1)),[3 1 2 4]);
        layers(index).weights=reshape(weights,k*k*dims(2),dims(1));
        layers(index).size=k;
    end
end
end

function fields=fieldsOf(bytes,pos,last)
% Protobuf wire types used in the bundled ONNX. Skip payloads without copying.
fields=zeros(0,5);
while pos<=last
    [key,pos]=varint(bytes,pos);
    number=floor(key/8); wire=mod(key,8); start=pos; value=0;
    switch wire
        case 0
            [value,pos]=varint(bytes,pos);
        case 1
            pos=pos+8;
        case 2
            [length,pos]=varint(bytes,pos);
            start=pos; pos=pos+length;
        case 5
            pos=pos+4;
        otherwise
            error('FilterLab:SceneModel','本地识图模型格式无效。');
    end
    fields(end+1,:)=[number wire start pos-1 value]; %#ok<AGROW>
end
end

function [n,pos]=varint(bytes,pos)
n=0; factor=1;
while true
    byte=double(bytes(pos)); pos=pos+1;
    n=n+mod(byte,128)*factor;
    if byte<128, return; end
    factor=factor*128;
end
end
