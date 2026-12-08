function [X,paths]=fl_photo_clipboard(action,X)
% Run the Windows Forms image clipboard on an STA thread, including in Runtime.
% roundtrip uses a private DataObject, leaving the user's clipboard untouched.
if ~ispc, error('fl_photo_clipboard:platform','系统照片剪贴板目前支持 Windows。'); end
action=validatestring(action,{'paste','copy','roundtrip'}); paths={};
work=tempname; mkdir(work); cleanup=onCleanup(@()clean(work)); %#ok<NASGU>
source=fullfile(work,'in.png'); result=fullfile(work,'out.png');
if ~strcmp(action,'paste'), imwrite(uint8(255*X),source); end
script=fullfile(fileparts(mfilename('fullpath')),'fl_clipboard.ps1');
start=System.Diagnostics.ProcessStartInfo();
start.FileName=fullfile(getenv('SystemRoot'),'System32','WindowsPowerShell','v1.0','powershell.exe');
start.Arguments=sprintf('-NoLogo -NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File "%s" %s "%s" "%s"',script,action,source,result);
start.UseShellExecute=false; start.CreateNoWindow=true;
worker=System.Diagnostics.Process.Start(start); release=onCleanup(@()worker.Dispose()); %#ok<NASGU>
if ~worker.WaitForExit(int32(25000))
    worker.Kill(); worker.WaitForExit(); error('fl_photo_clipboard:timeout','剪贴板没有响应，请重试。');
end
if worker.ExitCode==4, error('fl_photo_clipboard:empty','剪贴板中没有照片。请先复制一张图片或照片文件。'); end
if worker.ExitCode~=0, error('fl_photo_clipboard:failed','系统无法访问剪贴板，请稍后重试。'); end
if strcmp(action,'copy'), return; end
if isfile(result), X=fl_photo_load(result);
else, paths=cellstr(readlines([result '.txt'],'Encoding','UTF-8','EmptyLineRule','skip')); X=[]; end
end
function clean(work)
if isfolder(work), rmdir(work,'s'); end
end
