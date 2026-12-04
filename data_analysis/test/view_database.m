
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%Name: haptic experiment data viewing
% Contact: jensen.coombs@my.utexas.edu
% Affiliation: HuCo Lab at University of Texas in Austin
% Created: 11/10/2026
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

clear,clc, close all

%% Settings
% Database file: by default, the .db next to this script. Change the name
% (or give a full path) to view a different recording.
script_dir = fileparts(mfilename('fullpath'));
db_path = fullfile(script_dir, "test_sensors.db");

% ADC conversion (Arduino Uno R4: 14-bit, 5 V reference; see
% arduino_firmware/SensorPassthrough). Use ADC_MAX = 1023 for an Uno R3.
ADC_MAX = 16383;
V_REF   = 5.0;

% Background colors for each experiment screen
screen_names  = ["design", "report", "rest"];
screen_colors = [0.75 0.95 0.75;    % design: green
                 0.75 0.85 0.98;    % report: blue
                 0.92 0.92 0.92];   % rest:   gray

%% Reading Database
conn = sqlite(db_path, 'readonly');

% Fetch data from a specific table into a MATLAB Table object
raw_data = fetch(conn, 'SELECT * FROM data ORDER BY id');

% Close the connection when done
close(conn);

% Indexing rows from data
screen = string(raw_data.screen);   % string array so screen == "design" works

time = raw_data.time;

x = raw_data.x;
y = raw_data.y;
z = raw_data.z;

F_x = raw_data.F_x;
F_y = raw_data.F_y;
F_z = raw_data.F_z;

%% Converting physiological sensors from raw ADC counts
eda_V  = raw_data.eda * V_REF / ADC_MAX;                 % EDA output (V)
temp_C = (raw_data.temp * V_REF / ADC_MAX - 0.5) * 100;  % MCP9700: 10 mV/degC, 0.5 V at 0 degC
pulse  = raw_data.pulse;                                 % raw PPG waveform (counts)

%% Cleaning the pulse signal with an FFT band-pass filter
% Step 1: resample onto an evenly spaced time grid. The FFT assumes every
% sample is exactly 1/fs apart; the logged times wobble slightly and have
% an occasional gap, so interpolate onto a perfect grid first.
fs = 20;                                    % Hz (database save rate, 0.05 s)
t_u = (time(1) : 1/fs : time(end))';
pulse_u = interp1(time, pulse, t_u, 'linear');

% Step 2: band-pass in the frequency domain.
%   - FFT turns the waveform into how much of each frequency it contains.
%   - Keep 0.7-3.5 Hz (42-210 bpm, where a heartbeat can be); set the rest
%     to zero: below is drift (breathing, hand pressure), above is noise.
%   - The band edges are tapered smoothly over TAPER Hz instead of cut off
%     sharply; a hard cut makes small artificial ripples ("ringing").
%   - Inverse FFT turns the kept frequencies back into a waveform.
F_LOW  = 0.7;                               % Hz
F_HIGH = 3.5;                               % Hz
TAPER  = 0.2;                               % Hz

N = numel(pulse_u);
spectrum = fft(pulse_u - mean(pulse_u));
f = (0:N-1)' * fs / N;
f_abs = min(f, fs - f);                     % the FFT's upper half mirrors the lower half

gain = zeros(N, 1);
gain(f_abs >= F_LOW & f_abs <= F_HIGH) = 1;
lo = f_abs > F_LOW - TAPER & f_abs < F_LOW;              % ramp up 0 -> 1
gain(lo) = 0.5 * (1 - cos(pi * (f_abs(lo) - (F_LOW - TAPER)) / TAPER));
hi = f_abs > F_HIGH & f_abs < F_HIGH + TAPER;            % ramp down 1 -> 0
gain(hi) = 0.5 * (1 + cos(pi * (f_abs(hi) - F_HIGH) / TAPER));

pulse_clean = real(ifft(spectrum .* gain));

% One-sided amplitude spectrum, for plotting and the average heart rate
half = 1 : floor(N/2) + 1;
f_half = f(half);
amp = abs(spectrum(half)) / N;
amp(2:end) = 2 * amp(2:end);
in_band = f_half >= F_LOW & f_half <= F_HIGH;
[~, k_peak] = max(amp .* in_band);
f_peak = f_half(k_peak);
fprintf('Dominant pulse frequency %.2f Hz = %.1f bpm (resolution %.1f bpm)\n', ...
    f_peak, 60 * f_peak, 60 * fs / N);

% Steps 3-4: find each beat on the cleaned waveform and take
% 60 / (time between beats). A beat must be a peak that
%   - is at least 0.4 s from the previous one (under 150 bpm),
%   - stands out from its surroundings (prominence), and
%   - is above the waveform's average (> 0); this rejects the small
%     secondary bump in each pulse wave (the dicrotic notch).
beats = islocalmax(pulse_clean, 'MinSeparation', 0.4, 'SamplePoints', t_u, ...
    'MinProminence', 0.5 * std(pulse_clean)) & pulse_clean > 0;
beat_times = t_u(beats);
heart_rate = 60 ./ diff(beat_times);        % bpm, one value per beat interval
fprintf('Detected %d beats, mean heart rate %.1f bpm\n', ...
    numel(beat_times), mean(heart_rate));

%% Plotting data
% Plotting kinematic data
figure(1)
sgtitle('Kinematic Measurements')

