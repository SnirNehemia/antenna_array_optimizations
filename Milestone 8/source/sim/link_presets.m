function presets = link_presets()
% ══════════════════════════════════════════════════════════════════
% LINK_PRESETS
% The OFDM links the bench knows by name: their numbers and rate tables.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   presets = LINK_PRESETS()
%
%   Each preset holds the keys of the configuration's link section that
%   describe the protocol (the packet length, the gap and the QAM order of
%   the simulated packets are the user's, and stay as set):
%       name            : a label.
%       sample_rate_mhz : the receiver's sample rate = the channel's band.
%       fft_size        : the subcarrier spacing is sample_rate / fft_size.
%       cp_samples      : the cyclic prefix.
%       subcarriers     : [first, last], the used subcarriers on each side of
%                         DC (-last..-first and first..last).
%       pilots          : the pilot subcarriers (not scored).
%       rate_table      : struct with mer_db and rate_mbps (1 x n): a packet
%                         carries the highest rate whose MER it meets.
%
%   THE FIRST PRESET IS THE VALIDATED ONE: 802.11a/g at 20 MHz, the link of
%   every study (validate_config compares a configuration's link with it).
%   The two others are the 802.11n (HT, 40 MHz) and 802.11ac (VHT, 80 MHz)
%   numerologies, one spatial stream, 800 ns guard interval: the standard's
%   subcarriers and pilots; the rates of MCS 0-7 (HT) and 0-9 (VHT); each
%   rate's MER threshold is the standard's transmit EVM limit for its
%   modulation and code rate (802.11n: -5 ... -28 dB; 802.11ac: -5 ... -32
%   dB). They run the same methods; no study validated them.
%
%   Outputs:
%       presets : (1 x 3) struct array with the fields above.

presets = struct( ...
    'name', {'Wi-Fi 20 MHz (802.11a/g)', 'Wi-Fi 40 MHz (802.11n, HT40)', 'Wi-Fi 80 MHz (802.11ac, VHT80)'}, ...
    'sample_rate_mhz', {20, 40, 80}, ...
    'fft_size', {64, 128, 256}, ...
    'cp_samples', {16, 32, 64}, ...
    'subcarriers', {[1, 26], [2, 58], [2, 122]}, ...
    'pilots', {[-21, -7, 7, 21], [-53, -25, -11, 11, 25, 53], [-103, -75, -39, -11, 11, 39, 75, 103]}, ...
    'rate_table', { ...
        struct('mer_db', [5, 8, 10, 13, 16, 19, 22, 25], 'rate_mbps', [6, 9, 12, 18, 24, 36, 48, 54]), ...
        struct('mer_db', [5, 10, 13, 16, 19, 22, 25, 28], ...
               'rate_mbps', [13.5, 27, 40.5, 54, 81, 108, 121.5, 135]), ...
        struct('mer_db', [5, 10, 13, 16, 19, 22, 25, 27, 30, 32], ...
               'rate_mbps', [29.3, 58.5, 87.8, 117, 175.5, 234, 263.3, 292.5, 351, 390])});
end
