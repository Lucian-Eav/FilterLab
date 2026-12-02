function [result,info,model] = fl_dehaze_preview(image,strength,model)
% The preview owner clears the model whenever it replaces the source pixels.
if isempty(model)
    [result,info,model]=fl_dehaze(image,strength);
    return
end
validateattributes(strength,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
info=model.Info;
info.Strength=double(strength);
if strength==0
    result=image;
    info.Airlight=[]; info.Applied=false; info.Reason='identity'; info.MeanTransmission=1;
elseif ~info.Applied
    result=image;
else
    transmission=1-(single(strength)*model.Confidence).*(1-model.Transmission);
    result=max(0,min(1,model.Air + (image-model.Air)./transmission));
    info.MeanTransmission=sum(transmission(:),'double')/numel(transmission);
end
end
