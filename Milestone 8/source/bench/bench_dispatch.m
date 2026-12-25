function [results, cancelled, used_pool] = bench_dispatch(n_jobs, job_fn, shared, workers, progress_fn)
% ══════════════════════════════════════════════════════════════════
% BENCH_DISPATCH
% Run independent jobs on a pool of workers when the Parallel Computing
% Toolbox is there, else one after another. The same results either way.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [results, cancelled, used_pool] = BENCH_DISPATCH(n_jobs, job_fn, shared, workers, progress_fn)
%
%   Each job is job_fn(shared, k), k = 1..n_jobs, and depends on nothing
%   but its arguments: its random streams come from its own seed, so the
%   order the jobs run in, and the worker that runs them, change nothing.
%
%   POOL when workers > 0 and the Parallel Computing Toolbox is installed
%   and licensed (in the compiled app, its runtime add-on). The shared data
%   (the array models, tens of MB) goes to each worker once, as a
%   parallel.pool.Constant; an open pool of another size is reused as it
%   is. LOOP otherwise, or when workers = 0.
%
%   PROGRESS AND CANCEL. After each job, progress_fn(done, n_jobs) is called
%   on the client; it returns false to cancel. Jobs not yet finished are
%   then cancelled and their results left empty. With a pool it is also
%   called every POLL_S while waiting, done unchanged, so that a window
%   can answer its user between two long jobs.
%
%   Inputs:
%       n_jobs      : number of jobs.
%       job_fn      : handle, result = job_fn(shared, k).
%       shared      : any value the jobs read (not changed by them).
%       workers     : 0 for a loop; more for a pool of that size.
%       progress_fn : handle, keep_going = progress_fn(done, total), or [].
%
%   Outputs:
%       results   : 1 x n_jobs cell, in job order ({} for a cancelled job).
%       cancelled : true if progress_fn stopped the run.
%       used_pool : true if a pool ran the jobs.
%
%   [MATLAB] parfeval / parallel.pool.Constant: Parallel Computing Toolbox.

POLL_S = 0.1;                       % the longest wait between two calls of progress_fn (pool)

results = cell(1, n_jobs);
cancelled = false;
used_pool = workers > 0 && has_parallel();
if isempty(progress_fn)
    progress_fn = @(done, total) true;
end

if ~used_pool
    for k = 1:n_jobs
        results{k} = job_fn(shared, k);
        if ~progress_fn(k, n_jobs)
            cancelled = k < n_jobs;
            return
        end
    end
    return
end

pool = gcp('nocreate');
if isempty(pool)
    pool = parpool(workers);
end
constant = parallel.pool.Constant(shared);
futures = parallel.FevalFuture.empty(0, n_jobs);
for k = 1:n_jobs
    futures(k) = parfeval(pool, @(c, j) job_fn(c.Value, j), 1, constant, k);
end
cleanup = onCleanup(@() cancel(futures));
done = 0;
while done < n_jobs
    [k, value] = fetchNext(futures, POLL_S);                  % k = []: none finished in time
    if ~isempty(k)
        results{k} = value;
        done = done + 1;
    end
    if ~progress_fn(done, n_jobs)
        cancelled = done < n_jobs;
        return
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function yes = has_parallel()
% The toolbox installed and licensed (deployed: compiled in, its runtime
% add-on present). gcp is the toolbox's own: without it the call fails.
yes = false;
try
    gcp('nocreate');
    yes = license('test', 'Distrib_Computing_Toolbox');
catch
end
end
