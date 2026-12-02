function [verification,results] = replay_course(folder)
%REPLAY_COURSE Reproduce a FilterLab 4.x report from its full precision arrays.
% Run replay_course in the exported report folder, or pass the report folder.
% [verification,results] = replay_course(folder) returns numeric errors and
% the recalculated images. Uses base MATLAB only.
%
% results.mat stores x, xn; b1/a1: Butterworth 10, b2/a2: equiripple FIR 4,
% b3/a3: equiripple FIR 12. Each suffix also names row_clean, row_noisy,
% clean, noisy, step, impulse, H (complex), magnitude, phase, group_delay,
% shift [dy dx], and metrics [DC, overshoot, raw MSE, shifted MSE,
% gain-corrected MSE, shape MSE, ringing, mean group delay, std group delay].
% frequency runs from 0 to 1 (Nyquist); omega is radians/sample.
if nargin==0, folder=fileparts(mfilename('fullpath')); end
d=load(fullfile(folder,'results.mat'));
labels=["Butterworth 10"; "FIR 4"; "FIR 12"];
errors=zeros(3,6);
allShifts=[d.shift1;d.shift2;d.shift3];
rows=1:(size(d.x,1)-max(allShifts(:,1)));
columns=1:(size(d.x,2)-max(allShifts(:,2)));
reference=d.x(rows,columns);
for k=1:3
    key=num2str(k);
    b=d.(['b' key]); a=d.(['a' key]);
    rowClean=filter(b,a,d.x,[],2); rowNoisy=filter(b,a,d.xn,[],2);
    clean=filter(b,a,rowClean,[],1); noisy=filter(b,a,rowNoisy,[],1);
    delays=d.(['shift' key]);
    crop=@(img) img(rows+delays(1),columns+delays(2));
    dc=sum(b)/sum(a);
    step=filter(b,a,ones(size(d.(['step' key]))));
    delta=zeros(size(step)); delta(1)=1; impulse=filter(b,a,delta);
    % Evaluate the polynomial directly at exp(-i*omega), matching the z^-1 convention.
    z=exp(-1i*d.omega);
    H=polyval(fliplr(b),z)./polyval(fliplr(a),z);
    % The full unwrapped phase and group delay are archived. Compare in the
    % passband, where all three filters have appreciable magnitude.
    pass=d.frequency<=.36; phase=unwrap(angle(H));
    groupDelay=-gradient(phase,d.omega(2)-d.omega(1));
    metrics=[dc, max(0,max(step)-dc), mean((noisy-d.x).^2,'all'), ...
        mean((crop(noisy)-reference).^2,'all'),mean((crop(noisy)/dc^2-reference).^2,'all'), ...
        mean((crop(clean)/dc^2-reference).^2,'all'), ...
        max([0,max(clean(:))/dc^2-max(d.x(:)),min(d.x(:))-min(clean(:))/dc^2]), ...
        mean(groupDelay(pass)),std(groupDelay(pass))];
    rawPhase=d.(['phase' key]); rawDelay=d.(['group_delay' key]);
    errors(k,:)=[max(diffmax(rowClean,d.(['row_clean' key])),diffmax(rowNoisy,d.(['row_noisy' key]))), ...
        max(diffmax(clean,d.(['clean' key])),diffmax(noisy,d.(['noisy' key]))), ...
        max(diffmax(step,d.(['step' key])),diffmax(impulse,d.(['impulse' key]))), ...
        max(diffmax(H,d.(['H' key])),diffmax(abs(H),d.(['magnitude' key]))), ...
        max(diffmax(phase(pass),rawPhase(pass)),diffmax(groupDelay(pass),rawDelay(pass))), ...
        diffmax(metrics,d.(['metrics' key]))];
    results(k)=struct('name',labels(k),'rowClean',rowClean,'clean',clean,'rowNoisy',rowNoisy, ...
        'noisy',noisy,'step',step,'impulse',impulse,'response',H,'metrics',metrics); %#ok<AGROW>
end
verification=array2table(errors,'VariableNames',{'rowMax','imageMax','transientMax','responseMax','passbandPhaseDelayMax','metricsMax'});
verification.Properties.RowNames=cellstr(labels);
disp(verification);
assert(all(errors(:)<1e-8),'FilterLab:ReplayMismatch','The report differs from the recomputed values.');
end
function value=diffmax(a,b)
assert(isequal(size(a),size(b)),'FilterLab:ReplayShape','Array dimensions differ.');
value=max(abs(a-b),[],'all');
end
