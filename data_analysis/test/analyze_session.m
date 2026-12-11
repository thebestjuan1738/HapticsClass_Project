function S = analyze_session(db_path, cfg, session_id, participant, t_start)
% ANALYZE_SESSION  Process one recording (.db) into time series and a
% per-visit summary table. No plotting; see plot_session for figures.
%
%   S = analyze_session(db_path, cfg)
%   S = analyze_session(db_path, cfg, session_id, participant, t_start)
%
%   cfg          struct from analysis_config
%   session_id   label stored in every row of S.visits (default: file name)
%   participant  participant label (default: "")
%   t_start      analysis start in s (default: cfg.T_START)
%
%   S.visits has one row per screen visit, with session and participant
%   columns, so tables from many sessions can be stacked with vertcat.
%
%   Methods:
%     EDA          percent change from the tutorial-screen baseline mean
%     Heart rate   FFT band-pass, peak detection, Lipponen & Tarvainen (2019)
%                  artefact correction (lt_classify)
%     Temperature  within-visit change and slope, after Vergara et al. (2017);
%                  no baseline

[~, file_name] = fileparts(db_path);
if nargin < 3 || strlength(session_id) == 0, session_id = string(file_name); end
if nargin < 4, participant = ""; end
if nargin < 5 || isnan(t_start), t_start = cfg.T_START; end
session_id = string(session_id);
participant = string(participant);

S.session = session_id;
S.participant = participant;
S.db_path = string(db_path);
S.t_start = t_start;

%% Read the database
conn = sqlite(db_path, 'readonly');
raw = fetch(conn, 'SELECT * FROM data ORDER BY id');
close(conn);
raw = raw(raw.time >= t_start, :);          % skip the setup period
if height(raw) == 0
    error('analyze_session:empty', '%s: no rows after t_start = %g s', session_id, t_start);
end

S.time   = raw.time;
S.screen = string(raw.screen);
S.x = raw.x;  S.y = raw.y;  S.z = raw.z;
S.F_x = raw.F_x;  S.F_y = raw.F_y;  S.F_z = raw.F_z;

%% Physiological sensors from raw ADC counts
S.eda_V  = raw.eda * cfg.V_REF / cfg.ADC_MAX;                 % EDA output (V)
S.temp_C = (raw.temp * cfg.V_REF / cfg.ADC_MAX - 0.5) * 100;  % MCP9700: 10 mV/degC, 0.5 V at 0 degC
S.pulse  = raw.pulse;                                         % raw PPG waveform (counts)

%% Pulse: FFT band-pass filter
% Resample onto an even grid (the FFT assumes equal spacing). Rows saved
% twice with the same timestamp are dropped first; interp1 needs unique times.
fs = cfg.FS;
t_u = (S.time(1) : 1/fs : S.time(end))';
[t_unique, i_unique] = unique(S.time);
pulse_u = interp1(t_unique, S.pulse(i_unique), t_u, 'linear');

N = numel(pulse_u);
spectrum = fft(pulse_u - mean(pulse_u));
f = (0:N-1)' * fs / N;
f_abs = min(f, fs - f);                     % upper half mirrors the lower half

gain = zeros(N, 1);
gain(f_abs >= cfg.F_LOW & f_abs <= cfg.F_HIGH) = 1;
lo = f_abs > cfg.F_LOW - cfg.TAPER & f_abs < cfg.F_LOW;     % ramp up 0 -> 1
gain(lo) = 0.5 * (1 - cos(pi * (f_abs(lo) - (cfg.F_LOW - cfg.TAPER)) / cfg.TAPER));
hi = f_abs > cfg.F_HIGH & f_abs < cfg.F_HIGH + cfg.TAPER;   % ramp down 1 -> 0
gain(hi) = 0.5 * (1 + cos(pi * (f_abs(hi) - cfg.F_HIGH) / cfg.TAPER));

