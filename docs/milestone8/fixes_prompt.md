# Milestone 8 pre-work, part 2: fixes F1–F3 for gap MVDR `[M8-PRE]`

Written 2026-12-16. **Time box: results and a recommendation by the end of Thursday 17 Dec**, so
the interface freeze on Fri 18 Dec holds. Delivery is Mon 28 Dec. This is not a deep dive: each
fix gets one design, one threshold pass, one verification run. A fix that fails its acceptance
checks is **dropped and documented as a limit**, not re-tuned.

## Read first

- `MATLAB/anti-jammer-OFDM/m8_prework/README.md`: W1/W2 findings, W5 findings 3–5, the trace
  table and "Recommended fixes (not implemented)" F1–F3. They are the spec for this task.
- `docs/milestone8/plan.md` §1 decisions 16–19 and §8 (the reference numbers).
- `CLAUDE.md` rules (ask before assuming; base MATLAB R2020a; `[MATLAB]` flags; no silent
  defaults), and the detector information rule at the top of the pre-work README: a method may
  use only the buffer's samples, the array model, the buffer framing and the configured
  minimum idle time. **Never** the simulator's gap length, the jammer schedule or any truth.

## The user's decisions (2026-12-16)

1. **`gap_guard` ships.**
2. **No automatic fallback.** A configured minimum idle time of 0 means a continuous link and
   selects max SINR. The `fallback` option stays in the research code for the record but is not
   a candidate and is not part of this work.
3. **Implement and verify F1 + F2 + F3** (this task).
4. The calculator uses the ε formula on every array (not this task).

## The fixes

All three go into `agnostic_pilot/agnostic_beamformer.m` as options of `gap_guard`, each with its
own switch, required fields and no defaults, so that every combination can be run. Keep
`test_agnostic_beamformer` (9/9), `test_gating` (3/3) and `m8_prework/test_w12` (12/12) passing,
and add synthetic checks for each fix.

- **F3. Always put the head into R_in.** The head is the configured minimum idle time, which is
  guaranteed signal-free, so the power detector need not choose its blocks. Expected: identical
  to `gap_guard` wherever the edge rule already took the head; closes the blind spot of a pulse
  that covers only the gap's last blocks. Verify with a locked run whose pulse sits in the gap's
  last blocks (construct the phase) and confirm the steady replay is unchanged.
- **F1. Check that the gap weights null what is in the packet.** Per packet, compare the output
  power on the packet samples under the gap weights with that under max SINR (whole-buffer
  covariance, the rule's L, its covariance kept every packet with the same λ). Both are
  distortionless toward the signal, so a ratio above a threshold T1 means something in the
  packet the gap weights do not null: use max SINR's weights for that packet.
  - **R_in keeps its normal `gap_guard` update whether or not F1 fires.** That is what keeps F1
    out of the fallback's sparse cycle (the fallback skipped the R_in update).
  - T1 must clear max SINR's own signal self-cancellation with hardware errors (several dB at
    SNR 20). Set it once from the measured ratio: its distribution on the steady and spectrum
    cells (no false switches) against the locked and onset packets. State the margin. A jammer
    weaker than the margin stays missed; report how weak.
- **F2. Drop a remembered null when the jammer is gone.** Test the head's power along R_in's
  jammer subspace against the noise floor; when the jammer is absent, use the no-jammer weights
  for this packet. Do not modify R_in itself, only this packet's weights. Threshold T2 set once
  from the measured statistic, with the margin stated.
  - Check the interaction: a jammer absent from the head but present in the packet (F2 drops the
    null) must then be caught by F1.

## Acceptance (per fix, judged on the cumulative variants)

Run cumulative variants, e.g. `guard+F3`, `guard+F3+F1`, `guard+F3+F1+F2`, paired with the stored
runs (same seeds), so each fix's contribution can be read off.

- **No regression** (against the stored `gap_guard` numbers, same seeds):
  - steady replay: still 48 of 48 within 0.30 dB at SNR 5 / 20, and 24 of 24 at SNR 0;
  - W5 spectrum settings, `gap640`, fast pulses (period 160 / 2000) and duty 0.9: each cell's
    median within 0.05 dB of `gap_guard`, or the difference reported and explained;
  - the onset, sparse (q > 0) and gapped-link studies: no cell worse by more than 0.05 dB;
  - F1's switch rate on the steady cells (false switches) reported; the target is 0.
- **Targets:**
  - F1: the locked cells (`locked2080_d10/d50`) from 1.4–36.5 dB to about max SINR's loss
    (0–6.4 dB); the onset-after-forgetting packets of `p200000_d10` toward the trace's "onset at
    the oracle" column (0.17–0.47 dB on irr4).
  - F2: the held-null cells toward the trace's "no-jammer at the oracle" column (patchs
    `p20000_d10` J40 1.34 → ~0.00, J20 1.46 → ~0.30).
- Report how F1 changes the SNR-independence check (`gap_guard`'s gap to the oracle is identical
  at SNR 5 and 20 in all 252 cell pairs): once max SINR's weights are used, the signal enters.
- Keep both rate measures (mean per-packet rate and rate at the median MER) in the tables.

## Compute

Budget about 4 h on four chains, at most. Re-run only the new columns and reuse the stored
references and oracles where pairing allows (check the pairing as before). Suggested set: the six
steady-replay shards; the W5 shards for the locked, p20000, p200000 and a sample of the spectrum
and fast-pulse settings; the onset, sparse and gapped-link shards of the W1/W2 studies. If the
full W5 grid fits the budget with only the new columns, run it all. Finite assertions on every
output; no code edits while runs are going.

## Finishing

1. Add a section "F1–F3" to `m8_prework/README.md` with every table, the thresholds and margins,
   and the per-fix verdict: **adopt** or **drop and document the limit**.
2. Update `docs/milestone8/plan.md` §8 with the new reference numbers for the adopted variant.
3. Add an addendum to the `[M8-PRE]` entry in `docs/notes.md` (or a new `[M8-PRE]` entry).
4. Do not commit; ask the user.
5. Close with a short summary: which fixes are adopted, T1 / T2 and their margins, the limits
   that remain, and anything the user must decide. Then tell the user to return to the planning
   session to pack up Milestone 8.
