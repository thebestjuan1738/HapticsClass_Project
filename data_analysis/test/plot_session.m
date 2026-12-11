function plot_session(S, cfg)
% PLOT_SESSION  Figures 1-8 for one session analyzed by analyze_session.
names  = cfg.screen_names;
colors = cfg.screen_colors;
time = S.time;  screen = S.screen;
x = S.x;  y = S.y;  z = S.z;
tag = " (" + S.session + ")";

%% Figure 1: kinematics
figure(1), clf
sgtitle("Kinematic Measurements" + tag, 'Interpreter', 'none')
data = {x, y, z};  lbl = {'x-position (mm)', 'y-position (mm)', 'z-position (mm)'};
style = {'b*', 'r*', 'k*'};
for i = 1:3
    subplot(3,1,i)
    plot(time, data{i}, style{i})
    shade_screens(time, screen, names, colors)
    ylabel(lbl{i})
end
xlabel('Time (sec)')

%% Figure 2: forces
figure(2), clf
sgtitle("Kinetic Measurements" + tag, 'Interpreter', 'none')
data = {S.F_x, S.F_y, S.F_z};  lbl = {'Force in x (N)', 'Force in y (N)', 'Force in z (N)'};
for i = 1:3
    subplot(3,1,i)
    plot(time, data{i}, style{i})
    shade_screens(time, screen, names, colors)
    ylabel(lbl{i})
end
xlabel('Time (sec)')

%% Figure 3: 3-D position (first sample skipped: taken before the device
% reports a settled position)
figure(3), clf
scatter3(x(2:end), z(2:end), y(2:end), 5, time(2:end), 'filled')
hold on
scatter3(x(2), z(2), y(2), 100, [0 0 0], 'filled')   % black dot = start
colormap(turbo)
cb = colorbar;  cb.Label.String = 'Time (sec)';
title("Full Experiment Position Tracking" + tag, 'Interpreter', 'none')
xlabel('X (mm)'), ylabel('Z (mm)'), zlabel('Y (mm)')

%% Figure 4: sketched strokes (stylus pressed, F_y > 0, on the design screen)
sketching = S.F_y > 0 & screen == "design";
x_line = x;  z_line = z;
x_line(~sketching) = NaN;               % NaN breaks the line between strokes
z_line(~sketching) = NaN;
figure(4), clf
scatter(x(sketching), z(sketching), 20, time(sketching), 'filled')
hold on
plot(x_line, z_line, '--k')
colormap(turbo)
cb = colorbar;  cb.Label.String = 'Time (sec)';
title("Sketched lines tracking" + tag, 'Interpreter', 'none')
xlabel('X (mm)'), ylabel('Z (mm)')

%% Figure 5: physiological signals
figure(5), clf
tl = tiledlayout(4, 1, 'TileSpacing', 'compact');
title(tl, "Physiological sensor output" + tag, 'Interpreter', 'none')

nexttile
plot(time, S.eda_pct, 'k-')
shade_screens(time, screen, names, colors)
yline(0, '--k', 'baseline', 'HandleVisibility', 'off')
ylabel('EDA change (%)')

nexttile
plot(S.t_u, S.pulse_clean, 'k-')
hold on
plot(S.beat_times, S.pulse_clean(S.beats), 'rv', 'MarkerFaceColor', 'r')
shade_screens(time, screen, names, colors)
ylabel('Pulse (filtered)')

nexttile
plot(S.hr_raw_time, S.hr_raw, '-', 'Color', [0.6 0.6 0.6])    % gray: before correction
hold on
plot(S.hr_time, S.heart_rate, 'k.-')                          % black: corrected
plot(S.hr_time(S.hr_bad), S.heart_rate(S.hr_bad), 'rx')       % red x: corrected intervals
shade_screens(time, screen, names, colors)
yline(S.hr_base, '--k', 'baseline', 'HandleVisibility', 'off')
ylabel('Heart Rate (bpm)')

nexttile
plot(time, S.temp_C, 'k-')
shade_screens(time, screen, names, colors)
ylabel('Skin temp (\circC)')
xlabel('Time (sec)')

legend_patches = gobjects(1, numel(names));
for i = 1:numel(names)
    legend_patches(i) = patch(NaN, NaN, colors(i,:), 'EdgeColor', 'none');
end
lgd = legend(legend_patches, names, 'Orientation', 'horizontal', 'Interpreter', 'none');
lgd.Layout.Tile = 'south';

%% Figure 6: pulse raw vs. filtered, and the spectrum
figure(6), clf
sgtitle("Pulse Signal: Raw vs. FFT Band-Pass Filtered" + tag, 'Interpreter', 'none')
ax1 = subplot(3,1,1);
plot(time, S.pulse, 'Color', [0.5 0.5 0.5])
ylabel('Raw (counts)')
title('Original sensor data')

