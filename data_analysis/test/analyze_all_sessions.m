% ANALYZE_ALL_SESSIONS  Run every recording in sessions.csv through the same
% analysis and write combined tables for statistics.
%
% Outputs (in results/):
%   all_seconds.csv        EDA at 1 Hz, all sessions stacked, raw (V) and
%                          z-scored per participant
%   all_visits.csv         one row per screen visit, all sessions stacked
%   screen_summary.csv     one row per session x screen (long format):
%                          visit-level measures averaged within each screen
%   session_summary.csv    one row per session: baseline, data quality
%   <session>_fig<k>.png   per-session figures, if SAVE_FIGURES is true
%
% To add a recording: copy its .db here and add a row to sessions.csv.
% EDA z-scores (Romine et al., 2020) use each participant's mean and SD over all
% of that participant's included sessions, so they change when sessions are
% added: always rerun this script on the full set.

clear, clc, close all

SAVE_FIGURES = false;   % true = export figures 1-8 of every session to results/

script_dir  = fileparts(mfilename('fullpath'));
results_dir = fullfile(script_dir, "results");
if ~isfolder(results_dir), mkdir(results_dir); end

cfg = analysis_config();
sessions = load_sessions(fullfile(script_dir, "sessions.csv"));
if numel(unique(sessions.session)) < height(sessions)
    error('Session labels in sessions.csv must be unique.');
end

seconds_all = table();
visits_all  = table();
session_sum = table();
for i = 1:height(sessions)
    row = sessions(i, :);
    fprintf('[%d/%d] %s (%s)\n', i, height(sessions), row.session, row.file);
    S = analyze_session(row.file, cfg, row.session, row.participant, row.t_start_s);

    seconds_all = [seconds_all; S.seconds]; %#ok<AGROW>
    visits_all  = [visits_all; S.visits]; %#ok<AGROW>
    session_sum = [session_sum; table(S.session, S.participant, S.t_start, ...
        S.time(end) - S.time(1), diff(S.t_base), S.eda_base, S.hr_base, ...
        S.artifacts.beats, S.artifacts.pct, ...
        'VariableNames', {'session', 'participant', 't_start_s', 'duration_s', ...
        'baseline_s', 'eda_base_V', 'hr_base_bpm', 'beats', 'hr_artifact_pct'})]; %#ok<AGROW>

    if SAVE_FIGURES
        plot_session(S, cfg)
        for k = 1:8
            exportgraphics(figure(k), fullfile(results_dir, ...
                sprintf('%s_fig%d.png', S.session, k)), 'Resolution', 150);
        end
        close all
    end
end

% EDA z-scores per participant (Romine et al., 2020): (x - mean) / SD, using
% the participant's own 1 Hz EDA pooled over all their sessions. EDA only:
% heart rate (bpm) and temperature (degC) stay in physical units.
z_names = {'eda_z'};
seconds_all = zscore_by_group(seconds_all, 'participant', {'eda_V'}, z_names);

% Mean EDA z per visit (from the seconds assigned to that visit), added to the
% visit table. A visit shorter than ~1 s may own no whole second: NaN.
visit_z = groupsummary(seconds_all, {'session', 'visit'}, 'mean', z_names);
visit_z = renamevars(visit_z, "mean_" + z_names, z_names);
visit_z = removevars(visit_z, 'GroupCount');
visits_all = outerjoin(visits_all, visit_z, 'Keys', {'session', 'visit'}, ...
    'Type', 'left', 'MergeKeys', true);
visits_all = sortrows(visits_all, {'session', 'visit'});

% Per session x screen. Visit measures are averaged over that screen's
% visits (NaN visits, e.g. too short for a temperature change, are skipped);
% n_visits and total_s say how much data each mean rests on.
measures = [{'eda_pct', 'eda_slope_pct_per_min', 'temp_mean_C', 'temp_dT_C', ...
    'temp_slope_C_per_min', 'hr_bpm', 'hr_corrected_pct'}, z_names];
screen_sum = groupsummary(visits_all, {'session', 'participant', 'screen'}, 'mean', measures);
screen_sum = renamevars(screen_sum, 'GroupCount', 'n_visits');
total_s = groupsummary(visits_all, {'session', 'screen'}, 'sum', 'duration_s');
screen_sum.total_s = total_s.sum_duration_s;   % same group order (session, screen)
screen_sum.n_temp_dT = groupsummary(visits_all, {'session', 'screen'}, ...
    @(v) sum(~isnan(v)), 'temp_dT_C').fun1_temp_dT_C;

writetable(seconds_all, fullfile(results_dir, "all_seconds.csv"));
writetable(visits_all,  fullfile(results_dir, "all_visits.csv"));
writetable(screen_sum,  fullfile(results_dir, "screen_summary.csv"));
writetable(session_sum, fullfile(results_dir, "session_summary.csv"));

fprintf('\n%d sessions, %d participants, %d visits, %d seconds. Tables written to %s\n', ...
    height(sessions), numel(unique(sessions.participant)), height(visits_all), ...
    height(seconds_all), results_dir);
disp(session_sum)
disp(screen_sum)

%% Local functions
function T = zscore_by_group(T, group_var, vars, out_names)
% z-score each variable within each group: (x - group mean) / group SD,
% ignoring NaN. A group with zero SD gets NaN (no variation to scale by).
[g, ~] = findgroups(T.(group_var));
for k = 1:numel(vars)
    x = T.(vars{k});
    mu = splitapply(@(v) mean(v, 'omitnan'), x, g);
    sd = splitapply(@(v) std(v, 'omitnan'), x, g);
    sd(sd == 0) = NaN;
    T.(out_names{k}) = (x - mu(g)) ./ sd(g);
end
end