S.t_u = t_u;
S.pulse_clean = real(ifft(spectrum .* gain));

% One-sided amplitude spectrum (for plotting and the dominant pulse rate)
half = 1 : floor(N/2) + 1;
S.f_half = f(half);
S.amp = abs(spectrum(half)) / N;
S.amp(2:end) = 2 * S.amp(2:end);
in_band = S.f_half >= cfg.F_LOW & S.f_half <= cfg.F_HIGH;
[~, S.k_peak] = max(S.amp .* in_band);
S.f_peak = S.f_half(S.k_peak);

%% Beats: peaks >= MIN_BEAT_GAP apart, prominent, and above zero (rejects
% the dicrotic notch)
S.beats = islocalmax(S.pulse_clean, 'MinSeparation', cfg.MIN_BEAT_GAP, 'SamplePoints', t_u, ...
    'MinProminence', 0.5 * std(S.pulse_clean)) & S.pulse_clean > 0;
beat_times = t_u(S.beats);
S.beat_times = beat_times;

%% Pulse intervals and artefact correction, Lipponen & Tarvainen (2019),
% Section 2.2: extra beat removed (intervals merged), missed beat split in
% half, ectopic/long/short replaced by linear interpolation.
rr_raw = diff(beat_times);
S.hr_raw = 60 ./ rr_raw;
S.hr_raw_time = beat_times(2:end);          % stamped at the interval's second beat
cls = lt_classify(rr_raw, cfg.LT_ALPHA, cfg.LT_C1, cfg.LT_C2);
S.cls = cls;

j_extra  = find(cls.extra);
j_missed = find(cls.missed);
j_interp = find((cls.ectopic | cls.longshort) & ~cls.extra & ~cls.missed);

remove_beat = false(size(beat_times));
remove_beat(j_extra + 1) = true;            % the detection that ends the short interval
added_beats = (beat_times(j_missed) + beat_times(j_missed + 1)) / 2;
beat_times_c = sort([beat_times(~remove_beat); added_beats]);

rr_c = diff(beat_times_c);
hr_time = beat_times_c(2:end);
from_extra  = ismember(hr_time, beat_times(min(j_extra + 2, end)));
from_missed = ismember(hr_time, [added_beats; beat_times(j_missed + 1)]);
to_interp   = ismember(hr_time, beat_times(j_interp + 1));

rr_c(to_interp) = NaN;
rr_c = fillmissing(rr_c, 'linear', 'SamplePoints', hr_time, 'EndValues', 'nearest');
S.hr_time = hr_time;
S.heart_rate = 60 ./ rr_c;                  % bpm, corrected
S.hr_bad = from_extra | from_missed | to_interp;

S.artifacts = struct('beats', numel(beat_times), 'intervals', numel(rr_raw), ...
    'ectopic', sum(cls.ectopic), 'longshort', sum(cls.longshort & ~cls.missed & ~cls.extra), ...
    'missed', numel(j_missed), 'extra', numel(j_extra), 'pct', 100 * mean(cls.any));

%% Baselines (EDA, heart rate) from the tutorial screen
in_base = S.screen == cfg.BASELINE_SCREEN;
if ~any(in_base)
    warning('analyze_session:noBaseline', ...
        '%s: no "%s" rows after t_start; using the first %g s as the baseline.', ...
        session_id, cfg.BASELINE_SCREEN, cfg.BASELINE_FALLBACK_S);
    in_base = S.time < S.time(1) + cfg.BASELINE_FALLBACK_S;
end
S.t_base = [min(S.time(in_base)) max(S.time(in_base))];
S.eda_base = mean(S.eda_V(in_base));
S.hr_base  = median(S.heart_rate(hr_time >= S.t_base(1) & hr_time <= S.t_base(2)));

% EDA: percent change from baseline (+ = more aroused than at baseline)
S.eda_pct = 100 * (S.eda_V - S.eda_base) / S.eda_base;

