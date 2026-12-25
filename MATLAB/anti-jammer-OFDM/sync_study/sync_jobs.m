function jobs = sync_jobs(design, context)
% ══════════════════════════════════════════════════════════════════
% SYNC_JOBS
% [SYNC] Every case: array x jammer x SNR x JNR x pair x hardware build.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   jobs = SYNC_JOBS(design, context)
%
%   Outputs:
%       jobs : (1 x n) struct array: array, jammer, snr, jnr, pair, build, index.

jobs = struct('array', {}, 'jammer', {}, 'snr', {}, 'jnr', {}, 'pair', {}, 'build', {}, 'index', {});
for a = 1:numel(context.arrays)
    for j = 1:numel(design.jammers)
        for snr = design.snr_port_db
            for jnr = design.jnr_port_db
                for p = 1:numel(design.pair_index)
                    for b = 1:numel(context.seeds)
                        jobs(end + 1) = struct('array', a, 'jammer', j, 'snr', snr, 'jnr', jnr, ...
                            'pair', p, 'build', b, 'index', numel(jobs) + 1); %#ok<AGROW>
                    end
                end
            end
        end
    end
end
end
