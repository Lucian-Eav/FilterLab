function verify_history(folder)
% Extract the actual release ZIPs and check each workspace and course example.
oldFolder = pwd;
oldPath = path;
reset = onCleanup(@() restore(oldFolder, oldPath)); %#ok<NASGU>
for version = ["3.2","3.3","3.4","3.4.1"]
    cd(oldFolder); path(oldPath); clear functions
    scratch = tempname;
    mkdir(scratch);
    finish = onCleanup(@() cleanup(scratch, oldFolder, oldPath));
    name = sprintf('FilterLab-%s-MATLAB-Source.zip',version);
    unzip(fullfile(folder,name),scratch);
    app = fullfile(scratch,'app');
    cd(app);
    assert(strcmp(which('FL_main'),fullfile(app,'FL_main.m')));
    fig = FL_main('gui','Visible','off');
    assert(isgraphics(fig,'figure') && ~isempty(findall(fig,'Tag','FilterLabWorkspaces')));
    delete(fig);
    model = FL_assignment('Export',false);
    assert(numel(model.Filters)==3);
    expected = [.17456452862682975 .20679735008207889 .14387990464130801];
    delta = max(abs([model.Filters.RawMSE]-expected));
    assert(delta<1e-8);
    sources = [dir(fullfile(app,'assets','*.jpg')); dir(fullfile(app,'assets','*.png'))];
    for n = 1:numel(sources)
        data = imread(fullfile(app,'assets',sources(n).name));
        assert(size(data,1)>1 && size(data,2)>1);
    end
    fprintf('PASS v%s | MATLAB %s | GUI, %d JPEG/PNG files, original course | max raw MSE difference %.3g\n', ...
        version,versionString(),numel(sources),delta);
    clear finish
end
end

function v=versionString()
v = version('-release');
end

function restore(folder,oldPath)
cd(folder);
path(oldPath);
end

function cleanup(scratch,folder,oldPath)
restore(folder,oldPath);
rmdir(scratch,'s');
end
