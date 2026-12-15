# `approaches_review/`: the three review pages of the anti-jam approaches

Built 2026-12-02 for the algorithm-recommendation meeting. Reads the result files of the
earlier studies, the preamble pilot and the protocol-agnostic pilot (`../agnostic_pilot/`),
changes none of them, and writes six
self-contained pages to `docs/anti-jammer-OFDM/`:

| Page | Reader | Content |
|---|---|---|
| `approaches_overview.html` | the client's manager | no equations; recommendation, one entry per approach, situation chooser, live toy demo, measured bars, onset strip, proposed tool |
| `approaches_deep_dive.html` | the client's engineers | mechanisms and equations, live toy model, loading-window calculator, measured explorers (steady, onset, calibration tolerance, scheduler), situations, limits |
| `approaches_deep_dive_internal.html` | us only | the deep dive plus definitions, traps and dead ends, ranked open risks, likely questions, code and result pointers. **Do not send it to the client.** |
| `approaches_brief.html` | the client's manager, 5–10 min | added 2026-12-11: the recommendation, what we did in one paragraph, the two-knowledge grid, the delivered methods explained, a gap-learning timeline, two measured bar charts, one line on each method not chosen, open points and five questions |
| `approaches_brief_internal.html` | us only, pre-meeting refresher | the 30-second pitch, the mechanism with equations, the stack with exact settings, numbers to have at hand, why each other method lost, where the case is thin, hard questions. **Do not send it to the client.** |
| `approaches_algorithms.html` | anyone, ~8 min | added 2026-12-11: all 16 algorithms written (milestone and OFDM), with status, when to use, textbook origin and what we added; plus the evaluation tools |

## Files

| File | Role |
|---|---|
| `extract_review_data.m` | Collects the measured numbers: the 48 steady cells of both pilots (paired by cell; gap / spectral columns from `agnostic_pilot.json`), median onset series per packet (both pilots + E3's L_rule), point 2's phase-tolerance curves, point 4's track scores. Medians over stored runs only |
| `build_reviews.m` | Fills the templates with the shared CSS/JS and the data; writes the three pages (and, given a folder, the unwrapped copies that claude.ai artifacts take) |
| `overview_template.html`, `deep_dive_template.html`, `brief_client_template.html`, `brief_internal_template.html`, `algorithms_template.html` | Page sources. Blocks between `<!--INTERNAL-->` and `<!--/INTERNAL-->` appear only in the internal page |
| `review_common.css`, `review_common.js` | House style of the OFDM reports, method colours, chart helpers, and the toy model (8-element line array, exact covariance + one simulated 160-sample L-LTF block + one 320-sample silent gap for gap MVDR) |
| `review_situations.js` | The situation x method verdicts, each with its number and source tag; six main columns (gap MVDR added 2026-12-10); dashed add-on cards for the notch, fix 2, Mode S and spectral MVDR |
| `review_earlier.js` | Hand-copied numbers of the three earlier studies: RF notch (M10, milestone P10), Mode S (M6, P3–P6), narrowband vs Wi-Fi (NB). M10 and M6 are output SINR from the pattern-level simulator, not MER |

## To regenerate

```matlab
addpath approaches_review
build_reviews                    % repository pages only
build_reviews('some/folder')     % also the unwrapped copies for publishing
```

The toy model is a teaching aid: it reproduces the mechanisms, not the studies'
numbers. The numbers in the verdict cards are hand-copied from the reports and the pilot
(source tags E2, P1–P4, STAT, PRE, AG); recheck them if a study is re-run.
