function generate_editor_kernel()
% Generate standalone C++ from the MATLAB tone curve and colour gamut mapping.
here=fileparts(mfilename('fullpath'));
work=tempname; mkdir(work); previous=pwd; cd(work);
restore=onCleanup(@()cd(previous)); %#ok<NASGU>
addpath(here);
if isempty(which('codegen'))
    installed=fullfile(matlabroot,'toolbox','coder','matlabcoder');
    if isfolder(installed), addpath(installed); end
end
if ispc
    % MSVC's vcvarsall.bat can return legacy PATH entries using another codepage.
    % Keep MATLAB's path check intact and restore the process environment on exit.
    original=getenv('PATH');
    restoreEnv=onCleanup(@()setenv('PATH',original)); %#ok<NASGU>
    entries=strsplit(original,pathsep);
    use=cellfun(@(entry)all(double(entry)<128),entries);
    setenv('PATH',strjoin(entries(use),pathsep));
end
cfg=coder.config('lib'); cfg.TargetLang='C++'; cfg.GenCodeOnly=true;
cfg.SupportNonFinite=false; cfg.GenerateReport=false;
codegen('-config',cfg,'fl_tone_pixel','-args',{zeros(8,1)},'-d',work);
dest=fullfile(fileparts(here),'src','generated_tone');
if ~isfolder(dest), mkdir(dest); end
files=[dir(fullfile(work,'*.cpp')); dir(fullfile(work,'*.h'))];
for k=1:numel(files)
    copyfile(fullfile(files(k).folder,files(k).name),fullfile(dest,files(k).name),'f');
end
% MATLAB Host Computer's generated rtwtypes.h imports this SDK header.
copyfile(fullfile(matlabroot,'extern','include','tmwtypes.h'),fullfile(dest,'tmwtypes.h'),'f');
fprintf('Saved %d generated source files.\n',numel(files));
end
