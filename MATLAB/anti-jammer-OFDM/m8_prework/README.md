# `m8_prework/`: Milestone 8 pre-work `[M8-PRE]`

Written 2026-12-15/16 for the anti-jam deliverable due 28 Dec 2026. The plan is
`docs/milestone8/plan.md`; the task list is `docs/milestone8/prework_prompt.md` (W0–W6).
This folder **measures** what must be known before the interface freeze on 18 Dec. It is not
the deliverable: `Milestone 8/` is a clean rewrite that must reproduce the numbers here.

Code runs on base MATLAB R2020a (no toolbox) except `w0_pool/`, which needs the Parallel
Computing Toolbox by design. Results go to `results/` (gitignored by the root `.gitignore`).
Nothing outside this folder was changed except new options in
`agnostic_pilot/agnostic_beamformer.m`: `gap_guard` and the fallback (W1, W2), and the fixes
`f1` / `f2` / `f3` with a fix log (section "F1–F3"). Its own tests still pass (9/9, gating 3/3).
**The shipped detector is `gap_guard` + F3 + F1** (section "F1–F3"; F2 dropped).

---

## What the gap detector may know (enforced)

The algorithm may use only:
- the buffer's samples;
- the array model (clean calibration);
- the buffer framing, from the end of the previous packet to the end of this packet (perfect
  packet timing, approved scope);
- configured link properties, namely the **minimum idle time** before a packet (320 samples,
  16 µs).

It must not use the simulator's actual gap length. In the code:
- `agnostic_beamformer` options carry `min_idle_samples`. The buffer's **head** is its first
  `min_idle_samples`; the **tail** is the rest. `gap_guard` and the fallback decide from head and
  tail only. The simulator's gap length (`n_gap_blocks`) is kept for the diagnostic column only,
  and for the legacy `gap_flush`, which is not a candidate.
- `max_sinr_buffer` and the fallback's max SINR take their covariance from the **whole buffer**
  (user's choice, 2026-12-15), so they need no packet start either.
- `m8_loop` hands a method only the gap and packet samples; the timeline's masks and data stay
  with the scorer.
- W5 has one cell where the actual gap (640) is twice the configured minimum.

---

## Files

| File | Item | Role |
|---|---|---|
| `w0_pool/pool_smoke.m` | W0 | Compiled-pool smoke test: `parpool('Processes', n)`, `parfor` + DataQueue, `parfeval` + `afterEach`, cancel |
| `../agnostic_pilot/agnostic_beamformer.m` | W1, W2 | New mode `gap_guard`; new option `fallback` (for `gap_edge` and `gap_guard`); a second output, the decision log |
| `max_sinr_buffer.m` | W2 | Max SINR with the buffer covariance, as the fallback uses it (bit-identical when the fallback fires on every packet) |
| `w12_design.m`, `w12_extras.m` | W1, W2 | The 2 × 2 and its studies; the contestants, fresh per run |
| `w12_shard.m` | W1, W2 | The gating study's cells (paired with the stored 12-14 runs, checked) and the link study (continuous / gapped) |
| `w12_steady_shard.m` | W1, W2 | E2 replayed packet for packet at port SNR 0 / 5 / 20, paired with E2 (checked) |
| `analyze_w12.m` | W1, W2 | Tables; `results/w12_summary.{mat,json}` |
| `test_w12.m` | W1, W2 | Synthetic checks, 12/12 PASS |
| `timeline_segment.m` | W3 | `simulate_ofdm_packet` with an explicit gate mask (CW, partial band, barrage) and any length |
| `link_timeline.m` | W3 | The link on one sample clock: [gap \| packet] repeated, jammer = spectrum × gate |
| `m8_loop.m` | W3 | Methods over a timeline: buffer in, weights out; no scoring |
| `test_w3_timeline.m` | W3 | Bit-exact reproduction of E2, `scheduled_gap_source`, `packet_pulse`; gated noise jammers. 9/9 PASS |
| `m8_score.m` | W4 | MER, output SINR, rate for any line list and gate |
| `test_w4_score.m` | W4 | Against the CW closed forms and against demodulation. 8/8 PASS |
| `w5_design.m`, `w5_shard.m` | W5 | The validation grid (approved 2026-12-15) |
| `analyze_w5.m` | W5 | Tables, failing cells; `results/w5_summary.{mat,json}` (`analyze_w5(1, true)` reads the smoke files) |
| `w6_eps_table.m` | W6 | Formula ε² vs Monte-Carlo ε², 7 arrays × ½ / 1 / 2× |
| `run_chain.sh` | all | Runs MATLAB jobs one after another in a batch MATLAB, logging each exit code |
| `fx_*.m`, `analyze_fx.m`, `check_fx_live.m`, `test_fx.m`, `fx_run_chain.sh` | F1–F3 | The fixes' measuring and live passes, thresholds, scoring and checks (section "F1–F3") |

---

## W0: compiled parallel pool — it works

`mcc -m pool_smoke.m` with R2026a (`D:\MATLAB`), run as `pool_smoke.exe 2`.

| Question | Result |
|---|---|
| Does it work? | **Yes.** The exe starts a local pool; progress arrives live from `parfor` (DataQueue + `afterEach`) and from `parfeval` (+ `afterEach`); a running `parfeval` cancels at once. |
| Pool start | **22.1 s** for 2 workers (`Processes` profile). Whole run 42 s wall, of which ~7 s is the runtime starting. |
| Live progress | 8 cases of 1 s on 2 workers: callbacks at 1.7, 1.7, 2.7, 2.7, 3.7, 3.7, 4.7, 4.7 s (parfor) and 1.1 … 4.1 s (parfeval), i.e. as the cases finish, not at the end. |
| Cancel | `cancel` on a running future: state `running` → `finished` (cancelled) immediately. |
| `requiredMCRProducts.txt` | `35000 35002 35003 35010 35180`: MATLAB Extended, Graphics and Standard Runtime add-ons, MATLAB Base Runtime, and **Parallel Computing Toolbox Standard Runtime Addon (35180)** (names from `buildresult.json`). |
| Exe size | **1.3 MB** (1,335,638 bytes); `mcc` took 12.9 s. |

Caveats: it ran on the build machine against the R2026a install's runtime folder
(`D:\MATLAB\runtime\win64` on `PATH`), not a separate MATLAB Runtime install, so the customer's
Runtime R2026a must include the PCT add-on (35180). The GUI's event loop (a `uifigure` updated
from `afterEach`) was not tested; the console exe shows that the callbacks fire while the client
waits.

---

## W1 + W2: `gap_guard` and the fallback to max SINR

