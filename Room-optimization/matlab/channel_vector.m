function channel = channel_vector(array, rays, local_axes)
% ══════════════════════════════════════════════════════════════════
% CHANNEL_VECTOR
% The narrowband channel at every element: all rays, seen through the array.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   channel = CHANNEL_VECTOR(array, rays, local_axes)
%
%   TR 38.901 Step 11 in its scalar form, receive side, at the carrier:
%
%       h_u = sum over rays r of  a_r * F_u(r_r)
%
%   where a_r is the ray's complex gain (power and phase, from
%   generate_room_rays) and F_u(r_r) is element u's pattern in the ray's
%   arrival direction, expressed in the device's own frame. The element's
%   position phase is inside F_u (load_device_array). The AP is isotropic, so
%   no departure pattern appears.
%
%   Delays are ignored here: this is the narrowband (single-frequency) stage.
%   The customer's own numbers show the channel is nearly flat across 20 MHz
%   (|R(df)| >= 0.87 up to 200 MHz); the subcarrier stage will add the
%   exp(-j 2 pi f tau) factor per ray.
%
%   With an isotropic element (F = 1) this is the customer's narrowband
%   TDL coefficient, so E|h|^2 = 1 (gate G2).
%
%   Inputs:
%       array      : struct from load_device_array.
%       rays       : struct from generate_room_rays.
%       local_axes : (3 x 3) from device_orientation.
%
%   Outputs:
%       channel : (n_elements x 1) complex. Units: sqrt(realized gain), relative
%                 to an isotropic antenna's unit mean power.

% Room-frame arrival directions into the device's frame: u_local = A' * u_room.
local_direction = rays.direction * local_axes;
element_response = pattern_response(array, local_direction);
channel = element_response * rays.amplitude;
end
