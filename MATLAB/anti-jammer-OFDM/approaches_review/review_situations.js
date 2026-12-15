/* Approaches review: "which method for which situation". One verdict per
   situation x method, each with its number and the study it comes from.
   v: good (works), ok (works with a cost or a condition), bad (fails),
   na (not tested / cannot run). Numbers are medians unless stated.
   Sources: [E2] the loading study's packet cases, replayed by the preamble
   pilot (2026-12-02); [P1]-[P4] the client points 1-4; [STAT] the measured-band
   statistics study; [PRE] the preamble pilot's onset runs; [NB] the narrowband vs
   Wi-Fi comparison; [AG] the protocol-agnostic pilot (gap and spectral MVDR,
   2026-12-09, same E2 / E3 packets). [M10] and [M6] are milestone phases scored by output SINR in the
   pattern-level simulator, not by Wi-Fi MER (see review_earlier.js).
   extras: optional add-on / other-regime cards [key, v, num, why, src], shown in a
   second row so they never mix with the six main methods. */
const SITUATION_METHODS = ['none', 'dn', 'fix1', 'ms', 'gap', 'mvdr'];
const SITUATIONS = [
  { id: 'strong-clean', label: 'Strong jammer, well-calibrated hardware',
    detail: 'Jammer 40 dB above the noise, signal 5 or 20 dB above it, hardware exactly as the CST model.',
    v: {
      none:   ['bad',  '39–43 dB short', 'The jammer passes straight through.', 'E2'],
      dn:     ['ok',   '3–4 dB short', 'Its null is built at the carrier; the jammer tone sits 3.28 MHz away (beam squint). At 60 dB above the noise it is 22–26 dB short.', 'E2, STAT'],
      fix1:   ['good', '0.0 dB short', 'Places the null at the tone’s own frequency. Worst angle pair 0.9 dB short.', 'STAT'],
      ms:     ['good', '0.0–0.2 dB short', 'Learns the jammer from the received data.', 'E2'],
      gap:    ['good', '0.0 dB short', 'Learns the jammer only from the silence before each packet, so its covariance holds no signal to cancel.', 'AG'],
      mvdr:   ['good', '0.0–0.2 dB short', 'Learns the jammer from the data and measures the signal direction.', 'E2'],
    },
    extras: [
      ['notch', 'ok', '+0.02 to +9.4 dB SINR', 'An add-on to any spatial method: it removes only what the null leaves. Little on an array with spare elements (8-element line array), +9.4 dB on the 6-element patchs array. Pattern-level simulator.', 'M10'],
    ] },
  { id: 'strong-cal', label: 'Strong jammer, realistic calibration error',
    detail: 'Jammer 40 dB above the noise; every element off by about 1° phase and 0.5 dB gain, plus a −30 dB pattern ripple (the "combined point" of point 2).',
    v: {
      none:   ['bad',  '39–42 dB short', 'No null at all.', 'E2'],
      dn:     ['bad',  '15–17 dB short', 'A null placed from the model is only as deep as the calibration; the leak grows dB for dB with the jammer.', 'E2, P2'],
      fix1:   ['bad',  'up to 24 dB short', 'Same model-based null. It loses 3 dB already at 0.06–1.8° RMS phase error, depending on array and jammer.', 'P2'],
      ms:     ['ok',   '0.3–3.5 dB short', 'Its null follows the real hardware, but it takes the signal direction from the model and cancels part of the signal.', 'E2'],
      gap:    ['good', '0.0–0.8 dB short', 'The jammer null follows the real hardware and there is no signal in its covariance to cancel. Worst cell 0.76 dB (irregular_array_4, SNR 20); 0.02 dB with ideal gap timing.', 'AG'],
      mvdr:   ['good', '0.0–0.2 dB short', 'Measures the signal direction on the actual hardware every packet, so there is nothing to cancel by mistake.', 'E2'],
    },
    extras: [
      ['spectral', 'good', '0.0–0.4 dB short', 'Learns a narrowband jammer from its own frequency bins with the signal subtracted; needs no gaps. Works once the jammer stands above the signal in its bins.', 'AG'],
    ] },
  { id: 'moderate-cal', label: 'Moderate jammer, strong signal, realistic calibration',
    detail: 'Jammer 5–10 dB above the noise, signal 20 dB above it, with the combined calibration error.',
    v: {
      none:   ['bad',  '5.6–12.5 dB short', 'A moderate tone still costs a lot of MER.', 'E2'],
      dn:     ['good', '0.0–0.2 dB short', 'A weak jammer needs only a shallow null, which the calibration allows.', 'E2'],
      fix1:   ['good', 'as detect & null', 'Matches detect & null wherever the jammer is weak.', 'P1, P2'],
      ms:     ['bad',  '5.7–6.9 dB short', 'No loading works here: the signal leak and the jammer sit at the same level (the "closed band").', 'E2'],
      gap:    ['good', '0.0–0.2 dB short', 'No signal in its covariance, so the loading stays at the noise level and the moderate jammer is nulled. No training field needed.', 'AG'],
      mvdr:   ['good', '0.0–0.3 dB short', 'No signal in its covariance, so the loading can stay at the noise level.', 'E2'],
    },
    extras: [
      ['spectral', 'bad', 'up to 12.4 dB short', 'A jammer weaker than the signal in its frequency bins is not found, so the beam stays plain: no better than no nulling here (SNR 20, jammer 5–10 dB).', 'AG'],
    ] },
  { id: 'weak-signal', label: 'Weak signal (5 dB above the noise)',
    detail: 'Signal 5 dB above the noise at each element, jammer anywhere from −5 to 40 dB above it; clean or calibrated hardware.',
    v: {
      none:   ['bad',  'up to 42 dB short', '', 'E2'],
      dn:     ['ok',   '0.0–1.8 dB, but 3–17 dB at 40 dB', 'Fine against weak and moderate jammers; the strong-jammer leak remains.', 'E2'],
      fix1:   ['good', '0.0–0.1 dB at 5/5', 'Equal to detect & null at weak jammers; fixes the strong-jammer squint on clean hardware.', 'P1'],
      ms:     ['ok',   '0.0–1.9 dB short', 'A weak signal has little to cancel; the rule sets a light loading.', 'E2'],
      gap:    ['good', '0.0–0.3 dB short', '', 'AG'],
      mvdr:   ['good', '0.0–0.3 dB short', 'Training is still accurate at 5 dB SNR (160 samples).', 'E2'],
    } },
  { id: 'onset', label: 'A jammer switches on',
    detail: 'Jammer 20 or 40 dB above the noise appears; average gap over its first 10 packets, weights applied to the packet they were formed from.',
    v: {
      none:   ['bad',  '19–41 dB short', '', 'PRE'],
      dn:     ['ok',   '0.1–0.2 dB at 20 dB; 4 dB at 40 dB', 'Nulls from the first packet, but keeps its steady-state losses: beam squint against a strong tone, 2–17 dB more with calibration error.', 'PRE, P3'],
      fix1:   ['good', 'within 3 dB on packet 1', 'Nulls from 2–6 samples.', 'P3'],
      ms:     ['bad',  '0.5–8 dB short', 'Waits for its memory to lift the jammer above the loading: 6–44 packets to settle at 20 dB (loading 30).', 'PRE, P3'],
      gap:    ['ok', '0.1–1.0 dB; 3.8 dB in one cell', 'Its gap detector measures power through the previous weights, which do not yet null the new jammer. Against a 40 dB jammer on irregular_array_4 with calibration error it needs 8 packets to settle; with ideal gap timing, 0.0 dB.', 'AG'],
      mvdr:   ['good', '0.0–0.4 dB short', 'Right from the first jammed packet, in every case.', 'PRE'],
    } },
  { id: 'hop', label: 'The jammer hops to a new direction',
    detail: 'The jammer reappears somewhere else every 60 packets (5.3 ms). Share of jammed packets within 3 dB of the oracle.',
    v: {
      none:   ['bad',  '–', '', 'P4'],
      dn:     ['ok',   '100 % with the trigger', 'The delivered loop tracks only 31–54 % at 20 dB; the re-scan trigger + flush brings it to 100 %. At 40 dB it still misses ~46 % of hops (beam squint).', 'P4'],
      fix1:   ['good', '100 % with the trigger', '98 % if the receiver can only apply weights from the previous packet.', 'P4'],
      ms:     ['ok',   '45–97 % with the trigger', 'The flush helps (irregular_array_4, loading 30: 68 → 93 %), but a loading that is wrong for the array caps it: 45 % on patchs_with_monopoles at loading 30, 95–97 % at the rule.', 'P4'],
      gap:    ['na', 'not tested', 'Expected to behave as at a switch-on after each hop; not simulated.', ''],
      mvdr:   ['na',   'not tested', 'Expected to follow at once (no angle memory), but not simulated yet.', ''],
    },
    extras: [
      ['notch', 'good', '+5.5 dB SINR, 96.8 → 99.6 %', 'Against a jammer that hops in frequency and switches on and off: the notch re-locks within one step of a hop and covers the spatial loop\u2019s re-acquisition. Pattern-level simulator.', 'M10'],
    ] },
  { id: 'pulsed', label: 'Pulsed or low-duty jammer',
    detail: 'Short pulses (5 or 352 µs) at duty cycles down to 1 %.',
    v: {
      none:   ['bad',  '–', '', 'P3'],
      dn:     ['good', 'held null', 'The null outlives each pulse by 6–14 ms; 5 µs pulses are nulled at any duty.', 'P3'],
      fix1:   ['good', 'within 0.2 dB', '', 'P3'],
      ms:     ['bad',  '7–17 dB short', 'The pulses are diluted in its memory (20 dB jammer, 10 % duty, loading 30).', 'P3'],
      gap:    ['na', 'open risk', 'A pulse that misses the gaps is never learned, and the detector may take a pulse-free stretch of packet for silence. Not tested.', ''],
      mvdr:   ['na',   'open risk', 'A pulse that misses the 8 µs training field is not seen by that packet’s training. Not tested.', ''],
    } },
  { id: 'no-sweep', label: 'Array without a measured frequency sweep',
    detail: 'Only a one-frequency pattern model is available for the array.',
    v: {
      none:   ['na',   '–', '', ''],
      dn:     ['bad',  '22–26 dB short', 'At 60 dB above the noise: its null misses the tone.', 'STAT'],
      fix1:   ['bad',  '13–22 dB short', 'Built on the one-frequency model and run on the real band, against a jammer 40 dB above the signal.', 'STAT'],
      ms:     ['good', 'unaffected', 'Needs only the signal direction, no band model.', 'STAT'],
      gap:    ['good', 'unaffected', 'Needs only the signal direction, as max SINR.', ''],
      mvdr:   ['good', 'unaffected', 'Needs no patterns at all.', 'E2'],
    } },
  { id: 'main-beam', label: 'Jammer inside the main beam',
    detail: 'The jammer is within half a beamwidth of the wanted signal (the guard sector: 10–15° on irregular_array_4, 27–38° on patchs_with_monopoles). Out of scope for every spatial method.',
    v: {
      none:   ['bad',  'passes', 'The beam points at the jammer too.', ''],
      dn:     ['bad',  'out of scope', 'A null there would remove the wanted signal with the jammer.', ''],
      fix1:   ['bad',  'out of scope', 'As detect & null.', ''],
      ms:     ['bad',  'out of scope', 'No spatial weights can separate two sources in the same direction.', ''],
      gap:    ['bad', 'out of scope', 'As max SINR: the limit is the geometry.', ''],
      mvdr:   ['bad',  'out of scope', 'As max SINR: the limit is the geometry, not the method.', ''],
    },
    extras: [
      ['notch', 'good', '0.0 → 27.9 dB SINR', 'Removes the tone by frequency, whatever its direction: 0 → 99.9 % of the time above threshold. Costs a wideband signal about 1 % of its power (0.06 dB for a 200 kHz notch). Needs a narrowband jammer. Pattern-level simulator, patchs_with_monopoles.', 'M10'],
    ] },
  { id: 'barrage', label: 'Wideband (barrage) jammer',
    detail: 'A noise jammer spread across the band instead of a single tone. SNR 20, jammer 20 or 40 dB above the signal, clean hardware, two arrays (patchs_with_monopoles, irregular_array_3).',
    v: {
      none:   ['bad',  '40–64 dB short', '', 'NB'],
      dn:     ['bad',  'up to 36 dB short', 'A null at one frequency cannot cover the band: 16–36 dB short on the 11-element array, up to 11 dB on the 6-element one.', 'NB'],
      fix1:   ['bad',  'up to 39 dB short', 'There is no single tone frequency to aim at; its "peak" is a random frequency in the band.', 'NB'],
      ms:     ['good', '0.0–2.3 dB short', 'The covariance holds the jammer across the band; one weight vector nulls it nearly everywhere.', 'NB'],
      gap:    ['na', 'not tested', 'Expected to work like max SINR without the self-cancellation (the gap holds the jammer across the band); not simulated.', ''],
      mvdr:   ['na',   'not tested', 'Expected to behave like max SINR without the self-cancellation; one weight vector across the band limits the depth.', ''],
    },
    extras: [
      ['fix2', 'good', '0.0–0.7 dB short', 'Places nulls at several frequencies across the band (2 constraints here). Costs degrees of freedom: affordable on 11 elements, tight on 6.', 'NB'],
      ['notch', 'bad', 'cannot', 'A notch wide enough to cover the jammer removes the signal too.', 'M10'],
    ] },
  { id: 'narrowband-signal', label: 'Narrowband signal (not OFDM)',
    detail: 'The same tone jammer and arrays, with the wanted signal treated as narrowband: the receiver filters out anything off its frequency, so the tone sits on the signal\u2019s own frequency. Clean hardware, SNR 20.',
    v: {
      none:   ['bad',  '41–64 dB short', '', 'NB'],
      dn:     ['good', '0.0 dB short', 'With no bandwidth there is no beam squint: the carrier null is exact.', 'NB'],
      fix1:   ['good', '0.0 dB short', 'Same as detect & null when the tone is on the carrier.', 'NB'],
      ms:     ['good', '0.0–0.6 dB short', 'At loading 30 on clean hardware.', 'NB'],
      gap:    ['na', 'not tested', 'Runs with no waveform knowledge; not simulated.', ''],
      mvdr:   ['na',   'depends', 'Needs a known training sequence in the waveform.', ''],
    } },
  { id: 'no-preamble', label: 'Waveform without a known training field',
    detail: 'The protocol has no known preamble or pilots the receiver can use, or it is not known in advance.',
    v: {
      none:   ['good', 'runs', '', ''],
      dn:     ['good', 'runs', 'Needs no waveform knowledge, only the element samples and the patterns.', ''],
      fix1:   ['good', 'runs', 'Needs a narrowband jammer to find the tone, and a frequency sweep of the array.', ''],
      ms:     ['good', 'runs', 'Needs only the signal direction; no waveform knowledge.', ''],
      gap:    ['good', 'runs', 'Needs gaps in the wanted transmission (any half-duplex or bursty link) and the signal direction; nothing about the waveform.', 'AG'],
      mvdr:   ['bad',  'cannot run', 'It fits the known training symbols. Any known reference works (pilots, sync words, LTE/5G reference signals); with none it does not apply.', ''],
    } },
  { id: 'no-gaps', label: 'Continuous link with no gaps',
    detail: 'The wanted transmitter never pauses (a broadcast or a continuous carrier), so there is no silence to learn the jammer in.',
    v: {
      none:   ['good', 'runs', '', ''],
      dn:     ['good', 'runs', '', ''],
      fix1:   ['good', 'runs', '', ''],
      ms:     ['good', 'runs', 'With its known losses (closed band, onset, pulses).', ''],
      gap:    ['bad',  'cannot run', 'No silent stretch to learn from; it would fall back to max SINR.', ''],
      mvdr:   ['ok',   'if a reference exists', 'Runs wherever the continuous waveform carries known pilots or sync words.', ''],
    },
    extras: [
      ['spectral', 'ok', '0.0–0.4 dB vs a strong tone', 'Needs no gaps; finds a narrowband jammer above the signal\u2019s per-bin level, gives the plain beam below it.', 'AG'],
    ] },
  { id: 'no-samples', label: 'Only the combined output is available',
    detail: 'The receiver does not expose each element\u2019s samples, only the combined signal and a link-quality reading (SINR or EVM) after it.',
    v: {
      none:   ['good', 'runs', '', ''],
      dn:     ['bad',  'cannot run', 'Its direction scan needs the element samples.', ''],
      fix1:   ['bad',  'cannot run', 'As detect & null.', ''],
      ms:     ['bad',  'cannot run', 'Needs the element covariance.', ''],
      gap:    ['bad', 'cannot run', 'Needs the element samples.', ''],
      mvdr:   ['bad',  'cannot run', 'Needs the training symbols on each element.', ''],
    },
    extras: [
      ['bandit', 'ok', '2.8–4.3 dB short', 'Tries beams from a codebook built offline from the model, each with a null in a different sector, and keeps the one with the best reading. Above the 10 dB threshold 85–97 % of the time (99 % for the element-sample beamformer). Pattern-level simulator, one 20-element array.', 'M6'],
      ['spsa', 'bad', '2–14 dB short', 'Perturbs the weights and follows the reading. Needs about 1,000 readings to converge on a 20-element array, so it never caught up with a moving jammer.', 'M6'],
    ] },
  { id: 'compute', label: 'Compute per packet (88 µs)',
    detail: 'What each method must compute for every Wi-Fi packet.',
    v: {
      none:   ['good', 'none', '', ''],
      dn:     ['ok',   'MUSIC scan', 'A full scan took 58–118 ms on a desktop CPU: it must be scheduled (re-scan trigger) or accelerated.', 'P4'],
      fix1:   ['ok',   'MUSIC scan + FFT', 'As detect & null.', 'P4'],
      ms:     ['good', 'one 8×8 solve', '', ''],
      gap:    ['good', 'one 8×8 solve', 'Plus the power of a few 80-sample blocks for the gap detector.', ''],
      mvdr:   ['good', 'one 8×8 solve + fit', 'A 160-sample least-squares fit and one small solve.', ''],
    } },
];
const SOURCE_LABEL = {
  E2: 'loading study packets (E2), replayed in the preamble pilot', P1: 'point 1: weak signal, weak jammer',
  P2: 'point 2: hardware pattern noise', P3: 'point 3: reaction time', P4: 'point 4: re-scan scheduler',
  STAT: 'measured-band statistics study', PRE: 'preamble pilot, onset runs',
  AG: 'protocol-agnostic pilot (gap and spectral MVDR on the same packets)',
  NB: 'narrowband vs Wi-Fi comparison (MER, clean hardware)',
  M10: 'milestone phase P10: frequency estimation + RF notch (output SINR, pattern-level simulator)',
  M6: 'milestone phases P3–P6: Mode S campaign (output SINR, pattern-level simulator)',
};

