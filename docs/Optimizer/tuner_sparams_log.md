# ManualWeightsTuner S-parameter work — implementation log

A running record of what was changed, how each change was tested, and what was learned along
the way. The plan of record is [`tuner_sparams_plan.md`](tuner_sparams_plan.md), approved
2026-12-11. Each stage ends in one commit on branch `tuner-sparams`, so any stage can be
reverted on its own (`git revert <hash>`).

| Stage | Plan WP | Commit | Status |
|---|---|---|---|
| 0 | Set-up (branch, this log, plan, reference data) | see below | done |

---

## Stage 0 — set-up (2026-12-11)

- Branch `tuner-sparams` created from `antijam-clear` @ `f70befa`. `ManualWeightsTuner.m` and
  `load_element_patterns.m` are identical to `main`, so the branch can be merged into either.
- Uncommitted work that was already in the tree (anti-jam OFDM files, the earlier parts of
  `docs/notes.md`) is **left out** of every commit on this branch. Only the files listed
  under each stage are staged.
- Reference data committed: `data/irregular_4_on_beast/` (11 `.ffs` + `.s11p`, same CST
  model) and `data/irregular_array_4/s_paramters.snp` (2-port; a negative test for the
  port-count check).
