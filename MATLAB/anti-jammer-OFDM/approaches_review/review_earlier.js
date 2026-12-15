/* Approaches review: the earlier studies outside the Wi-Fi loading campaign.
   Hand-copied from their stored results; recheck if a study is re-run.

   EARLIER.notch  [M10] milestone phase P10, jammer carrier-frequency estimation
                  + RF notch. Pattern-level snapshot simulator, scored by output
                  SINR (dB). patchs_with_monopoles, total pol, 6 elements, J/N 20 dB,
                  fs 24 MHz, K 128, 200 kHz notch. Source: antijam_milestone_plan.md
                  P10 "Measured", results/freq_notch_demo/.
   EARLIER.modes  [M6] milestone phases P3-P6, Mode S (scalar SINR readout only)
                  against the Mode C covariance beamformer. Pattern-level simulator,
                  ManyDipoles (20 el, Theta pol, phi cut at theta = 90 deg), J/N 20 dB,
                  signal 3 dB, availability threshold 10 dB SINR, 5 seeds per
                  scenario. Source: results/antijam/2026-07-19_222223/kpi_table.csv.
   EARLIER.nb     [NB] narrowband vs Wi-Fi comparison (notes.md 2026-10-30): the
                  same CW jammer scored as a narrowband signal and as Wi-Fi OFDM,
                  plus a barrage (noise) jammer. Gap to the oracle in dB of MER; SNR
                  20, clean hardware, max SINR at loading 30. Source:
                  docs/anti-jammer-OFDM/cw_vs_ofdm_comparison.html (STUDY). */
const EARLIER = {
  notch: [
    { label: 'Jammer off the beam',              nullOnly: 23.6, withNotch: 33.0, availFrom: null, availTo: null },
    { label: 'Jammer inside the main beam',      nullOnly: 0.0,  withNotch: 27.9, availFrom: 0,    availTo: 99.9 },
    { label: 'Carrier hopping + on/off',         nullOnly: 28.4, withNotch: 34.0, availFrom: 96.8, availTo: 99.6 },
  ],
  modes: {
    scenarios: ['S1', 'S2', 'S3', 'S4', 'S5', 'S6'],
    scenarioLabel: { S1: 'static', S2: 'drift 2°/s', S3: 'drift + 10° jump', S4: 'power step +10 dB',
                     S5: 'drift + on/off', S6: 'off–on–off' },
    // availability (% of time SINR >= 10 dB) and mean oracle gap (dB), per scenario S1..S6
    cov:    { avail: [99.8, 97.5, 97.4, 99.7, 98.2, 99.9], gap: [1.33, 1.45, 1.46, 1.34, 0.87, 0.59] },
    bandit: { avail: [92.2, 86.2, 85.4, 92.1, 90.1, 97.2], gap: [3.35, 4.21, 4.26, 3.53, 3.83, 2.84] },
    spsa:   { avail: [15.4, 5.5, 6.8, 4.6, 62.6, 84.1],    gap: [10.36, 12.03, 12.25, 13.58, 6.06, 2.20] },
    oracleAvail: [99.9, 98.9, 98.8, 99.9, 99.0, 100.0],
  },
  nb: [
    {"a":"patchs","th":75,"jsr":20,"nb":{"none":40.85,"dn":0,"fix1":0,"fix2":0,"ms":0.05},"tone":{"none":42.03,"dn":0.37,"fix1":0.01,"fix2":0.84,"ms":0.2},"bar":{"none":40.5,"dn":0.2,"fix1":0.9,"fix2":0.47,"ms":0.23},"oracle":{"nb":25.8,"tone":26.7,"bar":26.3}},
    {"a":"patchs","th":75,"jsr":40,"nb":{"none":60.85,"dn":0,"fix1":0,"fix2":0,"ms":0.02},"tone":{"none":62.03,"dn":9.69,"fix1":0.01,"fix2":0.84,"ms":0.1},"bar":{"none":60.04,"dn":10.84,"fix1":14.6,"fix2":0.01,"ms":2.28},"oracle":{"nb":25.8,"tone":26.7,"bar":25.9}},
    {"a":"patchs","th":90,"jsr":20,"nb":{"none":41.39,"dn":0,"fix1":0,"fix2":0,"ms":0.06},"tone":{"none":42.57,"dn":-0.02,"fix1":-0.04,"fix2":0.74,"ms":0.19},"bar":{"none":41.36,"dn":0,"fix1":0.04,"fix2":0.74,"ms":0.03},"oracle":{"nb":24.9,"tone":25.8,"bar":25.8}},
    {"a":"patchs","th":90,"jsr":40,"nb":{"none":61.39,"dn":0,"fix1":0,"fix2":0,"ms":0.02},"tone":{"none":62.57,"dn":1.63,"fix1":-0.04,"fix2":0.74,"ms":0.03},"bar":{"none":60.76,"dn":1.83,"fix1":3.98,"fix2":0.14,"ms":1.34},"oracle":{"nb":24.9,"tone":25.8,"bar":25.1}},
    {"a":"irr3","th":75,"jsr":20,"nb":{"none":42.32,"dn":0,"fix1":0,"fix2":0,"ms":0.55},"tone":{"none":43.66,"dn":14.15,"fix1":0.15,"fix2":0.47,"ms":0.49},"bar":{"none":42,"dn":15.91,"fix1":17.36,"fix2":0.05,"ms":0.82},"oracle":{"nb":37.1,"tone":38,"bar":37.7}},
    {"a":"irr3","th":75,"jsr":40,"nb":{"none":62.32,"dn":0,"fix1":0,"fix2":0,"ms":0.56},"tone":{"none":63.66,"dn":33.98,"fix1":0.15,"fix2":0.47,"ms":0.49},"bar":{"none":61.95,"dn":35.75,"fix1":37.19,"fix2":0,"ms":0.91},"oracle":{"nb":37.1,"tone":38,"bar":37.6}},
    {"a":"irr3","th":90,"jsr":20,"nb":{"none":44.32,"dn":0,"fix1":0,"fix2":0,"ms":0.53},"tone":{"none":45.39,"dn":11,"fix1":0.14,"fix2":0.43,"ms":0.48},"bar":{"none":44.08,"dn":16.63,"fix1":18.83,"fix2":0.08,"ms":0.85},"oracle":{"nb":37,"tone":37.9,"bar":37.7}},
    {"a":"irr3","th":90,"jsr":40,"nb":{"none":64.32,"dn":0,"fix1":0,"fix2":0,"ms":0.54},"tone":{"none":65.39,"dn":30.63,"fix1":0.14,"fix2":0.44,"ms":0.47},"bar":{"none":64,"dn":36.47,"fix1":38.68,"fix2":0,"ms":1.26},"oracle":{"nb":37,"tone":37.9,"bar":37.6}},
  ],
  nbArray: { patchs: 'patchs_with_monopoles (6 el.)', irr3: 'irregular_array_3 (11 el.)' },
};