**Contestants.** `gap_edge` (the pilot's detector), `gap_guard` (W1), each ± the W2 fallback
(`_fb`), and max SINR at the rule L = ε·N·SNR with the buffer covariance (what the fallback
switches to). The legacy `gap_flush` and the ideal `gap_ideal` columns are the stored 12-14
gating runs, paired run by run (pairing checked to 1e-4 dB on the shared columns). Threshold
**T = 3 dB** in every run. 98 shards, all exit 0; `analyze_w12`, `results/w12_summary.{mat,json}`.

**`gap_guard`** (W1). When the tail of the buffer looks as quiet as the head (more than half its
blocks within 3 dB of the quietest: the previous weights left the jammer in the packet), R_in is
updated from the head only, the configured minimum idle time (320 samples), never from the
packet. Otherwise it is `gap_edge` bit for bit.

**The fallback** (W2). Contrast C = 10 log10(P_tail / P_head) at the output of the previous
weights. C < T: no gap seen; the weights come from max SINR (its own whole-buffer covariance,
updated every packet) and R_in is not updated.

### Findings

1. **`gap_guard` meets every gapped-link target and fixes the onset.**
   - Onset, irr4 SNR 20 combined J30 / 40 / 50: **0.02 / 0.02 / 0.02 dB**, against
     `gap_edge` 0.68 / 0.91 / 0.95 and `gap_flush` 0.11 / 0.15 / 0.14.
   - Steady replay: **48 of 48 cells within 0.30 dB** (worst 0.30, patchs SNR 20 combined J0).
     `gap_edge` reproduces the pilot's 47 of 48 exactly, including the 0.76 dB exception
     (irr4 SNR 20 combined J40), which `gap_guard` brings to 0.02.
   - Sparse J40, every q > 0: ≤ 0.03 dB (`gap_edge` 0.35–0.37 on irr4 combined). Pulse: ≤ 0.03.
     Gapped link: ≤ 0.02. Never worse than `gap_edge` on a gapped link.
   - The mechanism it fixes: the first jammed packet under weights that do not yet null the
     jammer looks quiet everywhere, so `gap_edge` puts the whole packet, signal included, into
     R_in. With hardware errors that costs up to 27 dB on the first packet and decays with
     λ = 0.9 (2.8 dB still at packet 31, < 0.75 dB by packet 40). `gap_guard` marks that buffer
     suspicious (tail share 1.00) and learns from the head only.
2. **The fallback is needed only on a continuous link, and there it works.** With no idle gap,
   every gap variant without the fallback learns from the signal: irr4 / patchs SNR 20 combined
   lose **27.5 / 18.1 dB**. The fallback fires on 100 % of the packets (contrast −0.6 to +0.8 dB)
   and gives max SINR's 2.3–5.0 dB.
3. **On gapped links the fallback never fires after the settle** (steady replay, gapped link,
   pulse: rate 0). It fires once per onset (the first jammed packet, C ≈ 0–1 dB), costing up to
   0.18 dB on the onset mean against `gap_guard`; and it closes the 0.76 dB steady exception too (it skips the
   R_in update on that packet).
4. **The fallback as built fails badly when the jammer is in some gaps and not others.** Sparse,
   J40, q = 0.5 / 0.25 / 0.1: both `_fb` variants lose **37–42 dB**, as `gap_flush` does, on clean
   and combined hardware alike. Trace (irr4 J40 q = 0.5, one run, packet by packet):
   - a packet whose gap holds the jammer comes after weights that do not null it, so the jammer
     fills head and tail: C = 0.3–0.5 dB, the fallback fires, and **R_in is not updated**;
   - the next packet's gap is jammer-free; the previous (max SINR) weights null the jammer, C =
     28 dB, no fallback, and the gap MVDR runs on an R_in that has never seen the jammer: the
     quiescent beam, 40 dB lost;
   - so the next jammed gap again comes after unnulled weights. The cycle never breaks.
   The fallback rate is close to the share of jammed gaps (irr4 0.44 / 0.23 / 0.09, patchs
   0.50 / 0.25 / 0.10).
5. **Limits shared by every gap variant** (not new): a reactive jammer (q = 0, never in a gap)
   is never seen (20–42 dB lost; the contrast is high, 28–37 dB, so the fallback does not catch
   it either; only max SINR works). A jammer in one gap in ten forgets too fast at λ = 0.9 on
   patchs J20 (1.5 dB).

### The threshold

| Where | Contrast, dB |
|---|---|
| Continuous link, highest over all runs (2 arrays, SNR 0 / 5 / 20, J20 / 40) | **0.79** |
| Gapped link with the jammer nulled, lowest after the settle (gapped, pulse, steady replay) | **3.78** (patchs, port SNR 0, J20–40) |
| Packets whose previous weights did not yet null the jammer (first packet of a run or an onset; the sparse cycle) | −0.01 to 3.7 (set by the quiescent beam's sidelobe toward the jammer) |

The contrast is about 10 log10(1 + output SNR), so it shrinks with SNR: ≥ 21.9 dB at port SNR 20,
7.6–14.8 dB at 5, 3.8–10.2 dB at 0. **T stays at 3 dB:** a continuous link never exceeded 0.79 dB,
and where a gapped link comes near the threshold (3.8 dB, low SNR) a wrong fallback costs at most
0.54 dB, because max SINR at the rule is within 0.54 dB of the oracle at port SNR 0; missing a
continuous link costs 18–28 dB. The midpoint, 2.3 dB, would change some first-packet decisions in
the gapped study (1–3.7 dB contrasts before the settle), so it is not adopted without a rerun.

### Recommendation (not implemented)

- **Gap variant: `gap_guard`.** It is never worse than `gap_edge` on a gapped link and fixes the
  onset everywhere.
- **Fallback: not as built.** Two ways out, for the user to choose:
  - **(a) No automatic fallback; a configured "continuous link" setting selects max SINR.** The
    detector rule already allows configured link properties (minimum idle time 0 = continuous).
    Zero risk on gapped links; no protection if a link configured as gapped loses its gaps.
  - **(b) Keep the automatic fallback but measure the contrast at the output of the max SINR
    weights instead of the previous weights.** Max SINR's covariance holds the jammer whatever
    its gap schedule, so on a sparse link the jammed-gap packet shows C ≈ output SNR, no
    fallback, and R_in learns the jammer; on a continuous link the head holds signal, C ≈ 0, the
    fallback fires as now. Cost: one more N × N solve per packet, a few lines in
    `agnostic_beamformer`; to verify, rerun the sparse, onset and link studies (~2.5 h on four
    cores) and W5's `_fb` columns.
  - Not recommended: updating R_in from the head when falling back. It also breaks the sparse
    cycle, but on a continuous link the head holds the signal, and on the change back to a
    gapped link `gap_guard` would start from a signal-contaminated R_in (the onset mechanism).

### Steady replay (E2 packet for packet, 12 pairs × 6 variants per cell)

| Method | SNR 5 / 20 (48 cells) | SNR 0 (24 cells) | worst cell, dB | where |
|---|---|---|---|---|
| gap_edge | 47 | 24 | 0.76 | irr4 SNR 20 combined J40 |
| gap_guard | 48 | 24 | 0.30 | patchs SNR 20 combined J0 |
| gap_edge_fb | 48 | 24 | 0.30 | patchs SNR 20 combined J0 |
| gap_guard_fb | 48 | 24 | 0.30 | patchs SNR 20 combined J0 |
| max_sinr_rule | 14 | 18 | 6.39 | irr4 SNR 20 combined J10 |

Fallback rate on the scored packets: 0 in every cell, both `_fb` variants. Lowest contrast:
3.78 dB (patchs SNR 0 combined J20–40).

### Full tables

<details><summary>Onset (jammer on after 30 packets): mean gap on the jammed packets, dB</summary>

| Array | SNR | JNR | hw | gap_edge | **gap_guard** | gap_edge_fb | gap_guard_fb | max SINR rule | gap_flush (stored) | fallbacks / run |
|---|---|---|---|---|---|---|---|---|---|---|
| irr4 | 5 | 20 | clean | 0.01 | **0.01** | 0.03 | 0.03 | 0.02 | 0.01 | 0.8 |
| irr4 | 5 | 20 | combined | 0.04 | **0.03** | 0.06 | 0.06 | 1.16 | 0.04 | 0.8 |
| irr4 | 5 | 30 | clean | 0.00 | **0.00** | 0.01 | 0.01 | 0.01 | 0.01 | 1.0 |
| irr4 | 5 | 30 | combined | 0.03 | **0.02** | 0.04 | 0.04 | 1.13 | 0.03 | 1.0 |
| irr4 | 5 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 1.0 |
| irr4 | 5 | 40 | combined | 0.03 | **0.02** | 0.04 | 0.04 | 1.13 | 0.03 | 1.0 |
| irr4 | 5 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 1.0 |
| irr4 | 5 | 50 | combined | 0.03 | **0.02** | 0.04 | 0.04 | 1.13 | 0.03 | 1.0 |
| irr4 | 20 | 20 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 2.85 | 0.01 | 0.0 |
| irr4 | 20 | 20 | combined | 0.03 | **0.03** | 0.03 | 0.03 | 4.82 | 0.03 | 0.0 |
| irr4 | 20 | 30 | clean | 0.01 | **0.00** | 0.14 | 0.14 | 0.65 | 0.01 | 0.6 |
| irr4 | 20 | 30 | combined | 0.68 | **0.02** | 0.20 | 0.18 | 2.84 | 0.11 | 0.6 |
| irr4 | 20 | 40 | clean | 0.01 | **0.00** | 0.04 | 0.04 | 0.15 | 0.01 | 0.9 |
| irr4 | 20 | 40 | combined | 0.91 | **0.02** | 0.08 | 0.08 | 2.33 | 0.15 | 0.9 |
| irr4 | 20 | 50 | clean | 0.01 | **0.00** | 0.01 | 0.01 | 0.08 | 0.01 | 1.0 |
| irr4 | 20 | 50 | combined | 0.95 | **0.02** | 0.06 | 0.06 | 2.25 | 0.14 | 1.0 |
| patchs | 5 | 20 | clean | 0.05 | **0.05** | 0.07 | 0.07 | 0.04 | 0.03 | 1.0 |
| patchs | 5 | 20 | combined | 0.07 | **0.05** | 0.08 | 0.08 | 0.42 | 0.04 | 1.0 |
| patchs | 5 | 30 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 0.01 | 0.01 | 1.0 |
| patchs | 5 | 30 | combined | 0.02 | **0.01** | 0.02 | 0.02 | 0.39 | 0.02 | 1.0 |
| patchs | 5 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.01 | 1.0 |
| patchs | 5 | 40 | combined | 0.01 | **0.01** | 0.02 | 0.02 | 0.38 | 0.01 | 1.0 |
| patchs | 5 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.01 | 1.0 |
| patchs | 5 | 50 | combined | 0.01 | **0.01** | 0.02 | 0.02 | 0.38 | 0.01 | 1.0 |
| patchs | 20 | 20 | clean | 0.05 | **0.05** | 0.05 | 0.05 | 2.44 | 0.05 | 0.0 |
| patchs | 20 | 20 | combined | 0.05 | **0.05** | 0.05 | 0.05 | 2.95 | 0.05 | 0.0 |
| patchs | 20 | 30 | clean | 0.03 | **0.01** | 0.14 | 0.14 | 0.56 | 0.02 | 0.8 |
| patchs | 20 | 30 | combined | 0.21 | **0.02** | 0.14 | 0.12 | 2.16 | 0.06 | 0.8 |
| patchs | 20 | 40 | clean | 0.02 | **0.00** | 0.04 | 0.04 | 0.12 | 0.02 | 1.0 |
| patchs | 20 | 40 | combined | 0.21 | **0.01** | 0.06 | 0.06 | 1.82 | 0.05 | 1.0 |
| patchs | 20 | 50 | clean | 0.02 | **0.00** | 0.02 | 0.02 | 0.08 | 0.02 | 1.0 |
| patchs | 20 | 50 | combined | 0.21 | **0.01** | 0.05 | 0.05 | 1.75 | 0.05 | 1.0 |

</details>

<details><summary>Sparse (jammer always on; present in a share q of the gaps): gap over the scored packets, dB</summary>

| Array | JNR | q | hw | gap_edge | **gap_guard** | gap_edge_fb | gap_guard_fb | max SINR rule | gap_flush (stored) | fallback share |
|---|---|---|---|---|---|---|---|---|---|---|
| irr4 | 20 | 1.00 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 1.99 | 0.00 | 0.00 |
| irr4 | 20 | 1.00 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 3.66 | 0.02 | 0.00 |
| irr4 | 20 | 0.50 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 2.24 | 0.01 | 0.00 |
| irr4 | 20 | 0.50 | combined | 0.03 | **0.03** | 0.03 | 0.03 | 3.91 | 0.03 | 0.00 |
| irr4 | 20 | 0.25 | clean | 0.06 | **0.06** | 0.06 | 0.06 | 2.38 | 0.06 | 0.00 |
| irr4 | 20 | 0.25 | combined | 0.08 | **0.08** | 0.08 | 0.08 | 4.05 | 0.08 | 0.00 |
| irr4 | 20 | 0.10 | clean | 0.34 | **0.34** | 0.34 | 0.34 | 2.47 | 0.34 | 0.00 |
| irr4 | 20 | 0.10 | combined | 0.37 | **0.37** | 0.37 | 0.37 | 4.14 | 0.37 | 0.00 |
| irr4 | 20 | 0.00 | clean | 20.59 | **20.59** | 20.59 | 20.59 | 2.54 | 20.59 | 0.00 |
| irr4 | 20 | 0.00 | combined | 20.46 | **20.46** | 20.46 | 20.46 | 4.21 | 20.46 | 0.00 |
| irr4 | 40 | 1.00 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.09 | 0.00 | 0.00 |
| irr4 | 40 | 1.00 | combined | 0.35 | **0.02** | 0.02 | 0.02 | 2.26 | 0.02 | 0.00 |
| irr4 | 40 | 0.50 | clean | 0.00 | **0.00** | 37.58 | 37.58 | 0.11 | 37.55 | 0.44 |
| irr4 | 40 | 0.50 | combined | 0.35 | **0.02** | 37.42 | 37.42 | 2.27 | 37.40 | 0.44 |
| irr4 | 40 | 0.25 | clean | 0.01 | **0.00** | 39.32 | 39.32 | 0.12 | 39.33 | 0.22 |
| irr4 | 40 | 0.25 | combined | 0.36 | **0.03** | 39.15 | 39.15 | 2.28 | 39.19 | 0.23 |
| irr4 | 40 | 0.10 | clean | 0.03 | **0.01** | 40.00 | 40.00 | 0.12 | 40.07 | 0.09 |
| irr4 | 40 | 0.10 | combined | 0.37 | **0.03** | 39.87 | 39.87 | 2.28 | 39.89 | 0.09 |
| irr4 | 40 | 0.00 | clean | 40.56 | **40.56** | 40.56 | 40.56 | 0.13 | 40.56 | 0.00 |
| irr4 | 40 | 0.00 | combined | 40.43 | **40.43** | 40.43 | 40.43 | 2.28 | 40.43 | 0.00 |
| patchs | 20 | 1.00 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 1.44 | 0.01 | 0.00 |
| patchs | 20 | 1.00 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 2.57 | 0.01 | 0.00 |
| patchs | 20 | 0.50 | clean | 0.05 | **0.05** | 0.05 | 0.05 | 1.64 | 0.05 | 0.00 |
| patchs | 20 | 0.50 | combined | 0.06 | **0.06** | 0.06 | 0.06 | 2.67 | 0.06 | 0.00 |
| patchs | 20 | 0.25 | clean | 0.24 | **0.24** | 0.24 | 0.24 | 1.76 | 0.24 | 0.00 |
| patchs | 20 | 0.25 | combined | 0.25 | **0.25** | 0.25 | 0.25 | 2.73 | 0.25 | 0.00 |
| patchs | 20 | 0.10 | clean | 1.49 | **1.49** | 1.49 | 1.49 | 1.83 | 1.49 | 0.00 |
| patchs | 20 | 0.10 | combined | 1.53 | **1.53** | 1.53 | 1.53 | 2.77 | 1.53 | 0.00 |
| patchs | 20 | 0.00 | clean | 22.45 | **22.45** | 22.45 | 22.45 | 1.89 | 22.45 | 0.00 |
| patchs | 20 | 0.00 | combined | 22.20 | **22.20** | 22.20 | 22.20 | 2.81 | 22.20 | 0.00 |
| patchs | 40 | 1.00 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.04 | 0.00 | 0.00 |
| patchs | 40 | 1.00 | combined | 0.06 | **0.01** | 0.01 | 0.01 | 1.72 | 0.01 | 0.00 |
| patchs | 40 | 0.50 | clean | 0.00 | **0.00** | 39.39 | 39.39 | 0.05 | 39.41 | 0.50 |
| patchs | 40 | 0.50 | combined | 0.06 | **0.01** | 39.18 | 39.18 | 1.72 | 39.19 | 0.50 |
| patchs | 40 | 0.25 | clean | 0.01 | **0.00** | 41.16 | 41.16 | 0.05 | 41.19 | 0.25 |
| patchs | 40 | 0.25 | combined | 0.06 | **0.01** | 40.98 | 40.98 | 1.72 | 40.97 | 0.25 |
| patchs | 40 | 0.10 | clean | 0.03 | **0.02** | 41.97 | 41.97 | 0.05 | 41.97 | 0.10 |
| patchs | 40 | 0.10 | combined | 0.08 | **0.03** | 41.73 | 41.73 | 1.73 | 41.75 | 0.10 |
| patchs | 40 | 0.00 | clean | 42.43 | **42.43** | 42.43 | 42.43 | 0.06 | 42.43 | 0.00 |
| patchs | 40 | 0.00 | combined | 42.18 | **42.18** | 42.18 | 42.18 | 1.73 | 42.18 | 0.00 |

</details>

<details><summary>Pulse (jammer on for a share d of each 320-sample (16 us) period, period = gap): worst over d = 1 / 0.75 / 0.5 / 0.25 / 0.1, dB</summary>

| Array | JNR | hw | gap_edge | **gap_guard** | gap_edge_fb | gap_guard_fb | max SINR rule | fallback share |
|---|---|---|---|---|---|---|---|---|
| irr4 | 20 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 3.93 | 0.00 |
| irr4 | 20 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 5.68 | 0.00 |
| irr4 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.18 | 0.00 |
| irr4 | 40 | combined | 0.64 | **0.02** | 0.02 | 0.02 | 2.41 | 0.00 |
| patchs | 20 | clean | 0.02 | **0.02** | 0.02 | 0.02 | 3.46 | 0.00 |
| patchs | 20 | combined | 0.03 | **0.03** | 0.03 | 0.03 | 3.17 | 0.00 |
| patchs | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.10 | 0.00 |
| patchs | 40 | combined | 0.10 | **0.01** | 0.01 | 0.01 | 1.78 | 0.00 |

</details>

<details><summary>Link study, continuous (no idle gap): mean gap on the jammed packets, dB</summary>

| Array | SNR | JNR | hw | gap_edge | **gap_guard** | gap_edge_fb | gap_guard_fb | max SINR rule | fallback share | contrast low / high |
|---|---|---|---|---|---|---|---|---|---|---|
| irr4 | 0 | 20 | clean | 0.01 | **0.03** | 0.01 | 0.01 | 0.01 | 1.00 | -0.6 / 0.8 |
| irr4 | 0 | 20 | combined | 0.42 | **0.43** | 0.60 | 0.60 | 0.60 | 1.00 | -0.6 / 0.8 |
| irr4 | 0 | 40 | clean | 0.00 | **0.01** | 0.00 | 0.00 | 0.00 | 1.00 | -0.6 / 0.8 |
| irr4 | 0 | 40 | combined | 0.40 | **0.42** | 0.59 | 0.59 | 0.59 | 1.00 | -0.6 / 0.8 |
| irr4 | 5 | 20 | clean | 0.02 | **0.05** | 0.02 | 0.02 | 0.02 | 1.00 | -0.5 / 0.7 |
| irr4 | 5 | 20 | combined | 2.25 | **2.29** | 1.48 | 1.48 | 1.48 | 1.00 | -0.6 / 0.7 |
| irr4 | 5 | 40 | clean | 0.01 | **0.04** | 0.01 | 0.01 | 0.01 | 1.00 | -0.5 / 0.7 |
| irr4 | 5 | 40 | combined | 2.24 | **2.28** | 1.46 | 1.46 | 1.46 | 1.00 | -0.6 / 0.7 |
| irr4 | 20 | 20 | clean | 0.26 | **0.99** | 2.85 | 2.85 | 2.85 | 1.00 | -0.5 / 0.6 |
| irr4 | 20 | 20 | combined | 27.52 | **27.48** | 4.99 | 4.99 | 4.99 | 1.00 | -0.5 / 0.6 |
| irr4 | 20 | 40 | clean | 0.24 | **0.98** | 0.18 | 0.18 | 0.18 | 1.00 | -0.5 / 0.6 |
| irr4 | 20 | 40 | combined | 27.51 | **27.47** | 2.90 | 2.90 | 2.90 | 1.00 | -0.5 / 0.6 |
| patchs | 0 | 20 | clean | 0.05 | **0.06** | 0.02 | 0.02 | 0.02 | 1.00 | -0.6 / 0.7 |
| patchs | 0 | 20 | combined | 0.12 | **0.13** | 0.15 | 0.15 | 0.15 | 1.00 | -0.6 / 0.7 |
| patchs | 0 | 40 | clean | 0.00 | **0.01** | 0.00 | 0.00 | 0.00 | 1.00 | -0.6 / 0.7 |
| patchs | 0 | 40 | combined | 0.07 | **0.08** | 0.13 | 0.13 | 0.13 | 1.00 | -0.6 / 0.7 |
| patchs | 5 | 20 | clean | 0.06 | **0.07** | 0.04 | 0.04 | 0.04 | 1.00 | -0.6 / 0.6 |
| patchs | 5 | 20 | combined | 0.41 | **0.45** | 0.55 | 0.55 | 0.55 | 1.00 | -0.6 / 0.6 |
| patchs | 5 | 40 | clean | 0.01 | **0.03** | 0.01 | 0.01 | 0.01 | 1.00 | -0.6 / 0.6 |
| patchs | 5 | 40 | combined | 0.36 | **0.41** | 0.51 | 0.51 | 0.51 | 1.00 | -0.6 / 0.6 |
| patchs | 20 | 20 | clean | 0.20 | **0.90** | 2.45 | 2.45 | 2.45 | 1.00 | -0.5 / 0.5 |
| patchs | 20 | 20 | combined | 18.12 | **18.21** | 3.42 | 3.42 | 3.42 | 1.00 | -0.5 / 0.5 |
| patchs | 20 | 40 | clean | 0.14 | **0.82** | 0.15 | 0.15 | 0.15 | 1.00 | -0.5 / 0.5 |
| patchs | 20 | 40 | combined | 18.08 | **18.16** | 2.33 | 2.33 | 2.33 | 1.00 | -0.5 / 0.6 |

</details>

<details><summary>Link study, gapped (320-sample gaps, steady jammer): gap over the scored packets, dB</summary>

| Array | SNR | JNR | hw | gap_edge | **gap_guard** | gap_edge_fb | gap_guard_fb | max SINR rule | fallback share | contrast low / high |
|---|---|---|---|---|---|---|---|---|---|---|
| irr4 | 0 | 20 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 7.0 / 10.2 |
| irr4 | 0 | 20 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 0.47 | 0.00 | 6.9 / 10.1 |
| irr4 | 0 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 7.0 / 10.2 |
| irr4 | 0 | 30 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 0.47 | 0.00 | 6.9 / 10.1 |
| irr4 | 0 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 7.0 / 10.2 |
| irr4 | 0 | 40 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 0.47 | 0.00 | 6.9 / 10.1 |
| irr4 | 0 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 7.0 / 10.2 |
| irr4 | 0 | 50 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 0.47 | 0.00 | 6.9 / 10.1 |
| irr4 | 5 | 20 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.01 | 0.00 | 11.5 / 14.8 |
| irr4 | 5 | 20 | combined | 0.03 | **0.02** | 0.02 | 0.02 | 1.14 | 0.00 | 11.4 / 14.7 |
| irr4 | 5 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 11.5 / 14.8 |
| irr4 | 5 | 30 | combined | 0.03 | **0.02** | 0.02 | 0.02 | 1.14 | 0.00 | 11.3 / 14.7 |
| irr4 | 5 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 11.5 / 14.8 |
| irr4 | 5 | 40 | combined | 0.03 | **0.02** | 0.02 | 0.02 | 1.14 | 0.00 | 11.3 / 14.7 |
| irr4 | 5 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 11.5 / 14.8 |
| irr4 | 5 | 50 | combined | 0.03 | **0.02** | 0.02 | 0.02 | 1.14 | 0.00 | 11.3 / 14.7 |
| irr4 | 20 | 20 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 1.99 | 0.00 | 26.2 / 29.6 |
| irr4 | 20 | 20 | combined | 0.02 | **0.02** | 0.02 | 0.02 | 3.66 | 0.00 | 26.1 / 29.6 |
| irr4 | 20 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.32 | 0.00 | 26.2 / 29.6 |
| irr4 | 20 | 30 | combined | 0.23 | **0.02** | 0.02 | 0.02 | 2.52 | 0.00 | 24.8 / 29.6 |
| irr4 | 20 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.09 | 0.00 | 26.2 / 29.6 |
| irr4 | 20 | 40 | combined | 0.35 | **0.02** | 0.02 | 0.02 | 2.26 | 0.00 | 25.9 / 29.6 |
| irr4 | 20 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.07 | 0.00 | 26.2 / 29.6 |
| irr4 | 20 | 50 | combined | 0.37 | **0.02** | 0.02 | 0.02 | 2.24 | 0.00 | 26.0 / 29.6 |
| patchs | 0 | 20 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 0.00 | 0.00 | 5.5 / 8.9 |
| patchs | 0 | 20 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.10 | 0.00 | 5.3 / 8.9 |
| patchs | 0 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 5.5 / 8.9 |
| patchs | 0 | 30 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.10 | 0.00 | 5.3 / 8.9 |
| patchs | 0 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 5.5 / 8.9 |
| patchs | 0 | 40 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.10 | 0.00 | 5.3 / 8.9 |
| patchs | 0 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 5.5 / 8.9 |
| patchs | 0 | 50 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.10 | 0.00 | 5.3 / 8.9 |
| patchs | 5 | 20 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 0.01 | 0.00 | 9.7 / 13.3 |
| patchs | 5 | 20 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.39 | 0.00 | 9.5 / 13.4 |
| patchs | 5 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 9.7 / 13.3 |
| patchs | 5 | 30 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.39 | 0.00 | 9.5 / 13.4 |
| patchs | 5 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 9.7 / 13.3 |
| patchs | 5 | 40 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.39 | 0.00 | 9.5 / 13.4 |
| patchs | 5 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.00 | 0.00 | 9.7 / 13.3 |
| patchs | 5 | 50 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 0.39 | 0.00 | 9.5 / 13.4 |
| patchs | 20 | 20 | clean | 0.01 | **0.01** | 0.01 | 0.01 | 1.44 | 0.00 | 24.2 / 28.1 |
| patchs | 20 | 20 | combined | 0.01 | **0.01** | 0.01 | 0.01 | 2.57 | 0.00 | 24.0 / 28.2 |
| patchs | 20 | 30 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.18 | 0.00 | 24.2 / 28.1 |
| patchs | 20 | 30 | combined | 0.06 | **0.01** | 0.01 | 0.01 | 1.86 | 0.00 | 24.0 / 28.2 |
| patchs | 20 | 40 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.04 | 0.00 | 24.2 / 28.1 |
| patchs | 20 | 40 | combined | 0.06 | **0.01** | 0.01 | 0.01 | 1.72 | 0.00 | 24.0 / 28.2 |
| patchs | 20 | 50 | clean | 0.00 | **0.00** | 0.00 | 0.00 | 0.03 | 0.00 | 24.2 / 28.1 |
| patchs | 20 | 50 | combined | 0.06 | **0.01** | 0.01 | 0.01 | 1.70 | 0.00 | 24.0 / 28.2 |

</details>

---

## W3: the link on one continuous timeline

Approved design (2026-12-15). Step k is `[idle gap of G samples | packet of P = 1760]` on one
absolute clock, G any integer ≥ 0 (G = 0: a continuous link). The jammer is **spectrum × gate**:
the spectrum from `make_ofdm_scenario` (CW at any in-band offset, partial band [low, high],
barrage); the gate on the absolute clock,

    on(s) = [ T = Inf  or  mod(s − phase, T) < duty·T ]  and  t_on ≤ s < t_off.

`timeline_segment` is `simulate_ofdm_packet` with an explicit mask and any length; it draws the
same random numbers in the same order, and a segment with no jammed sample draws none (as an
"off" packet does). Packets draw from the scenario's stream, gaps from their own (seed + 7919).
The CW start phase is random per segment, as before (needed to reproduce E2 exactly; the
covariance and the MER do not depend on it). Noise jammers are gated after the element response
(a ≤ 0.1-sample delay), so gating before or after differs only at the gate's edges.

**Checks (`test_w3_timeline`, 9/9 PASS):**

| Case | Reference | Result |
|---|---|---|
| Steady CW, G = 320 | E2's `simulate_ofdm_packet` packets; `gap_source` gaps | bit-exact, 6 steps |
| Steady CW, G = 0 | the same packets; empty gaps | bit-exact |
| Pulses, period = gap = 320, duty 0.25, offsets 0 and 100 | `simulate_ofdm_packet` on `sample_pulse`; `scheduled_gap_source` | bit-exact, masks equal |
| Per-packet on/off (2 on / 2 off after 30) | `packet_pulse` packets; `gap_source` gaps | bit-exact over 40 steps |
| Barrage, partial band, ungated | `simulate_ofdm_packet` | bit-exact |
| Partial band gated (8 µs, duty 0.5) | power on gated-off / gated-on samples | +0.02 dB re noise; −0.09 dB re J + N |

Not covered: the gating study's `sparse` schedule (the jammer absent from chosen gaps only) is
not a pulse train on one clock. It stays in `agnostic_pilot` as it is.

---

## W4: one scorer for every jammer

`m8_score` writes the error on data symbol m, subcarrier k (ideal equalisation) as

    e_mk = ( N‖w‖² + Σ_l p_l |w'e_j(f_l)|² L_ml(k) / 64 ) / S_k,   S_k = (64/52) P_s |w'e_s(f_k)|²
    L_ml(k) = | Σ_n g_m(n) exp(j2π(ν_l − k)n/64) |²     (g_m: the gate over symbol m's FFT window)

for any line list (CW = 1 line; partial band and barrage = 8 lines per subcarrier spacing). Per
packet, over the 48 data subcarriers × 20 data symbols:
- **MER** = −10 log10(mean e_mk) (error powers averaged, as 802.11 RMS EVM);
- **output SINR** = 2^mean(log2(1 + 1/e_mk)) − 1 (capacity-equivalent), in dB;
- **rate**: the 802.11a/g table at the packet's MER (≥ 5 / 8 / 10 / 13 / 16 / 19 / 22 / 25 dB →
  6 / 9 / 12 / 18 / 24 / 36 / 48 / 54 Mb/s; 0 below 5 dB). Per cell both the mean over packets of
  the per-packet rate and the rate at the median MER are reported.

References: the **oracle** (one-weight wideband MVDR on the true covariance; the jammer-on oracle
on any packet with a jammed sample), the **plain beam** (quiescent toward the model's e_s), the
**no-jammer reference** (the oracle at zero jammer power, scored without the jammer).

**Checks (`test_w4_score`, 8/8 PASS)**, irr4, three weight sets (plain beam, oracle, a random beam):

| Case | Reference | Largest difference |
|---|---|---|
| One CW line, ungated | `predict_cw_mer_db`, `cw_mer_batch_db` | 3.6e-15 dB |
| CW pulses (period 320, duty 0.25, 2 offsets) and no jammer | `predict_gated_cw_mer_db` | 7.1e-15 dB |
| Partial band centre 5 MHz, ungated | demodulated MER, ideal equalisation, 40 packets | +0.062 dB |
| Partial band channel edge [5, 10] MHz, ungated | same | +0.093 dB |
| Barrage, ungated | same | +0.055 dB |
| Partial band gated 8 µs / 0.5 | same | +0.093 dB |
| CW gated 104 µs / 0.5 (edge inside the data) | same | +0.077 dB |

**Stated tolerance: 0.15 dB** against demodulation. The largest differences are at the oracle
(MER ≈ 37 dB, noise-limited), where the formula reads 0.05–0.09 dB high; the jammer-limited
beams agree within ±0.04 dB. The 40-packet estimate's own spread is ~0.03 dB.

---

## W5: validation grid for the new jammer settings

Approved grid (2026-12-15), on the W3 timeline, scored by W4. 2 arrays (irr4, patchs) × 21
settings × port SNR 5 / 20 = 84 shards; inside each, port JNR 10 / 20 / 40 × E3's 8 pairs ×
6 variants (clean: 3 seeds; C2-combined 1×: 3 builds) = 144 runs. Each run is a settle of
30 packets plus max(60, 3 jammer periods) scored packets. The methods are W1 × W2's five
(`gap_edge`, `gap_guard`, each ± the fallback, and max SINR at the rule L = ε·N·SNR).

| Family | Settings | What it tests |
|---|---|---|
| spectrum (continuous jammer) | CW +3.28 MHz (10.5 subcarriers, between bins: the reference); CW +3.125 MHz (on data subcarrier 10); CW +9.0 MHz (outside the occupied ±8.125 MHz, inside ±10); partial band [−2.5, +2.5] MHz; partial band [+5, +10] MHz (channel edge); barrage | Does one wideband weight still reach the oracle when the jammer is not one line? |
| timing (CW +3.28 MHz) | period 160 / 2000 / 20000 / 200000 samples (8 µs / 100 µs / 1 ms / 10 ms) × duty 0.1 / 0.5 / 0.9; start phase uniform per seed | Pulses that drift through gap and packet (2000 ≠ the 2080 step: 80 samples a step) |
| locked | period 2080 = the step, duty 0.1 / 0.5 | A pulse that keeps its place in the frame and may never visit the gap |
| longgap | steady CW, actual gap 640 = 2× the configured 320 | The detector told only the minimum idle time |

Per run and method, over the scored packets: MER (error powers averaged), capacity-equivalent
SINR, mean per-packet rate and the rate at the median packet MER; gaps to the oracle (packet by
packet: the jammer-on oracle when any sample of the packet is jammed) and to the no-jammer
reference. Per cell (array × setting × SNR × JNR × hardware, 24 runs) the median and p90 over
runs. **A cell fails for a method if its median gap to the oracle exceeds 1 dB.** Every failing
cell is traced packet by packet to its mechanism; the fix is recommended with its cost, not
implemented.

Smoke (one pair, 18 runs per shard; cw_between irr4 SNR 20, p160_d50 irr4 SNR 5, barrage
patchs SNR 20): the four gap variants are within 0.07 dB of the oracle everywhere except
`gap_edge` at J40 with hardware errors on cw_between (0.40 dB; `gap_guard` 0.02). Max SINR at the
rule is 1.2–6.2 dB behind with hardware errors. The fallback never fired (gapped link).

### Results

84 shards (12,096 runs), all exit 0 and all finite. Four batch MATLABs took 1 h 42 min.
`analyze_w5` writes `results/w5_summary.{mat,json}`, and its log is `results/logs/analyze_w5.log`.
Each cell is array × setting × SNR × JNR × hardware, 24 runs. A cell **fails** if its median gap
to the oracle is over 1 dB.

Failing cells, of 504:

| Method | Failing cells |
|---|---|
| `gap_edge` | 80 |
| `gap_guard` | 80 |
| `gap_edge_fb` | 87 |
| `gap_guard_fb` | 87 |
| max SINR (rule) | 283 |

Every `gap_guard` failure falls in one of two families: the frame-locked pulse, and pulses slower
than about 1 ms. The table below has one row per setting × array and shows the **worst** cell's
median gap to the oracle (dB) over SNR 5 / 20 × JNR 10 / 20 / 40 × clean / combined. Bold marks a
failure. "Oracle below no-jammer" is the worst cell's shortfall of the one-weight oracle against
the no-jammer reference.

| Setting | Array | gap_edge | gap_guard | gap_edge_fb | gap_guard_fb | max SINR (rule) | plain | Fails guard / guard_fb / max SINR (of 12) | Oracle below no-jammer | Fallback share (guard_fb) | Packet / gap jammed |
|---|---|---|---|---|---|---|---|---|---|---|---|
| cw_between | irr4 | 0.35 | 0.03 | 0.03 | 0.03 | **6.45** | 40.51 | 0 / 0 / 8 | 0.6 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.07 | 0.07 | 0.07 | 0.07 | **4.59** | 42.42 | 0 / 0 / 5 | 2.0 | 0.00 | 1.00 / 1.00 |
| cw_on_bin | irr4 | 0.36 | 0.03 | 0.03 | 0.03 | **6.57** | 40.57 | 0 / 0 / 8 | 0.6 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.07 | 0.07 | 0.07 | 0.07 | **4.72** | 42.49 | 0 / 0 / 5 | 2.0 | 0.00 | 1.00 / 1.00 |
| cw_outside | irr4 | 0.34 | 0.02 | 0.02 | 0.02 | **2.21** | 23.30 | 0 / 0 / 6 | 0.6 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.05 | 0.01 | 0.01 | 0.01 | **1.69** | 24.96 | 0 / 0 / 3 | 2.0 | 0.00 | 1.00 / 1.00 |
| partial_centre | irr4 | 0.33 | 0.04 | 0.04 | 0.04 | **5.95** | 39.31 | 0 / 0 / 7 | 0.9 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.07 | 0.05 | 0.05 | 0.05 | **4.07** | 40.86 | 0 / 0 / 5 | 2.5 | 0.00 | 1.00 / 1.00 |
| partial_edge | irr4 | 0.31 | 0.02 | 0.02 | 0.02 | **5.12** | 38.28 | 0 / 0 / 8 | 0.9 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.04 | 0.03 | 0.03 | 0.03 | **3.16** | 39.80 | 0 / 0 / 4 | 2.3 | 0.00 | 1.00 / 1.00 |
| barrage | irr4 | 0.22 | 0.03 | 0.03 | 0.03 | **5.74** | 37.66 | 0 / 0 / 8 | 1.3 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.04 | 0.04 | 0.04 | 0.04 | **3.78** | 38.94 | 0 / 0 / 6 | 3.4 | 0.00 | 1.00 / 1.00 |
| p160_d10 | irr4 | 0.06 | 0.06 | 0.06 | 0.06 | **6.44** | 30.31 | 0 / 0 / 8 | 0.6 | 0.00 | 0.10 / 0.10 |
|  | patchs | 0.09 | 0.09 | 0.09 | 0.09 | **4.15** | 31.47 | 0 / 0 / 5 | 2.0 | 0.00 | 0.10 / 0.10 |
| p160_d50 | irr4 | 0.30 | 0.04 | 0.04 | 0.04 | **6.25** | 37.50 | 0 / 0 / 8 | 0.6 | 0.00 | 0.50 / 0.50 |
|  | patchs | 0.12 | 0.12 | 0.12 | 0.12 | **4.92** | 39.41 | 0 / 0 / 5 | 2.0 | 0.00 | 0.50 / 0.50 |
| p160_d90 | irr4 | 0.34 | 0.03 | 0.03 | 0.03 | **6.37** | 39.96 | 0 / 0 / 8 | 0.6 | 0.00 | 0.90 / 0.90 |
|  | patchs | 0.07 | 0.07 | 0.07 | 0.07 | **4.63** | 41.87 | 0 / 0 / 5 | 2.0 | 0.00 | 0.90 / 0.90 |
| p2000_d10 | irr4 | 0.34 | 0.34 | 0.34 | 0.34 | **6.71** | 30.67 | 0 / 0 / 8 | 0.6 | 0.00 | 0.10 / 0.10 |
|  | patchs | 0.68 | 0.68 | 0.78 | 0.78 | **4.63** | 32.59 | 0 / 0 / 5 | 1.9 | 0.02 | 0.10 / 0.10 |
| p2000_d50 | irr4 | 0.06 | 0.06 | 0.06 | 0.06 | **6.27** | 37.47 | 0 / 0 / 8 | 0.6 | 0.00 | 0.49 / 0.55 |
|  | patchs | 0.20 | 0.20 | 0.20 | 0.20 | **4.78** | 39.33 | 0 / 0 / 5 | 2.0 | 0.00 | 0.49 / 0.55 |
| p2000_d90 | irr4 | 0.03 | 0.03 | 0.03 | 0.03 | **6.45** | 40.03 | 0 / 0 / 8 | 0.6 | 0.00 | 0.90 / 0.92 |
|  | patchs | 0.08 | 0.08 | 0.08 | 0.08 | **4.68** | 41.94 | 0 / 0 / 5 | 2.0 | 0.00 | 0.90 / 0.92 |
| p20000_d10 | irr4 | 0.60 | 0.60 | **24.07** | **24.07** | **6.31** | 31.18 | 0 / 6 / 8 | 0.1 | 0.07 | 0.11 / 0.11 |
|  | patchs | **1.88** | **1.81** | **26.08** | **26.08** | **5.11** | 34.09 | 12 / 12 / 12 | 0.5 | 0.10 | 0.11 / 0.11 |
| p20000_d50 | irr4 | 0.33 | 0.25 | 0.25 | 0.25 | **6.57** | 37.81 | 0 / 0 / 8 | 0.3 | 0.00 | 0.51 / 0.51 |
|  | patchs | 0.73 | 0.73 | 0.73 | 0.73 | **5.39** | 40.12 | 0 / 0 / 8 | 1.2 | 0.00 | 0.51 / 0.51 |
| p20000_d90 | irr4 | 0.35 | 0.04 | 0.04 | 0.04 | **6.47** | 40.04 | 0 / 0 / 8 | 0.6 | 0.00 | 0.90 / 0.89 |
|  | patchs | 0.10 | 0.10 | 0.10 | 0.10 | **4.63** | 41.97 | 0 / 0 / 5 | 2.0 | 0.00 | 0.90 / 0.89 |
| p200000_d10 | irr4 | **8.08** | **7.91** | **8.21** | **8.21** | **4.50** | 31.02 | 8 / 8 / 8 | 0.1 | 0.01 | 0.10 / 0.10 |
|  | patchs | **13.60** | **13.59** | **13.91** | **13.91** | **4.13** | 33.94 | 8 / 9 / 10 | 0.3 | 0.01 | 0.10 / 0.10 |
| p200000_d50 | irr4 | 0.50 | 0.50 | 0.50 | 0.50 | **5.83** | 37.80 | 0 / 0 / 8 | 0.3 | 0.00 | 0.50 / 0.50 |
|  | patchs | **1.35** | **1.35** | **1.36** | **1.36** | **4.45** | 40.21 | 4 / 4 / 8 | 1.1 | 0.01 | 0.50 / 0.50 |
| p200000_d90 | irr4 | 0.14 | 0.08 | 0.08 | 0.08 | **6.54** | 40.11 | 0 / 0 / 8 | 0.5 | 0.00 | 0.90 / 0.90 |
|  | patchs | 0.21 | 0.21 | 0.21 | 0.21 | **4.73** | 42.10 | 0 / 0 / 5 | 1.8 | 0.00 | 0.90 / 0.90 |
| locked2080_d10 | irr4 | **26.44** | **26.44** | **26.44** | **26.44** | **6.38** | 29.93 | 12 / 12 / 8 | 0.6 | 0.00 | 0.10 / 0.08 |
|  | patchs | **28.41** | **28.41** | **28.41** | **28.41** | **3.96** | 31.37 | 12 / 12 / 5 | 2.0 | 0.00 | 0.10 / 0.08 |
| locked2080_d50 | irr4 | **34.81** | **34.81** | **34.81** | **34.81** | **5.98** | 37.16 | 12 / 12 / 8 | 0.6 | 0.00 | 0.53 / 0.33 |
|  | patchs | **36.52** | **36.52** | **36.52** | **36.52** | **4.37** | 38.26 | 12 / 12 / 5 | 2.0 | 0.00 | 0.53 / 0.33 |
| gap640 | irr4 | 0.28 | 0.03 | 0.03 | 0.03 | **6.36** | 40.51 | 0 / 0 / 5 | 0.6 | 0.00 | 1.00 / 1.00 |
|  | patchs | 0.08 | 0.07 | 0.07 | 0.07 | **4.59** | 42.42 | 0 / 0 / 5 | 2.0 | 0.00 | 1.00 / 1.00 |

### Findings

1. **Spectrum and the long gap: every gap variant reaches the oracle.**
   - The spectrum settings are CW between bins, on a bin, and outside the band, partial band
     (centre and edge), and barrage. On all of them `gap_guard` is within **0.07 dB** of the
     oracle in its worst cell. `gap_edge` is within 0.36 dB; its worst cells are J40 with
     hardware errors, the start-up contamination traced in the smoke test, which `gap_guard`
     removes.
   - The oracle itself sits 0.6–3.4 dB below the no-jammer reference, worst for barrage on
     patchs. That is the limit of one wideband weight, not of the method.
   - The long gap (actual 640 samples, configured minimum 320) gives `gap_guard` 0.03 / 0.07 dB.
     Telling the detector only the minimum idle time is enough.
2. **Fast pulses and long duty cycles pass.** These are periods of 160 and 2000 samples at any
   duty, duty 0.9 at any period, and duty 0.5 except patchs p200000_d50 at J20. The closest
   passing cells are both on patchs:
   - p2000_d10 (0.68 dB) is mechanism 4a below. The pulse drifts 80 samples per step, so it
     spends about 20 steps inside the packet between visits to the gap. With those onset
     packets at the oracle the cell is at 0.11 dB.
   - p20000_d50 (0.73 dB) is mechanism 4b. With the no-jammer packets at the oracle it is at
     0.22 / 0.03 / 0.00 dB for J10 / 20 / 40.
3. **A frame-locked pulse (period = the 2080-sample step) is seen or missed per run, nothing in
   between.** It costs 1.4–36.5 dB, the same for all four variants.
   - Traced run by run: a run whose pulse ever lands in a gap is at the oracle (−0.04 to +0.02 dB).
     A run whose pulse never does takes the plain beam's loss: irr4 d10 SNR 20 lost 2.7 / 10.3 /
     29.9 dB at J10 / 20 / 40, patchs d50 10.6 / 20.3 / 40.3.
   - The grid draws one start phase per seed, so a cell has three: 396, 462 and 1951 samples.
     Only 1951 (the pulse crosses the step boundary into the gap's first block) reaches a gap.
     So 8 of 24 runs see the jammer and the median is the missed case.
   - With a uniform phase, the share of phases that reach the gap is about (pulse + 320) / 2080:
     25 % at d10 and 65 % at d50 (not measured).
   - Code reading (no phase in the grid exercises it): a pulse that covers only the gap's last
     blocks is also missed. The edge rule takes blocks up to the last quiet block, and the guard
     does not trigger because the tail (the packet) is loud.
   - The fallback cannot catch any of this: the gap is quiet, so C ≫ 3 dB. **This is the
     reactive-jammer limit** (a jammer that transmits only during packets), now measured on the
     timeline.
   - Max SINR sees the pulse because its covariance includes the packet. At SNR 20, J40, with
     hardware errors it gives 50.6–54 Mb/s, against 18–19 Mb/s for `gap_guard`.
4. **Pulses slower than ~1 ms fail by two mechanisms that pull λ in opposite directions.** The
   failing settings are p200000_d10 (both arrays, 2.2–13.6 dB), patchs p200000_d50 at J20
   (1.31–1.36 dB) and patchs p20000_d10 (1.3–1.9 dB). The trace (table below) puts one class of
   packets at the oracle at a time and reads what is left.
   - **(a) Onset after forgetting.** λ = 0.9 forgets 0.46 dB per step, so a J20 / J40 jammer has
     left R_in after ~43 / ~87 jammer-free steps. p200000_d10 is off for 86 steps. The first
     jammed packet after that has a clean gap and no null. These packets are **1 %** of the
     total but carry most of the loss.
   - **(b) Held null.** After the jammer stops, R_in keeps it for the same ~43 / ~87 steps.
     Packets with no jammer pay the null's cost, which the per-packet oracle does not. That cost
     is the array's: about 2 dB on patchs (its steady "oracle below no-jammer") and 0.6 dB on irr4.
   - A longer memory reduces (a) and lengthens (b); a shorter one does the opposite.
   - **The fail rule is harsh here.** The MER averages error powers, so 1 % unnulled packets
     cost 8–14 dB of MER while the mean rate drops 1 % (irr4 p200000_d10 SNR 20 J40:
     53.5 against 54 Mb/s). The held null shows in the rate only at low SNR. At SNR 5, patchs
     p20000_d10 gives 13.2 Mb/s against the oracle's 15.7, and p200000_d50 gives 13.4 against
     14.8.
5. **The fallback as built fails again, by W2's sparse cycle.** On p20000_d10 the fallback
   fires on 6–10 % of the packets and the `_fb` variants lose 2.9–26 dB. The failing cells are
   irr4 SNR 5 J20 / J40 and SNR 20 J40, and patchs SNR 5 J10–40 and SNR 20 J40. W5 confirms
   "not as built". On every continuous, fast or long-gap setting the fallback never fired.
6. **Max SINR at the rule fails 283 of 504 cells.** This is what the fallback delivers on a
   continuous link. On the continuous-jammer settings with hardware errors it is 0.2–1.2 dB
   behind at SNR 5 and 1.2–6.6 dB behind at SNR 20. Clean, at SNR 20 J10 / J20, it is up to
   4.9 dB behind (nothing for the out-of-band CW), because the rule's L, sized for hardware
   errors, buries a weak jammer.
7. **`gap_guard`'s loss to the oracle does not depend on SNR.** Its weights never see the
   signal, so SNR 5 and SNR 20 give the same gap to the oracle in all 252 cell pairs (largest
   difference 0.00 dB; for example p200000_d10 gives 2.22 / 7.85 dB on irr4 J20 / J40 at both
   SNRs). This makes a free check for the rewrite. The SNR does move the others:
   - `gap_edge`, up to 0.34 dB in 17 pairs, because its first jammed packet puts signal into R_in;
   - the `_fb` variants, up to 9.7 dB, through the contrast;
   - max SINR, through the signal in its covariance.

**Trace: gap to the oracle (dB, `gap_guard`, SNR 20, clean) with one class of packets at the
oracle's MER.** "Onset" means jammed packets whose last jammed gap is more than 10 steps back.
"Recent" means 1–10 steps back. "No-jammer" means packets with no jammed sample.

| Cell | J10 / J20 / J40 as run | Onset at the oracle | Recent at the oracle | No-jammer at the oracle |
|---|---|---|---|---|
| irr4 p200000_d10 | 0.44 / 2.22 / 7.85 | **0.17 / 0.26 / 0.47** | 0.44 / 2.22 / 7.85 | 0.30 / 2.07 / 7.75 |
| patchs p200000_d50 | 0.83 / 1.35 / 0.79 | 0.53 / 0.66 / 0.76 | 0.83 / 1.35 / 0.79 | 0.53 / 0.80 / **0.03** |
| patchs p20000_d10 | 1.74 / 1.46 / 1.34 | — | 1.04 / 1.27 / 1.34 | 1.29 / **0.30 / 0.00** |
| irr4 p20000_d10 | 0.57 / 0.47 / 0.45 | — | 0.36 / 0.43 / 0.44 | 0.31 / **0.07 / 0.00** |

Hardware errors move these by ≤ 0.1 dB. In the locked cells, seen and missed runs are as in
finding 3.

### Recommended fixes (as proposed; implemented and measured in "F1–F3" below)

Costs are per packet, for N × N arrays. These are proposals, not measurements; each one names
the rerun that would check it.

- **F1. Frame-locked or reactive pulses, also the onset after forgetting (3, 4a): check that the
  gap weights null what is in the packet.**
  - Compare the packet's output power under the gap weights with its output power under max
    SINR. Max SINR's covariance covers the whole buffer and is already kept when the fallback
    is on.
  - Both weights are distortionless toward the signal, so a much higher output from the gap
    weights means something in the packet that they do not null. In that case, use max SINR
    for this packet.
  - The margin has to clear max SINR's own signal self-cancellation with hardware errors, which
    can be several dB at SNR 20. So a jammer weaker than the margin stays missed; on the locked
    cells that is 1.4–2.1 dB at J10.
  - Expected: the locked cells go from a 1.4–36.5 dB loss to max SINR's 0–6.4 dB, and the
    onset packets take max SINR's MER instead of the unnulled one. This would also break W2's
    sparse cycle.
  - Cost: one N × N solve and two quadratic forms per packet.
  - To verify: rerun the locked, timing and steady shards (≈ 1.5 h on four cores) and check for
    false switches on the steady ones.
- **F2. The held null (4b): drop the null when the remembered jammer is absent.**
  - Test the buffer's head power along R_in's jammer subspace against the noise floor. If the
    jammer is absent, use the no-jammer weights.
  - Expected: the no-jammer column of the trace. On patchs p20000_d10, J40 goes from 1.34 to
    0.00 and J20 from 1.46 to 0.30.
  - Cost: one N × N eigendecomposition of R_in per packet, and one threshold.
  - To verify: the p20000 / p200000 shards, 24 of them (≈ 1 h).
  - Alternative: accept it and document it. It costs rate only at low SNR (patchs, SNR 5:
    13.2 against 15.7 Mb/s).
- **F3. Always put the head in R_in.** The configured minimum idle time guarantees the head
  holds no signal, so the power detector need not choose its blocks. This closes the gap-tail
  blind spot (from code reading) at no cost. To verify: one locked run with the pulse in the
  gap's last blocks.
- **Not recommended:** changing λ alone, which only moves the loss between 4a and 4b.
- **The fallback:** W2's options (a) and (b) still stand. If (b) is chosen, add p20000_d10 to its
  verification. F1 would also cover the sparse cycle.

<details><summary>Rate, both measures (plan §7.2): mean of the per-packet rate / rate at the median packet MER, Mb/s</summary>

**Port SNR 20, JNR 40, hardware errors (combined).**

| Setting | Array | gap_guard | gap_guard_fb | max SINR (rule) | plain | oracle |
|---|---|---|---|---|---|---|
| cw_between | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.1 / 51 | 0.0 / 0 | 54.0 / 54 |
| cw_on_bin | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 50.9 / 48 | 0.0 / 0 | 54.0 / 54 |
| cw_outside | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 7.8 / 6 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.3 / 54 | 2.4 / 0 | 54.0 / 54 |
| partial_centre | irr4 | 54.0 / 54 | 54.0 / 54 | 53.8 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 49.7 / 48 | 0.0 / 0 | 54.0 / 54 |
| partial_edge | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 50.3 / 48 | 0.0 / 0 | 54.0 / 54 |
| barrage | irr4 | 52.5 / 54 | 52.5 / 54 | 47.4 / 48 | 0.0 / 0 | 52.5 / 54 |
|  | patchs | 51.6 / 54 | 51.6 / 54 | 43.1 / 48 | 0.0 / 0 | 51.8 / 54 |
| p160_d10 | irr4 | 54.0 / 54 | 54.0 / 54 | 53.9 / 54 | 1.9 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 50.6 / 48 | 0.0 / 0 | 54.0 / 54 |
| p160_d50 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.2 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 50.9 / 48 | 0.0 / 0 | 54.0 / 54 |
| p160_d90 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.1 / 51 | 0.0 / 0 | 54.0 / 54 |
| p2000_d10 | irr4 | 54.0 / 54 | 54.0 / 54 | 53.8 / 54 | 6.7 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 50.7 / 48 | 5.0 / 0 | 54.0 / 54 |
| p2000_d50 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.2 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.0 / 51 | 0.0 / 0 | 54.0 / 54 |
| p2000_d90 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.0 / 51 | 0.0 / 0 | 54.0 / 54 |
| p20000_d10 | irr4 | 54.0 / 54 | 51.0 / 54 | 53.8 / 54 | 43.3 / 54 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 50.5 / 54 | 50.9 / 54 | 43.2 / 54 | 54.0 / 54 |
| p20000_d50 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 21.7 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.0 / 51 | 21.6 / 0 | 54.0 / 54 |
| p20000_d90 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 1.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.0 / 51 | 0.9 / 0 | 54.0 / 54 |
| p200000_d10 | irr4 | 53.5 / 54 | 53.5 / 54 | 53.9 / 54 | 48.2 / 54 | 54.0 / 54 |
|  | patchs | 53.4 / 54 | 53.4 / 54 | 51.6 / 54 | 48.1 / 54 | 54.0 / 54 |
| p200000_d50 | irr4 | 54.0 / 54 | 54.0 / 54 | 53.8 / 54 | 26.2 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.1 / 51 | 26.2 / 0 | 54.0 / 54 |
| p200000_d90 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 5.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.0 / 51 | 5.0 / 0 | 54.0 / 54 |
| locked2080_d10 | irr4 | 19.2 / 0 | 19.2 / 0 | 54.0 / 54 | 2.0 / 0 | 54.0 / 54 |
|  | patchs | 18.0 / 0 | 18.0 / 0 | 50.6 / 48 | 0.0 / 0 | 54.0 / 54 |
| locked2080_d50 | irr4 | 18.0 / 0 | 18.0 / 0 | 54.0 / 54 | 0.2 / 0 | 54.0 / 54 |
|  | patchs | 18.0 / 0 | 18.0 / 0 | 50.9 / 51 | 0.0 / 0 | 54.0 / 54 |
| gap640 | irr4 | 54.0 / 54 | 54.0 / 54 | 54.0 / 54 | 0.0 / 0 | 54.0 / 54 |
|  | patchs | 54.0 / 54 | 54.0 / 54 | 51.8 / 54 | 0.0 / 0 | 54.0 / 54 |

**Port SNR 5, JNR 20, hardware errors (combined).**

| Setting | Array | gap_guard | gap_guard_fb | max SINR (rule) | plain | oracle |
|---|---|---|---|---|---|---|
| cw_between | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| cw_on_bin | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| cw_outside | irr4 | 17.2 / 18 | 17.2 / 18 | 16.1 / 18 | 11.0 / 10 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 7.0 / 6 | 13.5 / 12 |
| partial_centre | irr4 | 17.2 / 18 | 17.2 / 18 | 15.9 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| partial_edge | irr4 | 17.2 / 18 | 17.2 / 18 | 15.9 / 18 | 0.9 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| barrage | irr4 | 17.2 / 18 | 17.2 / 18 | 15.7 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.2 / 12 | 13.2 / 12 | 12.5 / 12 | 0.0 / 0 | 13.2 / 12 |
| p160_d10 | irr4 | 17.2 / 18 | 17.2 / 18 | 15.7 / 18 | 3.0 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.5 / 0 | 13.5 / 12 |
| p160_d50 | irr4 | 17.2 / 18 | 17.2 / 18 | 15.9 / 18 | 1.0 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| p160_d90 | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| p2000_d10 | irr4 | 17.2 / 18 | 17.1 / 18 | 15.7 / 18 | 4.4 / 0 | 17.3 / 18 |
|  | patchs | 13.0 / 12 | 12.9 / 12 | 13.1 / 12 | 1.9 / 0 | 13.5 / 12 |
| p2000_d50 | irr4 | 17.2 / 18 | 17.2 / 18 | 15.9 / 18 | 0.9 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| p2000_d90 | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| p20000_d10 | irr4 | 17.2 / 18 | 16.6 / 18 | 16.1 / 18 | 14.7 / 18 | 17.8 / 18 |
|  | patchs | 13.2 / 12 | 14.1 / 18 | 13.2 / 12 | 13.1 / 18 | 15.7 / 18 |
| p20000_d50 | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 7.7 / 0 | 17.5 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 6.6 / 0 | 14.6 / 12 |
| p20000_d90 | irr4 | 17.2 / 18 | 17.2 / 18 | 16.0 / 18 | 1.0 / 0 | 17.3 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.3 / 0 | 13.5 / 12 |
| p200000_d10 | irr4 | 17.5 / 18 | 17.5 / 18 | 17.0 / 18 | 16.1 / 18 | 17.9 / 18 |
|  | patchs | 14.5 / 12 | 14.5 / 12 | 14.0 / 12 | 14.5 / 18 | 15.9 / 18 |
| p200000_d50 | irr4 | 17.3 / 18 | 17.3 / 18 | 16.1 / 18 | 9.0 / 0 | 17.6 / 18 |
|  | patchs | 13.4 / 12 | 13.4 / 12 | 13.2 / 12 | 7.9 / 0 | 14.8 / 12 |
| p200000_d90 | irr4 | 17.2 / 18 | 17.2 / 18 | 15.9 / 18 | 2.1 / 0 | 17.3 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 1.5 / 0 | 13.8 / 12 |
| locked2080_d10 | irr4 | 8.3 / 8 | 8.3 / 8 | 15.9 / 18 | 3.8 / 0 | 17.2 / 18 |
|  | patchs | 5.2 / 0 | 5.2 / 0 | 13.1 / 12 | 0.8 / 0 | 13.5 / 12 |
| locked2080_d50 | irr4 | 6.3 / 0 | 6.3 / 0 | 15.9 / 18 | 1.0 / 0 | 17.2 / 18 |
|  | patchs | 4.8 / 0 | 4.8 / 0 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |
| gap640 | irr4 | 17.2 / 18 | 17.2 / 18 | 16.7 / 18 | 0.5 / 0 | 17.2 / 18 |
|  | patchs | 13.5 / 12 | 13.5 / 12 | 13.1 / 12 | 0.0 / 0 | 13.5 / 12 |

The two measures part where a few packets are lost. Under an intermittent jammer the plain
beam keeps the median packet clean (54 Mb/s at the median MER) while its mean rate drops
(43 Mb/s on p20000_d10). Under a locked jammer `gap_guard`'s mean is 18–19 Mb/s because one
run in three is at 54 Mb/s and two are at 0.

</details>

<details><summary>Full table: median gap to the oracle, dB, J10 / J20 / J40 per array × setting × SNR × hardware (fail > 1 dB in bold)</summary>

| Array | Setting | SNR | hw | gap_edge | gap_guard | gap_edge_fb | gap_guard_fb | max SINR (rule) | plain | oracle MER | fb share guard_fb |
|---|---|---|---|---|---|---|---|---|---|---|---|
| irr4 | cw_between | 5 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.04 / 0.01 / 0.00 | 10.85 / 20.55 / 40.51 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_between | 5 | combined | 0.03 / 0.03 / 0.03 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **1.19** / **1.14** / **1.14** | 10.73 / 20.42 / 40.38 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_between | 20 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | **4.85** / **1.99** / 0.09 | 10.85 / 20.55 / 40.51 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_between | 20 | combined | 0.03 / 0.02 / 0.35 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **6.45** / **3.66** / **2.26** | 10.73 / 20.42 / 40.38 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_on_bin | 5 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.04 / 0.01 / 0.01 | 10.90 / 20.60 / 40.57 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_on_bin | 5 | combined | 0.03 / 0.03 / 0.03 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **1.17** / **1.14** / **1.14** | 10.78 / 20.48 / 40.44 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_on_bin | 20 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | **4.88** / **2.01** / 0.17 | 10.90 / 20.60 / 40.57 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_on_bin | 20 | combined | 0.03 / 0.02 / 0.36 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **6.57** / **3.77** / **2.26** | 10.78 / 20.48 / 40.44 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_outside | 5 | clean | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.02 / -0.00 / 0.00 | 0.31 / 4.80 / 23.30 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_outside | 5 | combined | 0.01 / 0.02 / 0.02 | 0.01 / 0.02 / 0.02 | 0.01 / 0.02 / 0.02 | 0.01 / 0.02 / 0.02 | **1.11** / **1.14** / **1.14** | 0.31 / 4.71 / 23.18 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_outside | 20 | clean | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.01 / -0.00 / 0.00 | -0.18 / -0.03 / -0.00 | 0.31 / 4.80 / 23.30 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | cw_outside | 20 | combined | 0.01 / 0.02 / 0.34 | 0.01 / 0.02 / 0.02 | 0.01 / 0.02 / 0.02 | 0.01 / 0.02 / 0.02 | **2.00** / **2.18** / **2.21** | 0.31 / 4.71 / 23.18 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_centre | 5 | clean | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | 0.03 / 0.01 / 0.04 | 9.97 / 19.59 / 39.31 | 14.4 / 14.4 / 14.0 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_centre | 5 | combined | 0.03 / 0.03 / 0.05 | 0.03 / 0.02 / 0.04 | 0.03 / 0.02 / 0.04 | 0.03 / 0.02 / 0.04 | **1.16** / **1.13** / 0.98 | 9.85 / 19.47 / 39.19 | 14.3 / 14.3 / 13.9 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_centre | 20 | clean | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | 0.01 / 0.00 / 0.02 | **4.32** / **1.80** / 0.29 | 9.97 / 19.59 / 39.31 | 29.4 / 29.4 / 29.0 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_centre | 20 | combined | 0.03 / 0.02 / 0.33 | 0.03 / 0.02 / 0.04 | 0.03 / 0.02 / 0.04 | 0.03 / 0.02 / 0.04 | **5.95** / **3.45** / **2.08** | 9.85 / 19.47 / 39.19 | 29.3 / 29.3 / 28.9 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_edge | 5 | clean | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | 0.01 / 0.00 / 0.01 | 9.00 / 18.53 / 38.28 | 14.4 / 14.4 / 14.0 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_edge | 5 | combined | 0.02 / 0.02 / 0.02 | 0.02 / 0.02 / 0.01 | 0.02 / 0.02 / 0.02 | 0.02 / 0.02 / 0.02 | **1.15** / **1.13** / **1.00** | 8.89 / 18.41 / 38.16 | 14.3 / 14.3 / 14.0 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_edge | 20 | clean | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | 0.00 / 0.00 / -0.00 | **3.45** / **1.20** / 0.16 | 9.00 / 18.53 / 38.28 | 29.4 / 29.4 / 29.0 | 0.00 / 0.00 / 0.00 |
| irr4 | partial_edge | 20 | combined | 0.02 / 0.02 / 0.31 | 0.02 / 0.02 / 0.01 | 0.02 / 0.02 / 0.02 | 0.02 / 0.02 / 0.02 | **5.12** / **3.21** / **2.08** | 8.89 / 18.41 / 38.16 | 29.3 / 29.3 / 29.0 | 0.00 / 0.00 / 0.00 |
| irr4 | barrage | 5 | clean | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.02 / 0.01 / 0.05 | 9.63 / 19.18 / 37.57 | 14.4 / 14.3 / 13.6 | 0.00 / 0.00 / 0.00 |
| irr4 | barrage | 5 | combined | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.03 | **1.15** / **1.12** / 0.83 | 9.51 / 19.06 / 37.66 | 14.3 / 14.3 / 13.6 | 0.00 / 0.00 / 0.00 |
| irr4 | barrage | 20 | clean | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | **3.99** / **1.53** / **2.02** | 9.63 / 19.18 / 37.57 | 29.4 / 29.3 / 28.6 | 0.00 / 0.00 / 0.00 |
| irr4 | barrage | 20 | combined | 0.03 / 0.02 / 0.22 | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.03 | **5.74** / **3.44** / **3.25** | 9.51 / 19.06 / 37.66 | 29.3 / 29.3 / 28.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d10 | 5 | clean | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | 0.11 / 0.04 / 0.01 | 2.94 / 10.65 / 30.31 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d10 | 5 | combined | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | **1.25** / **1.16** / **1.14** | 2.87 / 10.57 / 30.23 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d10 | 20 | clean | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | 0.05 / 0.01 / 0.00 | **2.42** / **4.70** / 0.52 | 2.94 / 10.65 / 30.31 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d10 | 20 | combined | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | **3.80** / **6.44** / **2.51** | 2.87 / 10.57 / 30.23 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d50 | 5 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.06 / 0.01 / 0.00 | 8.15 / 17.57 / 37.50 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d50 | 5 | combined | 0.04 / 0.02 / 0.03 | 0.04 / 0.02 / 0.02 | 0.04 / 0.02 / 0.02 | 0.04 / 0.02 / 0.02 | **1.22** / **1.15** / **1.14** | 8.04 / 17.44 / 37.37 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d50 | 20 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | **4.70** / **2.90** / 0.14 | 8.15 / 17.57 / 37.50 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d50 | 20 | combined | 0.04 / 0.02 / 0.30 | 0.04 / 0.02 / 0.02 | 0.04 / 0.02 / 0.02 | 0.04 / 0.02 / 0.02 | **6.25** / **4.82** / **2.30** | 8.04 / 17.44 / 37.37 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d90 | 5 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.04 / 0.01 / 0.00 | 10.34 / 20.00 / 39.96 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d90 | 5 | combined | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **1.19** / **1.14** / **1.14** | 10.17 / 19.81 / 39.77 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d90 | 20 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | **4.74** / **2.00** / 0.08 | 10.34 / 20.00 / 39.96 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p160_d90 | 20 | combined | 0.03 / 0.02 / 0.34 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **6.37** / **3.77** / **2.26** | 10.17 / 19.81 / 39.77 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d10 | 5 | clean | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | 0.16 / 0.05 / 0.01 | 3.13 / 10.99 / 30.67 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d10 | 5 | combined | 0.34 / 0.07 / 0.02 | 0.34 / 0.07 / 0.02 | 0.34 / 0.07 / 0.02 | 0.34 / 0.07 / 0.02 | **1.34** / **1.21** / **1.17** | 3.14 / 10.99 / 30.67 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d10 | 20 | clean | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | 0.30 / 0.06 / 0.00 | **2.57** / **4.97** / 0.42 | 3.13 / 10.99 / 30.67 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d10 | 20 | combined | 0.34 / 0.07 / 0.04 | 0.34 / 0.07 / 0.02 | 0.34 / 0.07 / 0.02 | 0.34 / 0.07 / 0.02 | **3.88** / **6.71** / **2.62** | 3.14 / 10.99 / 30.67 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d50 | 5 | clean | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 8.12 / 17.53 / 37.47 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d50 | 5 | combined | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | **1.22** / **1.15** / **1.14** | 8.03 / 17.43 / 37.36 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d50 | 20 | clean | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | **4.73** / **3.01** / 0.14 | 8.12 / 17.53 / 37.47 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d50 | 20 | combined | 0.06 / 0.03 / 0.04 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | 0.06 / 0.03 / 0.02 | **6.27** / **4.75** / **2.29** | 8.03 / 17.43 / 37.36 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d90 | 5 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.04 / 0.01 / 0.00 | 10.41 / 20.07 / 40.03 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d90 | 5 | combined | 0.03 / 0.03 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **1.19** / **1.14** / **1.14** | 10.31 / 19.96 / 39.92 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d90 | 20 | clean | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | 0.02 / 0.00 / 0.00 | **4.88** / **2.12** / 0.11 | 10.41 / 20.07 / 40.03 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p2000_d90 | 20 | combined | 0.03 / 0.02 / 0.03 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **6.45** / **3.79** / **2.26** | 10.31 / 19.96 / 39.92 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d10 | 5 | clean | 0.57 / 0.47 / 0.45 | 0.57 / 0.47 / 0.45 | 0.57 / **7.82** / **23.66** | 0.57 / **7.82** / **23.66** | 0.47 / 0.45 / 0.45 | 3.57 / 11.44 / 31.12 | 14.8 / 14.8 / 14.8 | 0.02 / 0.06 / 0.07 |
| irr4 | p20000_d10 | 5 | combined | 0.60 / 0.48 / 0.46 | 0.60 / 0.48 / 0.45 | 0.60 / **7.91** / **23.42** | 0.60 / **7.91** / **23.42** | **1.62** / **1.56** / **1.55** | 3.61 / 11.49 / 31.18 | 14.7 / 14.7 / 14.7 | 0.01 / 0.06 / 0.07 |
| irr4 | p20000_d10 | 20 | clean | 0.57 / 0.47 / 0.45 | 0.57 / 0.47 / 0.45 | 0.57 / 0.47 / **23.83** | 0.57 / 0.47 / **23.83** | **2.83** / **4.51** / 0.66 | 3.57 / 11.44 / 31.12 | 29.8 / 29.8 / 29.8 | 0.00 / 0.00 / 0.06 |
| irr4 | p20000_d10 | 20 | combined | 0.60 / 0.48 / 0.59 | 0.60 / 0.48 / 0.45 | 0.60 / 0.48 / **24.07** | 0.60 / 0.48 / **24.07** | **4.56** / **6.31** / **2.88** | 3.61 / 11.49 / 31.18 | 29.7 / 29.7 / 29.7 | 0.00 / 0.00 / 0.06 |
| irr4 | p20000_d50 | 5 | clean | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | 0.26 / 0.22 / 0.22 | 8.44 / 17.88 / 37.81 | 14.6 / 14.6 / 14.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d50 | 5 | combined | 0.25 / 0.23 / 0.23 | 0.25 / 0.23 / 0.23 | 0.25 / 0.23 / 0.23 | 0.25 / 0.23 / 0.23 | **1.45** / **1.40** / **1.40** | 8.33 / 17.75 / 37.68 | 14.5 / 14.5 / 14.5 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d50 | 20 | clean | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | 0.24 / 0.22 / 0.22 | **4.84** / **2.95** / 0.29 | 8.44 / 17.88 / 37.81 | 29.6 / 29.6 / 29.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d50 | 20 | combined | 0.25 / 0.23 / 0.33 | 0.25 / 0.23 / 0.23 | 0.25 / 0.23 / 0.25 | 0.25 / 0.23 / 0.23 | **6.57** / **4.97** / **2.64** | 8.33 / 17.75 / 37.68 | 29.5 / 29.5 / 29.5 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d90 | 5 | clean | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | 10.42 / 20.08 / 40.04 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d90 | 5 | combined | 0.04 / 0.03 / 0.03 | 0.04 / 0.03 / 0.02 | 0.04 / 0.03 / 0.02 | 0.04 / 0.02 / 0.02 | **1.20** / **1.16** / **1.15** | 10.30 / 19.95 / 39.91 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d90 | 20 | clean | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | 0.02 / 0.01 / 0.01 | **4.90** / **2.18** / 0.10 | 10.42 / 20.08 / 40.04 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p20000_d90 | 20 | combined | 0.04 / 0.03 / 0.35 | 0.04 / 0.03 / 0.02 | 0.04 / 0.03 / 0.02 | 0.04 / 0.03 / 0.02 | **6.47** / **3.85** / **2.28** | 10.30 / 19.95 / 39.91 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d10 | 5 | clean | 0.44 / **2.22** / **7.84** | 0.44 / **2.22** / **7.85** | 0.44 / **2.22** / **8.18** | 0.44 / **2.22** / **8.18** | 0.22 / 0.26 / 0.46 | 3.54 / 11.34 / 31.02 | 14.9 / 14.9 / 14.9 | 0.00 / 0.01 / 0.01 |
| irr4 | p200000_d10 | 5 | combined | 0.43 / **2.24** / **7.91** | 0.43 / **2.24** / **7.91** | 0.43 / **2.25** / **8.21** | 0.43 / **2.25** / **8.21** | **1.49** / **1.49** / **1.59** | 3.48 / 11.25 / 30.92 | 14.8 / 14.8 / 14.8 | 0.00 / 0.01 / 0.01 |
| irr4 | p200000_d10 | 20 | clean | 0.44 / **2.22** / **7.85** | 0.44 / **2.22** / **7.85** | 0.44 / **2.22** / **8.19** | 0.44 / **2.22** / **8.19** | **2.01** / **2.39** / 0.47 | 3.54 / 11.34 / 31.02 | 29.9 / 29.9 / 29.9 | 0.00 / 0.00 / 0.01 |
| irr4 | p200000_d10 | 20 | combined | 0.43 / **2.24** / **8.08** | 0.43 / **2.24** / **7.91** | 0.43 / **2.24** / **8.14** | 0.43 / **2.24** / **8.08** | **3.88** / **4.50** / **2.79** | 3.48 / 11.25 / 30.92 | 29.8 / 29.8 / 29.8 | 0.00 / 0.00 / 0.01 |
| irr4 | p200000_d50 | 5 | clean | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | 0.24 / 0.25 / 0.27 | 8.44 / 17.87 / 37.80 | 14.6 / 14.6 / 14.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d50 | 5 | combined | 0.35 / 0.47 / 0.28 | 0.35 / 0.47 / 0.28 | 0.35 / 0.47 / 0.28 | 0.35 / 0.47 / 0.28 | **1.44** / **1.43** / **1.43** | 8.32 / 17.74 / 37.67 | 14.6 / 14.6 / 14.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d50 | 20 | clean | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | 0.37 / 0.50 / 0.27 | **3.97** / **2.89** / 0.44 | 8.44 / 17.87 / 37.80 | 29.6 / 29.6 / 29.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d50 | 20 | combined | 0.35 / 0.47 / 0.34 | 0.35 / 0.47 / 0.28 | 0.35 / 0.47 / 0.28 | 0.35 / 0.47 / 0.28 | **5.83** / **4.90** / **2.74** | 8.32 / 17.74 / 37.67 | 29.6 / 29.6 / 29.6 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d90 | 5 | clean | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | 0.09 / 0.06 / 0.05 | 10.48 / 20.15 / 40.11 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d90 | 5 | combined | 0.08 / 0.07 / 0.06 | 0.08 / 0.06 / 0.06 | 0.08 / 0.06 / 0.06 | 0.08 / 0.06 / 0.06 | **1.26** / **1.22** / **1.22** | 10.36 / 20.02 / 39.98 | 14.4 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d90 | 20 | clean | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | 0.06 / 0.05 / 0.05 | **4.86** / **2.17** / 0.14 | 10.48 / 20.15 / 40.11 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | p200000_d90 | 20 | combined | 0.08 / 0.06 / 0.14 | 0.08 / 0.06 / 0.06 | 0.08 / 0.06 / 0.07 | 0.08 / 0.06 / 0.06 | **6.54** / **4.02** / **2.35** | 10.36 / 20.02 / 39.98 | 29.4 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d10 | 5 | clean | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | 0.05 / 0.02 / 0.00 | 2.61 / 10.20 / 29.84 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d10 | 5 | combined | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **1.21** / **1.16** / **1.14** | 2.68 / 10.30 / 29.93 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d10 | 20 | clean | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | **1.43** / **7.24** / **26.36** | **2.09** / **4.33** / 0.30 | 2.61 / 10.20 / 29.84 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d10 | 20 | combined | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **1.46** / **7.30** / **26.44** | **3.97** / **6.38** / **2.46** | 2.68 / 10.30 / 29.93 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d50 | 5 | clean | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | 0.07 / 0.01 / 0.00 | 7.87 / 17.24 / 37.16 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d50 | 5 | combined | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **1.23** / **1.15** / **1.14** | 7.85 / 17.24 / 37.16 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d50 | 20 | clean | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | **6.04** / **14.90** / **34.76** | **4.53** / **2.85** / 0.15 | 7.87 / 17.24 / 37.16 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | locked2080_d50 | 20 | combined | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **6.06** / **14.96** / **34.81** | **5.98** / **4.76** / **2.28** | 7.85 / 17.24 / 37.16 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| irr4 | gap640 | 5 | clean | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.03 / 0.01 / 0.00 | 10.85 / 20.55 / 40.51 | 14.4 / 14.4 / 14.4 | 0.00 / 0.00 / 0.00 |
| irr4 | gap640 | 5 | combined | 0.03 / 0.03 / 0.03 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.97 / 0.92 / 0.92 | 10.73 / 20.42 / 40.38 | 14.3 / 14.3 / 14.3 | 0.00 / 0.00 / 0.00 |
| irr4 | gap640 | 20 | clean | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | 0.01 / 0.00 / 0.00 | **4.84** / **1.97** / 0.07 | 10.85 / 20.55 / 40.51 | 29.4 / 29.4 / 29.4 | 0.00 / 0.00 / 0.00 |
| irr4 | gap640 | 20 | combined | 0.03 / 0.02 / 0.28 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | 0.03 / 0.02 / 0.02 | **6.36** / **3.51** / **1.85** | 10.73 / 20.42 / 40.38 | 29.3 / 29.3 / 29.3 | 0.00 / 0.00 / 0.00 |
| patchs | cw_between | 5 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.03 / 0.01 / 0.00 | 12.61 / 22.44 / 42.42 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_between | 5 | combined | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.41 / 0.39 / 0.39 | 12.40 / 22.22 / 42.20 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | cw_between | 20 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | **4.59** / **1.44** / 0.04 | 12.61 / 22.44 / 42.42 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_between | 20 | combined | 0.07 / 0.01 / 0.06 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | **3.72** / **2.57** / **1.72** | 12.40 / 22.22 / 42.20 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | cw_on_bin | 5 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 12.67 / 22.51 / 42.49 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_on_bin | 5 | combined | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.43 / 0.40 / 0.39 | 12.46 / 22.28 / 42.26 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | cw_on_bin | 20 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | **4.72** / **1.60** / 0.08 | 12.67 / 22.51 / 42.49 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_on_bin | 20 | combined | 0.07 / 0.01 / 0.06 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | **3.85** / **2.69** / **1.77** | 12.46 / 22.28 / 42.26 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | cw_outside | 5 | clean | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.04 / -0.00 / 0.00 | -0.01 / 5.80 / 24.96 | 12.0 / 12.0 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_outside | 5 | combined | -0.06 / 0.00 / 0.01 | -0.06 / 0.00 / 0.01 | -0.06 / -0.00 / 0.01 | -0.06 / -0.00 / 0.01 | 0.35 / 0.38 / 0.39 | -0.06 / 5.61 / 24.74 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | cw_outside | 20 | clean | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.06 / -0.01 / 0.00 | -0.64 / -0.10 / -0.00 | -0.01 / 5.80 / 24.96 | 27.0 / 27.0 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | cw_outside | 20 | combined | -0.06 / 0.00 / 0.05 | -0.06 / 0.00 / 0.01 | -0.06 / 0.00 / 0.01 | -0.06 / 0.00 / 0.01 | **1.22** / **1.60** / **1.69** | -0.06 / 5.61 / 24.74 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | partial_centre | 5 | clean | 0.04 / 0.00 / 0.05 | 0.04 / 0.00 / 0.04 | 0.04 / 0.00 / 0.04 | 0.04 / 0.00 / 0.04 | 0.02 / 0.01 / 0.03 | 11.84 / 21.63 / 40.86 | 12.0 / 11.9 / 11.4 | 0.00 / 0.00 / 0.00 |
| patchs | partial_centre | 5 | combined | 0.05 / 0.01 / 0.05 | 0.05 / 0.01 / 0.05 | 0.05 / 0.01 / 0.05 | 0.05 / 0.01 / 0.05 | 0.40 / 0.39 / 0.33 | 11.58 / 21.35 / 40.54 | 11.8 / 11.7 / 11.2 | 0.00 / 0.00 / 0.00 |
| patchs | partial_centre | 20 | clean | 0.04 / 0.00 / 0.05 | 0.04 / 0.00 / 0.04 | 0.04 / 0.00 / 0.04 | 0.04 / 0.00 / 0.04 | **4.07** / **1.21** / 0.26 | 11.84 / 21.63 / 40.86 | 27.0 / 26.9 / 26.4 | 0.00 / 0.00 / 0.00 |
| patchs | partial_centre | 20 | combined | 0.05 / 0.01 / 0.07 | 0.05 / 0.01 / 0.05 | 0.05 / 0.01 / 0.05 | 0.05 / 0.01 / 0.05 | **3.44** / **2.50** / **1.67** | 11.58 / 21.35 / 40.54 | 26.8 / 26.7 / 26.2 | 0.00 / 0.00 / 0.00 |
| patchs | partial_edge | 5 | clean | 0.01 / 0.00 / -0.01 | 0.01 / 0.00 / -0.01 | 0.01 / 0.00 / -0.01 | 0.01 / 0.00 / -0.01 | 0.00 / 0.00 / -0.02 | 10.54 / 20.26 / 39.80 | 12.0 / 11.9 / 11.6 | 0.00 / 0.00 / 0.00 |
| patchs | partial_edge | 5 | combined | 0.03 / 0.01 / -0.00 | 0.03 / 0.01 / -0.00 | 0.03 / 0.01 / -0.00 | 0.03 / 0.01 / -0.00 | 0.39 / 0.39 / 0.32 | 10.35 / 20.06 / 39.49 | 11.8 / 11.7 / 11.4 | 0.00 / 0.00 / 0.00 |
| patchs | partial_edge | 20 | clean | 0.01 / 0.00 / -0.02 | 0.01 / 0.00 / -0.01 | 0.01 / 0.00 / -0.01 | 0.01 / 0.00 / -0.01 | **3.16** / 0.87 / 0.11 | 10.54 / 20.26 / 39.80 | 27.0 / 26.9 / 26.6 | 0.00 / 0.00 / 0.00 |
| patchs | partial_edge | 20 | combined | 0.03 / 0.01 / 0.04 | 0.03 / 0.01 / -0.00 | 0.03 / 0.01 / -0.00 | 0.03 / 0.01 / -0.00 | **2.98** / **2.36** / **1.53** | 10.35 / 20.06 / 39.49 | 26.8 / 26.7 / 26.4 | 0.00 / 0.00 / 0.00 |
| patchs | barrage | 5 | clean | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | 0.01 / 0.00 / -0.01 | 11.48 / 21.18 / 38.94 | 12.0 / 11.8 / 10.6 | 0.00 / 0.00 / 0.00 |
| patchs | barrage | 5 | combined | 0.04 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | 0.40 / 0.37 / 0.23 | 11.22 / 20.86 / 38.67 | 11.8 / 11.7 / 10.3 | 0.00 / 0.00 / 0.00 |
| patchs | barrage | 20 | clean | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | 0.03 / 0.00 / 0.01 | **3.78** / **1.08** / **2.68** | 11.48 / 21.18 / 38.94 | 27.0 / 26.8 / 25.6 | 0.00 / 0.00 / 0.00 |
| patchs | barrage | 20 | combined | 0.04 / 0.01 / 0.04 | 0.04 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | 0.04 / 0.01 / 0.01 | **3.36** / **2.47** / **2.74** | 11.22 / 20.86 / 38.67 | 26.8 / 26.7 / 25.3 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d10 | 5 | clean | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | 0.04 / 0.01 / 0.00 | 3.10 / 11.66 / 31.47 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d10 | 5 | combined | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | 0.36 / 0.41 / 0.39 | 2.93 / 11.55 / 31.37 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d10 | 20 | clean | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | 0.09 / 0.02 / 0.00 | **2.18** / **4.13** / 0.18 | 3.10 / 11.66 / 31.47 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d10 | 20 | combined | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | 0.09 / 0.03 / 0.01 | **3.07** / **4.15** / **1.86** | 2.93 / 11.55 / 31.37 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d50 | 5 | clean | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 9.78 / 19.45 / 39.41 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d50 | 5 | combined | 0.12 / 0.02 / 0.01 | 0.12 / 0.02 / 0.01 | 0.12 / 0.02 / 0.01 | 0.12 / 0.02 / 0.01 | 0.45 / 0.40 / 0.39 | 9.58 / 19.23 / 39.19 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d50 | 20 | clean | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | 0.10 / 0.01 / 0.00 | **4.92** / **2.49** / 0.09 | 9.78 / 19.45 / 39.41 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d50 | 20 | combined | 0.12 / 0.02 / 0.06 | 0.12 / 0.02 / 0.01 | 0.12 / 0.02 / 0.01 | 0.12 / 0.02 / 0.01 | **3.92** / **2.96** / **1.78** | 9.58 / 19.23 / 39.19 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d90 | 5 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.03 / 0.01 / 0.00 | 12.08 / 21.89 / 41.87 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d90 | 5 | combined | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.42 / 0.39 / 0.39 | 11.87 / 21.67 / 41.64 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d90 | 20 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | **4.63** / **1.55** / 0.05 | 12.08 / 21.89 / 41.87 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p160_d90 | 20 | combined | 0.07 / 0.01 / 0.06 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | 0.07 / 0.01 / 0.01 | **3.74** / **2.62** / **1.72** | 11.87 / 21.67 / 41.64 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d10 | 5 | clean | 0.68 / 0.49 / 0.01 | 0.68 / 0.48 / 0.01 | 0.78 / 0.52 / 0.01 | 0.78 / 0.52 / 0.01 | 0.00 / 0.01 / 0.00 | 3.98 / 12.75 / 32.59 | 12.0 / 12.0 / 12.0 | 0.01 / 0.02 / 0.00 |
| patchs | p2000_d10 | 5 | combined | 0.67 / 0.52 / 0.02 | 0.67 / 0.49 / 0.02 | 0.77 / 0.54 / 0.02 | 0.77 / 0.54 / 0.02 | 0.40 / 0.41 / 0.41 | 3.62 / 12.33 / 32.16 | 11.8 / 11.8 / 11.8 | 0.01 / 0.02 / 0.00 |
| patchs | p2000_d10 | 20 | clean | 0.68 / 0.48 / 0.01 | 0.68 / 0.48 / 0.01 | 0.68 / 0.48 / 0.01 | 0.68 / 0.48 / 0.01 | **2.94** / **4.63** / 0.20 | 3.98 / 12.75 / 32.59 | 27.0 / 27.0 / 27.0 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d10 | 20 | combined | 0.67 / 0.49 / 0.02 | 0.67 / 0.49 / 0.02 | 0.67 / 0.49 / 0.02 | 0.67 / 0.49 / 0.02 | **2.73** / **3.71** / **1.88** | 3.62 / 12.33 / 32.16 | 26.8 / 26.8 / 26.8 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d50 | 5 | clean | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | 0.05 / 0.01 / 0.00 | 9.70 / 19.36 / 39.33 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d50 | 5 | combined | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | 0.45 / 0.39 / 0.39 | 9.42 / 19.06 / 39.02 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d50 | 20 | clean | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | 0.18 / 0.03 / 0.00 | **4.78** / **2.28** / 0.04 | 9.70 / 19.36 / 39.33 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d50 | 20 | combined | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | 0.20 / 0.04 / 0.01 | **3.75** / **2.81** / **1.76** | 9.42 / 19.06 / 39.02 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d90 | 5 | clean | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 0.04 / 0.01 / 0.00 | 12.16 / 21.97 / 41.94 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d90 | 5 | combined | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.43 / 0.39 / 0.39 | 11.94 / 21.74 / 41.71 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d90 | 20 | clean | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 | **4.68** / **1.60** / 0.05 | 12.16 / 21.97 / 41.94 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p2000_d90 | 20 | combined | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | **3.77** / **2.64** / **1.73** | 11.94 / 21.74 / 41.71 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d10 | 5 | clean | **1.75** / **1.46** / **1.34** | **1.74** / **1.46** / **1.34** | **3.16** / **11.12** / **25.79** | **2.92** / **11.12** / **25.79** | **1.10** / **1.30** / **1.34** | 5.42 / 14.24 / 34.09 | 13.3 / 13.3 / 13.3 | 0.05 / 0.10 / 0.07 |
| patchs | p20000_d10 | 5 | combined | **1.88** / **1.51** / **1.36** | **1.81** / **1.50** / **1.36** | **3.24** / **10.75** / **26.08** | **2.97** / **10.75** / **26.08** | **1.68** / **1.80** / **1.80** | 5.16 / 13.89 / 33.73 | 13.3 / 13.2 / 13.2 | 0.05 / 0.10 / 0.07 |
| patchs | p20000_d10 | 20 | clean | **1.74** / **1.46** / **1.34** | **1.74** / **1.46** / **1.34** | **1.74** / **1.46** / **25.79** | **1.74** / **1.46** / **25.79** | **4.07** / **5.11** / **1.48** | 5.42 / 14.24 / 34.09 | 28.3 / 28.3 / 28.3 | 0.00 / 0.00 / 0.07 |
| patchs | p20000_d10 | 20 | combined | **1.81** / **1.50** / **1.36** | **1.81** / **1.50** / **1.36** | **1.81** / **1.50** / **26.08** | **1.81** / **1.50** / **26.08** | **4.10** / **4.99** / **3.31** | 5.16 / 13.89 / 33.73 | 28.3 / 28.2 / 28.2 | 0.00 / 0.00 / 0.07 |
| patchs | p20000_d50 | 5 | clean | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | 0.64 / 0.62 / 0.62 | 10.46 / 20.16 / 40.12 | 12.6 / 12.6 / 12.6 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d50 | 5 | combined | 0.73 / 0.64 / 0.64 | 0.73 / 0.64 / 0.63 | 0.73 / 0.64 / 0.63 | 0.73 / 0.64 / 0.63 | **1.13** / **1.09** / **1.06** | 10.24 / 19.93 / 39.89 | 12.5 / 12.5 / 12.5 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d50 | 20 | clean | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | 0.71 / 0.63 / 0.62 | **5.39** / **2.90** / 0.68 | 10.46 / 20.16 / 40.12 | 27.6 / 27.6 / 27.6 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d50 | 20 | combined | 0.73 / 0.64 / 0.65 | 0.73 / 0.64 / 0.63 | 0.73 / 0.64 / 0.63 | 0.73 / 0.64 / 0.63 | **4.48** / **3.53** / **2.36** | 10.24 / 19.93 / 39.89 | 27.5 / 27.5 / 27.5 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d90 | 5 | clean | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.05 / 0.01 / 0.01 | 12.18 / 21.99 / 41.97 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d90 | 5 | combined | 0.10 / 0.03 / 0.02 | 0.10 / 0.03 / 0.02 | 0.10 / 0.03 / 0.02 | 0.10 / 0.03 / 0.02 | 0.44 / 0.41 / 0.40 | 11.93 / 21.73 / 41.71 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d90 | 20 | clean | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | 0.08 / 0.01 / 0.01 | **4.63** / **1.54** / 0.06 | 12.18 / 21.99 / 41.97 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | p20000_d90 | 20 | combined | 0.10 / 0.03 / 0.08 | 0.10 / 0.03 / 0.02 | 0.10 / 0.03 / 0.02 | 0.10 / 0.03 / 0.02 | **3.76** / **2.62** / **1.75** | 11.93 / 21.73 / 41.71 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d10 | 5 | clean | 0.98 / **3.75** / **13.59** | 0.97 / **3.75** / **13.59** | **1.01** / **3.76** / **13.91** | **1.01** / **3.76** / **13.91** | 0.57 / 0.81 / **1.41** | 5.35 / 14.10 / 33.94 | 13.5 / 13.5 / 13.5 | 0.01 / 0.01 / 0.01 |
| patchs | p200000_d10 | 5 | combined | 0.92 / **3.50** / **13.36** | 0.92 / **3.50** / **13.36** | 0.97 / **3.51** / **13.67** | 0.97 / **3.51** / **13.67** | **1.15** / **1.36** / **1.89** | 5.23 / 13.94 / 33.77 | 13.5 / 13.4 / 13.4 | 0.01 / 0.01 / 0.01 |
| patchs | p200000_d10 | 20 | clean | 0.97 / **3.75** / **13.60** | 0.97 / **3.75** / **13.59** | 0.97 / **3.75** / **13.91** | 0.97 / **3.75** / **13.91** | **2.76** / **2.90** / **1.23** | 5.35 / 14.10 / 33.94 | 28.5 / 28.5 / 28.5 | 0.00 / 0.00 / 0.01 |
| patchs | p200000_d10 | 20 | combined | 0.92 / **3.50** / **13.37** | 0.92 / **3.50** / **13.36** | 0.92 / **3.50** / **13.67** | 0.92 / **3.50** / **13.67** | **3.98** / **4.13** / **3.20** | 5.23 / 13.94 / 33.77 | 28.5 / 28.4 / 28.4 | 0.00 / 0.00 / 0.01 |
| patchs | p200000_d50 | 5 | clean | 0.83 / **1.35** / 0.79 | 0.83 / **1.35** / 0.79 | 0.83 / **1.36** / 0.79 | 0.83 / **1.36** / 0.79 | 0.54 / 0.68 / 0.76 | 10.55 / 20.25 / 40.21 | 12.7 / 12.7 / 12.7 | 0.00 / 0.01 / 0.00 |
| patchs | p200000_d50 | 5 | combined | 0.80 / **1.31** / 0.81 | 0.80 / **1.31** / 0.81 | 0.80 / **1.33** / 0.81 | 0.80 / **1.33** / 0.81 | **1.02** / **1.14** / **1.21** | 10.36 / 20.04 / 40.01 | 12.6 / 12.6 / 12.6 | 0.00 / 0.01 / 0.00 |
| patchs | p200000_d50 | 20 | clean | 0.83 / **1.35** / 0.79 | 0.83 / **1.35** / 0.79 | 0.83 / **1.35** / 0.79 | 0.83 / **1.35** / 0.79 | **4.45** / **3.05** / 0.88 | 10.55 / 20.25 / 40.21 | 27.7 / 27.7 / 27.7 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d50 | 20 | combined | 0.80 / **1.31** / 0.82 | 0.80 / **1.31** / 0.81 | 0.80 / **1.31** / 0.81 | 0.80 / **1.31** / 0.81 | **4.00** / **3.64** / **2.54** | 10.36 / 20.04 / 40.01 | 27.6 / 27.6 / 27.6 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d90 | 5 | clean | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | 0.16 / 0.14 / 0.14 | 12.31 / 22.12 / 42.10 | 12.1 / 12.1 / 12.1 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d90 | 5 | combined | 0.21 / 0.15 / 0.15 | 0.21 / 0.15 / 0.15 | 0.21 / 0.15 / 0.15 | 0.21 / 0.15 / 0.15 | 0.56 / 0.52 / 0.52 | 12.10 / 21.90 / 41.88 | 11.9 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d90 | 20 | clean | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | 0.20 / 0.14 / 0.13 | **4.73** / **1.72** / 0.19 | 12.31 / 22.12 / 42.10 | 27.1 / 27.1 / 27.1 | 0.00 / 0.00 / 0.00 |
| patchs | p200000_d90 | 20 | combined | 0.21 / 0.15 / 0.16 | 0.21 / 0.15 / 0.15 | 0.21 / 0.15 / 0.15 | 0.21 / 0.15 / 0.15 | **3.88** / **2.81** / **1.86** | 12.10 / 21.90 / 41.88 | 26.9 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d10 | 5 | clean | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | -0.04 / -0.00 / 0.00 | 3.03 / 11.56 / 31.37 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d10 | 5 | combined | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | 0.34 / 0.41 / 0.39 | 2.68 / 11.03 / 30.80 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d10 | 20 | clean | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | **2.06** / **8.94** / **28.41** | **2.11** / **3.96** / 0.13 | 3.03 / 11.56 / 31.37 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d10 | 20 | combined | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | **1.93** / **8.62** / **28.04** | **2.70** / **3.75** / **1.85** | 2.68 / 11.03 / 30.80 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d50 | 5 | clean | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | 0.03 / 0.01 / 0.00 | 8.70 / 18.30 / 38.26 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d50 | 5 | combined | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | 0.44 / 0.40 / 0.39 | 8.60 / 18.21 / 38.16 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d50 | 20 | clean | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | **7.32** / **16.60** / **36.52** | **4.17** / **2.05** / 0.08 | 8.70 / 18.30 / 38.26 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | locked2080_d50 | 20 | combined | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | **6.96** / **16.18** / **36.08** | **4.37** / **3.00** / **1.75** | 8.60 / 18.21 / 38.16 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |
| patchs | gap640 | 5 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.03 / 0.00 / 0.00 | 12.61 / 22.44 / 42.42 | 12.0 / 11.9 / 11.9 | 0.00 / 0.00 / 0.00 |
| patchs | gap640 | 5 | combined | 0.08 / 0.02 / 0.01 | 0.07 / 0.02 / 0.01 | 0.07 / 0.02 / 0.01 | 0.07 / 0.02 / 0.01 | 0.34 / 0.31 / 0.31 | 12.40 / 22.22 / 42.20 | 11.8 / 11.7 / 11.7 | 0.00 / 0.00 / 0.00 |
| patchs | gap640 | 20 | clean | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | 0.06 / 0.01 / 0.00 | **4.59** / **1.44** / 0.04 | 12.61 / 22.44 / 42.42 | 27.0 / 26.9 / 26.9 | 0.00 / 0.00 / 0.00 |
| patchs | gap640 | 20 | combined | 0.07 / 0.02 / 0.04 | 0.07 / 0.02 / 0.01 | 0.07 / 0.02 / 0.01 | 0.07 / 0.02 / 0.01 | **3.68** / **2.29** / **1.37** | 12.40 / 22.22 / 42.20 | 26.8 / 26.7 / 26.7 | 0.00 / 0.00 / 0.00 |

</details>

---

## F1–F3: the fixes, implemented and measured

Written 2026-12-16 for `docs/milestone8/fixes_prompt.md`. The user's decisions of 2026-12-16
(plan §1, #16–#18):
- `gap_guard` ships;
- there is no automatic fallback: a configured minimum idle time of 0 means a continuous link
  and selects max SINR;
- F1 + F2 + F3 are to be implemented and verified, and a fix that fails its acceptance checks is
  dropped and documented as a limit, not re-tuned.

The design was approved on 2026-12-16. The F1 statistic was to be picked from the measured run.

**Verdicts:**

| Fix | Verdict | Why |
|---|---|---|
| **F3** | **Adopt** | It regresses nowhere and closes the gap-tail blind spot: locked2080_d50_tail goes from 37–39 dB to 0.04–0.09 dB. The fast pulses (100 µs, duty 0.1) halve, from 0.34 / 0.68 to 0.17 / 0.34 dB. |
| **F1** | **Adopt**, with a limit | It regresses nowhere and makes no false switch on the steady cells. W5 failing cells drop from 80 to 45 of 504. On the locked and 10 ms pulse settings it comes within 0.9 dB of max SINR's loss, or beats it, at SNR 5 from J20 and at J40. At SNR 20 it misses J10–J20 (finding 2). |
| **F2** | **Drop**, and document the held null as a limit | It fails acceptance: 35 fast-pulse cells worse (up to +13.5 dB), 23 duty-0.9 cells (+7.7 dB) and 21 sparse q > 0 cells (+19.8 dB). A clean head does not mean the jammer has gone (finding 3). |

**The shipped variant is `gap_guard` + F3 + F1** (`'f3', true, 'f1', true, 'f1_statistic',
'block_max', 'f1_threshold_db', 2, 'f1_loading', L_rule, 'f2', false`). The F2 code stays in
`agnostic_beamformer` for the record, switched off.

### The fixes as built

Each fix is an option of `gap_guard` in `agnostic_beamformer`, with its own switch (`f1`, `f2`,
`f3`). The switches are required for `gap_guard` and have no defaults. Other modes may omit them
but may not set them true, and none of them combines with the legacy fallback. The fixes never
change R_in: the detector keeps reading the output of the previous packet's **gap** weights, not
the weights F1 or F2 put on the packet. So R_in is updated exactly as in `gap_guard`+F3, whether
or not F1 or F2 acts.

| Fix | What it does | Statistic, threshold |
|---|---|---|
| F3 | The head (the configured minimum idle time, 320 samples) always goes into R_in. The edge rule chooses among the other blocks only. | none |
| F2 | If R_in's top eigenvalue is more than T2 above its floor but the head's power along that eigenvector is less than T2 above it, the jammer R_in remembers is taken to have gone. This packet then gets the plain beam, e_s / (e_s' e_s). | head power along R_in's top eigenvector over R_in's floor, dB; T2 |
| F1 | Max SINR gives w_ms each packet, from the whole-buffer covariance with λ = 0.9 and the rule's L = ε·N·SNR. The tail is the buffer after the head; the packet start is not known. If the tail output under this packet's weights (after F2) exceeds the output under w_ms by more than T1, something in the packet is not nulled, and this packet gets w_ms. | tail power ratio, dB: the largest ratio in one 80-sample block (`block_max`) or the ratio over the whole tail (`tail_mean`); T1 |

A third output of `agnostic_beamformer`, the fix log, records per packet:
- F3: whether F3 added blocks;
- F2: R_in's top over its floor, and the head's power along it;
- whether F2 dropped the null;
- F1: the four tail ratios (gap weights and plain beam, `tail_mean` and `block_max`);
- whether F1 switched, and which weights were used.

Every gate asserts that these are finite. A threshold of Inf never acts but still logs. The cost
per packet is one N × N eigendecomposition (F2), plus one N × N solve and three beams' outputs
over the tail (F1).

**How it was run.** Because F1 and F2 never touch R_in, one measuring pass is enough:
- `gap_guard`+F3 runs with F1 and F2 measuring only (T1 = T2 = Inf) and logs every statistic,
  packet by packet. Its gap weights are exactly `gap_guard`+F3's.
- Max SINR at the rule and the plain beam are already scored, packet by packet, in the stored runs
  of the same packets.
- So the variants +F1 and +F1+F2 at any T1 / T2 are an exact per-packet selection from stored
  columns (`analyze_fx`).
- A live pass, with the switches acting in the code, checks this selection packet for packet
  (`check_fx_live`).

Every shard re-runs `gap_guard` and checks it against the stored column, packet by packet:
- W5 and W1 / W2: to 1e-4 dB (stored in single);
- the steady replay: to 1e-9 dB, also max SINR and the quiescent beam.

The seed, phase, pair, JNR and hardware build are checked too. All 178 shards passed, so the stored
oracle, max SINR and plain-beam columns belong to the same packets.

The measuring pass (178 shards, all exit 0, 2 h 36 min on four batch MATLABs) covers:
- the whole W5 grid (84 shards, paired);
- two new F3 settings, each a frame-locked CW pulse that starts 160 samples into the gap. It covers
  the gap's last two blocks and the start of the packet, at duty 0.1 (`locked2080_d10_tail`) and
  0.5 (`locked2080_d50_tail`). That is 8 shards, not paired: the shard scores max SINR, the oracle
  and the plain beam itself.
- the W1 / W2 onset, sparse, pulse and gapped studies (80 shards);
- the E2 steady replay at port SNR 0 / 5 / 20 (6 shards).

The continuous study is not re-run, because a link configured with no idle time uses max SINR.

### Tests

- `test_fx`: **7 of 7 PASS** (synthetic, one packet stream each):
  1. F3 on a steady jammer changes nothing and adds no block.
  2. A gap-tail pulse: 13.7 dB → 0.02 dB with F3.
  3. A reactive jammer, never in a gap: F1 switches on 19 of 19 packets (smallest ratio 9.9 dB);
     23.6 → 0.83 dB.
  4. F1 at T1 = −Inf switches on every packet. R_in evolves exactly as without F1, and the weights
     equal `max_sinr_buffer`'s.
  5. A held null: F2 drops it on 14 of 14 packets after the jammer stops and on 0 of 14 while it
     is on.
  6. F2 then F1 on the same stream: 14 of 14 dropped and all switched; 0.83 against 0.02 dB. This
     is the cost of dropping a null that was still useful, and finding 3 in miniature.
  7. Six error cases (missing switch, fix on another mode, with the fallback, bad threshold /
     statistic / loading).
- The existing tests still pass: `test_agnostic_beamformer` 9/9, `test_gating` 3/3,
  `test_w12` 12/12 (with `f1`, `f2`, `f3` off).

### Thresholds, set once from the measuring pass

`analyze_fx('calibrate')` (log `results/logs/fx_calibrate.log`, `results/fx_calibration.mat`).

**F1.** Packets that must not switch are the steady replay, the W5 spectrum settings and gap640:
322,272 scored packets on which the jammer is nulled. The largest ratio per array × SNR, dB,
clean / combined hardware:

| Statistic | Array | SNR 0 | SNR 5 | SNR 20 |
|---|---|---|---|---|
| `tail_mean` | irr4 | 0.03 / 0.20 | 0.01 / 0.39 | 0.01 / 0.68 |
|  | patchs | 0.12 / 0.19 | 0.03 / 0.38 | 0.02 / **1.11** |
| `block_max` | irr4 | 0.09 / 0.39 | 0.07 / 0.57 | 0.25 / 0.82 |
|  | patchs | 0.28 / 0.47 | 0.12 / 0.69 | 0.26 / **1.26** |

The ratio grows with SNR under hardware errors up to SNR 20, then levels off. It was measured
again at SNR 25 and 30 (subsection "F1 above SNR 20"). That is max SINR's own signal
self-cancellation: with the signal in its covariance and the model's steering slightly wrong,
it gives up some signal, so its output is lower even with no jammer.

Targets: the share of packets above 2 dB and the median ratio, `tail_mean` / `block_max`. The
locked shares stop at 0.67, because a third of the runs see the pulse in a gap and are nulled
already.

| Target (jammed packets) | SNR 5, J10 | SNR 5, J20 | SNR 5, J40 | SNR 20, J20 | SNR 20, J40 |
|---|---|---|---|---|---|
| locked, irr4 | 0.04 / 0.22–0.25 | 0.34–0.39 / 0.58–0.60 | 0.67 / 0.67 | 0.00 / 0.00–0.03 | 0.54–0.56 / 0.67 |
| locked, patchs | 0.14–0.16 / 0.40–0.42 | 0.54 / 0.67 | 0.67 / 0.67 | 0.00 / 0.04–0.16 | 0.67 / 0.67 |
| p200000_d10 onset, irr4 | 0.03–0.04 / 0.12–0.18 | 0.74 / 0.88–0.90 | 0.96–0.97 / 1.00 | 0.00 / 0.00 | 0.40–0.50 / 0.72–0.76 |
| p200000_d10 onset, patchs | 0.11–0.12 / 0.40–0.46 | 0.94–0.96 / 1.00 | 1.00 / 1.00 | 0.00–0.03 / 0.00–0.07 | 0.81–0.85 / 1.00 |
| median ratio, irr4 onset, dB | 0.43–0.59 / 1.04–1.26 | 3.9–4.0 / 6.6–6.8 | 11.2–11.8 / 15.1–15.3 | 0.10–0.51 / 0.29–0.72 | 1.47–1.92 / 3.18–3.46 |

**Chosen: `block_max`, T1 = 2 dB.**
- At the same T1, both statistics clear the no-switch packets by a similar margin:
  - `block_max`: 0.74 dB above the largest (1.26 dB) and 0.87 dB above the p99.9 (1.13);
  - `tail_mean`: 0.89 dB above its largest (1.11 dB).
- But `block_max` puts the targets much further above T1:
  - the irr4 SNR 20 J40 onset median is 3.2–3.5 dB, against 1.5–1.9 dB for `tail_mean`;
  - it catches 0.72–0.76 of those packets, against 0.40–0.50.
- A short pulse raises a few blocks a lot, and averaging dilutes it.
- Lower T1 values were not taken: 1.5 dB would leave a margin of only 0.24 dB.

**F2.** The head statistic, dB over R_in's floor:

| Population | Packets | Min | p0.1 | Median | p99.9 | Max |
|---|---|---|---|---|---|---|
| Head clean, R_in top > 3 dB (W5, W1/W2) | 309,978 | −0.88 | −0.69 | 0.09 | 0.82 | **1.13** |
| Head partly jammed (W5) | 216,000 | **2.71** | 3.69 | 25.0 | 48.9 | 49.3 |
| Head fully jammed (W5, W1/W2) | 762,048 | 15.5 | 16.9 | 29.1 | 59.3 | 59.4 |
| Steady replay (always jammed, JNR −5 to 40) | 80,352 | **3.63** | 4.00 | 15.8 | 49.3 | 49.3 |

The smallest partly jammed head is JNR 10 with under a quarter of the head jammed. The smallest
fully jammed head is JNR −5 (3.63 dB) and JNR 0 (7.41 dB).

**Chosen: T2 = 2 dB**, the middle of the empty window between 1.13 and 2.71 dB:
- 0.87 dB above the largest clean head;
- 0.71 dB below the smallest partly jammed head;
- 1.63 dB below the smallest fully jammed head.

F2 failed for a reason no threshold can fix (finding 3), so T2 is recorded but not shipped.

### Results

`analyze_fx('score', 2, 2, 'block_max')` (log `results/logs/fx_score.log`;
`results/fx_summary.{mat,json}`). It uses the same cells and medians as `analyze_w5` /
`analyze_w12`. `gap_guard`'s W5 column reproduces `analyze_w5`'s 80 failing cells of 504.

**Steady replay (E2, packet for packet):**

| Variant | SNR 5 / 20, cells within 0.30 dB (48) | SNR 0 (24) | Worst, dB | F1 switches |
|---|---|---|---|---|
| `gap_guard` | 48 | 24 | 0.30 (patchs, combined, J0; equal at SNR 5 and 20) | — |
| guard+F3 | 48 | 24 | 0.30 | — |
| guard+F3+F1 | 48 | 24 | 0.30 | **0** in every cell |
| guard+F3+F1+F2 | 48 | 24 | 0.30 | 0 |
| max SINR (rule) | 14 | 18 | 6.39 | — |

**Acceptance and regression, against `gap_guard`.** A cell counts as worse or better when its
median gap to the oracle moves by more than 0.05 dB (W1/W2: the study's metric). Each entry gives
cells worse / better, then the worst change in dB.

| Family | Cells | guard+F3 | +F1 | +F1+F2 |
|---|---|---|---|---|
| W5 spectrum (6 settings) | 144 | 0 / 0; +0.00 | 0 / 0; +0.00 | 0 / 0; +0.00 |
| W5 gap640 | 24 | 0 / 0; +0.00 | 0 / 0; +0.00 | 0 / 0; +0.00 |
| W5 fast pulses (p160, p2000) | 144 | 0 / 12; +0.00 | 0 / 12; +0.00 | **35** / 3; **+13.53** |
| W5 duty 0.9 (p20000, p200000) | 48 | 0 / 0; +0.00 | 0 / 0; +0.00 | **23** / 8; **+7.72** |
| W1/W2 onset | 32 | 0 / 0; +0.00 | 0 / 0; +0.00 | 0 / 0; +0.00 |
| W1/W2 sparse q > 0 | 32 | 0 / 0; +0.00 | 0 / 0; +0.00 | **21** / 0; **+19.75** |
| W1/W2 gapped | 48 | 0 / 0; +0.00 | 0 / 0; +0.00 | 0 / 0; +0.00 |
| W1/W2 pulse (period 320) | 40 | 0 / 0; +0.00 | 0 / 0; +0.00 | 0 / 0; +0.00 |
| *Targets:* W5 p20000 / p200000, d10 / d50 | 96 | 0 / 4 | 0 / 24 | 25 / 70; +9.10 |
| *Targets:* W5 locked | 48 | 0 / 0 | 0 / 36 | 0 / 36 |
| *Targets:* W1/W2 sparse q = 0 | 8 | 0 / 0 | 0 / 7 | 0 / 7 |
| *New:* locked, gap-tail phase | 48 | 24 / 24; +1.75 | 24 / 24; +1.75 | 24 / 24; +1.75 |

The 24 "worse" gap-tail cells are all `locked2080_d10_tail`, and they are a scoring artefact, not
a loss:
- That pulse touches only the packet's first 48 samples, which are preamble. The scorer equalises
  ideally and scores the data only.
- `gap_guard` leaves the pulse unnulled and loses nothing that is scored. That puts it 0.5–1.75 dB
  *better* than the oracle, which pays for a null.
- F3 nulls the pulse, as the oracle does, and lands at −0.18 to +0.02 dB.
- On a real receiver an unnulled preamble pulse would hurt synchronisation and channel
  estimation, so F3 is right here.
- `locked2080_d50_tail` is the meaningful F3 check.

**W5: worst cell per setting × array**, median gap to the oracle in dB, over SNR 5 / 20 ×
J10 / 20 / 40 × clean / combined. Bold marks a failure (over 1 dB). Rows not shown are identical
for all four gap variants, to 0.01 dB: the six spectrum settings, p160 at all duties, p2000_d90
and gap640, with `gap_guard` at 0.01–0.12 dB.

| Setting | Array | gap_guard | +F3 | +F3+F1 | +F3+F1+F2 | max SINR | Fails (of 12) guard / F3 / F1 / F1+F2 |
|---|---|---|---|---|---|---|---|
| p2000_d10 | irr4 | 0.34 | 0.17 | 0.17 | **10.49** | **6.71** | 0 / 0 / 0 / 7 |
|  | patchs | 0.68 | 0.34 | 0.34 | **11.98** | **4.63** | 0 / 0 / 0 / 5 |
| p2000_d50 | irr4 | 0.06 | 0.06 | 0.06 | **13.54** | **6.27** | 0 / 0 / 0 / 5 |
|  | patchs | 0.20 | 0.20 | 0.20 | **12.76** | **4.78** | 0 / 0 / 0 / 4 |
| p20000_d10 | irr4 | 0.60 | 0.57 | 0.57 | **8.22** | **6.31** | 0 / 0 / 0 / 5 |
|  | patchs | **1.81** | **1.65** | **1.65** | **10.56** | **5.11** | 12 / 12 / 12 / 5 |
| p20000_d50 | irr4 | 0.25 | 0.25 | 0.25 | **7.94** | **6.57** | 0 / 0 / 0 / 4 |
|  | patchs | 0.73 | 0.73 | 0.73 | **8.05** | **5.39** | 0 / 0 / 0 / 4 |
| p20000_d90 | irr4 | 0.04 | 0.04 | 0.04 | **7.73** | **6.47** | 0 / 0 / 0 / 4 |
|  | patchs | 0.10 | 0.10 | 0.10 | **7.16** | **4.63** | 0 / 0 / 0 / 4 |
| p200000_d10 | irr4 | **7.91** | **7.91** | **2.24** | **2.09** | **4.50** | 8 / 8 / 3 / 2 |
|  | patchs | **13.59** | **13.59** | **3.75** | **3.32** | **4.13** | 8 / 8 / 6 / 2 |
| p200000_d50 | irr4 | 0.50 | 0.50 | 0.50 | **2.13** | **5.83** | 0 / 0 / 0 / 2 |
|  | patchs | **1.35** | **1.35** | **1.35** | **2.91** | **4.45** | 4 / 4 / 2 / 2 |
| p200000_d90 | irr4 | 0.08 | 0.08 | 0.08 | **2.03** | **6.54** | 0 / 0 / 0 / 2 |
|  | patchs | 0.21 | 0.21 | 0.21 | **2.35** | **4.73** | 0 / 0 / 0 / 2 |
| locked2080_d10 | irr4 | **26.44** | **26.44** | **7.30** | **7.30** | **6.38** | 12 / 12 / 5 / 5 |
|  | patchs | **28.41** | **28.41** | **8.94** | **8.94** | **3.96** | 12 / 12 / 5 / 5 |
| locked2080_d50 | irr4 | **34.81** | **34.81** | **14.90** | **14.90** | **5.98** | 12 / 12 / 7 / 7 |
|  | patchs | **36.52** | **36.52** | **16.13** | **16.13** | **4.37** | 12 / 12 / 5 / 5 |
| locked2080_d10_tail | irr4 | −0.52 | 0.02 | 0.02 | 0.02 | **2.19** | 0 / 0 / 0 / 0 |
|  | patchs | −1.67 | 0.01 | 0.01 | 0.01 | **1.67** | 0 / 0 / 0 / 0 |
| locked2080_d50_tail | irr4 | **37.15** | 0.04 | 0.04 | 0.04 | **5.94** | 12 / 0 / 0 / 0 |
|  | patchs | **38.94** | 0.09 | 0.09 | 0.09 | **4.54** | 12 / 0 / 0 / 0 |

Failing cells: W5's 504 cells give `gap_guard` 80, guard+F3 80, **+F1 45**, +F1+F2 81, and max
SINR 283. The 48 gap-tail cells give `gap_guard` 24 and every fixed variant 0.

**F1's targets, per cell** (median gap to the oracle, dB, J10 / J20 / J40):

| Cell | SNR | Hardware | gap_guard | +F3+F1 | max SINR |
|---|---|---|---|---|---|
| irr4 locked2080_d10 | 5 | clean | 1.43 / 7.24 / 26.36 | 0.46 / 0.01 / 0.00 | 0.05 / 0.02 / 0.00 |
|  | 5 | combined | 1.46 / 7.30 / 26.44 | 0.66 / 0.54 / 0.50 | 1.21 / 1.16 / 1.14 |
|  | 20 | clean | 1.43 / 7.24 / 26.36 | 1.43 / 7.24 / 0.18 | 2.09 / 4.33 / 0.30 |
|  | 20 | combined | 1.46 / 7.30 / 26.44 | 1.46 / 7.30 / 1.45 | 3.97 / 6.38 / 2.46 |
| patchs locked2080_d10 | 5 | clean | 2.06 / 8.94 / 28.41 | −0.04 / −0.00 / 0.00 | −0.04 / −0.00 / 0.00 |
|  | 5 | combined | 1.93 / 8.62 / 28.04 | 0.40 / 0.27 / 0.27 | 0.34 / 0.41 / 0.39 |
|  | 20 | clean | 2.06 / 8.94 / 28.41 | 2.06 / 8.94 / 0.09 | 2.11 / 3.96 / 0.13 |
|  | 20 | combined | 1.93 / 8.62 / 28.04 | 1.93 / 8.21 / 1.31 | 2.70 / 3.75 / 1.85 |
| irr4 locked2080_d50 | 5 | clean | 6.04 / 14.90 / 34.76 | 1.09 / 0.01 / 0.00 | 0.07 / 0.01 / 0.00 |
|  | 5 | combined | 6.06 / 14.96 / 34.81 | 1.30 / 0.51 / 0.50 | 1.23 / 1.15 / 1.14 |
|  | 20 | clean | 6.04 / 14.90 / 34.76 | 6.04 / 14.90 / 0.13 | 4.53 / 2.85 / 0.15 |
|  | 20 | combined | 6.06 / 14.96 / 34.81 | 6.06 / 12.83 / 1.21 | 5.98 / 4.76 / 2.28 |
| patchs locked2080_d50 | 5 | clean | 7.32 / 16.60 / 36.52 | 0.12 / 0.01 / 0.00 | 0.03 / 0.01 / 0.00 |
|  | 5 | combined | 6.96 / 16.18 / 36.08 | 0.58 / 0.28 / 0.28 | 0.44 / 0.40 / 0.39 |
|  | 20 | clean | 7.32 / 16.60 / 36.52 | 7.32 / 16.13 / 0.08 | 4.17 / 2.05 / 0.08 |
|  | 20 | combined | 6.96 / 16.18 / 36.08 | 6.96 / 9.14 / 1.29 | 4.37 / 3.00 / 1.75 |
| irr4 p200000_d10 | 5 | clean | 0.44 / 2.22 / 7.85 | 0.44 / 0.32 / 0.47 | 0.22 / 0.26 / 0.46 |
|  | 5 | combined | 0.43 / 2.24 / 7.91 | 0.43 / 0.30 / 0.49 | 1.49 / 1.49 / 1.59 |
|  | 20 | clean | 0.44 / 2.22 / 7.85 | 0.44 / 2.22 / 1.31 | 2.01 / 2.39 / 0.47 |
|  | 20 | combined | 0.43 / 2.24 / 7.91 | 0.43 / 2.24 / 0.82 | 3.88 / 4.50 / 2.79 |
| patchs p200000_d10 | 5 | clean | 0.97 / 3.75 / 13.59 | 0.68 / 0.80 / 1.39 | 0.57 / 0.81 / 1.41 |
|  | 5 | combined | 0.92 / 3.50 / 13.36 | 0.71 / 0.81 / 1.42 | 1.15 / 1.36 / 1.89 |
|  | 20 | clean | 0.97 / 3.75 / 13.59 | 0.97 / 3.75 / 1.49 | 2.76 / 2.90 / 1.23 |
|  | 20 | combined | 0.92 / 3.50 / 13.36 | 0.92 / 3.04 / 1.59 | 3.98 / 4.13 / 3.20 |

The p200000_d10 onset packets are the jammed packets whose last jammed gap is more than 10 steps
back. Mean gap per packet, dB, J10 / J20 / J40:

| Array | SNR | Hardware | gap_guard | +F3+F1 | max SINR |
|---|---|---|---|---|---|
| irr4 | 5 | clean | 7.51 / 16.14 / 25.26 | 6.79 / 2.71 / 0.06 | 3.41 / 1.80 / 0.06 |
|  | 5 | combined | 7.43 / 16.01 / 25.28 | 6.35 / 3.18 / 1.01 | 4.19 / 2.64 / 1.01 |
|  | 20 | clean | 7.51 / 16.14 / 25.26 | 7.51 / 16.14 / 9.44 | 7.14 / 12.79 / 5.00 |
|  | 20 | combined | 7.43 / 16.01 / 25.28 | 7.43 / 16.01 / 9.48 | 8.42 / 13.78 / 6.33 |
| patchs | 5 | clean | 8.79 / 18.09 / 29.89 | 6.12 / 2.11 / 0.08 | 3.98 / 2.11 / 0.08 |
|  | 5 | combined | 8.57 / 17.85 / 30.00 | 6.22 / 2.52 / 0.49 | 4.12 / 2.52 / 0.49 |
|  | 20 | clean | 8.79 / 18.09 / 29.89 | 8.79 / 18.09 / 3.90 | 8.17 / 13.04 / 3.90 |
|  | 20 | combined | 8.57 / 17.85 / 30.00 | 8.57 / 17.06 / 5.20 | 8.27 / 12.85 / 5.20 |

**W1/W2 sparse q = 0** (reactive jammer, SNR 20), gap on the jammed packets, dB, `gap_guard` →
+F3+F1 (max SINR):
- irr4 J40: 40.56 → **0.13** (0.13) clean, 40.43 → **2.28** (2.28) combined; F1 switches on
  every jammed packet.
- patchs J40: 42.43 → **0.06** (0.06), 42.18 → **1.73** (1.73).
- J20: irr4 20.59 → 20.59 clean, 20.46 → 19.40 combined (max SINR 2.54 / 4.21); patchs
  22.45 → 19.52 / 22.20 → 17.50 (1.89 / 2.81). F1 switches on only 3–45 % of these packets.

**F3's target, `locked2080_d50_tail`**, J10 / J20 / J40. The same at SNR 5 and 20, since the
gap variants never see the signal:
- irr4: `gap_guard` 7.85 / 17.22 / 37.15 → +F3 **0.02 / 0.00 / 0.00** clean (combined 7.73 /
  17.09 / 37.02 → 0.04 / 0.02 / 0.02);
- patchs: 9.35 / 18.99 / 38.94 → **0.08 / 0.01 / 0.00** clean (combined → 0.09 / 0.02 / 0.01).

**F2's target, patchs p20000_d10**, J10 / J20 / J40. +F3+F1 / +F3+F1+F2 / max SINR, with
`gap_guard` 1.74 / 1.46 / 1.34 clean and 1.81 / 1.50 / 1.36 combined:

| SNR | Hardware | +F3+F1 | +F3+F1+F2 | max SINR |
|---|---|---|---|---|
| 5 | clean | 1.56 / 1.46 / 1.34 | **0.94 / 0.15 / 0.04** | 1.10 / 1.30 / 1.34 |
| 5 | combined | 1.65 / 1.49 / 1.36 | **1.09 / 0.23 / 0.10** | 1.68 / 1.80 / 1.80 |
| 20 | clean | 1.56 / 1.46 / 1.34 | 3.24 / **10.56** / 0.16 | 4.07 / 5.11 / 1.48 |
| 20 | combined | 1.65 / 1.49 / 1.36 | 3.24 / **7.16** / 0.46 | 4.10 / 4.99 / 3.31 |

**Rates, both measures** (mean of the per-packet rate / rate at the median packet MER, Mb/s;
oracle in brackets):

| Cell | `gap_guard` | +F3+F1 | +F3+F1+F2 |
|---|---|---|---|
| irr4 locked2080_d10, SNR 5, J40, combined | 5.8 / 0 | **16.7 / 18** | 16.7 / 18 (17.2 / 18) |
| irr4 locked2080_d10, SNR 20, J40, combined | 19.2 / 0 | **53.9 / 54** | 53.9 / 54 (54.0 / 54) |
| irr4 locked2080_d10, SNR 20, J20, combined | 40.0 / 42 | 40.0 / 42 | 40.0 / 42 (54.0 / 54) |
| patchs locked2080_d50, SNR 20, J20, combined | 23.5 / 12 | 33.4 / 48 | 33.4 / 48 (54.0 / 54) |
| patchs p200000_d10, SNR 5, J40, clean | 14.1 / 12 | 14.3 / 12 | 17.6 / 18 (17.6 / 18) |
| patchs p20000_d10, SNR 5, J40, clean | 14.2 / 12 | 14.2 / 12 | 17.2 / 18 (17.2 / 18) |
| patchs p20000_d10, SNR 20, J20, clean | 53.8 / 54 | 53.8 / 54 | 50.0 / 54 (54.0 / 54) |
| irr4 locked2080_d50_tail, SNR 20, J20, clean | 18.0 / 12 | **54.0 / 54** | 54.0 / 54 (54.0 / 54) |
| patchs locked2080_d50_tail, SNR 20, J20, clean | 10.0 / 8 | **54.0 / 54** | 54.0 / 54 (54.0 / 54) |

The two measures part exactly where the method fails on some packets only: the mean rate
counts them, while the median ignores them while they are fewer than half.

**SNR independence** (W5 cell pairs, SNR 5 against SNR 20, |difference| of the median gap):

| Variant | Pairs | > 0.01 dB | Largest, dB |
|---|---|---|---|
| `gap_guard` | 276 | 0 | 0.00 |
| guard+F3 | 276 | 0 | 0.00 |
| guard+F3+F1 | 276 | 39 | 16.12 |
| guard+F3+F1+F2 | 276 | 112 | 16.12 |
| max SINR (rule) | 276 | 273 | 5.49 |

F3 keeps the check, but F1 breaks it in 39 pairs, because F1's decision depends on the signal
(finding 2). For the rewrite the check becomes: guard+F3 is SNR-independent to 0.00 dB, and
guard+F3+F1 differs from it only on packets where F1 switches.

### Findings

1. **F3 is free and closes the gap-tail blind spot.**
   - It changed nothing on the steady replay or on any W1/W2 study.
   - It improved the fast pulses because a pulse in the head now reaches R_in: p2000_d10 goes
     from 0.34 / 0.68 to 0.17 / 0.34 dB.
   - A pulse covering the gap's last blocks and the start of the packet goes from 37–39 dB to
     0.04–0.09 dB.
2. **F1 switches only when the jammer pulls some 80-sample block's output SINR below about
   2.3 dB.**
   - Why: the ratio is (S + N + J_r) / (S + N) at the output, where J_r is the jammer left by
     the gap weights. It exceeds T1 = 2 dB only when J_r > 0.58 (S + N).
   - At port SNR 5 that catches the locked and onset jammers from J20 up, and part of J10. Those
     cells reach max SINR's loss: locked −0.04 to 1.30 dB, p200000_d10 onset J40 0.06–1.01 dB.
   - At SNR 20 the signal dominates the output power. A J10–J20 jammer that costs 1.4–16.6 dB
     of MER barely moves it, so F1 never switches:
     - locked2080_d50 patchs J20 stays at 16.13 dB (max SINR 2.05);
     - the p200000_d10 onset packets stay at 16–18 dB at J20.
   - J40 is caught at both SNRs: locked 0.00–1.45 dB.
   - A lower T1 cannot help much. The no-switch packets already reach 1.26 dB at SNR 20 through
     max SINR's self-cancellation, and stay there at SNR 25 and 30 (subsection "F1 above
     SNR 20").
   - So F1 makes `gap_guard`'s result depend on SNR (the SNR-independence table).
3. **The held null is insurance, and F2 cancels it.**
   - F2 assumes that a jammer absent from the head has gone. Intermittent jammers break that:
     - a 100 µs pulse is in the head about 26 % of the time but somewhere in the buffer almost
       always;
     - a duty-0.9 jammer has short off-times;
     - the sparse jammer (q > 0) comes back on the next jammed packet.
   - When F2 drops the null, the plain beam meets the jammer in the packet. F1's check on the
     plain beam then fails at SNR 20 for the reason in finding 2.
   - So F2 lost up to 13.5 dB (p2000), 7.7 dB (duty 0.9) and 19.8 dB (sparse q = 0.1, J20).
   - On its own target it worked at SNR 5: patchs p20000_d10 J40 1.34 → 0.04 and J20 1.46 → 0.15,
     against the expected 0.00 and 0.30.
   - At SNR 20 it made the same cell worse, 1.46 → 10.56 dB at J20. The held null was protecting
     the onset of the next pulse.
   - No T2 fixes this. The statistic does what it was built for, but the premise does not hold.
     **Dropped.**
4. **The code does what the offline selection assumes.** The live pass, with the switches
   acting in `agnostic_beamformer`, gives the selected MER and every decision exactly (below).

### Limits that remain (shipped variant `gap_guard` + F3 + F1)

- **Weak frame-locked or reactive pulse at high SNR.** At port SNR 20, J10–J20, the
  frame-locked pulse is still missed:
  - median gap 1.4–16.6 dB, against max SINR's 2.0–6.4 dB;
  - this is the runs whose pulse never reaches a gap: 22 of 48 locked cells fail, and 45 of
    W5's 504 cells fail in all.
  - At J40, or at SNR 5 from J20, F1 brings it to max SINR's loss or better (0.00–1.45 dB, max
    SINR 0.00–2.46).
- **Onset after forgetting at high SNR.** p200000_d10 (10 ms pulse, duty 0.1) at SNR 20:
  - irr4 J20 is still 2.24 dB (cell median), and the onset packets 16 dB;
  - patchs J20 is 3.04–3.75 dB.
- **The held null** (unchanged, F2 dropped):
  - patchs p20000_d10 is 1.56–1.65 dB in every cell (12 of 12 fail);
  - mean rate at SNR 5 is 13.2–14.2 Mb/s, against the oracle's 15.7–17.2;
  - at SNR 20 the rate is within 2 %.
  - It is the price of being ready for the jammer's return; finding 3 shows what dropping it
    costs.
- **Reactive jammer (sparse q = 0) at J20:** 17.5–20.6 dB. F1 catches it at J40 (0.06–2.28 dB,
  equal to max SINR).
- **Above SNR 20 the weak-jammer limit widens; false switches do not appear** (subsection
  "F1 above SNR 20").
  - At SNR 25 and 30 the margin stays 0.74–0.76 dB, and no packet switches.
  - F1 catches only J40 there. Where it switches it gets max SINR, whose own loss grows with
    SNR.
- Not tried, and not a fix: a detector built on the difference of the two beams. Both are
  distortionless toward the signal, so the signal cancels in their difference. It would sidestep
  finding 2, but hardware errors leak signal into the difference, so it needs its own study.

### F1 above SNR 20

Added 2026-12-16 at the user's request, relayed by the planning session. The bench lets a user
quote an SNR top above 20 dB, so F1's no-switch margin was **measured** at port SNR 25 and 30
instead of only being warned about. Nothing was tuned: same code, T1 = 2 dB, `block_max`.

**How.** The run used the families that set T1:
- the steady replay: both arrays, 12 pairs × 6 variants × JNR −5 to 40;
- the W5 spectrum settings and gap640: both arrays, J10 / 20 / 40, clean / combined, 24 runs
  per cell.

These ran at port SNR 25 and 30, with max SINR at the exact rule L = ε·N·SNR for that SNR: irr4
169 / 535, patchs 63 / 199. Nothing is stored at these SNRs, so the shards run unpaired and score
max SINR, the oracle and the plain beam themselves:
- `fx_w5_shard` with `snr_index` 3 / 4;
- `fx_steady_shard` with `snr_index` 4 / 5, using `w12_steady_shard`'s oracle formula.

The targets ran too: locked2080_d10 / d50 and p200000_d10, all JNRs. That is 44 shards, all
exit 0, in about 1 h on four chains. The analysis is `analyze_fx_snr`: log
`results/logs/fx_snr_analyze.log`, results `results/fx_snr_summary.{mat,json}`. As a check,
guard+F3's cell gaps at 25 / 30 equal those at 5 / 20 (the SNR independence), for example
locked2080_d10 irr4 1.43 / 7.24 / 26.36 dB.

**The no-switch population.** Largest / p99.9 of the statistic, dB:

| Statistic | Array | Hardware | SNR 0 | SNR 5 | SNR 20 | SNR 25 | SNR 30 |
|---|---|---|---|---|---|---|---|
| `block_max` | irr4 | clean | 0.09 / 0.08 | 0.07 / 0.05 | 0.25 / 0.17 | 0.27 / 0.17 | 0.27 / 0.17 |
|  |  | combined | 0.39 / 0.37 | 0.57 / 0.54 | 0.82 / 0.73 | 0.85 / 0.77 | 0.83 / 0.78 |
|  | patchs | clean | 0.28 / 0.25 | 0.12 / 0.09 | 0.26 / 0.14 | 0.34 / 0.15 | 0.31 / 0.15 |
|  |  | combined | 0.47 / 0.37 | 0.69 / 0.55 | **1.26** / 1.13 | **1.26** / 1.15 | **1.24** / 1.14 |
| `tail_mean` (record) | irr4 | clean | 0.03 / 0.03 | 0.01 / 0.01 | 0.01 / 0.01 | 0.01 / 0.01 | 0.02 / 0.01 |
|  |  | combined | 0.20 / 0.19 | 0.39 / 0.35 | 0.68 / 0.65 | 0.72 / 0.68 | 0.75 / 0.73 |
|  | patchs | clean | 0.12 / 0.10 | 0.03 / 0.02 | 0.02 / 0.01 | 0.02 / 0.01 | 0.02 / 0.01 |
|  |  | combined | 0.19 / 0.17 | 0.38 / 0.30 | 1.11 / 1.00 | 1.17 / 1.07 | 1.19 / 1.09 |
| **Margin to T1 = 2 dB** (`block_max`) | | | 1.53 | 1.31 | 0.74 | **0.74** | **0.76** |
| **Packets above T1** | | | 0 of 26,784 | 0 of 147,744 | 0 of 147,744 | **0 of 147,744** | **0 of 147,744** |

**The margin holds.**
- The ratio rises from SNR 0 to SNR 20 and then levels off. The ratio is the share of signal
  that max SINR gives up through self-cancellation. The rule's L = ε·N·SNR grows with the
  signal, so that share stops growing once the signal dominates the output.
- At SNR 25 and 30 no packet switches. So F1 costs nothing on these cells: +F1 equals guard+F3
  to 0.00 dB in all 24 steady cells and all 84 spectrum / gap640 cells at each SNR.
- guard+F3 stays within 0.30 dB (steady) and 0.07 dB (spectrum and gap640), as at 5 and 20.
- Max SINR at the rule falls further behind on the same cells: worst 9.60 dB at SNR 25 and
  15.05 dB at SNR 30.

**The targets at SNR 25 / 30.** Median gap to the oracle, dB, at J40; in brackets, the share
of target packets above T1. "Target packets" are the jammed packets in the locked cells and the
onset packets in p200000_d10.

| Cell | Hardware | `gap_guard` / guard+F3 | SNR 25: +F1 (share) | SNR 25: max SINR | SNR 30: +F1 (share) | SNR 30: max SINR |
|---|---|---|---|---|---|---|
| irr4 locked2080_d10 | clean | 26.36 | 1.65 (0.58) | 1.99 | 7.59 (0.50) | 7.59 |
|  | combined | 26.44 | 3.81 (0.61) | 3.95 | 10.12 (0.50) | 9.67 |
| irr4 locked2080_d50 | clean | 34.76 | 0.87 (0.58) | 0.87 | 4.87 (0.50) | 4.05 |
|  | combined | 34.81 | 2.11 (0.62) | 2.61 | 6.43 (0.52) | 5.62 |
| patchs locked2080_d10 | clean | 28.41 | 0.44 (0.67) | 1.16 | 2.55 (0.67) | 6.04 |
|  | combined | 28.04 | 1.83 (0.67) | 2.64 | 3.94 (0.67) | 5.48 |
| patchs locked2080_d50 | clean | 36.52 | 0.47 (0.67) | 0.47 | 1.99 (0.67) | 2.33 |
|  | combined | 36.08 | 1.63 (0.67) | 2.13 | 2.95 (0.67) | 3.53 |
| irr4 p200000_d10 | clean | 7.85 | 5.52 (0.26) | 1.21 | 7.85 (0.01) | 5.08 |
|  | combined | 7.91 | 4.22 (0.39) | 3.44 | 7.91 (0.04) | 7.47 |
| patchs p200000_d10 | clean | 13.59 | 2.93 (0.69) | 1.98 | 8.33 (0.43) | 5.58 |
|  | combined | 13.36 | 3.30 (0.76) | 4.04 | 7.27 (0.44) | 5.94 |

The p200000_d10 onset packets at J40 (mean gap, dB) go from 25.3 (irr4) and 29.9–30.0 (patchs) to:
- at SNR 25: 21.6 / 19.7 and 16.1 / 15.0 (clean / combined); max SINR 12.1 / 13.2 and
  10.4 / 11.0;
- at SNR 30: 25.1 / 24.9 and 24.5 / 24.1; max SINR 20.4 / 21.2 and 18.8 / 18.8.

At J10 and J20, F1 never switches at SNR 25 or 30: the share is 0.00, except 0.03 in one cell.
The locked cells keep `gap_guard`'s 1.4–16.6 dB there, and max SINR is no better: 2.4–14.5 dB at
SNR 25 / 30. For example, locked2080_d50 irr4 J20 at SNR 30 gives guard+F3 14.96 and max SINR
14.50.

**Findings above SNR 20:**
1. **No false switches.** The margin is 0.74 dB at SNR 25 and 0.76 dB at SNR 30, the same as at
   SNR 20, and 0 of 147,744 packets switch at each. No change to T1 is needed, and no warning
   about false switching. The earlier limit ("the margin shrinks as SNR grows") is withdrawn:
   it was an extrapolation from SNR 5–20.
2. **Detection keeps weakening, as finding 2 predicts.**
   - At 25 / 30, F1 acts only at J40.
   - At SNR 30 it catches 1–4 % of the 10 ms pulse's onset packets on irr4 and 43–44 % on
     patchs.
   - Where it switches it gets max SINR, whose own loss grows with SNR at the rule's L (J40
     locked: 0.4–10.1 dB at 25–30, against 26–37 dB for `gap_guard`).
   - At J10–J20 the two methods are about equally poor at SNR 30, so the miss costs little
     against the alternative.
3. **For the GUI and the description,** the limit worth stating is about detection, not false
   switching. Above about SNR 20 only strong pulsed jammers that never reach a gap are caught,
   and max SINR's own loss grows. No option needs deciding, because the margin did not fail.

### Live spot-check

Six full shards were re-run with the switches acting at T1 = T2 = 2 dB, `block_max` (variants
guard+F3, +F1, +F1+F2; `results/fx/*_live.mat`, four chains, 10 min). `check_fx_live` (log
`results/logs/fx_check_live.log`) compares each with its measuring-pass twin and the stored
columns:

| Shard | Packets | Switches | Drops | Largest MER difference |
|---|---|---|---|---|
| irr4 locked2080_d50, SNR 20 | 12,960 | 6,036 | 0 | 0 dB |
| irr4 locked2080_d50_tail, SNR 5 | 12,960 | 0 | 0 | 0 dB |
| irr4 onset s20_j40 (W1) | 5,760 | 0 | 1,440 | 0 dB |
| patchs p20000_d10, SNR 20 | 12,960 | 415 | 11,088 | 0 dB |
| patchs p2000_d10, SNR 20 | 12,960 | 3,332 | 9,216 | 0 dB |
| patchs steady replay, SNR 0 | 13,392 | 0 | 0 | 0 dB |

That is 70,992 packets. Every F1 switch and F2 drop equals the offline decision, and every MER
equals the selected column bit for bit. So the tables above are what the code does.

### Files

| File | Role |
|---|---|
| `../agnostic_pilot/agnostic_beamformer.m` | Options `f1`, `f2`, `f3` (+ `f1_loading`, `f1_threshold_db`, `f1_statistic`, `f2_threshold_db`) for `gap_guard`; a third output, the fix log |
| `fx_design.m` | λ, minimum idle time, **T1 = 2 dB, T2 = 2 dB, `block_max`** (set once, with the margins in its header), the methods per pass, the two gap-tail settings |
| `fx_extras.m` | The contestants: `gap_guard`, `guard_f3m` (measuring), `guard_f3`, `guard_f3_f1`, `guard_f3_f1_f2`, `max_sinr_rule` |
| `fx_w5_shard.m`, `fx_w12_shard.m`, `fx_steady_shard.m` | The measuring and live passes, paired with the stored W5, W1/W2 and steady runs (checked per packet) |
| `analyze_fx.m` | `'calibrate'`: the statistics' distributions; `'score'`: the variants by exact per-packet selection, every table above |
| `check_fx_live.m` | Live pass against the offline selection: MER to 1e-4 dB and every decision exactly |
| `analyze_fx_snr.m` | F1 above SNR 20: the no-switch population at SNR 0–30, the cost of any switch, the targets at 25 / 30 (`fx_w5_shard` `snr_index` 3–4 and `fx_steady_shard` `snr_index` 4–5 run unpaired there) |
| `test_fx.m` | Synthetic checks, 7/7 PASS |
| `fx_run_chain.sh` | As `run_chain.sh`, for the fixes' job files (`results/fx_chain1..4.txt`, `results/fx_live1..4.txt`) |

---

## W6: the calculator's accuracy

The calculator computes the steering error from three knobs and the array alone:

    ε² = (1 − s/N) · v,   v = (π/180 · phase_rms)² + (ln10/20 · gain_rms_dB)² + 10^(σ_dB/10),
    s  = N Σ|c_n|⁴ / (Σ|c_n|²)²   (element power spread toward the signal; 1 = equal powers)

Monte Carlo (`loading_window/probes/leak_probe.m`'s definition): ε² = 1 − |c′t|² / (‖c‖²‖t‖²) per
direction × build, c the clean steering vector, t the build's. E1's pair set, 1× = 1°, 0.5 dB,
−30 dB, ℓ = 20°; ½× and 2× scale phase and gain and add 20 log10(scale) to σ. Columns: the
formula's and leak_probe's 3 builds' mean / median over directions (dB), their difference; and,
per direction, |formula − the Monte-Carlo mean over 20 builds| (median, p90 over directions).
`w6_eps_table(17)`, 57 min; `results/w6_eps_table_b20.mat`.

| Array | N | s | Scale | Formula mean / median | MC (3 builds) mean / median / p90 | Formula − MC, mean / median | Per direction vs 20 builds, median / p90 |
|---|---|---|---|---|---|---|---|
| irregular_array_4 | 8 | 1.01 | ½× | −30.0 / −30.0 | −30.0 / −29.5 / −28.4 | +0.01 / −0.50 | 0.33 / 0.60 |
| | | | 1× | −24.0 / −23.9 | −24.0 / **−23.5** / −22.4 | +0.07 / −0.44 | 0.35 / 0.61 |
| | | | 2× | −17.9 / −17.9 | −18.1 / −17.7 / −16.6 | +0.21 / −0.25 | 0.41 / 0.64 |
| patchs_with_monopoles | 6 | 4.85 | ½× | −34.1 / −36.5 | −33.8 / −35.7 / −30.2 | −0.36 / −0.84 | 0.33 / 0.67 |
| | | | 1× | −28.1 / −30.5 | −27.8 / **−29.6** / −24.1 | −0.35 / −0.89 | 0.36 / 0.71 |
| | | | 2× | −22.1 / −24.5 | −21.8 / −23.5 / −18.0 | −0.34 / −0.97 | 0.38 / 0.76 |
| irregular_array_3 | 11 | 1.01 | ½× | −29.8 / −29.8 | −31.0 / −31.1 / −29.1 | +1.19 / +1.27 | 0.13 / 0.36 |
| | | | 1× | −23.8 / −23.8 | −25.0 / −25.0 / −23.1 | +1.19 / +1.25 | 0.15 / 0.36 |
| | | | 2× | −17.8 / −17.8 | −19.0 / −18.9 / −17.1 | +1.21 / +1.17 | 0.19 / 0.40 |
| spacing0.6 | 16 | 1.06 | ½× | −29.7 / −29.7 | −30.8 / −31.1 / −29.9 | +1.09 / +1.46 | 0.29 / 0.36 |
| | | | 1× | −23.7 / −23.7 | −24.8 / −25.1 / −23.9 | +1.11 / +1.45 | 0.30 / 0.38 |
| | | | 2× | −17.6 / −17.6 | −18.8 / −19.1 / −18.0 | +1.17 / +1.42 | 0.38 / 0.45 |
| spacing0.6_disturbed3 | 16 | 1.53 | ½× | −29.8 / −29.8 | −31.0 / −31.0 / −30.0 | +1.23 / +1.19 | 0.29 / 0.48 |
| | | | 1× | −23.8 / −23.8 | −25.1 / −25.0 / −24.0 | +1.27 / +1.21 | 0.32 / 0.52 |
| | | | 2× | −17.8 / −17.8 | −19.1 / −19.0 / −18.2 | +1.37 / +1.26 | 0.39 / 0.60 |
| Monopoles | 14 | 1.31 | ½× | −29.8 / −29.8 | −30.3 / −30.5 / −28.9 | +0.50 / +0.72 | 0.25 / 0.35 |
| | | | 1× | −23.8 / −23.8 | −24.3 / −24.6 / −22.8 | +0.53 / +0.78 | 0.28 / 0.38 |
| | | | 2× | −17.8 / −17.8 | −18.4 / −18.7 / −16.9 | +0.60 / +0.91 | 0.36 / 0.48 |
| ManyDipoles | 20 | 1.17 | ½× | −29.7 / −29.6 | −30.5 / −30.3 / −30.0 | +0.89 / +0.65 | 0.42 / 0.54 |
| | | | 1× | −23.6 / −23.6 | −24.6 / −24.3 / −24.1 | +0.92 / +0.70 | 0.45 / 0.57 |
| | | | 2× | −17.6 / −17.6 | −18.6 / −18.3 / −18.1 | +0.98 / +0.73 | 0.51 / 0.64 |

(ε² in dB. Bold: the values the loading rule uses today, plan §8.)

**Reading.**
- **Per direction, the formula is within 0.13–0.51 dB (median) and 0.35–0.76 dB (p90) of the
  Monte Carlo averaged over 20 builds, on all 7 arrays at all three scales.** It is an expected
  value, so this is the right comparison.
- The +0.5 to +1.4 dB against leak_probe's mean on five arrays is the 3 fixed builds, not the
  formula: on irr3 the same formula is +1.2 dB from the 3 builds but 0.13 dB (median) from 20. The
  offset is the same at all scales because the builds are the same. One build's ε² spreads widely
  (the p90 is 2–6 dB above the median on patchs), so 3 builds cannot pin a mean to 1 dB.
- **On the two Milestone-8 arrays the formula's median is 0.44 dB (irr4) and 0.89 dB (patchs) below
  the Monte-Carlo median the rule uses today** (−23.9 vs −23.5; −30.5 vs −29.6). L = ε·N·SNR goes
  with ε, not ε², so the rule's L would be × 0.95 (irr4) and × 0.90 (patchs). patchs is the hardest
  case (s = 4.85: the elements' powers toward the signal differ a lot); its formula mean and median
  still bracket the MC's.
- The ε² scales as v: the 1× → 2× step is +6.0 dB in the formula and +5.9 to +6.4 dB in the MC.

Recommendation: the calculator may use the formula; its error is small against the spread of one
build. If the rewrite must reproduce today's loading numbers exactly (plan §8: L ≈ 54 / 20 at
SNR 20), keep the Monte-Carlo medians as the recorded constants for the two arrays and show the
formula's value beside them. The move (L × 0.95 / × 0.90, 0.2 / 0.45 dB) is small next to the
rule's own regret against the best L on E2 (irr4 median 1.3 dB, patchs 0.1 dB; notes 2026-11-26),
but it is in the wrong direction on irr4, where the rule already sits at the window's lower edge.
Not measured here: the MER cost of the formula's L; it was not asked and would need an E2 rerun.

---

## To regenerate

```matlab
% from m8_prework/, R2026a or R2020a (W0 needs R2026a + Compiler + PCT)
test_w12; test_w3_timeline; test_w4_score
% W0
cd w0_pool; mcc('-m', 'pool_smoke.m', '-o', 'pool_smoke', '-d', '../results/w0_build'); cd ..
% W1 + W2 (98 shards; or run_chain.sh, four chains)
for a = 1:2, for s = [1 2 4], w12_steady_shard(a, s); end, end
d = w12_design();
for a = 1:2, for st = d.studies, for c = 1:numel(d.cells.(st{1})), w12_shard(a, st{1}, c); end, end, end
analyze_w12
% W5 (84 shards; run as four run_chain.sh chains balanced by length: 1 h 42 min)
d5 = w5_design();
for a = 1:2, for k = 1:numel(d5.settings), for s = 1:2, w5_shard(a, k, s); end, end, end
analyze_w5
% W6
w6_eps_table(17)
% F1-F3 (178 measuring shards: fx_run_chain.sh m1..m4 results/fx_chain1..4.txt, 2 h 36 min)
test_fx
d5 = w5_design(); d12 = w12_design(); dx = fx_design();
for a = 1:2, for k = 1:numel(d5.settings) + numel(dx.tail_settings), for s = 1:2, fx_w5_shard(a, k, s, 'measure'); end, end, end
for a = 1:2, for st = {'onset', 'sparse', 'pulse', 'gapped'}, for c = 1:numel(d12.cells.(st{1})), fx_w12_shard(a, st{1}, c, 'measure'); end, end, end
for a = 1:2, for s = 1:3, fx_steady_shard(a, s, 'measure'); end, end
analyze_fx('calibrate')                                   % thresholds (now fixed in fx_design)
analyze_fx('score', dx.t1_db, dx.t2_db, dx.f1_statistic)
% live spot-check (results/fx_live1..4.txt), then
check_fx_live
% F1 above SNR 20 (44 unpaired shards: results/fx_snr_chain1..4.txt, about 1 h on four chains)
for a = 1:2, for s = 4:5, fx_steady_shard(a, s, 'measure'); end, end
for a = 1:2, for k = [1:6, 21, 16, 19, 20], for s = 3:4, fx_w5_shard(a, k, s, 'measure'); end, end, end
analyze_fx_snr
```
