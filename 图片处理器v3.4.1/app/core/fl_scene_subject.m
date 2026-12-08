function code = fl_scene_subject(X)
%FL_SCENE_SUBJECT Classify the photo locally with the same CPU model as the C++ studio.
code = 'unknown';
if isempty(X) || ndims(X)>3 || min(size(X,1),size(X,2))<24
    return;
end
if size(X,3)==1, X=repmat(X,[1 1 3]); end
if size(X,3)~=3, return; end
if ispc
    try
        [available, candidate] = windowsSubject(X);
        if available
            code = candidate;
            return;
        end
    catch
        % Continue with the same weights in base MATLAB.
    end
end
try
    code = fl_scene_native(X);
catch
    % Missing or damaged assets should still leave the photo editor usable.
end
end

function [available, candidate] = windowsSubject(X)
available = false;
candidate = 'unknown';
paths = fl_app_paths();
folder = fullfile(paths.Assets,'vision');
exe = fullfile(folder,'FilterLabScene.exe');
if ~isfile(exe) || ~isfile(fullfile(folder,'squeezenet1.1-7.onnx')), return; end
rgb = X;
if ~isa(X,'uint8')
    if isinteger(X)
        rgb = uint8(double(X) .* (255/double(intmax(class(X)))));
    else
        rgb = uint8(min(1,max(0,X)) .* 255);
    end
end
imagePath = [tempname '.bmp'];
cleanup = onCleanup(@() deleteIfPresent(imagePath)); %#ok<NASGU>
imwrite(rgb,imagePath,'bmp');
options = System.Diagnostics.ProcessStartInfo();
options.FileName = exe;
options.Arguments = ['"' imagePath '"'];
options.UseShellExecute = false;
options.CreateNoWindow = true;
options.RedirectStandardOutput = true;
process = System.Diagnostics.Process.Start(options);
closeProcess = onCleanup(@() process.Dispose()); %#ok<NASGU>
if ~process.WaitForExit(15000)
    process.Kill();
    process.WaitForExit();
    return;
end
candidate = strtrim(char(process.StandardOutput.ReadToEnd()));
available = process.ExitCode==0 && any(strcmp(candidate,{'unknown','animal','city','food','nature','portrait'}));
end

function deleteIfPresent(file)
if isfile(file), delete(file); end
end
