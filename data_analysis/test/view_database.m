
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%Name: haptic experiment data viewing
% Contact: jensen.coombs@my.utexas.edu
% Affiliation: HuCo Lab at University of Texas in Austin
% Created: 11/10/2026
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%
% View ONE recording: prints its summary and draws figures 1-8.
% For all recordings at once, run analyze_all_sessions.
%
% Files:
%   analysis_config.m      settings shared by every session
%   sessions.csv           list of recordings (start time, participant, include)
%   analyze_session.m      processing for one .db file (no plots)
%   plot_session.m         figures for one session
%   analyze_all_sessions.m every session in sessions.csv -> combined tables
%   lt_classify.m          Lipponen & Tarvainen (2019) beat classification

clear, clc, close all

%% Which recording
SESSION = "demo2";      % a "session" label from sessions.csv

script_dir = fileparts(mfilename('fullpath'));
cfg = analysis_config();
sessions = load_sessions(fullfile(script_dir, "sessions.csv"));
row = sessions(sessions.session == SESSION, :);
if height(row) ~= 1
    error('Session "%s" not found (or listed twice) in sessions.csv', SESSION);
end

%% Analyze
S = analyze_session(row.file, cfg, row.session, row.participant, row.t_start_s);

A = S.artifacts;
fprintf('Session %s (participant %s), from t = %g s\n', S.session, S.participant, S.t_start);
fprintf('Dominant pulse frequency %.2f Hz = %.1f bpm\n', S.f_peak, 60 * S.f_peak);
fprintf(['Detected %d beats; artefacts: %d ectopic, %d long/short, %d missed, %d extra ' ...
    '(%.0f%% of %d intervals); mean pulse rate %.1f bpm after correction\n'], ...
    A.beats, A.ectopic, A.longshort, A.missed, A.extra, A.pct, A.intervals, mean(S.heart_rate));
fprintf('Baseline window (%s) %.1f-%.1f s: EDA %.4f V, heart rate %.1f bpm\n', ...
    cfg.BASELINE_SCREEN, S.t_base(1), S.t_base(2), S.eda_base, S.hr_base);

fprintf(['\nPer screen visit: EDA %% change from baseline; skin temperature mean, change\n' ...
    'within the visit (last %g s - first %g s; blank under %g s) and slope; slopes\n' ...
    'blank under %g s; heart rate and %% of its intervals corrected (high = unreliable):\n'], ...
    cfg.TEMP_WINDOW_S, cfg.TEMP_WINDOW_S, 2 * cfg.TEMP_WINDOW_S, cfg.MIN_SLOPE_S);
shown = removevars(S.visits, {'session', 'participant'});
num = varfun(@isnumeric, shown, 'OutputFormat', 'uniform');
shown(:, num) = varfun(@(c) round(c, 2), shown(:, num));
disp(shown)

%% Figures
plot_session(S, cfg)