function renderSituations(chooser, panel, opts) {
  const { h, METHODS, swatch } = RV;
  const methods = (opts && opts.methods) || SITUATION_METHODS;
  const VLABEL = { good: 'works', ok: 'with a cost', bad: 'fails', na: 'not tested' };
  let current = SITUATIONS[0].id;
  const btns = SITUATIONS.map((sit) => {
    const b = h('button', { type: 'button', 'aria-pressed': String(sit.id === current) }, sit.label);
    b.addEventListener('click', () => { current = sit.id; btns.forEach((x, i) => x.setAttribute('aria-pressed', String(SITUATIONS[i].id === current))); draw(); });
    return b;
  });
  chooser.replaceChildren(...btns);
  function draw() {
    const sit = SITUATIONS.find((x) => x.id === current);
    const cards = methods.map((key) => {
      const [v, num, why, src] = sit.v[key];
      const srcText = src ? 'Source: ' + src.split(', ').map((x) => SOURCE_LABEL[x] || x).join('; ') : '';
      return h('div', { class: 'v' },
        h('div', { class: 'who' }, swatch(key), METHODS[key].short),
        h('span', { class: 'chip ' + v }, VLABEL[v]),
        h('div', { class: 'num' }, num),
        why ? h('div', { class: 'why' }, why) : null,
        srcText ? h('span', { class: 'src' }, srcText) : null);
    });
    const extras = (sit.extras || []).map(([key, v, num, why, src]) => {
      const srcText = src ? 'Source: ' + src.split(', ').map((x) => SOURCE_LABEL[x] || x).join('; ') : '';
      return h('div', { class: 'v extra' },
        h('div', { class: 'who' }, swatch(key), METHODS[key].short),
        h('span', { class: 'chip ' + v }, VLABEL[v]),
        h('div', { class: 'num' }, num),
        why ? h('div', { class: 'why' }, why) : null,
        srcText ? h('span', { class: 'src' }, srcText) : null);
    });
    panel.replaceChildren(h('p', { class: 'note', style: { margin: '0 0 10px' } }, sit.detail), h('div', { class: 'verdicts' }, cards),
      extras.length ? h('p', { class: 'note', style: { margin: '14px 0 8px' } }, 'Add-ons and other regimes (section "Earlier studies"):') : null,
      extras.length ? h('div', { class: 'verdicts' }, extras) : null);
  }
  draw();
}
