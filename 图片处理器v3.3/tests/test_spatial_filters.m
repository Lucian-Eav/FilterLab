function test_spatial_filters
% Run from the project folder: addpath('tests'); test_spatial_filters
originalPath = path;
cleanupPath = onCleanup(@() path(originalPath));
project = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project, 'app', 'core'));
assert(exist('fl_spatial_filter', 'file') == 2, 'Spatial filter entry point is missing.');

% An isolated impulse makes the actual averaging weights visible.
impulse = zeros(9, 'single');
impulse(5,5) = 1;
[Y, meta] = fl_spatial_filter(impulse, 'mean');
want = zeros(9); want(4:6,4:6) = 1/9;
check(Y, want);
check(meta.Kernel, ones(3)/9);
[Y, meta] = fl_spatial_filter(impulse, 'gaussian', struct('Size', 5, 'Sigma', 1));
check(sum(Y(:)), 1);
check(Y(5,6)/Y(5,5), exp(-0.5));
check(Y(4,4)/Y(5,5), exp(-1));
check(meta.Kernel, Y(3:7,3:7));
Y = fl_spatial_filter(impulse, 'gaussian', struct('Sigma', realmin));
check(Y, impulse);

% Index -1 (two samples before the first column) separates all borders.
shift = [0 0 0 0 1];
line = [.25 .75 1];
for item = {'replicate', 'symmetric', 'zero'}
    boundary = item{1};
    Y = fl_spatial_filter(line, 'custom', struct('Kernel', shift, 'Boundary', boundary));
    switch boundary
        case 'replicate', check(Y, [.25 .25 .25]);
        case 'symmetric', check(Y, [.75 .25 .25]);
        case 'zero',      check(Y, [0 0 .25]);
    end
end
Y = fl_spatial_filter([.1 .8 .3 .9], 'custom', struct('Kernel', [-2 0 2]));
check(Y, [0 0 0 0]); % All x[n-1]-x[n+1] <= 0 for these four positions.
Y = fl_spatial_filter([.9 .8 .2 .1], 'custom', struct('Kernel', [-2 0 2]));
check(Y, [.2 1 1 .2]);
fine = .5 + [0 1 2]*2^-30;
check(fl_spatial_filter(fine,'custom',struct('Kernel',2^28*[1 0 -1])), [.25 .5 .25]);
check(fl_spatial_filter(.7, 'mean', struct('Boundary','zero')), .7/9);
check(fl_spatial_filter(.7, 'median', struct('Boundary','symmetric','Size',7)), .7);

% A flat RGB triplet remains channel-specific in all intensity operators.
color = repmat(reshape([.1 .4 .8], 1, 1, 3), 7, 6);
for k = {'mean','gaussian','median','sharpen','erode','dilate','open','close'}
    [Y, meta] = fl_spatial_filter(color, k{1});
    assert(isa(Y,'single') && isequal(size(Y), size(color)));
    assert(~isempty(meta.Description));
    check(Y, color);
end
noisy = .3 * ones(9); noisy(5,5) = 1; noisy(2,2) = 0;
check(fl_spatial_filter(noisy, 'median'), .3 * ones(9));
% A 7x7 median must also remove isolated defects along tile boundaries.
wide = repmat(single(linspace(0,1,320)),300,1);
damage = wide; damage(146,146) = 1; damage(292,290) = 0;
check(fl_spatial_filter(damage,'median',struct('Size',7)),wide);

% A unit step has Sobel and Prewitt magnitude 1 in its two transition columns.
step = zeros(7,8); step(:,5:end) = 1;
band = zeros(size(step)); band(:,4:5) = 1;
for k = {'sobel','prewitt'}
    check(fl_spatial_filter(step, k{1}), band);
    check(fl_spatial_filter(.3 * step, k{1}), .3 * band);
end
check(fl_spatial_filter(step, 'directional', struct('Angle',0)), band);
check(fl_spatial_filter(step, 'directional', struct('Angle',90)), zeros(size(step)));
check(fl_spatial_filter(step', 'directional', struct('Angle',90)), band');
check(fl_spatial_filter(step, 'directional', struct('Angle',45)), band / sqrt(2));
[rg,cg] = ndgrid((0:4)/10, (0:4)/10);
D = fl_spatial_filter(rg+cg, 'directional', struct('Angle',45));
check(D(3,3), .2*sqrt(2));
D = fl_spatial_filter(rg+cg, 'directional', struct('Angle',-45));
check(D(3,3), 0);
check(fl_spatial_filter(.3*step, 'edge', struct('Threshold',.2)), band);
check(fl_spatial_filter(.3*step, 'edge', struct('Threshold',.4)), zeros(size(step)));
check(fl_spatial_filter(zeros(5), 'edge', struct('Threshold',0)), zeros(5));
red = cat(3, step, zeros(size(step)), zeros(size(step)));
edgeRed = fl_spatial_filter(red, 'sobel');
assert(ismatrix(edgeRed) && edgeRed(3,4) > .2 && edgeRed(3,4) < .31);
check(fl_spatial_filter(red, 'edge', struct('Threshold',.5)), zeros(size(step)));
L = fl_spatial_filter(impulse,'laplacian');
check(L(5,5), 1); check(L(5,6), .25); check(L(4,4), 0);
pic = .4 * ones(7); pic(4,4) = .5;
check(fl_spatial_filter(pic,'sharpen',struct('Amount',0)), pic);
Y = fl_spatial_filter(pic,'sharpen',struct('Amount',1));
check(Y(4,4), .9); check(Y(4,5), .3);

block = zeros(9); block(3:7,3:7) = 1;
hole = block; hole(5,5) = 0;
speck = block; speck(1,1) = 1;
small = zeros(9); small(4:6,4:6) = 1;
check(fl_spatial_filter(block,'erode'), small);
check(fl_spatial_filter(impulse,'dilate',struct('Size',5)), block);
check(fl_spatial_filter(hole,'close',struct('Boundary','zero')), block);
check(fl_spatial_filter(speck,'open',struct('Boundary','zero')), block);
bad(@() fl_spatial_filter(impulse,'custom',struct('Kernel',ones(2))));
bad(@() fl_spatial_filter(impulse,'custom',struct('Kernel',Inf)));
bad(@() fl_spatial_filter(impulse,'gaussian',struct('Sigma',0)));
bad(@() fl_spatial_filter(impulse,'mean',struct('Size',4)));
bad(@() fl_spatial_filter(impulse,'edge',struct('Threshold',1.1)));
bad(@() fl_spatial_filter(impulse,'mean',struct('Boundary','circular')));
bad(@() fl_spatial_filter(impulse,'bogus'));
bad(@() fl_spatial_filter([NaN 0],'mean'));
bad(@() fl_spatial_filter([-.1 1],'mean'));
fprintf('PASS test_spatial_filters: 14 operators, boundary handling, RGB, parameter validation.\n');
end

function check(actual, expected)
assert(isequal(size(actual),size(expected)), 'Unexpected output dimensions.');
assert(all(abs(double(actual(:)) - double(expected(:))) < 2e-5), 'Unexpected pixel value.');
end

function bad(f)
try
    f();
catch err
    assert(startsWith(err.identifier,'FL:Spatial'), 'Unexpected error: %s', err.message);
    return
end
error('test_spatial_filters:ExpectedError','Invalid input was accepted.');
end
