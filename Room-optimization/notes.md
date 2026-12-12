# Room-optimization — session log

Newest entry at the top. Each entry is also summarised in `docs/notes.md` (CLAUDE.md rule 6).

### 2026-10-08 — [ROOM-R1/R2] Stage 1 built, validated and run

**Decision.** irregular_array_4 replaces irregular_array_3: compact, irregular, and far field
from 1.97 m. The near-field model is dropped.

**Built** (`matlab/`, R2020a, base MATLAB):
- **Channel:** CDL-A/D tables, a port of the customer's `tdl_profile`, ray generation with a
  rigid LOS-anchored rotation plus random roll (NLOS: a spin about the vertical).
- **Device:** bilinear pattern lookup, two orientations.
- **Boundary:** a snapshot boundary as in antijam_clear.
- **Receivers:** element 1, best element, steering (eigenvector beamscan), eigen-beam, oracle.
- **Experiment:** runner, plots, and a 6-gate test.

**Gates G1–G6 pass.**
- The port matches the customer's own output to 8.5e-14 ns and 2.1e-15 relative.
- Through an isotropic antenna, it reproduces K 7.0000 dB, energy 1, 22 MHz and |R| 0.871.

**Found while gating:**
- Ludwig-3 components are singular at the array's BACK pole (co = −E_x cos 2φ − E_y sin 2φ), so
  the G3 probe there was ill-posed. Documented as a scalar-model limitation.
- `fileparts` read 'spacing0.6' as name 'spacing0'; fixed.
- `0x` hex literals are uint8 (plot colours went black); fixed.

**Results** (`stage1_narrowband_findings.md`):
- In LOS, steering ≈ eigen-beam ≈ ceiling.
- In NLOS, the eigen-beam beats steering by 3.8 dB at the median and 4.6 dB at 1% (spacing0.6).
- At low SNR the blind estimate has a √(N/K) threshold, and the spiked-covariance theory
  matches the measured loss.
- Orientation (AP behind the array) costs about 16 dB.
- No pattern optimiser is needed so far.

**R2020a verified.** On `D:\MATLAB2020a` (9.8, `-batch`): gates, full run and plots, exit 0.
`results/20261008_211500_narrowband/` reproduces the first run to 1e-13 dB (400 summary rows)
and 9e-16 dB (snapshot sweep).

### 2026-10-08 — [ROOM-R0] Orientations accepted; NLOS = CDL-A; irregular arrays checked

**Settled:** orientations are face-up and upright facing +x. The blocked-LOS test uses the
customer's NLOS model, CDL-A, at 10 ns.

**Inspection.** `checks/inspect_arrays.m` now takes an array list and finds the largest subset
whose far field starts at the closest AP distance (aperture ≤ 2.83λ). None of irregular_array_1/2/3
fits whole: 1.35–1.53 m, with far field from 29–38 m. Their compliant subsets:
- irregular_array_1: a regular 4 × 3 block at 0.78λ, 12 elements;
- irregular_array_2: 5 sparse elements;
- irregular_array_3: a 4-element line.

**Open:** keep irregular_array_3 with the §7.6.13 near-field model, or use a subset.

### 2026-10-08 — [ROOM-R0] Section 8 answered; array inspection

**User's answers:**
- low transmit power, and maximise the link;
- arrays `spacing0.6` and `irregular_array_3`;
- 20 MHz Wi-Fi OFDM;
- an isotropic AP in the array's dominant polarisation (the device does not know the AP direction);
- two fixed orientations per array;
- one blocked-LOS test.

**Inspection** (`checks/inspect_arrays.m`, existing loaders unmodified):
- **spacing0.6:** 16 elements, dominant `Cross` (89%), faces +z, aperture 31.6 cm, far field from 1.6 m.
- **irregular_array_3:** 11 elements, dominant `Copol` (92%), faces +z, aperture **1.35 m**, far field
  from **29 m**. It is in the near field everywhere in the room and is not a hand-held size.

**Proposed to the user, awaiting approval:**
- narrowband first;
- the TR §7.6.13 element-wise spherical model for both arrays;
- orientations face-up and upright facing +x;
- blocked LOS as CDL-D without the specular ray.

### 2026-10-08 — [ROOM-R0] Decisions taken; customer proposal published

**Decisions** (from the user):
- The array is on the user's device.
- 2.4 GHz.
- The device knows nothing, as in the jammer code: snapshots only, and no assumed signal
  direction either.
- MATLAB.

**What changed.** These decisions remove problems B and C from the first entry. The method is now
blind eigen-beamforming: the dominant eigenvector of the sample covariance, which is MRC, the
maximum-SNR weight for the room channel. `checks/room_geometry.py` was redone for the device side,
with arrival angles and a link budget. The earlier entry's "near-wall reflection cannot be
separated" applied to an AP-side array. At the device the same path arrives 90° off the LOS.

**Link budget.** InH LOS gives a per-element SNR of 63–67 dB at 20 dBm (43–47 dB at 0 dBm). The
operating point is now the first open question to the customer.

**Room size.** The user asked whether 120 × 50 m was a misreading. It is not: 120 × 50 × 3 m is
TR 38.901 Table 7.2-2, the InH-Office evaluation layout (12 ceiling APs at 20 m spacing). It is not
the customer's room. The concern is that the InH angular-spread statistics come from that layout,
so they will be swept.

**Deliverable.** `room_optimization_proposal.html`, published privately at
https://claude.ai/artifact/R1hE7Hm6ywenR6wm9pcRvx. `request_analysis.md` was rewritten as its
internal companion.

**Open, for the customer:** operating point, device array, signal bandwidth, AP antenna, device
orientation, NLOS inclusion.

### 2026-10-08 — [ROOM-R0] Request analysis and proposal (no implementation)

**Request.** The customer asked for optimal beam-steering of an array in a multipath room, with
no jammer, and supplied a TR 38.901 room model (TDL-D, K 7 dB, DS 10 ns, static, 4 × 4 × 3 m,
ceiling Tx), its Python generator, and the full TR. The files are copied unmodified into
`customer_docs/`.

**Verified.** The customer's script, run unmodified, reproduces their note: K 7.00 dB, DS 10.00 ns,
energy 1.001, 22 MHz diffuse coherence bandwidth, |R| ≥ 0.87 to 200 MHz.

**Key finding.** A TDL is a CDL seen through isotropic antennas (TR 38.901 §7.7.4), so it holds no
directions and a radiation pattern cannot affect it. CDL-D has identical delays and powers plus
angles. A correct CDL-D with isotropic patterns must reproduce the customer's TDL numbers; that is
the acceptance gate for the spatial channel.

**Geometry** (`checks/room_geometry.py`):
- The LOS departs at ZOD 126–180°, while CDL-D tabulates 98.5°, so the angles must be translated.
- 88% of first-order wall reflections depart at angles no LOS uses.
- A near-wall reflection sits 5.7° and 0.9 ns from the LOS and cannot be separated by the array.
- At 2.4 GHz a 4 × 4 array's far-field distance is 1.1–1.6 m, against a LOS range of 2.0–3.5 m.

**Proposal.** `request_analysis.md` covers:
- three problem readings: A (full CSI, closed form), B (known direction, outage-optimal),
  C (fixed coverage pattern);
- hypotheses H1–H3;
- plan R0–R3, with no optimizer until R2 baselines show a gap;
- one trap: MPDR self-nulls coherent multipath.

**Blocking:** the nine questions in `request_analysis.md` §9.
