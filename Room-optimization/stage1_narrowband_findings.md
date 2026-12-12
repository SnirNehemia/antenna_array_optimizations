# Stage 1 (narrowband) — findings

Run `results/20261008_210141_narrowband/` (`matlab/run_room_narrowband.m`):
- 8 configurations: 2 arrays × 2 orientations × LOS/NLOS;
- 4000 room positions each;
- 5 reference SNRs;
- K = 128 samples.

All R1 gates passed first. Re-running everything on MATLAB R2020a (`results/20261008_211500_narrowband/`)
reproduces every number to 1e-13 dB. The figures are `cdf_snr_ref_0dB.png`, `cdf_snr_ref_-10dB.png` and
`snapshot_sweep.png` in that folder.

**Reference SNR** is the mean SNR of an isotropic antenna at the device, i.e. the link budget
before any antenna gain. Output SNR is scored on the true channel.

## Headline numbers at reference SNR 0 dB, face-up

Values are median / 1st-percentile output SNR, in dB.

| | single element | best element | steering | **eigen-beam** | oracle |
|---|---|---|---|---|---|
| spacing0.6, LOS | 4.6 / −4.4 | 7.4 / 2.7 | 16.8 / 11.7 | **17.0 / 12.2** | 17.0 / 12.2 |
| spacing0.6, NLOS | −5.6 / −23.0 | 0.3 / −4.9 | 3.6 / −1.2 | **7.4 / 3.4** | 7.5 / 3.7 |
| irregular_array_4, LOS | 5.0 / −4.9 | 7.3 / 1.5 | 14.2 / 7.6 | **14.4 / 8.2** | 14.4 / 8.2 |
| irregular_array_4, NLOS | −5.6 / −25.0 | −0.7 / −7.3 | 2.5 / −3.3 | **4.3 / −0.9** | 4.4 / −0.5 |

## Findings

1. **With a direct path, multipath does not break steering.** Steering, the eigen-beam and the
   true-channel ceiling agree within 0.2 dB.
   - Over a single element the array gains about 12.4 dB at the median (16 elements) and
     9.4 dB (8 elements).
   - In the fade tail the gain is larger: 16.6 and 13.1 dB at the 1% point.
2. **Without a direct path, the eigen-beam is the one that holds up.** It stays within 0.1–0.4 dB
   of the ceiling.
   - It beats steering by 3.8 dB at the median and 4.6 dB at 1% (spacing0.6); for
     irregular_array_4 the margins are 1.8 and 2.4 dB.
   - Over a single element, spacing0.6 gains 13 dB at the median and **26 dB at 1%**. The
     array turns a Rayleigh channel into a nearly flat one.
3. **At low SNR the blind estimate has a threshold.** The dominant eigenvector of a sample
   covariance carries information only when the true combined SNR exceeds √(N/K): −4.5 dB for
   16 elements and −6.0 dB for 8, at K = 128.
   - Above the threshold, the measured loss follows the spiked-covariance prediction
     −10·log₁₀[(1 − c/ρ²)/(1 + c/ρ)], with c = N/K (1.41 vs 1.59 dB, 0.68 vs 0.77, 0.12 vs 0.13).
   - Below it, the loss climbs to 10·log₁₀ N, a random beam: 12.3 dB measured against 12.0, and
     9.55 against 9.0.
   - This is what drives the large gaps at a reference SNR of −10 dB. The worst case is an
     upright array with the AP behind it: median gap 9.3 dB on spacing0.6.
4. **More samples move the threshold down** by 1.5 dB per doubling of K.
   - Face-up, LOS, −10 dB: the median loss is 1.7 / 0.95 / 0.46 / 0.23 / 0.12 / 0.06 dB for
     K = 8 … 256. The 95th percentile at K = 8 is 5.5 dB (spacing0.6) and 7.5 dB (irregular_array_4).
   - A whole Wi-Fi packet carries thousands of samples. On a static channel, averaging over it
     (or over several packets) would push the threshold toward −12 dB.
5. **Orientation matters more than the algorithm.** An upright array with the AP behind it
   loses about 16 dB of ceiling SNR against face-up: on spacing0.6 in LOS at 0 dB, the median
   ceiling falls from 17.0 to 1.3 dB. No receiver recovers what the element patterns do not
   collect.
6. **Regular 16 against irregular 8.** irregular_array_4 sits 2.6–3.1 dB lower, about the 3 dB
   that half the elements explains. Its smaller steering gap in NLOS (1.8 against 3.8 dB) fits
   its wider beams, each of which collects more of the spread multipath.
7. **Model sensitivity (NLOS).** CDL-A's arrivals cluster near the horizon, so NLOS favours
   the upright array: ceiling 10.0 dB upright against 7.5 dB face-up on spacing0.6.

## What this means for the next steps

- **Stage 2 (52 subcarriers)** still has to show that one weight vector suffices across
  20 MHz. The customer's |R| ≥ 0.87 suggests it will.
- **R3 candidates, where stage 1 shows a gap.** Only at low SNR and with the AP behind the
  array, both the blind-estimation threshold:
  - (a) estimate over more samples: a whole packet, or several;
  - (b) pilot-aided estimation from the known Wi-Fi preamble. This removes the threshold, but
    it assumes the device knows the preamble, which needs the user's agreement.
- **No pattern optimiser is needed** for any configuration run so far.
