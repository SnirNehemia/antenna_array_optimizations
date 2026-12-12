# `loading_window/`: max SINR's diagonal loading, a self-contained ablation

Plan: `docs/anti-jammer-OFDM/loading_study_plan.md`. It follows client points 1–3, each of
which ended on the loading.

This folder is its own study. It reads the parent folder (`../`) and `antijam_clear`, and
changes neither. Results go to `loading_window/results/`, which is gitignored.

## The idea in one line

`(R + L·σ²I)⁻¹` suppresses an interference direction only if its power is well above
`(1 + L)σ²`, and then to a depth of about `−20 log10(1 + N·JNR/(1 + L))`. So the loading is a
threshold, and every 10 dB of extra loading costs about 20 dB of null depth. The signal leaks
`N·SNR·ε²` through steering mismatch, so the best L lies in a window between that leak and the
jammer.

## Files

| File | Role |
|---|---|
| `loading_window_design.m` | The E1 design (plan decisions D1–D4):<br>• 7 arrays<br>• port SNR −5…30 and JNR −5…50 dB<br>• L and τ on {1, 3, 10, 30, 100, 300, 1000, 3000}<br>• mismatch 0 / ½ / 1 / 2 × the C2 combined point, 3 builds each<br>• the 100 random pairs of `sweep_statistics_design` |
| `selective_null_weights.m` | E4: a full-depth null on every direction above a threshold (the look direction is projected out to pick; the full jammer vectors are rebuilt with the signal removed by its Capon power) |
| `loading_window_shard.m` | E1 on one array: the exact covariance at the carrier. Scores the SINR loss against the true-channel oracle for every L and every τ |
| `analyze_loading_window.m` | Pools the shards per cell (array, mismatch, SNR, JNR):<br>• best L, the 1 / 3 dB windows, closed cells<br>• fixed-L regret, and the fitted rule `L = c·N·SNR_port`<br>• selective null vs best L<br>Writes `results/loading_window.{mat,json}` |
| `test_loading_window.m` | Synthetic 8-element ULA checks:<br>• the depth rule<br>• the selective null's limits (quiescent, exact null, never the look direction, no-signal path) |
| `run_chain.sh` | Runs E1 shards one after another in a batch MATLAB (start four chains at most) |
| `loading_ofdm_design.m` | The E2 design:<br>• the 2 swept arrays<br>• port SNR {0, 5, 10, 20} × JNR {−5, 0, 5, 10, 20, 40} dB<br>• L and τ on {1 … 1000}<br>• clean (3 noise seeds) and the C2 combined point (3 builds, E1's seeds)<br>• `pattern_noise_design`'s 12 pairs |
| `loading_ofdm_shard.m` | E2 on one (array, SNR): Wi-Fi packets with a CW tone on the measured band, through `run_ofdm_closed_loop` with the clean array for the algorithms and the truth array for the packets. One packet set serves every L and τ. Stores, per case:<br>• the closed-form and LTF MER of every approach<br>• E1's analytic loss for the same case (paired E1-vs-E2)<br>• the selective null's direction count and how often it toggles. Resumable. |
| `analyze_loading_ofdm.m` | Pools E2 per cell (array, hardware, SNR, JNR): best L / τ, windows, closed cells, paired E1-vs-E2 agreement, fixed-value and rule regret (incl. E1's fitted c scored on E2), toggling, rate ≥ 16 dB. Writes `results/loading_ofdm.{mat,json}` |
| `run_ofdm_chain.sh` | Runs E2 shards (`array:snr` jobs) one after another in a batch MATLAB |
| `analyze_loading_rules.m` | E3, analysis only. Fits the deployment rules on E1 at 1×:<br>• L = 30, the best constant L<br>• `L = c·N·SNR` with one c, robust c, per-array c, c for the top of a 10 dB SNR range<br>• the selective null at constant τ and with a τ rule<br>Scores them on E1 at every calibration class and on E2, with the SNR off by −10 / 0 / +10 dB. Writes `results/loading_rules.{mat,json}` |
| `loading_onset_shard.m` | E3 onset: C3's switch-on / switch-off run (`make_pulsed_scenario` 'onset', SNR 20, J20 / J40, its 8 pairs). Runs on clean (3 seeds) and combined hardware (3 builds), with the settings read from `loading_rules.mat`. Records both latencies and the selective null's direction count |
| `analyze_loading_onset.m` | Onset cost:<br>• first-10-packet cost, recover / settle / relax (C3's definitions), final gap<br>• the selective null's pre-onset false nulls and its hold after switch-off<br>Writes `results/loading_onset.{mat,json}` |
| `run_onset_chain.sh` | Runs onset shards (`array:cell` jobs) in a batch MATLAB |

## To regenerate

```matlab
run('test_loading_window.m')
for a = 1:7, loading_window_shard(a); end     % or 4 parallel chains of run_chain.sh
analyze_loading_window();
% E2 (about 1 h on 4 parallel chains of run_ofdm_chain.sh)
for a = 1:2, for s = 1:4, loading_ofdm_shard(a, s); end, end
analyze_loading_ofdm();
% E3
analyze_loading_rules();
for a = 1:2, for c = 2:3, loading_onset_shard(a, c); end, end   % about 10 min on 4 chains
analyze_loading_onset();
```

## Scope

- E1 is narrowband, with an exact covariance: no snapshots, no OFDM, no band squint. It maps
  where the window is. E2 (OFDM packets on the swept arrays) confirms it with an estimated
  covariance (forgetting 0.9) and the measured band, CW tone at +3.28 MHz as C1/C2.
- **Not adaptive loading.** L and τ are fixed per deployment. Data-driven adaptive loading is
  closed (brief §3.1).
