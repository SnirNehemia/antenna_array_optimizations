# `Room-optimization/matlab` — beamforming at a device in a multipath room

MATLAB R2020a, base MATLAB only. This folder reuses `MATLAB/antijam_clear`
(the CST loaders and `steering_vector`) and `MATLAB/matlab_utils` unmodified;
`setup_room_paths` adds both to the path.

## Run

```matlab
cd Room-optimization/matlab
test_room_channel                      % R1 gates G1-G6: run first, must all pass
folder = run_room_narrowband();        % stage 1, about 9 minutes
plot_room_narrowband(folder)           % figures into the same folder
```

Results go to `Room-optimization/results/<timestamp>_narrowband/`:

| File | Contents |
|---|---|
| `summary.csv` | Per configuration, subset, reference SNR and receiver: mean, median, 5% and 1% output SNR, and the median gap to the oracle |
| `snapshot_sweep.csv` | Eigen-beam loss against the number of samples |
| `narrowband_raw.mat` | Every draw |
| `*.png` | The figures |

## What is where

| Role | File |
|---|---|
| **Channel (truth)** | `cdl_table` (TR 38.901 Tables 7.7.1-1/-4, arrival side), `cdl_profile` (K and DS scaling, a port of the customer's `tdl_profile`), `customer_room`, `generate_room_rays` (rays, phases, placement in the room), `rotation_between`, `rotation_about_axis` |
| **Device** | `load_device_array`, `device_orientation`, `pattern_response` (bilinear lookup of the CST patterns), `channel_vector` |
| **Boundary** | `simulate_room_snapshots`: the channel goes in, samples come out. Receivers see nothing else. |
| **Receivers** | `eigen_beam_weights` (proposed), `steering_weights` with `steering_scan_grid`, `best_element_weights`; element 1 and the oracle are formed in the runner |
| **Scoring** | `output_snr_db`, `percentile_value` |
| **Experiment** | `run_room_narrowband`, `plot_room_narrowband`, `test_room_channel` |

## The model in one paragraph

The channel is CDL-D (LOS, K 7 dB) or CDL-A (NLOS), at a 10 ns delay spread, with the
customer's scaling reproduced exactly (gate G1). Each realization draws:
- a device position, uniform over the 4 × 4 m room at 1 m, at least 0.25 m from the walls;
- 20 rays per cluster, with random AOA/ZOA coupling and random phases;
- for LOS, a rigid rotation that puts the LOS on the true device-to-AP direction, then
  a random roll about it;
- for NLOS, a random spin about the vertical.

Each array element sees every ray through its CST pattern in the array's dominant
polarisation, which is the scalar form of TR 38.901 Step 11. The AP is isotropic. The
channel is normalised so an isotropic antenna gets unit mean power, so the
**reference SNR** is that antenna's mean SNR.

## Gates (`test_room_channel`)

| Gate | Checks |
|---|---|
| G1 | `cdl_profile` against the customer's own `tdl_profile` output (`checks/fixtures/tdl_profiles.csv`), 6 cases: delays within 1e-13 ns, powers within 2e-15 relative |
| G2 | Through an isotropic antenna: K = 7.0000 dB, energy 1, Monte-Carlo moment K ≈ 7 dB, 22 MHz diffuse coherence bandwidth, \|R\| ≥ 0.87 to 200 MHz |
| G3 | Pattern interpolation equals the CST value, and `steering_vector`, on grid directions |
| G4 | The LOS ray points at the AP; rotations preserve every angle between rays |
| G5 | A single ray gives that direction's steering vector, in both orientations |
| G6 | The oracle equals \|h\|²/σ², and the eigen-beam reaches it at high SNR |

## Known limitations

- **Narrowband.** Delays are carried but not used. Stage 2 adds the 52 subcarriers.
- **Scalar polarisation** (user decision). Both arrays use Ludwig-3 components, which are
  singular at the array's back pole: there, co = −E_x cos 2φ − E_y sin 2φ. Rays from directly
  behind the array therefore get a scrambled phase. Their phases are random anyway, and these
  ground-plane-backed arrays put only 1–3% of their power behind them.
- **No path loss or shadowing.** The model is small-scale fading only, as in the customer's
  note. Path loss across the room spans 4.8 dB, from nadir to a corner.
- **CDL-A keeps its tabulated zenith angles**, which sit mostly near the horizon. NLOS
  results therefore favour an upright array over a face-up one; that is a property of the
  model, not of the room.
- **spacing0.6 is a `.txt` export.** Realized gain assumes CST's default 0.5 W stimulated
  power, the same value the `.ffs` files state, and `load_array` warns about it.
- **The "single element" baseline is element 1.**
