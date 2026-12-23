function not_my_jam(config_path, mode, out_folder)
% ══════════════════════════════════════════════════════════════════
% NOT_MY_JAM
% Start the anti-jam bench's window. The exe is built from this file.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   not_my_jam                       % from source/: the shipped bench_config.yaml
%   not_my_jam('my_config.yaml')     % another configuration
%   not_my_jam.exe my_config.yaml    % the compiled app (Run_not_my_jam.bat
%                                    % passes the shipped configuration)
%
%   not_my_jam(config, 'check', out_folder)
%   not_my_jam.exe config check out_folder
%       The installation check: opens the window, runs the geometry check,
%       the loading calculator, a single run and a preview sweep of that
%       configuration (with its workers) and a coarse jammer map (a 30 deg
%       grid: seconds), saves a picture of each tab and a log (check.log)
%       in out_folder, and closes. The log ends with
%       "CHECK PASSED", or "CHECK FAILED" and the reason.
%
%   Needs base MATLAB R2020a or newer. The Parallel Computing Toolbox, when
%   present, runs the sweeps and runs on a pool of workers.

if verLessThan('matlab', '9.8')
    error('not_my_jam:MATLAB', 'not_my_jam needs MATLAB R2020a (9.8) or newer; this is %s.', version);
end
here = fileparts(mfilename('fullpath'));
if ~isdeployed
    addpath(genpath(here));
end
if nargin < 1 || isempty(config_path)
    shipped = fullfile(here, 'bench_config.yaml');
    if ~isdeployed && isfile(shipped)
        config_path = shipped;
    else
        [file, folder] = uigetfile('*.yaml', 'Open a not_my_jam configuration');
        if isequal(file, 0)
            return
        end
        config_path = fullfile(folder, file);
    end
end
if ~isfile(config_path)
    error('not_my_jam:NotFound', 'Configuration not found: %s', config_path);
end
if nargin >= 2
    if ~strcmpi(mode, 'check') || nargin < 3
        error('not_my_jam:Mode', 'Usage: not_my_jam(config, ''check'', out_folder).');
    end
    installation_check(config_path, out_folder);
    return
end
try
    app = NotMyJamApp(config_path);
catch err
    if isdeployed                                       % no console to read it in
        uiwait(errordlg(err.message, 'not_my_jam: cannot open the configuration', 'modal'));
        return
    end
    rethrow(err);
end
app.run();
end

% ════════════════════════════════════════════════════════════════════
% THE INSTALLATION CHECK
% ════════════════════════════════════════════════════════════════════

function installation_check(config_path, out_folder)
if ~exist(out_folder, 'dir')
    mkdir(out_folder);
end
log_file = fopen(fullfile(out_folder, 'check.log'), 'w');
closer = onCleanup(@() fclose(log_file));
note = @(varargin) log_line(log_file, sprintf(varargin{:}));
note('not_my_jam installation check, MATLAB %s, deployed %d', version, isdeployed);
note('configuration: %s', config_path);
steps = {'check_geometry', 'compute', 'single_run', 'sweep', 'map'};
MAP_CHECK_STEP_DEG = 30;                                  % a coarse map: the check, not the result
app = [];
try
    clock_start = tic;
    app = NotMyJamApp(config_path, 'test', true);         % the user's remembered window is left alone
    drawnow;
    note('window opened (%.1f s)', toc(clock_start));
    t = app.test_access();
    if ~isempty(t.cfg_error)
        error('not_my_jam:Check', 'the configuration has an error: %s', t.cfg_error);
    end
    for k = 1:numel(steps)
        clock_start = tic;
        if strcmp(steps{k}, 'sweep')
            app.test_do('sweep', 'preview');
        elseif strcmp(steps{k}, 'map')
            app.test_do('edit', {'jammer_map', 'step_deg'}, MAP_CHECK_STEP_DEG);   % not saved
            app.test_do('map');
        else
            app.test_do(steps{k});
        end
        t = app.test_access();
        switch steps{k}
            case 'check_geometry'
                detail = t.geometry;
            case 'compute'
                if isempty(t.calc)
                    error('not_my_jam:Check', 'the loading calculator gave no result');
                end
                detail = t.calc_out;
            case 'single_run'
                if isempty(t.single_result)
                    error('not_my_jam:Check', 'the single run gave no result');
                end
                detail = sprintf('%d runs, pool used: %d', numel(t.single_result.seeds), ...
                                 t.single_result.used_pool);
            case 'sweep'
                if isempty(t.sweep_result)
                    error('not_my_jam:Check', 'the preview sweep gave no result');
                end
                detail = sprintf('%d x %d cells', numel(t.sweep_result.snr_port_db), ...
                                 numel(t.sweep_result.jnr_port_db));
            case 'map'
                if isempty(t.map_result) || isempty(t.map_table)
                    error('not_my_jam:Check', 'the jammer map gave no result');
                end
                detail = sprintf('%d directions (a %g deg grid); %s, %s: %s of the sky within 1 dB', ...
                                 numel(t.map_result.weights_sr), MAP_CHECK_STEP_DEG, t.map_table{1, 1}, ...
                                 t.map_table{1, 2}, t.map_table{1, 3});
        end
        note('%s: done (%.1f s). %s', steps{k}, toc(clock_start), detail);
    end
    if ~verLessThan('matlab', '9.9')                      % [MATLAB] exportapp: R2020b+
        tabs = app.test_access().tabs;                    % the main tabs (the single run has its own)
        for k = 1:numel(tabs.Children)
            tabs.SelectedTab = tabs.Children(k);
            drawnow;
            exportapp(app.fig, fullfile(out_folder, sprintf('tab_%d.png', k)));
        end
        note('pictures of the %d tabs saved', numel(tabs.Children));
    end
    note('CHECK PASSED');
catch err
    note('CHECK FAILED: %s', err.message);
end
delete(findall(groot, 'Type', 'figure'));             % the app exits once no window is open
try
    delete(gcp('nocreate'));                            % and without waiting for the pool's own shutdown
catch
end
end

function log_line(file, text)
fprintf(file, '%s  %s\r\n', datestr(now, 'HH:MM:SS'), text);
fprintf('%s\n', text);
end
