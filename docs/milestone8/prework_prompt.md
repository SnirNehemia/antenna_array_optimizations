# Prompt for the Milestone 8 pre-work session `[M8-PRE]`

Paste everything below the line into a new session in this repository.

---

You are doing the pre-work for the Milestone 8 anti-jam deliverable, which is due 28 December 2026.
This session measures and settles what must be known before the deliverable's interface is
frozen on **Friday 18 December**. It does **not** build the deliverable. That happens later in
another session, in `Milestone 8/`, as a clean rewrite that must reproduce the numbers you record here.

**Read first:**
- `docs/milestone8/plan.md`, especially sections 1, 2 and 8. The decisions in section 1 are the user's and are settled.
- `MATLAB/anti-jammer-OFDM/agnostic_pilot/README.md`: gap MVDR, the gating study, `gap_edge` and `gap_flush`.
- The top four entries of the `docs/notes.md` session log.
- `docs/progress_2026-12/anti_jam_visual.html`: the plan the customer approved.

**Rules:**
- Follow `CLAUDE.md`: ask before assuming, and describe each new piece in 2–4 sentences and wait for approval before coding it.
- Code must run on base MATLAB R2020a (rewrite brief, trap 7). The Parallel Computing Toolbox is installed here (R2026a) and may be used to *run* shards, but no deliverable code may depend on it.
- **Never edit an algorithm file while a run is in flight** (rewrite brief, trap 3).
- Every gate asserts finite SINR and finite weights, not only that the run completed (trap 1).
- Ask the user whether to commit the untracked research work before you edit anything. `git status` shows about 25 untracked files under `MATLAB/anti-jammer-OFDM/`.
- Put new code in a new self-contained folder, `MATLAB/anti-jammer-OFDM/m8_prework/`, with its own README and a gitignored `results/`. New detector modes may go into `agnostic_pilot/agnostic_beamformer.m`, as earlier modes did, provided its tests still pass (9/9, gating 3/3).
- The session log entry in `notes.md` uses the tag `[M8-PRE]`.
- **No deep dives.** The user's decision 5 is: measure, document, and *recommend* a fix if one is needed. Do not implement fixes for anything W5 finds. The user decides after seeing the results.

**What the gap detector may know.** Write this into the README and enforce it in the code. The algorithm may use only:
- the buffer's samples;
- the array model;
- the buffer framing, which runs from the end of the previous packet to the end of this packet (perfect packet timing, approved scope);
- configured link properties, namely the minimum idle time before a packet.

It must not use the simulator's actual gap length. Today `gap_flush` takes `n_gap_blocks` from the simulator's gap. In W1/W2, the "gap blocks" of a buffer are its first *configured minimum idle time* of samples, and W5 includes one check where the actual gap is longer than that minimum.

## Work items, in this order

**W0: compiled parallel pool (30 min).**
1. Compile a tiny function with `mcc` (R2026a at `D:\MATLAB`) that starts `parpool('Processes', 2)`, runs a `parfor` and a `parfeval` with `afterEach` progress callbacks, and prints timings.
2. Run the exe and record:
   - whether it works;
   - the pool start time;
   - the Runtime add-ons `requiredMCRProducts.txt` lists;
   - the exe size.

   If it fails, stop and tell the user: decision 11 depends on it.