ax2 = subplot(3,1,2);
plot(S.t_u, S.pulse_clean, 'k-')
hold on
plot(S.beat_times, S.pulse_clean(S.beats), 'rv', 'MarkerFaceColor', 'r')
ylabel('Filtered (counts)')
xlabel('Time (sec)')
title(sprintf('Filtered %.1f-%.1f Hz, %d beats detected, mean %.0f bpm', ...
    cfg.F_LOW, cfg.F_HIGH, numel(S.beat_times), mean(S.heart_rate)))
linkaxes([ax1 ax2], 'x')
xlim(ax1, [time(1) time(end)])

subplot(3,1,3)
patch([cfg.F_LOW cfg.F_HIGH cfg.F_HIGH cfg.F_LOW], [0 0 1 1] * max(S.amp) * 1.3, ...
    [0.75 0.95 0.75], 'EdgeColor', 'none', 'FaceAlpha', 0.6)
hold on
plot(S.f_half, S.amp, 'k-')
plot(S.f_peak, S.amp(S.k_peak), 'rv', 'MarkerFaceColor', 'r')
text(S.f_peak, S.amp(S.k_peak), sprintf('  %.2f Hz = %.0f bpm', S.f_peak, 60*S.f_peak), ...
    'VerticalAlignment', 'bottom')
xlim([0 cfg.FS/2])
ylim([0 max(S.amp) * 1.3])
xlabel('Frequency (Hz)'), ylabel('Amplitude (counts)')
title('Frequency spectrum (green = kept band)')

%% Figures 7-8: per screen visit, one bar per visit in order, colored by
% screen; the label on a bar is the slope within that visit
V = S.visits;
figure(7), clf
plot_visit_bars(V.eda_pct, V.eda_slope_pct_per_min, V.screen, names, colors, ...
    '%+.1f %%/min', 'EDA change from baseline (%)', ...
    "EDA per screen visit (labels: slope within the visit)" + tag)

figure(8), clf
plot_visit_bars(V.temp_dT_C, V.temp_slope_C_per_min, V.screen, names, colors, ...
    '%+.2f \\circC/min', 'Skin temp change within visit (\circC)', ...
    sprintf('Skin temperature: last %g s minus first %g s of each visit (labels: slope)', ...
    cfg.TEMP_WINDOW_S, cfg.TEMP_WINDOW_S) + tag)
if all(isnan(V.temp_dT_C))
    text(0.5, 0.5, sprintf('No visit is %g s or longer', 2 * cfg.TEMP_WINDOW_S), ...
        'Units', 'normalized', 'HorizontalAlignment', 'center')
end
end

%% Local functions
function plot_visit_bars(values, slopes, visit_screens, screen_names, screen_colors, ...
    slope_format, y_label, plot_title)
% One bar per screen visit, colored by screen, with each visit's slope on
% its bar. NaN values draw no bar; NaN slopes draw no label.
n = numel(values);
b = bar(1:n, values, 'FaceColor', 'flat', 'EdgeColor', [0.3 0.3 0.3]);
for v = 1:n
    c = screen_colors(screen_names == visit_screens(v), :);
    if isempty(c), c = [1 1 1]; end         % unknown screen name: white
    b.CData(v, :) = c;
end
hold on
yline(0, '--k', 'HandleVisibility', 'off')
for v = 1:n
    if ~isnan(slopes(v)) && ~isnan(values(v))
        if values(v) >= 0, va = 'bottom'; else, va = 'top'; end
        text(v, values(v), sprintf(slope_format, slopes(v)), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', va, 'FontSize', 8)
    end
end
yl = ylim;
ylim(yl + [-0.1 0.1] * diff(yl))            % room for the labels
xticks(1:n)
xticklabels(string((1:n)') + " " + visit_screens)
xtickangle(45)
set(gca, 'TickLabelInterpreter', 'none')
xlabel('Screen visit (in order)')
ylabel(y_label)
title(plot_title, 'Interpreter', 'tex')
end

function shade_screens(time, screen, screen_names, screen_colors)
% Shade the axes background by experiment screen, one patch per visit.
ax = gca;
hold(ax, 'on')
xlim(ax, [time(1) time(end)])
yl = ylim(ax);
run_start = [1; find(screen(2:end) ~= screen(1:end-1)) + 1];
run_end   = [run_start(2:end) - 1; numel(time)];
for k = 1:numel(run_start)
    t0 = time(run_start(k));
    if k < numel(run_start)
        t1 = time(run_start(k+1));          % end where the next screen starts
    else
        t1 = time(run_end(k));
    end
    color = screen_colors(screen_names == screen(run_start(k)), :);
    if isempty(color), color = [1 1 1]; end % unknown screen name: unshaded
    p = patch(ax, [t0 t1 t1 t0], [yl(1) yl(1) yl(2) yl(2)], color, ...
        'EdgeColor', 'none', 'FaceAlpha', 0.6, 'HandleVisibility', 'off');
    uistack(p, 'bottom')
end
ylim(ax, yl)
end
