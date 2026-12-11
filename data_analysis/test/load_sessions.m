function T = load_sessions(csv_path)
% LOAD_SESSIONS  Read the session list (sessions.csv).
%   One row per recording:
%     file         .db file name, relative to the CSV's folder (or a full path)
%     session      short label used in tables and figure titles
%     participant  participant ID (same ID on several rows = repeated sessions)
%     t_start_s    analysis start in s (end of the setup period); blank = default
%     include      1 = analyze, 0 = skip (keep bad recordings listed, with a note)
%     notes        free text
%   Returns only the included rows, with file resolved to a full path.
opts = detectImportOptions(csv_path, 'TextType', 'string', 'Delimiter', ',');
opts = setvartype(opts, {'file', 'session', 'participant', 'notes'}, 'string');
opts = setvartype(opts, {'t_start_s', 'include'}, 'double');
T = readtable(csv_path, opts);
T = T(T.include == 1, :);

folder = fileparts(csv_path);
for i = 1:height(T)
    if ~isfile(T.file(i))
        T.file(i) = fullfile(folder, T.file(i));
    end
    if ~isfile(T.file(i))
        error('load_sessions:missing', 'Session file not found: %s', T.file(i));
    end
end
end
