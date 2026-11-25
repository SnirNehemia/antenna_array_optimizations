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
| `run_chain.sh` | Runs shards one after another in a batch MATLAB (start four chains at most) |

## To regenerate

```matlab
run('test_loading_window.m')
for a = 1:7, loading_window_shard(a); end     % or 4 parallel chains of run_chain.sh
analyze_loading_window();
```

## Scope

- E1 is narrowband, with an exact covariance: no snapshots, no OFDM, no band squint. It maps
  where the window is. E2 (OFDM packets on the swept arrays) confirms it.
- **Not adaptive loading.** L and τ are fixed per deployment. Data-driven adaptive loading is
  closed (brief §3.1).
