# Room optimization — internal notes

**Customer-facing version:** `room_optimization_proposal.html`
(published at https://claude.ai/artifact/R1hE7Hm6ywenR6wm9pcRvx).
This file holds what the customer does not need: the decisions log, what the repo
already provides, the traps, and the readings the decisions replaced.

The numbers come from running the customer's script and `checks/room_geometry.py`.

## Decisions (user, 2026-10-08)

| # | Decision | Consequence |
|---|---|---|
| 1 | The array is on the **user's device** (1 m height). The AP is a single antenna at the ceiling centre. | Arrival angles (AOA/ZOA) matter. The device orientation is unknown, so the CST patterns (device LCS) are rotated into the room GCS per realization (TR 38.901 §7.1, §7.6.7). |
| 2 | **2.4 GHz** | The existing CST arrays apply. Which one represents the device is still open. |
| 3 | The device knows **nothing**: no channel, no position, "just like in the jammer code". | Read as per-element snapshots only. **Unlike** antijam_clear, there is no known signal direction either (`array.profile.signal_theta_deg` has no analogue here). Algorithm: the dominant eigenvector of the sample covariance. |
| 4 | **MATLAB** (R2020a) | Port `tdl_room_channel.py` and validate it against its own Python output. |
| 5 | **Operating point:** low transmit power; maximise the link | Sweep per-element SNR (isotropic reference) at the low end. |
| 6 | **Arrays:** `spacing0.6` and `irregular_array_3` | See the inspection below. `irregular_array_3` is in the near field. |
| 7 | **Signal:** 20 MHz Wi-Fi OFDM | Proposed staging: narrowband first, then 52 subcarriers, with the full waveform optional. |
| 8 | **AP:** isotropic, radiating in the array's dominant polarisation | Use the scalar (no-polarisation) form of Step 11 with the dominant component: `Cross` for spacing0.6, `Copol` for irregular_array_3. |
| 9 | **Orientation:** two fixed orientations per array | **Accepted:** face-up, and upright facing +x. |
| 10 | **One blocked-LOS test** | **The customer's NLOS model: CDL-A**, the twin of their TDL-A, at DS 10 ns (their NLOS sensitivity case is 10–15 ns). With no LOS to anchor the rotation, the tabulated zenith angles are kept and only the azimuth is randomised; to be confirmed. |
| 11 | **irregular_array_3: near field?** | **Replaced by irregular_array_4** (8 elements, 35.1 cm, far field from 1.97 m). The near-field model is out of scope. |
| 12 | **Placing CDL-D in the room** | Implemented as a rigid rotation that puts the LOS on the true AP direction, plus a random roll about it. This keeps every inter-path angle. It refines the "spin about the vertical" wording used earlier; a spin about the vertical is kept only for CDL-A. |

## Array inspection (`checks/inspect_arrays.m`, 2026-10-08)

| | spacing0.6 | irregular_array_3 |
|---|---|---|
| Elements, format | 16, `.txt` | 11, `.ffs` |
| Dominant component | **`Cross`**, 89% (CST's `.txt` "Copol" is the weak one, as `antijam_clear/run_demo.m` already notes) | **`Copol`**, Ludwig-3 x, 92% |
| Faces | +z: 97% of power at θ ≤ 90°, peak mean element gain 6.7 dBi at θ 12° | +z: 99% at θ ≤ 90°, peak 9.4 dBi at θ 2° |
| Fitted layout | 4 × 4 at about 0.59λ, coherence ≥ 0.97 | 10.8λ × 5.2λ, coherence ≥ 0.99 |
| Aperture | 31.6 cm | **135 cm** |
| 2D²/λ | 1.60 m (far field from 2.0 m) | **29 m: the whole room is in the near field** |
| Plane-wave phase error at 2.0 m | about 18° | about 390° |

**The other irregular arrays.** Far field at 2.0 m requires an aperture of at most 2.83λ (35 cm).

| Array | Whole aperture | 2D²/λ | Largest compliant subset (greedy) | What that subset is |
|---|---|---|---|---|
| irregular_array_1 (23 el.) | 138 cm | 30 m | 12 el., files 1–12, 35.0 cm | a **regular** 4 × 3 block at 0.78λ. Elements 1–16 are a 4 × 4 block (41.5 cm, far field from 2.75 m); 17–23 are a line at 1.2λ. |
| irregular_array_2 (23 el.) | 153 cm | 38 m | 5 el., files 1 2 3 18 19, 35.3 cm | a line of 3 at 0.8λ plus 2 elements 2.38λ away. Mixed polarisation across the whole array (dominant only 78%), but 92–93% within the subset. |
| irregular_array_3 (11 el.) | 135 cm | 29 m | 4 el., files 1–4, 29.9 cm | a straight line of 4 at 0.8λ |

No irregular array has a device-sized subset that is both irregular and well populated.

`irregular_array_3` therefore needs element-wise spherical waves. TR 38.901 §7.6.13 (the UT-side
option) covers this: exact element distances for LOS, and last-bounce distances
`s·(d_3D + τ c)` for NLOS clusters (InH: k1 = 4, Beta(1.25, 1.27)). The CST patterns share one
phase origin, so the far-field position phase is removed with the fitted positions before the
spherical phase is applied. The blind eigen-beam is model-free and unaffected; plane-wave
direction steering is not.

## The core argument (details in the HTML)

- A TDL is a CDL seen through isotropic antennas (§7.7.4), so it is direction-blind and no pattern can change it.
- CDL-D has the same 14 taps plus angles. A correct CDL-D with isotropic antennas must reproduce the customer's numbers; that is the R1 acceptance gate.
- With no interference: `R = P h h' + σ² I`. The dominant eigenvector is `∝ h`, which is MRC, the maximum-SNR weight (Cauchy–Schwarz). It is computed blindly from the samples.

## Room size — clarified with the user

The customer's room is 4 × 4 × 3 m, and every geometry number here uses it.
120 × 50 × 3 m is TR 38.901 Table 7.2-2: the InH-Office **evaluation layout**, an open-plan
floor with 12 ceiling APs at 20 m spacing. The InH LSP statistics (DS, angular spreads, K)
were derived for that layout. The customer already moved off it for delay spread
(10 ns versus an InH LOS median of about 20 ns), so the angular spreads get the same
treatment: start at the InH LOS medians (ASA ≈ 42°, ZSA ≈ 17° at f_c = 6 GHz per Note 6)
and sweep.

## Device-side geometry (`checks/room_geometry.py`)

- **Arrival zenith in the room frame:** LOS 0–54° (from above), walls 46–72°, floor 145–180° (from below).
- **CDL-D tabulates LOS ZOA 81.5°**, so the angles need translating (§7.7.5.1).
- **Device by a wall at (3.8, 2, 1):** that wall's reflection is 0.9 ns late and −0.9 dB, but **90° off the LOS**. At the device it is separable in angle. From the AP the same path is only 6° off, so the side of the link the array sits on matters.
- **Link budget**, InH LOS PL, 20 MHz, NF 9 dB: per-element SNR 63–67 dB at 20 dBm, 43–47 dB at 0 dBm. This is open question (a) for the customer. Until they answer, sweep SNR as the antijam work does.
- **Far field:** a 4 × 4 at 2.4 GHz needs 1.1–1.6 m; the minimum LOS range is 2.0 m.

## Reuse map

| Need | Existing code |
|---|---|
| CST patterns, both components | `MATLAB/antijam_clear/load_array.m`, `load_ffs_array.m`. `.ffs` gives E_θ/E_φ directly, which Step 11 needs. `.txt` gives Ludwig-3 Copol/Cross, which must be rotated by φ to get θ/φ. |
| Array response per direction | `steering_vector.m` (y = w'x convention, nearest grid point; rays need interpolation or a finer grid; decide in R1). |
| Bandwidth | `MATLAB/anti-jammer-OFDM/estimate_phase_centres.m`, `wideband_steering.m` (linear-phase approximation). |
| Waveform and metrics | `anti-jammer-OFDM`: `wifi_numerology`, `ofdm_modulate/demodulate`, `subcarrier_sinr_db`, the capacity-equivalent band metric, and the `wideband_oracles` split (one weight versus per subcarrier). |
| "Direction steering" baseline | `estimate_jammer_angle.m` (MUSIC scan) to find the strongest arrival, then `quiescent_weights.m` toward it. |
| Sim/algorithm boundary | `simulate_snapshots.m` pattern: truth in, snapshots out. |

## Traps

1. **MPDR self-nulling.** Do not use `max_sinr_weights` (MPDR on an assumed direction). Coherent reflections of the wanted signal get cancelled. There is no assumed direction here anyway.
2. **Fixed CDL angles.** §7.7.5.1 warns that they bias toward fixed beams. Randomise the directions and the device orientation per realization.
3. **Polarisation.** Step 11 couples θ and φ through the XPR matrix. Copol-only patterns are not enough for the channel, even though CLAUDE.md's co-pol default applies to pattern optimisation. Confirm with the user when R1 starts.
4. **Ray directions off the CST grid.** CDL rays fall between 1° grid points. Nearest-point snapping adds a phase error that grows with aperture; check it against interpolation in R1.

## Readings the decisions replaced

The first version of this file treated the array as the ceiling AP and allowed for a
system with CSI or position knowledge. That produced problems A (full CSI), B (known
direction, outage-optimal pattern) and C (a fixed room-coverage pattern that suppresses
wall reflections at the source). Decisions 1 and 3 remove B and C. A survives as the
blind eigen-beam, with the CSI supplied by the snapshots instead of by the system.
