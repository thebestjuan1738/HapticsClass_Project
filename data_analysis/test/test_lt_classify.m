%% Check lt_classify.m (Lipponen & Tarvainen 2019) on synthetic data
% Builds a clean beat series (~75 bpm with breathing-like variability),
% plants one artefact of each type at known times, and checks that the
% classifier finds each one with the right type and flags nothing else.
% Mirrors the paper's validation idea (simulated missed, extra and
% misaligned beats), at a much smaller scale.

clear, clc

rng(1)                                      % repeatable
n  = 600;
k  = (1:n)';
rr = 0.8 + 0.03 * sin(2 * pi * k / 4.5) + 0.01 * randn(n, 1);   % s
bt = [0; cumsum(rr)];                       % beat times

% Planted artefacts (beat numbers in the clean series)
k_missed  = 100;                            % detection 100 dropped
k_extra   = 200;                            % extra detection inside interval 200
k_ectopic = [300 400];                      % beats moved early by 0.25 s

t_missed  = bt(k_missed + 1);               % time of the dropped beat
t_extra   = (bt(k_extra) + bt(k_extra + 1)) / 2;
bt_art = bt;
bt_art(k_ectopic + 1) = bt(k_ectopic + 1) - 0.25;
bt_art(k_missed + 1) = [];
bt_art = sort([bt_art; t_extra]);
t_ectopic = bt(k_ectopic + 1) - 0.25;

rr_art = diff(bt_art);
cls = lt_classify(rr_art, 5.2, 0.13, 0.17);
t_end = bt_art(2:end);                      % each interval stamped at its end beat

% Report every flagged interval
flag = find(cls.any);
fprintf('%d of %d intervals flagged:\n', numel(flag), numel(rr_art));
for j = flag'
    types = ["ectopic", "long/short", "missed", "extra"];
    is = [cls.ectopic(j), cls.longshort(j) & ~cls.missed(j) & ~cls.extra(j), ...
          cls.missed(j), cls.extra(j)];
    fprintf('  interval %3d ends %7.2f s  RR %.3f s  -> %s\n', j, t_end(j), ...
        rr_art(j), strjoin(types(is), ', '));
end

% Expected: which intervals each planted artefact produces
near = @(t) find(abs(t_end - t) < 1e-9);
j_missed  = find(t_end > t_missed, 1);      % the long interval spanning the gap
j_extra   = near(t_extra);                  % the short first half (+1: second half)
j_ectopic = arrayfun(near, t_ectopic);      % short interval ending at the moved beat
% An early beat gives a short interval then a long one. By Eq. 10 and 13
% the long one is classified ectopic and the short one as short; both are
% corrected by interpolation.
ectopic_ok = cls.ectopic(j_ectopic + 1) & cls.longshort(j_ectopic);

ok = cls.missed(j_missed) && cls.extra(j_extra) && all(ectopic_ok);
expected = [j_missed; j_extra; j_extra + 1; j_ectopic(:); j_ectopic(:) + 1];
false_pos = setdiff(flag, expected);

fprintf('\nmissed beat found as missed:    %d\n', cls.missed(j_missed));
fprintf('extra beat found as extra:      %d\n', cls.extra(j_extra));
fprintf('early beats found (short + ectopic): %d of %d\n', sum(ectopic_ok), numel(j_ectopic));
fprintf('flags on normal beats:          %d\n', numel(false_pos));
if ok && isempty(false_pos)
    fprintf('PASS\n')
else
    fprintf('FAIL\n')
end
