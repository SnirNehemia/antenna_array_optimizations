function ofdm = ofdm_numerology(link, n_data_symbols)
% ══════════════════════════════════════════════════════════════════
% OFDM_NUMEROLOGY
% The configured OFDM link as numbers: wifi_numerology's struct for any
% sample rate, FFT size, cyclic prefix, subcarriers and pilots.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   ofdm = OFDM_NUMEROLOGY(link)
%   ofdm = OFDM_NUMEROLOGY(link, n_data_symbols)
%
%   The 802.11a/g link (20 MHz, FFT 64, CP 16, subcarriers 1..26, pilots
%   -21 -7 7 21) is wifi_numerology itself, its L-LTF and pilot values
%   included, so a seed draws the same packets as every study. Any other
%   link gets the same packet: two training symbols of a fixed BPSK sequence
%   on every used subcarrier (the receiver's channel estimate, as the
%   L-LTF), then the data symbols; its pilots carry +1. Like the Wi-Fi
%   packet it leaves out synchronisation (assumed perfect).
%
%   Inputs:
%       link           : cfg.link from validate_config: sample_rate_hz,
%                        fft_size, cp_samples, subcarriers [first, last],
%                        pilots, modulation_order, data_symbols.
%       n_data_symbols : data symbols per packet (default link.data_symbols;
%                        the idle gap's segment asks for its own count).
%
%   Outputs:
%       ofdm : struct with wifi_numerology's fields.

TRAINING_SEED = 802;                 % the fixed BPSK training sequence of a non-Wi-Fi link
N_TRAINING_SYMBOLS = 2;

if nargin < 2
    n_data_symbols = link.data_symbols;
end
wifi = link.sample_rate_hz == 20e6 && link.fft_size == 64 && link.cp_samples == 16 && ...
       isequal(link.subcarriers(:).', [1, 26]) && isequal(sort(link.pilots(:)).', [-21, -7, 7, 21]);
if wifi
    ofdm = wifi_numerology(link.modulation_order, n_data_symbols);
    return
end

first = link.subcarriers(1);
last = link.subcarriers(2);
used_bins = [-last:-first, first:last].';
pilot_bins = sort(link.pilots(:));
data_bins = setdiff(used_bins, pilot_bins);
stream = RandStream('mt19937ar', 'Seed', TRAINING_SEED);
training = 2 * (rand(stream, numel(used_bins), 1) < 0.5) - 1;
symbol_length = link.fft_size + link.cp_samples;

ofdm = struct( ...
    'sample_rate_hz',        link.sample_rate_hz, ...
    'fft_size',              link.fft_size, ...
    'cp_length',             link.cp_samples, ...
    'symbol_length',         symbol_length, ...
    'subcarrier_spacing_hz', link.sample_rate_hz / link.fft_size, ...
    'used_bins',             used_bins, ...
    'data_bins',             data_bins, ...
    'pilot_bins',            pilot_bins, ...
    'pilot_values',          ones(numel(pilot_bins), 1), ...
    'ltf_values',            training, ...
    'n_ltf_symbols',         N_TRAINING_SYMBOLS, ...
    'n_data_symbols',        n_data_symbols, ...
    'modulation_order',      link.modulation_order, ...
    'bits_per_symbol',       log2(link.modulation_order), ...
    'packet_length',         (N_TRAINING_SYMBOLS + n_data_symbols) * symbol_length);
end
