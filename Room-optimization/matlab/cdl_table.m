function table_struct = cdl_table(model_name)
% ══════════════════════════════════════════════════════════════════
% CDL_TABLE
% The tabulated CDL model of TR 38.901 clause 7.7.1, arrival side.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   table_struct = CDL_TABLE(model_name)
%
%   WHY CDL AND NOT TDL. The customer's TDL models are these CDL models seen
%   through isotropic antennas (TR 38.901 clause 7.7.4): the delays and powers
%   below are IDENTICAL to their TDL tables (7.7.2-1 and 7.7.2-4), and CDL adds
%   the direction every cluster arrives from. An array needs exactly that.
%
%   ARRIVAL SIDE ONLY. The array is on the device (the receiver) and the AP is
%   a single isotropic antenna, so departure angles (AOD, ZOD) never enter the
%   channel and are not carried. Neither is XPR: the AP radiates in the array's
%   dominant polarization, which is the TR's scalar (no-polarization) option of
%   Step 11.
%
%   Only CDL-A (the customer's NLOS model) and CDL-D (their LOS model) are
%   transcribed -- the two this study uses. Adding B, C or E is a table entry.
%
%   Inputs:
%       model_name : 'A' (NLOS, Table 7.7.1-1) or 'D' (LOS, Table 7.7.1-4).
%                    Case-insensitive.
%
%   Outputs:
%       table_struct : struct with fields
%           model_name        : 'A' | 'D'.
%           normalized_delay  : (n_clusters x 1) delays for DS = 1. Units: none.
%           power_db          : (n_clusters x 1) cluster powers. Units: dB.
%           aoa_deg           : (n_clusters x 1) azimuth of arrival. Units: degrees.
%           zoa_deg           : (n_clusters x 1) zenith of arrival.  Units: degrees.
%           is_los            : (n_clusters x 1) logical, true for the specular
%                               LOS entry (CDL-D row 1 only).
%           cluster_asa_deg   : per-cluster rms azimuth spread of arrival. Units: degrees.
%           cluster_zsa_deg   : per-cluster rms zenith spread of arrival.  Units: degrees.

switch upper(model_name)
    case 'A'
        % Table 7.7.1-1. Columns: normalized delay, power [dB], AOA [deg], ZOA [deg].
        rows = [ ...
            0.0000  -13.4    51.3  125.4
            0.3819    0.0  -152.7   91.3
            0.4025   -2.2  -152.7   91.3
            0.5868   -4.0  -152.7   91.3
            0.4610   -6.0    76.6   94.0
            0.5375   -8.2    76.6   94.0
            0.6708   -9.9    76.6   94.0
            0.5750  -10.5    -1.8   47.1
            0.7618   -7.5   -41.9   56.0
            1.5375  -15.9    94.2   30.1
            1.8978   -6.6    51.9   58.8
            2.2242  -16.7  -115.9   26.0
            2.1718  -12.4    26.6   49.2
            2.4942  -15.2    76.6  143.1
            2.5119  -10.8    -7.0  117.4
            3.0582  -11.3   -23.0  122.7
            4.0810  -12.7   -47.2  123.2
            4.4579  -16.2   110.4   32.6
            4.5695  -18.3   144.5   27.2
            4.7966  -18.9   155.3   15.2
            5.0066  -16.6   102.0  146.0
            5.3043  -19.9  -151.8  150.7
            9.6586  -29.7    55.2  156.1];
        is_los = false(size(rows, 1), 1);
        cluster_asa_deg = 11;
        cluster_zsa_deg = 3;

    case 'D'
        % Table 7.7.1-4. Row 1 is the specular LOS path; row 2 is the Laplacian
        % cluster at the same delay and angles. Same columns as above.
        rows = [ ...
            0.000   -0.2  -180.0   81.5
            0.000  -13.5  -180.0   81.5
            0.035  -18.8    89.2   86.9
            0.612  -21.0    89.2   86.9
            1.363  -22.8    89.2   86.9
            1.405  -17.9   163.0   79.4
            1.804  -20.1   163.0   79.4
            2.596  -21.9   163.0   79.4
            1.775  -22.9  -137.0   78.2
            4.042  -27.8    74.5   73.6
            7.937  -23.6   127.7   78.3
            9.424  -24.8  -119.6   87.0
            9.708  -30.0    -9.1   70.6
           12.525  -27.7   -83.8   72.9];
        is_los = false(size(rows, 1), 1);
        is_los(1) = true;
        cluster_asa_deg = 8;
        cluster_zsa_deg = 3;

    otherwise
        error('cdl_table:UnknownModel', ...
              'CDL model ''%s'' is not transcribed. Available: ''A'' (NLOS), ''D'' (LOS).', ...
              model_name);
end

table_struct = struct( ...
    'model_name',       upper(model_name), ...
    'normalized_delay', rows(:, 1), ...
    'power_db',         rows(:, 2), ...
    'aoa_deg',          rows(:, 3), ...
    'zoa_deg',          rows(:, 4), ...
    'is_los',           is_los, ...
    'cluster_asa_deg',  cluster_asa_deg, ...
    'cluster_zsa_deg',  cluster_zsa_deg);
end