%% Per screen visit
% A visit is one continuous stretch on a screen; a screen that comes back
% later counts as a new visit.
time = S.time;
v_start = [1; find(S.screen(2:end) ~= S.screen(1:end-1)) + 1];
v_end   = [v_start(2:end) - 1; numel(time)];
n = numel(v_start);
t0 = time(v_start);
t1 = time(v_end);
W = cfg.TEMP_WINDOW_S;

eda_mean = NaN(n, 1);  eda_slope = NaN(n, 1);
temp_dT  = NaN(n, 1);  temp_slope = NaN(n, 1);  temp_mean = NaN(n, 1);
hr_mean  = NaN(n, 1);  hr_fixed = NaN(n, 1);
for v = 1:n
    r = v_start(v) : v_end(v);
    tv = time(r);
    eda_mean(v)  = mean(S.eda_pct(r));
    temp_mean(v) = mean(S.temp_C(r));

    % Heart-rate intervals that end inside this visit
    if v < n
        in_v = hr_time >= t0(v) & hr_time < t0(v+1);
    else
        in_v = hr_time >= t0(v);
    end
    if any(in_v)
        hr_mean(v)  = mean(S.heart_rate(in_v));
        hr_fixed(v) = 100 * mean(S.hr_bad(in_v));
    end

    % Slopes (straight-line fit), only for visits long enough to fit a line
    if t1(v) - t0(v) >= cfg.MIN_SLOPE_S
        p = polyfit(tv, S.eda_pct(r), 1);
        eda_slope(v) = p(1) * 60;           % %/min
        p = polyfit(tv, S.temp_C(r), 1);
        temp_slope(v) = p(1) * 60;          % degC/min
    end

    % Temperature change within the visit (Vergara et al., 2017): mean of
    % the last W s minus mean of the first W s, non-overlapping windows
    if t1(v) - t0(v) >= 2 * W
        first = tv < t0(v) + W;
        last  = tv > t1(v) - W;
        temp_dT(v) = mean(S.temp_C(r(last))) - mean(S.temp_C(r(first)));
    end
end

S.visits = table(repmat(session_id, n, 1), repmat(participant, n, 1), (1:n)', ...
    S.screen(v_start), t0, t1, t1 - t0, eda_mean, eda_slope, ...
    temp_mean, temp_dT, temp_slope, hr_mean, hr_fixed, ...
    'VariableNames', {'session', 'participant', 'visit', 'screen', 'start_s', 'end_s', ...
    'duration_s', 'eda_pct', 'eda_slope_pct_per_min', 'temp_mean_C', 'temp_dT_C', ...
    'temp_slope_C_per_min', 'hr_bpm', 'hr_corrected_pct'});

%% EDA at 1 Hz (after Romine et al., 2020; EDA only)
% EDA: mean of the samples in each whole second. Screen and visit: the one
% that covers most of that second. Seconds with fewer than
% cfg.MIN_SAMPLES_PER_S samples (gaps, edges) are dropped. The z-scores
% are added in analyze_all_sessions (they need all of a participant's data).
visit_of_sample = cumsum([true; S.screen(2:end) ~= S.screen(1:end-1)]);
[g, sec] = findgroups(floor(time));
n_samp = splitapply(@numel, time, g);
keep = n_samp >= cfg.MIN_SAMPLES_PER_S;
vis_1 = splitapply(@mode, visit_of_sample, g);
eda_1 = splitapply(@mean, S.eda_V, g);
k = numel(sec);
S.seconds = table(repmat(session_id, k, 1), repmat(participant, k, 1), sec + 0.5, ...
    S.screen(v_start(vis_1)), vis_1, eda_1, n_samp, ...
    'VariableNames', {'session', 'participant', 't_s', 'screen', 'visit', ...
    'eda_V', 'n_samples'});
S.seconds = S.seconds(keep, :);
end
