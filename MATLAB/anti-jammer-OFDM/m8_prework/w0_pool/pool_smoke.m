function pool_smoke(n_workers)
%POOL_SMOKE  [M8-PRE] W0: can a compiled exe start a local pool and report progress?
%
%   pool_smoke          2 workers
%   pool_smoke 4        (exe: pool_smoke.exe 4)
%
%   Starts parpool('Processes', n), then runs
%     1. a parfor whose iterations send() to a DataQueue with an afterEach callback;
%     2. parfeval futures with an afterEach callback on the futures;
%     3. a parfeval that is cancelled while it runs.
%   Each callback prints its time since the batch started, so the log shows whether
%   progress arrives while the work runs (live) or only when it ends (batched).
%   Research harness for decision 11 of docs/milestone8/plan.md; not deliverable code.
%   Needs the Parallel Computing Toolbox (R2026a) by design.

if nargin < 1
    n_workers = 2;
elseif ischar(n_workers)                    % exe arguments arrive as text
    n_workers = str2double(n_workers);
end
n_cases = 8;
t_case = 1.0;                               % seconds of work per case

fprintf('W0 pool smoke: isdeployed = %d, MATLAB %s\n', isdeployed, version);

existing = gcp('nocreate');
if ~isempty(existing)
    delete(existing);
end
t0 = tic;
pool = parpool('Processes', n_workers);
fprintf('pool start: %.1f s, %d workers\n', toc(t0), pool.NumWorkers);

% 1. parfor + DataQueue progress
q = parallel.pool.DataQueue;
t1 = tic;
afterEach(q, @(k) fprintf('  parfor progress  t = %5.2f s  case %d\n', toc(t1), k));
out = zeros(1, n_cases);
parfor k = 1:n_cases
    out(k) = work_case(k, t_case);
    send(q, k);
end
fprintf('parfor: %d cases of %.1f s in %.2f s, all finite = %d\n', ...
    n_cases, t_case, toc(t1), all(isfinite(out)));

% 2. parfeval + afterEach on the futures
t2 = tic;
futures(1:n_cases) = parallel.FevalFuture;
for k = 1:n_cases
    futures(k) = parfeval(pool, @work_case, 1, k, t_case);
end
cb = afterEach(futures, @(r) fprintf('  parfeval progress t = %5.2f s  result %.4f\n', toc(t2), r), 0);
wait(cb);
res = fetchOutputs(futures);
fprintf('parfeval: %d cases in %.2f s, all finite = %d\n', n_cases, toc(t2), all(isfinite(res)));

% 3. cancel a running future
t3 = tic;
f = parfeval(pool, @work_case, 1, 99, 30);
pause(1.0);
state_before = f.State;
cancel(f);
fprintf('cancel: state before = %s, after = %s, took %.2f s\n', state_before, f.State, toc(t3));

t4 = tic;
delete(pool);
fprintf('pool delete: %.1f s\n', toc(t4));
fprintf('W0 total: %.1f s\n', toc(t0));
end

function r = work_case(k, seconds)
%WORK_CASE  Busy work for about SECONDS; returns a finite number.
rng(k);
t = tic;
r = 0;
while toc(t) < seconds
    r = r + sum(svd(randn(60))) * 1e-6;
end
end