**W1: the safer gap detector, `gap_guard`.** It is `gap_edge` plus one rule. On a *suspicious* packet (more than 50 % of the packet's blocks taken as silent), R_in is updated from that buffer's gap blocks only, never from its packet blocks, and the old R_in is never discarded. Its gap blocks are the first minimum-idle-time samples. Then:
- Re-run the gating study (`gating_design` / `gating_shard`: sparse, pulse and onset; 56 shards; ~2.2 h on 4 chains last time) with `gap_guard` added.
- Replay the 48 steady E2 cells of the pilot (`agnostic_steady_shard`).

The targets to compare against:

| Case | Reference result |
|---|---|
| Onset on the on-segment, irr4, combined hardware, SNR 20, J30–50 | `gap_flush` 0.11–0.15 dB, `gap_edge` 0.55–0.95 dB |
| Sparse | `gap_edge`: ≤ 0.37 dB at J40; 1.5 dB at patchs J20 q = 0.1. `gap_flush` lost 37–42 dB at J40, q = 0.1–0.5 |
| Pulse | ≤ 0.03 dB |
| Steady | ≤ 0.30 dB in 47 of 48 cells |

Report `gap_guard` against all of these.

**W2: fallback to max SINR.** The approved flow chart says gap MVDR falls back to max SINR by itself when a buffer has no quiet time. Propose the test and wait for approval before coding. My suggestion:
- Compare the power of the buffer's head (the minimum idle time) with its busy tail, at the previous weights' output.
- Below a contrast threshold tied to the detector's 3 dB, the buffer counts as "no gap". This packet's weights then come from max SINR at the rule, and R_in is not updated from the buffer.
- Max SINR keeps its own covariance, updated every packet, so it is warm when needed.

Before the null forms, a strong jammer makes the head and tail equal, so this fallback may also remove the onset tail without W1. So **run W1 and W2 as a 2 × 2**: {`gap_edge`, `gap_guard`} × {fallback off, on}. Validate:
- a continuous link (signal always on, no gap) must fall back on every packet;
- gapped links at port SNR {0, 5, 20} × the gating JNRs must not, and the false-fallback rate is reported;
- onset behaviour on the onset cells.

Pick the threshold from the data and explain it in one sentence. Max SINR's loading follows the rule, L = ε·N·SNR, with ε² at 1× of −23.5 dB (irr4) and −29.6 dB (patchs).

**W3: simulator on one continuous timeline.** The pilot's `scheduled_gap_source` only allows pulse periods that divide the gap. Build a link timeline that repeats [idle gap of G samples | packet], with these options:
- G configurable;
- a continuous-link option with no gap;
- a jammer gate as a pulse train (period, duty, start phase) on the same absolute sample clock;
- a jammer spectrum from `make_ofdm_scenario` (CW at any in-band offset, partial band [low, high], barrage).

Check, with paired random streams, that it reproduces the existing special cases exactly:
- a steady jammer = E2;
- a pulse with period = gap = `scheduled_gap_source`;
- per-packet on/off = `make_pulsed_scenario` `packet_pulse`.

**W4: one scorer for every jammer.** Today's closed-form MER (`predict_cw_mer_db`, `predict_gated_cw_mer_db`, `cw_mer_batch_db`) is CW-only. Generalise it to any list of spectral lines and to a gate within the packet. Also provide:
- output SINR over the band (capacity-equivalent, `2^mean(log2(1+SINR)) − 1`);
- the no-jammer reference, the best beam at zero jammer power;
- the plain beam;
- the 8-rate 802.11a/g table (MER ≥ 5 / 8 / 10 / 13 / 16 / 19 / 22 / 25 dB → 6 / 9 / 12 / 18 / 24 / 36 / 48 / 54 Mb/s), as both the per-packet rate averaged over packets and the rate at the median MER.

Checks:
- one CW line equals the existing closed form to within 1e-6 dB;
- barrage and partial band agree with demodulated MER under ideal equalisation within a stated tolerance.

**W5: validation grid for the new jammer settings.** Propose the grid with a compute estimate and wait for approval; aim for ≤ 8 h on this machine. My suggestion:

| Dimension | Values |
|---|---|
| Arrays | both swept arrays, measured band |
| Hardware | clean and combined 1× |
| Port SNR | 5, 20 |
| Port JNR | 10, 20, 40 |
| Pairs and seeds | E3's 8 pairs × 3 seeds |
| Methods | the W1/W2 winner, max SINR at the rule, oracle, plain beam, no-jammer reference |
| Spectrum (continuous jammer) | CW between subcarriers (+3.28 MHz, the reference), CW on a subcarrier, CW outside the occupied ±8.1 MHz but inside ±10 MHz, partial band 5 MHz wide at centre and at an edge, barrage |
| Timing (CW +3.28 MHz) | period {8 µs (shorter than the gap), ≈104 µs (gap + packet), ≈1 ms (the memory horizon), ≈10 ms} × duty {0.1, 0.5, 0.9}, random start phase per seed |
| Longer gap | one cell where the actual gap is 2× the configured minimum |

Score with W4. Report the median gap to the oracle and to the no-jammer reference. Wherever something fails, state:
- the mechanism, traced per packet as in the gating study;
- a recommended fix, as a proposal with its cost. Do not implement it.

**W6: calculator accuracy.** Using `loading_window/probes/leak_probe.m`, tabulate the formula ε² = (1 − s/N)(phase² + gain² + σ²) against the Monte-Carlo ε² on all 7 arrays at ½×, 1× and 2× of the combined point. The calculator will quote this as its own accuracy.

## When you finish

1. Write `m8_prework/README.md`: what was built, every table, the assumptions, and how to regenerate.
2. Add the `[M8-PRE]` entry to `docs/notes.md`.
3. Update section 8 of `docs/milestone8/plan.md` with the numbers the rewrite must reproduce.
4. Close with a short summary to the user that lists the **decisions needed**:
   - which gap variant ships, and with or without the fallback;
   - the fallback threshold;
   - each limit W5 found, with its recommended fix;
   - anything in plan section 7 the results bear on.
5. Then tell the user to return to the Milestone 8 packaging session.
