function local_axes = device_orientation(orientation_name)
% ══════════════════════════════════════════════════════════════════
% DEVICE_ORIENTATION
% Where the device's own axes point in the room.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   local_axes = DEVICE_ORIENTATION(orientation_name)
%
%   The CST patterns live in the array's local frame (LCS), where every array
%   used here faces +z (97-99% of the radiated power in theta <= 90 deg; see
%   checks/inspect_arrays.m). The channel is built in the room frame (GCS).
%   This matrix connects the two, TR 38.901 clause 7.1:
%
%       u_room  = local_axes * u_local
%       u_local = local_axes' * u_room
%
%   The two orientations agreed with the user:
%
%     'face_up'   -- lying flat, facing the ceiling. LCS = GCS. The AP is always
%                    within 54 deg of where the array points.
%     'upright_x' -- standing on edge, facing the +x wall: local z (the face)
%                    along room +x, local y up, local x along room +y. The AP
%                    (at x = 2 m) is in front of the array when the device is
%                    at x < 2 m and behind it when x > 2 m.
%
%   Inputs:
%       orientation_name : 'face_up' | 'upright_x'.
%
%   Outputs:
%       local_axes : (3 x 3) columns are the device's local x, y, z axes in
%                    room coordinates. Orthonormal, right-handed. Units: none.

switch orientation_name
    case 'face_up'
        local_axes = eye(3);
    case 'upright_x'
        local_x = [0; 1; 0];
        local_y = [0; 0; 1];
        local_z = [1; 0; 0];
        local_axes = [local_x, local_y, local_z];
    otherwise
        error('device_orientation:Unknown', ...
              'Unknown orientation ''%s''. Available: ''face_up'', ''upright_x''.', ...
              orientation_name);
end
end