subplot(3,1,1)
plot(time, x, 'b*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('x-position (mm)')

subplot(3,1,2)
plot(time, y, 'r*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('y-position (mm)')

subplot(3,1,3)
plot(time, z,'k*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('z-position (mm)')
xlabel('Time (sec)')

% Plotting kinetic data
figure(2)
sgtitle('Kinetic Measurements')

subplot(3,1,1)
plot(time, F_x, 'b*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Force in x (N)')

subplot(3,1,2)
plot(time, F_y, 'r*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Force in y (N)')

subplot(3,1,3)
plot(time, F_z,'k*')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Force in z (N)')
xlabel('Time (sec)')

% Plotting scatterplot of position
% The first sample is skipped: it is taken before the device reports a
% settled position and jumps away from the rest of the trace.
figure(3)
scatter3(x(2:end), z(2:end), y(2:end), 5, time(2:end),'filled')
hold on
scatter3(x(2),z(2),y(2), 100, [0, 0, 0], 'filled')   % black dot = start

colormap(turbo)
cb = colorbar;
cb.Label.String = 'Time (sec)';

title('Full Experiment Position Tracking')
xlabel('X (mm)')
ylabel('Z (mm)')
zlabel('Y (mm)')

% Plotting sketched lines
% Sketching = stylus pressed into the page (F_y > 0) while on the design
% screen. Contact on the report/rest screens is the hand resting, not drawing.
sketching = F_y > 0 & screen == "design";

% Break the dashed line wherever contact is lost, so separate strokes are
% not joined together (MATLAB leaves a gap in a line at every NaN).
x_line = x;  z_line = z;
x_line(~sketching) = NaN;
z_line(~sketching) = NaN;

figure(4)
scatter(x(sketching), z(sketching), 20, time(sketching), 'filled')
hold on
plot(x_line, z_line, '--k')

colormap(turbo)
cb = colorbar;
cb.Label.String = 'Time (sec)';

title('Sketched lines tracking')
xlabel('X (mm)')
ylabel('Z (mm)')

figure(5)
% tiledlayout keeps the legend in its own tile, so it doesn't shrink the
% bottom plot, and lines up the y-labels
tl = tiledlayout(4, 1, 'TileSpacing', 'compact');
title(tl, 'Physiological sensor output')
nexttile
plot(time, eda_V,'k-')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('EDA (V)')

nexttile
plot(t_u, pulse_clean,'k-')
hold on
plot(beat_times, pulse_clean(beats), 'rv', 'MarkerFaceColor', 'r')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Pulse (filtered)')

nexttile
plot(beat_times(2:end), heart_rate, 'k.-')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Heart Rate (bpm)')

nexttile
plot(time, temp_C,'k-')
shade_screens(time, screen, screen_names, screen_colors)
ylabel('Skin Temp (\circC)')
xlabel('Time (sec)')

legend_patches = gobjects(1, numel(screen_names));
for i = 1:numel(screen_names)
    legend_patches(i) = patch(NaN, NaN, screen_colors(i,:), 'EdgeColor', 'none');
end
lgd = legend(legend_patches, screen_names, 'Orientation', 'horizontal');
lgd.Layout.Tile = 'south';

% Pulse cleaning: raw vs. FFT-filtered, and the spectrum the filter used
figure(6)
sgtitle('Pulse Signal: Raw vs. FFT Band-Pass Filtered')

ax1 = subplot(3,1,1);
plot(time, pulse, 'Color', [0.5 0.5 0.5])
ylabel('Raw (counts)')
title('Original sensor data')

ax2 = subplot(3,1,2);
plot(t_u, pulse_clean, 'k-')
hold on
plot(beat_times, pulse_clean(beats), 'rv', 'MarkerFaceColor', 'r')
ylabel('Filtered (counts)')
xlabel('Time (sec)')
title(sprintf('Filtered %.1f-%.1f Hz, %d beats detected, mean %.0f bpm', ...
    F_LOW, F_HIGH, numel(beat_times), mean(heart_rate)))
linkaxes([ax1 ax2], 'x')
xlim(ax1, [time(1) time(end)])

subplot(3,1,3)
patch([F_LOW F_HIGH F_HIGH F_LOW], [0 0 1 1] * max(amp) * 1.3, ...
    [0.75 0.95 0.75], 'EdgeColor', 'none', 'FaceAlpha', 0.6)
hold on
plot(f_half, amp, 'k-')
plot(f_peak, amp(k_peak), 'rv', 'MarkerFaceColor', 'r')
text(f_peak, amp(k_peak), sprintf('  %.2f Hz = %.0f bpm', f_peak, 60*f_peak), ...
    'VerticalAlignment', 'bottom')
xlim([0 fs/2])
ylim([0 max(amp) * 1.3])
xlabel('Frequency (Hz)')
ylabel('Amplitude (counts)')
title('Frequency spectrum (green = kept band)')

%% Local functions
function shade_screens(time, screen, screen_names, screen_colors)
% Shade the background of the current axes by experiment screen. Each run
% of consecutive samples on the same screen gets one patch, so a screen
% that appears more than once (e.g. design -> report -> design) is shaded
% every time.
    ax = gca;
    hold(ax, 'on')
    xlim(ax, [time(1) time(end)])
    yl = ylim(ax);

    run_start = [1; find(screen(2:end) ~= screen(1:end-1)) + 1];
    run_end   = [run_start(2:end) - 1; numel(time)];

    for k = 1:numel(run_start)
        t0 = time(run_start(k));
        % End each patch where the next screen starts, so there are no gaps
        if k < numel(run_start)
            t1 = time(run_start(k+1));
        else
            t1 = time(run_end(k));
        end
        color = screen_colors(screen_names == screen(run_start(k)), :);
        if isempty(color)
            color = [1 1 1];    % unknown screen name: leave unshaded
        end
        p = patch(ax, [t0 t1 t1 t0], [yl(1) yl(1) yl(2) yl(2)], color, ...
            'EdgeColor', 'none', 'FaceAlpha', 0.6, 'HandleVisibility', 'off');
        uistack(p, 'bottom')
    end
    ylim(ax, yl)
end
