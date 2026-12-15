# `preamble_pilot/`: a beamformer that measures the signal's direction instead of looking it up

Pilot of 2026-12-02, asked for ahead of the algorithm-recommendation meeting. It reads the
parent folder (`../`), `../loading_window/` and `antijam_clear`, and changes none of them.
Results go to `preamble_pilot/results/`, which is gitignored.

## The idea in one paragraph

Max SINR needs exactly one thing from the element patterns: the signal's steering vector
`e_s`. When the hardware differs from the CST model, the mismatch makes it cancel part of
the wanted signal, so the loading has to be raised, and a raised loading hides moderate
jammers. Every Wi-Fi packet, though, starts with a known training field (the L-LTF:
160 samples whose content the standard fixes). Fitting the received training against
the known one gives `h_hat`, the signal's direction **as this hardware delivers it**, every
packet, with no patterns at all. That is a textbook idea: reference-signal adaptive arrays
(Widrow/Compton, 1960s–70s), and the MMSE interference-rejection combiner (IRC) of LTE/5G
receivers, which trains on known reference symbols in the same way.

## The three modes (`preamble_beamformer.m`)

| mode | covariance | steering | what it shows |
|---|---|---|---|
| `mmse` | the training block's own `X X'/K` (signal included) | `X d'/K` from the **same** samples | the textbook least-squares / MMSE-IRC combiner, per packet, no memory |
| `mvdr` | the training block **minus the fitted signal**, averaged over packets (λ = 0.9) | `h_hat` | no signal in R, so nothing to self-cancel |
| `hybrid` | the loop's long covariance (signal included), as max SINR | `h_hat` | diagnostic: measuring `h` is not enough on its own |

Found while building it (unit test T3): `hybrid` still cancels the signal. The 160-sample
estimate of `h` has an error of ε² ≈ −43 dB at SNR 20, and with the signal inside a
covariance estimated from *other* samples, that error costs about `ε²·(N·SNR/(1+L))²`:
10 dB at L = 1. It is the loading study's lower edge `L ≈ ε·N·SNR` again, with a smaller ε.
`mmse` avoids it because the covariance and the steering come from the same samples, so
their errors cancel. `mvdr` avoids it because there is no signal in its covariance.

## Files

| File | Role |
|---|---|
| `preamble_beamformer.m` | The three modes, as a stateful `run_ofdm_closed_loop` extra approach. Never reads the patterns for the weights (only for a diagnostic: the measured hardware-vs-model mismatch) |
| `preamble_extras.m` | The pilot's five contestants: `mmse` and `mvdr` at L = 1 and 10, `hybrid` at L = 10. Fresh state per call |
| `test_preamble_beamformer.m` | Synthetic 8-element checks: pattern-free weights, exact signature, the mechanism (model steering and `hybrid` cancel the signal at 2° / 0.5 dB error; `mmse`, `mvdr` within 1 dB of the oracle), no self-cancellation without a jammer. 10/10 PASS |
| `preamble_steady_shard.m` | The loading study's E2 cases (`loading_ofdm_design`, SNR 5 and 20) replayed packet for packet; asserts the built-in columns equal E2's stored file, case by case |
| `preamble_onset_shard.m` | The loading study's E3 onset runs (J20 / J40, both latencies) replayed; asserts equality with E3's stored series |
| `analyze_preamble_pilot.m` | Pools pilot + E2/E3 files: median / p90 gap to the oracle per cell, including max SINR at the D5 rule L (interpolated in log L), at the best L in hindsight, and the selective null τ = 300; onset first-10-packet cost and packets to settle. `('_smoke')` reads the smoke files. Writes `results/preamble_pilot.{mat,json}` |
| `run_pilot_chain.sh`, `wait_then_run.sh`, `count_scheduler.ps1` | Queue: wait for point 4's scheduler shards to finish, then four chains (steady then onset per array × cell), then the analysis |

## Assumptions, stated

- Perfect packet timing and no frequency offset, as in the whole OFDM study. On hardware,
  finding the packet under a strong jammer is the open risk of this approach.
- One wanted transmitter per packet. The beamformer locks onto whoever sent the packet.
- `mmse` and `mvdr` use only the training block, so on hardware their weights exist 8 µs
  into the packet and apply to that same packet's data.

## To regenerate

```matlab
test_preamble_beamformer
preamble_steady_shard(1, 2); preamble_steady_shard(1, 4);   % irr4, SNR 5 / 20
preamble_steady_shard(2, 2); preamble_steady_shard(2, 4);   % patchs
preamble_onset_shard(1, 2);  preamble_onset_shard(1, 3);    % J20 / J40
preamble_onset_shard(2, 2);  preamble_onset_shard(2, 3);
analyze_preamble_pilot
```
