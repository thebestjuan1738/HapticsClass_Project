function cfg = analysis_config()
% ANALYSIS_CONFIG  Settings shared by every session analysis.
%   cfg = analysis_config() returns one struct used by analyze_session,
%   view_database (one session) and analyze_all_sessions (many sessions),
%   so every recording is processed with identical parameters.
%   Per-session settings (start time, participant) live in sessions.csv.

% Analysis start: rows before this time are dropped (setup period while
% the sensors are put on). Default only; sessions.csv overrides it per file.
cfg.T_START = 0;                    % s

% Baseline for EDA and heart rate: this screen (the tutorial), after T_START.
% If a recording has no such screen, the first BASELINE_FALLBACK_S are used.
cfg.BASELINE_SCREEN = "training";
cfg.BASELINE_FALLBACK_S = 10;       % s

% Per-visit slopes: only fitted for visits at least this long.
cfg.MIN_SLOPE_S = 10;               % s

% Skin temperature change within a visit, after Vergara et al. (2017):
% mean of the last TEMP_WINDOW_S minus mean of the first TEMP_WINDOW_S.
% Only computed when the two windows do not overlap (visit >= 2 windows).
cfg.TEMP_WINDOW_S = 10;             % s

% EDA at 1 Hz (Romine et al., 2020): a second is kept only if it has at
% least this many samples (20 Hz logging -> 20 per full second).
cfg.MIN_SAMPLES_PER_S = 10;

% Pulse: FFT band-pass on an even grid at the database save rate
cfg.FS     = 20;                    % Hz (database save rate, 0.05 s)
cfg.F_LOW  = 0.7;                   % Hz (42 bpm)
cfg.F_HIGH = 3.5;                   % Hz (210 bpm)
cfg.TAPER  = 0.2;                   % Hz, raised-cosine band edges

% Pulse-beat detection: minimum time between two detected beats
cfg.MIN_BEAT_GAP = 0.4;             % s (= 150 bpm maximum)

% Pulse-interval artefact correction: Lipponen & Tarvainen (2019).
% Constants as published; do not change them if the paper is cited.
cfg.LT_ALPHA = 5.2;                 % threshold scaling factor (Section 2)
cfg.LT_C1    = 0.13;                % ectopic decision boundary (Eq. 10)
cfg.LT_C2    = 0.17;                % ectopic decision boundary (Eq. 10)

% ADC conversion (Arduino Uno R4: 14-bit, 5 V reference).
% Use ADC_MAX = 1023 for an Uno R3.
cfg.ADC_MAX = 16383;
cfg.V_REF   = 5.0;

% Experiment screens and their background colors
cfg.screen_names  = ["training", "design", "disp_eval", "report", "rest"];
cfg.screen_colors = [0.98 0.90 0.75;    % training:  orange
                     0.75 0.95 0.75;    % design:    green
                     0.92 0.80 0.95;    % disp_eval: purple
                     0.75 0.85 0.98;    % report:    blue
                     0.92 0.92 0.92];   % rest:      gray
end
