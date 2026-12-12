# Room-optimization — array beamforming in a multipath room

Customer request: steer an antenna array **optimally in a small multipath room**
(no jammer), for the best received signal. The customer supplied a 3GPP TR 38.901
room channel model and asked how to solve it.

**Status:** stage 1 (narrowband) is built, validated and run.
- **Settled:**
  - the array is on the user's device; arrays `spacing0.6` and `irregular_array_4`;
  - 2.4 GHz; the device sees only its own samples;
  - orientations face-up and upright facing +x;
  - LOS = CDL-D, NLOS = CDL-A;
  - MATLAB.
- **Next:** stage 2 (52 Wi-Fi subcarriers).

| Path | What |
|---|---|
| `stage1_narrowband_findings.md` | **Results so far.** Headline numbers and what they mean |
| `room_optimization_proposal.html` | Customer-facing proposal, published at https://claude.ai/artifact/R1hE7Hm6ywenR6wm9pcRvx (private until shared). Predates the stage-1 results. |
| `request_analysis.md` | Internal notes: decisions, array inspection, reuse map, traps |
| `matlab/` | The implementation. Its README covers how to run it, the gates (G1–G6) and the limitations |
| `results/<timestamp>_narrowband/` | Run outputs: summary CSV, raw draws, figures |
| `customer_docs/` | The customer's files, unmodified |
| `checks/` | `room_geometry.py` (geometry and link-budget numbers), `inspect_arrays.m` (array inspection), `export_tdl_fixture.py` plus `fixtures/` (the customer's profiles, as gate G1's ground truth) |
| `notes.md` | Session log for this sub-project |

All code and documents for this sub-project live in this folder.
