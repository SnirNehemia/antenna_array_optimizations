function room = customer_room()
% ══════════════════════════════════════════════════════════════════
% CUSTOMER_ROOM
% The room geometry from the customer's note, as one struct.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   room = CUSTOMER_ROOM()
%
%   Every value here is stated in the customer's note "Small-Scale Fading
%   Model for a 4 x 4 m Room" or settled with the user; none is a default.
%   The room frame follows TR 38.901 clause 7.1: x, y horizontal, z up, so a
%   zenith angle of 0 is straight up (toward the ceiling).
%
%   Outputs:
%       room : struct with fields
%           size_m            : [x y z] room dimensions. Units: m. (note: 4 x 4 x 3)
%           ap_position_m     : AP at the ceiling centre. Units: m. (note: Tx at 3 m)
%           device_height_m   : device reference point height. Units: m. (note: Rx at 1 m)
%           position_margin_m : nearest the device centre may come to a wall,
%                               so a 35 cm array stays inside the room. Units: m.
%           carrier_hz        : carrier frequency. Units: Hz. (user: 2.4 GHz)
%           wavelength_m      : free-space wavelength at the carrier. Units: m.

% Free-space speed of light. Units: m/s.
SPEED_OF_LIGHT_MPS = 299792458;

% Half the largest device array (irregular_array_4, 35.1 cm), rounded up, so
% every element is inside the room. Units: m.
POSITION_MARGIN_M = 0.25;

room = struct( ...
    'size_m',            [4 4 3], ...
    'ap_position_m',     [2 2 3], ...
    'device_height_m',   1, ...
    'position_margin_m', POSITION_MARGIN_M, ...
    'carrier_hz',        2.4e9, ...
    'wavelength_m',      SPEED_OF_LIGHT_MPS / 2.4e9);
end
