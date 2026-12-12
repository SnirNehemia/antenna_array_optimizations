function rows = summarize_ofdm(results, settle_steps, label)
% ══════════════════════════════════════════════════════════════════
% SUMMARIZE_OFDM
% One table: what each approach delivers across the band, against its ceilings.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   rows = SUMMARIZE_OFDM(results, settle_steps, label)
%
%   Settled steps only (as compare_approaches). Per approach and ceiling:
%
%     centre_db   antijam_clear's number: SINR at the carrier only.
%     band_db     CAPACITY-EQUIVALENT SINR: 2^mean(log2(1 + SINR)) - 1 over
%                 subcarriers and steps, in dB -- the flat SINR that would carry
%                 the same throughput. Not the linear mean: with a partial-band
%                 jammer a few healthy subcarriers would dominate a linear mean
%                 and hide that the jammed ones carry nothing.
%     worst_db    the worst subcarrier (of its settled mean) -- where a wideband
%                 null fills in, this is the first number to drop.
%     edge_loss_db  best minus worst subcarrier: the band's tilt. 0 = flat.
%     measured_db what the Wi-Fi receiver got: sent power / error power after
%                 LTF equalisation, over all data subcarriers. Sits ~1.8 dB
%                 below band_db by construction (two-symbol channel estimate:
%                 its noise adds half the data noise again).
%     ber         raw (uncoded) bit error rate.
%     stale_evm_db  WORST over steps and subcarriers of 20log10|g(m)/g(m-1) - 1|,
%                 g = w' e_s(f_k): the EVM floor a receiver would hit if weights
%                 changed after its LTF without re-estimating the channel.
%                 Worst, not median: the weights jump only at jammer
%                 transitions, which a median hides. Below about -30 dB is
%                 harmless for 64-QAM.
%
%   Ceilings have no demodulated numbers (they are not run through the
%   receiver) and are printed with dashes there.
%
%   Inputs:
%       results      : struct from run_ofdm_closed_loop.
%       settle_steps : first step scored. Units: count.
%       label        : text naming the run, printed and stored in each row.
%
%   Outputs:
%       rows : struct array, one per approach then per ceiling, with the
%              fields above plus label and name.

scored = settle_steps:size(results.centre_sinr_db, 1);
if isempty(scored)
    error('summarize_ofdm:NothingToScore', 'settle_steps %d leaves nothing to score.', settle_steps);
end

fprintf('\n%s\n', label);
fprintf('  %-22s %8s %8s %8s %8s %9s %9s %10s\n', 'approach', 'centre', 'band', ...
    'worst sc', 'tilt', 'measured', 'BER', 'stale EVM');

rows = struct('label', {}, 'name', {}, 'centre_db', {}, 'band_db', {}, 'worst_db', {}, ...
              'edge_loss_db', {}, 'measured_db', {}, 'ber', {}, 'stale_evm_db', {});

for a = 1:numel(results.names)
    row = band_numbers(results.subcarrier_sinr_db(scored, :, a));
    row.label     = label;
    row.name      = results.names{a};
    row.centre_db = mean(results.centre_sinr_db(scored, a));

    error_power     = results.error_power(scored, :, a);
    row.measured_db = -10 * log10(mean(error_power(:)));
    row.ber         = sum(results.bit_errors(scored, a)) / (numel(scored) * results.bits_per_step);

    channel   = results.effective_channel(scored, :, a);
    jump      = abs(channel(2:end, :) ./ channel(1:end - 1, :) - 1);
    row.stale_evm_db = 20 * log10(max(jump(:)));

    rows(end + 1) = order_fields(row); %#ok<AGROW>
    fprintf('  %-22s %8.2f %8.2f %8.2f %8.2f %9.2f %9.2e %10s\n', row.name, row.centre_db, ...
        row.band_db, row.worst_db, row.edge_loss_db, row.measured_db, row.ber, ...
        db_text(row.stale_evm_db));
end

for c = 1:numel(results.ceiling_names)
    row = band_numbers(results.ceiling_subcarrier_sinr_db(scored, :, c));
    row.label = label;
    row.name  = results.ceiling_names{c};
    row.centre_db = NaN;  row.measured_db = NaN;  row.ber = NaN;  row.stale_evm_db = NaN;
    rows(end + 1) = order_fields(row); %#ok<AGROW>
    fprintf('  %-22s %8s %8.2f %8.2f %8.2f %9s %9s %10s\n', row.name, '-', row.band_db, ...
        row.worst_db, row.edge_loss_db, '-', '-', '-');
end
end


% ────────────────────────── HELPERS ───────────────────────────────

function row = band_numbers(sinr_db)
% sinr_db : (n_scored x 52). Capacity-equivalent band SINR; worst and best
% subcarrier (each subcarrier's settled mean of linear SINR).
linear = 10 .^ (sinr_db / 10);
per_subcarrier_db = 10 * log10(mean(linear, 1));
row.band_db      = 10 * log10(2 ^ mean(log2(1 + linear(:))) - 1);
row.worst_db     = min(per_subcarrier_db);
row.edge_loss_db = max(per_subcarrier_db) - min(per_subcarrier_db);
end

function row = order_fields(row)
row = orderfields(row, {'label', 'name', 'centre_db', 'band_db', 'worst_db', ...
                        'edge_loss_db', 'measured_db', 'ber', 'stale_evm_db'});
end

function text = db_text(value_db)
% The quiescent beam never changes, so its jump is exactly zero.
if isinf(value_db)
    text = 'none';
else
    text = sprintf('%.1f', value_db);
end
end
