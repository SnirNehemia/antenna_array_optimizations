function ofdm = wifi_numerology(modulation_order, n_data_symbols)
% ══════════════════════════════════════════════════════════════════
% WIFI_NUMEROLOGY
% The 802.11a/g 20 MHz OFDM frame, as numbers.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   ofdm = WIFI_NUMEROLOGY(modulation_order, n_data_symbols)
%
%   Legacy Wi-Fi (802.11a at 5 GHz, 802.11g at 2.4 GHz; the PHY is the same):
%
%       sample rate        20 MHz            (= the band the receiver digitises)
%       FFT size           64                -> subcarrier spacing 312.5 kHz
%       cyclic prefix      16 samples (0.8 us) -> symbol 80 samples (4 us)
%       used subcarriers   52 of 64, at -26..-1 and 1..26 (DC and edges empty)
%       pilots             4, at -21, -7, 7, 21
%       data               48
%
%   One PACKET here is two long-training symbols (the L-LTF, a known BPSK
%   sequence the receiver estimates the channel from) followed by
%   n_data_symbols data symbols. The short-training field and the SIGNAL field
%   are left out: timing and frequency synchronisation are assumed perfect,
%   because nothing in them interacts with spatial nulling. Each LTF symbol
%   carries an ordinary 16-sample prefix rather than the standard's single
%   32-sample one -- same energy, simpler indexing, no effect on any metric.
%
%   The four pilots carry a fixed +1 +1 +1 -1 (the standard's polarity
%   scrambling is omitted; with no frequency offset there is no phase to track).
%
%   Inputs:
%       modulation_order : QAM order on the data subcarriers: 4, 16, 64, 256 or
%                          1024 (802.11a/g stops at 64; the bench does not).
%       n_data_symbols   : data OFDM symbols per packet. Units: count.
%
%   Outputs:
%       ofdm : struct with fields
%           sample_rate_hz       : 20e6.
%           fft_size             : 64.
%           cp_length            : 16.     Units: samples.
%           symbol_length        : 80.     Units: samples.
%           subcarrier_spacing_hz: 312.5e3.
%           used_bins            : (52 x 1) subcarrier indices, -26..26 without 0.
%           data_bins            : (48 x 1) subcarrier indices.
%           pilot_bins           : (4 x 1)  subcarrier indices.
%           pilot_values         : (4 x 1)  pilot symbols.
%           ltf_values           : (52 x 1) L-LTF BPSK, aligned with used_bins.
%           n_ltf_symbols        : 2.
%           n_data_symbols       : as given.
%           modulation_order     : as given.
%           bits_per_symbol      : log2(modulation_order).
%           packet_length        : samples in one packet.

if ~any(modulation_order == [4, 16, 64, 256, 1024])
    error('wifi_numerology:BadModulation', ...
        'modulation_order must be 4, 16, 64, 256 or 1024 (square QAM); got %g.', modulation_order);
end
if ~(n_data_symbols >= 1 && n_data_symbols == round(n_data_symbols))
    error('wifi_numerology:BadSymbolCount', ...
        'n_data_symbols must be a positive integer; got %g.', n_data_symbols);
end

% ────────────────────────── THE STANDARD'S NUMBERS ────────────────

SAMPLE_RATE_HZ = 20e6;
FFT_SIZE       = 64;
CP_LENGTH      = 16;
N_LTF_SYMBOLS  = 2;

used_bins  = [-26:-1, 1:26].';
pilot_bins = [-21; -7; 7; 21];
data_bins  = setdiff(used_bins, pilot_bins);

% L-LTF, subcarriers -26..26 including the empty DC (802.11a Eq. 17-8).
ltf_with_dc = [ 1  1 -1 -1  1  1 -1  1 -1  1  1  1  1  1  1 -1 -1  1  1 -1  1 -1  1  1  1  1 ...
                0 ...
                1 -1 -1  1  1 -1  1 -1  1 -1 -1 -1 -1 -1  1  1 -1 -1  1 -1  1 -1  1  1  1  1].';
ltf_values = ltf_with_dc([1:26, 28:53]);

ofdm = struct( ...
    'sample_rate_hz',        SAMPLE_RATE_HZ, ...
    'fft_size',              FFT_SIZE, ...
    'cp_length',             CP_LENGTH, ...
    'symbol_length',         FFT_SIZE + CP_LENGTH, ...
    'subcarrier_spacing_hz', SAMPLE_RATE_HZ / FFT_SIZE, ...
    'used_bins',             used_bins, ...
    'data_bins',             data_bins, ...
    'pilot_bins',            pilot_bins, ...
    'pilot_values',          [1; 1; 1; -1], ...
    'ltf_values',            ltf_values, ...
    'n_ltf_symbols',         N_LTF_SYMBOLS, ...
    'n_data_symbols',        n_data_symbols, ...
    'modulation_order',      modulation_order, ...
    'bits_per_symbol',       log2(modulation_order), ...
    'packet_length',         (N_LTF_SYMBOLS + n_data_symbols) * (FFT_SIZE + CP_LENGTH));
end
