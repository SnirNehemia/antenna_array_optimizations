function not_my_jam(config_path, mode, out_folder, extra)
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
%   not_my_jam.exe config check out_folder [pictures]
%       The installation check: opens the window, runs the geometry check,
%       the loading calculator, a single run (its spectrograms and views of
%       the weights too; again on the workers) and a preview sweep of that
%       configuration (with its workers) and a coarse jammer map (a 30 deg
%       grid: seconds), saves a log (check.log) in out_folder, and closes.
%       The log ends with "CHECK PASSED", or "CHECK FAILED" and the reason.
%       With 'pictures' it also saves a picture of each tab: they show the
%       window on a machine nobody watches, take up to 8 GB of memory, and
%       one that cannot be saved is noted, not a failure.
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
    with_pictures = nargin >= 4;
    if with_pictures && ~strcmpi(extra, 'pictures')
        error('not_my_jam:Mode', 'After the check''s folder only ''pictures'' can follow, not ''%s''.', extra);
    end
    installation_check(config_path, out_folder, with_pictures);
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

function installation_check(config_path, out_folder, with_pictures)
if ~exist(out_folder, 'dir')
    mkdir(out_folder);
end
log_file = fopen(fullfile(out_folder, 'check.log'), 'w');
closer = onCleanup(@() fclose(log_file));
note = @(varargin) log_line(log_file, sprintf(varargin{:}));
note('not_my_jam installation check, MATLAB %s, deployed %d', version, isdeployed);
note('configuration: %s', config_path);
steps = {'check_geometry', 'compute', 'single_run', 'pool', 'player', 'views', 'sweep', 'map'};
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
        elseif strcmp(steps{k}, 'pool')
            workers = app.test_access().raw.sweep.workers;
            with_pool = workers > 0 && ~isempty(ver('parallel'));
            if with_pool                                      % a short single run starts none, but uses an open one
                if isempty(gcp('nocreate'))
                    parpool(workers);                         % [MATLAB] Parallel Computing Toolbox
                end
                app.test_do('single_run');
            end
        elseif strcmp(steps{k}, 'player')
            app.test_do('view', 'Weights');
            app.test_do('play', 'fast');                      % to the last packet
            app.test_do('view', 'Beam pattern');
        elseif strcmp(steps{k}, 'views')
            n_drawn = check_views(app);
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
            case 'pool'
                detail = 'not used: no workers in the configuration, or no Parallel Computing Toolbox';
                if with_pool
                    if isempty(t.single_result) || ~t.single_result.used_pool
                        error('not_my_jam:Check', 'the single run did not use the pool of %d workers', workers);
                    end
                    detail = sprintf('the single run again, on %d workers', workers);
                end
            case 'player'
                last = size(t.single_result.weights, 2);
                if t.player.packet ~= last || t.player.playing
                    error('not_my_jam:Check', 'the player stopped at packet %d of %d', t.player.packet, last);
                end
                detail = sprintf('the weights of %d elements played to packet %d', ...
                                 size(t.single_result.weights, 1), last);
            case 'views'
                detail = sprintf('%d spectrograms, the dials and the tiles drawn', n_drawn);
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
                detail = sprintf('%d directions (a %g deg grid); %s, %s: %s %s, %s %s', ...
                                 numel(t.map_result.weights_sr), MAP_CHECK_STEP_DEG, t.map_table{1, 1}, ...
                                 t.map_table{1, 2}, t.map_columns{3}, t.map_table{1, 3}, ...
                                 t.map_columns{5}, t.map_table{1, 5});
        end
        note('%s: done (%.1f s). %s', steps{k}, toc(clock_start), detail);
    end
    if with_pictures && ~verLessThan('matlab', '9.9')                      % [MATLAB] exportapp: R2020b+
        tabs = app.test_access().tabs;                    % the main tabs (the single run has its own)
        n_tabs = numel(tabs.Children);
        n_saved = 0;
        try                                               % every step is checked by now: a picture only shows it
            if ~isempty(ver('parallel'))
                delete(gcp('nocreate'));                  % the pictures take up to 8 GB; the pool holds 2
            end
            for k = 1:n_tabs
                tabs.SelectedTab = tabs.Children(k);
                drawnow;
                exportapp(app.fig, fullfile(out_folder, sprintf('tab_%d.png', k)));
                n_saved = k;
            end
            note('pictures of the %d tabs saved', n_tabs);
        catch err
            note(['pictures: %d of the %d tabs saved, then the capture stopped (%s). It needs up to 8 GB of free ' ...
                  'memory; the steps above are not affected'], n_saved, n_tabs, err.message);
        end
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

function n_drawn = check_views(app)
% Every spectrogram over both spans, the dials and the tiles; then the
% views the tab opened with.
t = app.test_access();
plots = t.left_items;
left_ax = t.player.time_axes(1);
spans = {'the whole run', 'the packet shown'};
n_drawn = 0;
for p = 2:numel(plots)                                    % 1: the MER per packet
    for s = 1:numel(spans)
        app.test_do('left_plot', plots{p}, spans{s});
        drawnow;
        if isempty(findobj(left_ax, 'Type', 'image'))
            error('not_my_jam:Check', 'nothing drawn for "%s" over %s', plots{p}, spans{s});
        end
        n_drawn = n_drawn + 1;
    end
end
app.test_do('left_plot', plots{1}, spans{2});
app.test_do('view', 'Weights');
for form = {'dials', 'tiles'}
    app.test_do('weight_view', [form{1}, ': the packet shown']);
    drawnow;
    if isempty(app.test_access().element_player.values)
        error('not_my_jam:Check', 'the %s were not drawn', form{1});
    end
end
app.test_do('weight_view', 'lines: over the run');
app.test_do('view', 'Beam pattern');
end

function log_line(file, text)
fprintf(file, '%s  %s\r\n', datestr(now, 'HH:MM:SS'), text);
fprintf('%s\n', text);
end
