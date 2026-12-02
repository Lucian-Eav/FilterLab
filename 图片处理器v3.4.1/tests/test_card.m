function test_card(dest)
% Verify A/B phases, truncated last stripe, lossless source and real PDF layout.
if nargin<1, dest=tempname; end
here=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(here,'app'),fullfile(here,'app','core'));
W=117; H=73;
A=zeros(H,W,3,'uint8'); A(:,:,1)=255; B=zeros(size(A),'like',A); B(:,:,3)=255;
R=fl_barrier_build(A,B,4); f=fl_barrier_export(R,dest,100);
base=imread(f.Base); [~,~,alpha]=imread(f.Grating);
isB=fl_barrier_columns(W,4,0);
assert(isequal(alpha,repmat(255*uint8(isB),H,1)));
assert(isequal(base(:,~isB,:),A(:,~isB,:)) && isequal(base(:,isB,:),B(:,isB,:)));
fid=fopen(f.PDF,'rb'); bytes=fread(fid,Inf,'*uint8')'; fclose(fid);
text=char(bytes); assert(startsWith(text,'%PDF-1.4') && isfile(f.Guide));
assert(contains(text,'/Count 2') && contains(text,'100.00 x 62.39 mm') && contains(text,'Slide 3.419 mm'));
assert(numel(strfind(text,'50 mm calibration'))==2);
main=FL_photo('Visible','off'); guard=onCleanup(@()delete(main)); %#ok<NASGU>
api=getappdata(main,'PhotoActions'); panel=api.OpenBarrier();
tools=getappdata(panel,'BarrierActions'); tools.SetCardWidth(140); paths=tools.Export(dest);
assert(isfile(paths.PDF));
drawnow; exportapp(main,fullfile(dest,'双图变画卡.png'));
fprintf('PASS test_card both phases, PDF geometry, GUI export. QA=%s\n',dest);
end
