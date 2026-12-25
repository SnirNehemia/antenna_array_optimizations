// Builds docs/milestone8/not_my_jam_deck.pptx: the delivery-day deck (customer-safe, with
// backup slides). Every number on it comes from the Milestone 8 pages or plan.md §8.
//
//   cd docs/milestone8/tools
//   npm install pptxgenjs@3            (once, anywhere on NODE_PATH)
//   set APPLY_THEME=<pptx skill>/scripts/apply_theme.js   (writes the theme colours)
//   node build_deck.js
//
// Without APPLY_THEME the deck opens with Office's stock theme colours.

const path = require("path");
const pptxgen = require("pptxgenjs");

const ROOT = path.resolve(__dirname, "..", "..", "..");
const FIG = (f) => path.join(ROOT, "Milestone 8", "docs", "figures", f);
const OUT = path.join(ROOT, "docs", "milestone8", "not_my_jam_deck.pptx");

const THEME = {
  name: "not_my_jam",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1B2631", lt1: "FFFFFF", dk2: "0E1A24", lt2: "EEF2F5",
    accent1: "1F6FB2",   // gap MVDR (the app's blue)
    accent2: "E07B24",   // max SINR (the app's orange)
    accent3: "C62F3B",   // the jammer
    accent4: "7D8791",   // the plain beam, quiet text
    accent5: "2E9E5B",   // the signal
    accent6: "5B4B8A",
    hlink: "1F6FB2", folHlink: "5B4B8A",
  },
};
const HEX = THEME.colors;

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE";            // 13.333 x 7.5 in
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "not_my_jam: anti-jam beamforming for packet links";
const C = pres.SchemeColor;
const W = 13.333;

// ---------------------------------------------------------------- layouts
const footer = (text) => [
  { text: { text, options: { x: 0.6, y: 7.0, w: 8, h: 0.3, fontSize: 10, color: C.accent4, margin: 0 } } },
];
pres.defineSlideMaster({
  title: "Title",
  background: { color: C.text2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.7, y: 2.0, w: 7.2, h: 1.3, fontSize: 54, bold: true,
      color: C.background1, fontFace: THEME.headFontFace, valign: "bottom", align: "left", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.7, y: 3.45, w: 7.0, h: 1.3, fontSize: 22,
      color: C.background2, valign: "top", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "meta", type: "body", x: 0.7, y: 6.2, w: 7.0, h: 0.5, fontSize: 14,
      color: C.accent4, margin: 0 }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "Content",
  background: { color: C.background1 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.13, h: 0.85, fontSize: 32, bold: true,
      color: C.text1, fontFace: THEME.headFontFace, valign: "middle", margin: 0 }, text: "" } },
    ...footer("not_my_jam · Milestone 8 · 28 December 2026"),
  ],
  slideNumber: { x: 12.23, y: 7.0, w: 0.5, h: 0.3, fontSize: 10, color: HEX.accent4, align: "right" },
});
pres.defineSlideMaster({
  title: "Backup",
  background: { color: C.background1 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.13, h: 0.85, fontSize: 30, bold: true,
      color: C.text1, fontFace: THEME.headFontFace, valign: "middle", margin: 0 }, text: "" } },
    ...footer("not_my_jam · backup"),
  ],
  slideNumber: { x: 12.23, y: 7.0, w: 0.5, h: 0.3, fontSize: 10, color: HEX.accent4, align: "right" },
});
pres.defineSlideMaster({
  title: "Closing",
  background: { color: C.text2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.7, y: 0.5, w: 11.9, h: 1.0, fontSize: 36, bold: true,
      color: C.background1, fontFace: THEME.headFontFace, valign: "middle", margin: 0 }, text: "" } },
  ],
});

// ---------------------------------------------------------------- helpers
let objCount = 0;
const nm = (base) => `${base}_${++objCount}`;
// a number never wraps away from its unit ("2 dB", "16 µs", "9 ms")
const keep = (str) => str.replace(/(\d) (dB|µs|ms|MHz|Mb\/s|dBi)/g, "$1\u00A0$2");
const text = (slide, t, o) => slide.addText(
  typeof t === "string" ? keep(t) : t.map((r) => ({ ...r, text: keep(r.text) })),
  { isTextBox: true, margin: 0, fontSize: 14, color: C.text1, valign: "top", objectName: nm("text"), ...o });
const card = (slide, x, y, w, h, fill = C.background2) => slide.addShape(pres.shapes.ROUNDED_RECTANGLE,
  { x, y, w, h, rectRadius: 0.08, fill: { color: fill }, line: { type: "none" }, objectName: nm("card") });
const dot = (slide, x, y, d, fill, label, size = 14) => {
  slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: fill }, line: { type: "none" }, objectName: nm("dot") });
  if (label !== undefined) text(slide, label, { x, y, w: d, h: d, align: "center", valign: "middle", bold: true,
    fontSize: size, color: C.background1 });
};
const stat = (slide, x, y, w, big, label, color = C.accent1) => {
  text(slide, big, { x, y, w, h: 0.75, fontSize: 40, bold: true, color, fontFace: THEME.headFontFace, valign: "bottom" });
  text(slide, label, { x, y: y + 0.8, w, h: 0.75, fontSize: 14, color: C.text1 });
};
const pic = (slide, file, x, y, w, ratio, border = true) => {
  const h = w / ratio;
  slide.addImage({ path: FIG(file), x, y, w, h, objectName: nm("figure"),
    ...(border ? { line: { color: "D5DCE2", width: 0.75 } } : {}) });
  return h;
};
const rows = (items) => items.map((t, i) => ({ text: t, options: { breakLine: i < items.length - 1 } }));

// ================================================================ 1. title
pres.addSection({ title: "Opening" });
{
  const s = pres.addSlide({ masterName: "Title", sectionTitle: "Opening" });
  s.addText("not_my_jam", { placeholder: "title" });
  s.addText("Anti-jam beamforming for packet links: what we built, and why", { placeholder: "body" });
  s.addText("Milestone 8 delivery · 28 December 2026", { placeholder: "meta" });
  card(s, 8.25, 1.55, 4.55, 3.15, C.background1);
  pic(s, "plot_beam_cut.png", 8.38, 1.68, 4.3, 899 / 570, false);
  text(s, "Gap MVDR's beam on an 8-element array: the signal kept at 0 dB, the jammer at −60 dB.",
    { x: 8.25, y: 4.85, w: 4.55, h: 0.6, fontSize: 12, color: C.background2 });
  s.addNotes("One sentence to open with: learn the jammer when your own transmitter is quiet, and the signal can never be cancelled. " +
    "The picture is a real beam from the bench: full gain toward the signal at 30 degrees, a 60 dB null on the jammer at 75 degrees.");
}

// ================================================================ 2. the task
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Opening" });
  s.addText("Keep the link up against one unknown jammer", { placeholder: "title" });
  text(s, [
    { text: "An adaptive array keeps its beam on the wanted signal and puts a null on the jammer.", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "The jammer's direction, power, spectrum and timing are unknown. A method may use only what a receiver has: the element samples and the array model." },
  ], { x: 0.6, y: 1.6, w: 4.5, h: 3.4, fontSize: 18 });
  text(s, "Constraint: base MATLAB R2020a, no toolboxes.", { x: 0.6, y: 5.95, w: 4.5, h: 0.4, fontSize: 14, color: C.accent4, italic: true });
  const cards = [
    ["Your arrays", "One CST far-field export per element, and how each element changes across the 20 MHz channel.", C.accent1],
    ["Real hardware", "Every unit has its own phase, gain and pattern errors: the model never matches it exactly.", C.accent3],
    ["Your yardstick", "MER (EVM) and the data rate on a 20 MHz Wi-Fi link, against the best weights possible.", C.accent5],
    ["Any link", "No preamble, pilot or frame structure: Wi-Fi measures the methods, it does not define them.", C.accent2],
  ];
  cards.forEach(([head, body, col], i) => {
    const x = 5.55 + (i % 2) * 3.7, y = 1.6 + Math.floor(i / 2) * 2.5;
    card(s, x, y, 3.45, 2.25);
    dot(s, x + 0.25, y + 0.25, 0.45, col, String(i + 1));
    text(s, head, { x: x + 0.85, y: y + 0.25, w: 2.4, h: 0.45, fontSize: 18, bold: true, valign: "middle" });
    text(s, body, { x: x + 0.25, y: y + 0.9, w: 3.0, h: 1.2, fontSize: 14 });
  });
  s.addNotes("These four came from you over the last months: your arrays and exports, hardware that is not the model, " +
    "MER as the score since October, and since early December the requirement that the method not depend on Wi-Fi.");
}

// ================================================================ 3. how we got here
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Opening" });
  s.addText("How we got here", { placeholder: "title" });
  const lineY = 3.95;
  s.addShape(pres.shapes.LINE, { x: 0.6, y: lineY, w: 12.13, h: 0, line: { color: HEX.accent4, width: 1.5 }, objectName: nm("timeline") });
  const ev = [
    ["Sep 2026", "8,700 simulated runs on 7 arrays. The methods worked but were hard to explain: rebuild around what is understood."],
    ["Oct", "Scored by MER on Wi-Fi, your metric. A null steered at one frequency fills in across 20 MHz: learn the covariance instead."],
    ["Nov", "Your four questions: weak signals, pattern errors, settling time, re-scan. A loading rule from calibration accuracy."],
    ["Dec 9–10", "The method must not depend on the protocol: gap MVDR, which learns in the idle time."],
    ["Dec 15", "Plan approved, with three notes: any in-band jammer and duty cycle, a loading calculator, a sweep in Mb/s."],
    ["Dec 16–18", "504 jammer cells measured before building; then the bench, tested, reproduced and packaged."],
  ];
  const x0 = 2.1, dx = (11.23 - 2.1) / 5, cw = 3.0, ch = 2.15;
  ev.forEach(([when, what], i) => {
    const cx = x0 + i * dx, up = i % 2 === 0;
    const y = up ? 1.45 : 4.4;
    s.addShape(pres.shapes.LINE, { x: cx, y: up ? y + ch : lineY, w: 0, h: up ? lineY - (y + ch) : y - lineY,
      line: { color: HEX.accent4, width: 1 }, objectName: nm("tick") });
    dot(s, cx - 0.11, lineY - 0.11, 0.22, i === 3 ? C.accent1 : C.text2);
    card(s, cx - cw / 2, y, cw, ch);
    text(s, when, { x: cx - cw / 2 + 0.2, y: y + 0.15, w: cw - 0.4, h: 0.35, fontSize: 16, bold: true,
      color: i === 3 ? C.accent1 : C.text2 });
    text(s, what, { x: cx - cw / 2 + 0.2, y: y + 0.55, w: cw - 0.4, h: ch - 0.65, fontSize: 14 });
  });
  s.addNotes("September: a large campaign with direction finding, prediction and on/off policies. It worked, but it could not be explained in a meeting, " +
    "so we rebuilt around the parts we understood. October: your MER metric showed that steering a null at one frequency is not enough over 20 MHz. " +
    "November: your four follow-up questions led to the loading rule. December 9-10: the protocol-agnostic requirement led to gap MVDR. " +
    "December 15: you approved the plan with three notes, all of which are in the package.");
}

// ================================================================ 4. one beamformer, two ways
pres.addSection({ title: "Decisions" });
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Decisions" });
  s.addText("One beamformer, two ways to feed it", { placeholder: "title" });
  card(s, 0.6, 1.45, 12.13, 1.25);
  text(s, [
    { text: "w = R", options: {} }, { text: "−1", options: { superscript: true } }, { text: " e", options: {} },
    { text: "s", options: { subscript: true } }, { text: "  /  ( e", options: {} }, { text: "s", options: { subscript: true } },
    { text: "H", options: { superscript: true } }, { text: " R", options: {} }, { text: "−1", options: { superscript: true } },
    { text: " e", options: {} }, { text: "s", options: { subscript: true } }, { text: " )", options: {} },
  ], { x: 0.9, y: 1.55, w: 5.2, h: 1.05, fontSize: 28, fontFace: THEME.headFontFace, valign: "middle" });
  text(s, "MVDR: the least output power, with the signal's direction kept at unit gain. R is the covariance of what the array hears. " +
    "Which samples go into R decides everything.", { x: 6.2, y: 1.6, w: 6.3, h: 0.95, fontSize: 15, valign: "middle" });

  // the link strip: gap | packet | gap | packet | gap | packet
  const y = 3.35, h = 0.62, gapW = 0.55, pktW = 3.49;
  let x = 0.6;
  for (let k = 0; k < 3; k++) {
    s.addShape(pres.shapes.RECTANGLE, { x, y, w: gapW, h, fill: { color: "D5DCE2" }, line: { color: "FFFFFF", width: 1 }, objectName: nm("gap") });
    text(s, "gap", { x, y, w: gapW, h, fontSize: 12, align: "center", valign: "middle", color: C.text1 });
    s.addShape(pres.shapes.RECTANGLE, { x: x + gapW, y, w: pktW, h, fill: { color: "9FC3DF" }, line: { color: "FFFFFF", width: 1 }, objectName: nm("packet") });
    text(s, "packet (signal)", { x: x + gapW, y, w: pktW, h, fontSize: 14, align: "center", valign: "middle", color: C.text1 });
    s.addShape(pres.shapes.LINE, { x: x + 0.04, y: y + h + 0.22, w: gapW - 0.08, h: 0, line: { color: HEX.accent1, width: 4 }, objectName: nm("learn_gap") });
    x += gapW + pktW;
  }
  s.addShape(pres.shapes.RECTANGLE, { x: 0.6, y: y - 0.32, w: 12.13, h: 0.16, fill: { color: HEX.accent3 }, line: { type: "none" }, objectName: nm("jammer") });
  text(s, "jammer (on throughout here)", { x: 0.6, y: y - 0.72, w: 4, h: 0.35, fontSize: 12, color: C.accent3, valign: "bottom" });
  s.addShape(pres.shapes.LINE, { x: 0.6, y: y + h + 0.45, w: 12.13, h: 0, line: { color: HEX.accent2, width: 4 }, objectName: nm("learn_all") });
  text(s, "blue: what gap MVDR learns    orange: what max SINR learns", { x: 7.2, y: y + h + 0.55, w: 5.53, h: 0.3, fontSize: 12,
    color: C.accent4, align: "right" });

  const two = [
    ["Max SINR learns from everything", C.accent2, 0.6, ["Works on any link, also one that never goes quiet.",
      "The signal is in R: any model error makes it cancel part of the signal. A loading limits that, and must be set."]],
    ["Gap MVDR learns from the gaps only", C.accent1, 6.79, ["No signal in R: nothing to cancel, nothing to tune.",
      "Needs idle time on the link, with the jammer in it."]],
  ];
  two.forEach(([head, col, cx, [plus, minus]]) => {
    card(s, cx, 4.95, 5.94, 1.85);
    dot(s, cx + 0.25, 5.13, 0.3, col);
    text(s, head, { x: cx + 0.7, y: 5.08, w: 5.0, h: 0.4, fontSize: 17, bold: true, valign: "middle" });
    text(s, [
      { text: "+  ", options: { bold: true, color: C.accent5 } }, { text: plus, options: { breakLine: true } },
      { text: "−  ", options: { bold: true, color: C.accent3 } }, { text: minus },
    ], { x: cx + 0.25, y: 5.6, w: 5.45, h: 1.1, fontSize: 14, paraSpaceAfter: 4 });
  });
  s.addNotes("Both methods are the same textbook beamformer. The only difference is which samples build the covariance. " +
    "If the signal is in it, a calibration error makes part of the signal look like interference next to the look direction, and the solver cancels it. " +
    "That is signal cancellation, also called self-nulling, and the loading is what limits it. If only the gaps go in, there is no signal to cancel.");
}

// ================================================================ 5. gap MVDR results
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Decisions" });
  s.addText("Gap MVDR: learn while your transmitter is silent", { placeholder: "title" });
  const jnr = ["−5", "0", "5", "10", "20", "40"];
  s.addChart(pres.charts.BAR, [
    { name: "gap MVDR", labels: jnr, values: [0.09, 0.08, 0.05, 0.03, 0.02, 0.02] },
    { name: "max SINR", labels: jnr, values: [2.95, 3.79, 5.66, 6.39, 3.45, 2.27] },
  ], {
    x: 0.6, y: 1.4, w: 7.4, h: 4.75, barDir: "col", barGrouping: "clustered", barGapWidthPct: 60,
    chartColors: [HEX.accent1, HEX.accent2],
    showTitle: true, title: "Loss to the best possible weights (dB)", titleFontSize: 14, titleColor: HEX.dk1, titleFontFace: "+mn-lt",
    showValue: true, dataLabelPosition: "outEnd", dataLabelFormatCode: "0.00", dataLabelFontSize: 11, dataLabelColor: HEX.dk1,
    dataLabelFontFace: "+mn-lt",
    showLegend: true, legendPos: "t", legendFontSize: 12, legendFontFace: "+mn-lt", legendColor: HEX.dk1,
    catAxisTitle: "jammer power, JNR per port (dB)", showCatAxisTitle: true, catAxisTitleFontSize: 12, catAxisTitleColor: HEX.accent4,
    catAxisLabelFontSize: 12, catAxisLabelColor: HEX.dk1, catAxisLabelFontFace: "+mn-lt", catAxisTitleFontFace: "+mn-lt",
    valAxisMinVal: 0, valAxisMaxVal: 8, valAxisMajorUnit: 2, valAxisLabelFontSize: 12, valAxisLabelColor: HEX.accent4,
    valAxisLabelFontFace: "+mn-lt", valAxisLabelFormatCode: "0",
    valGridLine: { color: "E3E8EC", size: 0.75 }, catGridLine: { style: "none" },
    objectName: nm("chart_loss"),
  });
  text(s, "8-element array (irregular_array_4), port SNR 20 dB, hardware with calibration errors (1° phase, 0.5 dB gain, −30 dB pattern), " +
    "median of 36 runs per bar. With no nulling at all (the plain beam) the same cells lose 0.8 to 39 dB.",
    { x: 0.6, y: 6.2, w: 7.4, h: 0.65, fontSize: 12, color: C.accent4 });
  stat(s, 8.6, 1.4, 4.1, "48 of 48", "test cells within 0.30 dB of the best possible weights: 2 arrays, SNR 5 and 20, JNR −5 to 40");
  stat(s, 8.6, 3.15, 4.1, "0.07 dB", "at most, for any jammer spectrum inside the channel: a tone, a partial band, a barrage");
  stat(s, 8.6, 4.9, 4.1, "0.02 dB", "on the packets right after a jammer switches on (JNR 30 to 50)");
  s.addNotes("The blue bars are gap MVDR, all under a tenth of a dB. The orange bars are max SINR on the same cells: 2 to 6 dB, " +
    "the price of learning with the signal present on imperfect hardware. Gap MVDR's loss is the same at SNR 5 and SNR 20, because its weights never see the signal. " +
    "Onset: on the first jammed packet only the guaranteed idle time is learned, and that is enough for a strong jammer.");
}

// ================================================================ 6. what we ruled out
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Decisions" });
  s.addText("What we tried first, and why we moved on", { placeholder: "title" });
  const items = [
    ["Find the jammer, steer a null at it", "A null placed at one frequency fills in across a 20 MHz band: MER 4 dB where 38 dB was possible " +
      "(11 elements, jammer 40 dB above the signal). Direction finding also cost 42 to 126 times the rest."],
    ["Train on the Wi-Fi preamble", "As good as gap MVDR, but it ties the method to one protocol's preamble. Kept as an optional plug-in idea."],
    ["Null the jammer's frequency bins", "Works only once the jammer is above the signal in its own bins; below that it does nothing."],
    ["More elaborate release and loading policies", "Built and measured in the September campaigns: the best they could add was under 1 point in 100 " +
      "on our tracking score. Not kept."],
  ];
  items.forEach(([head, body], i) => {
    const y = 1.5 + i * 1.12;
    card(s, 0.6, y, 12.13, 0.97);
    dot(s, 0.85, y + 0.24, 0.5, C.text2, String(i + 1), 16);
    text(s, head, { x: 1.6, y: y + 0.12, w: 3.9, h: 0.73, fontSize: 16, bold: true, valign: "middle" });
    text(s, body, { x: 5.6, y: y + 0.1, w: 6.9, h: 0.77, fontSize: 14, valign: "middle" });
  });
  text(s, "A simpler method we can explain beats a better one we cannot.", { x: 0.6, y: 6.1, w: 12.13, h: 0.55, fontSize: 20,
    italic: true, color: C.accent1, fontFace: THEME.headFontFace, valign: "middle" });
  s.addNotes("Each of these was built and measured, not dismissed on paper. Steering a null at the jammer's direction was our first approach; on a 20 MHz Wi-Fi band " +
    "the null fills in away from the frequency it was placed at (beam squint). Preamble training works as well as gap MVDR but only for Wi-Fi. " +
    "The last row is the lesson of the September campaigns: the elaborate parts bought less than a point, so the rewrite kept the core we could explain.");
}

// ================================================================ 7. max SINR and the rule
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Decisions" });
  s.addText("Max SINR: for links that never go quiet", { placeholder: "title" });
  card(s, 0.6, 1.45, 6.0, 1.05);
  text(s, [
    { text: "L = ε · N · SNR" }, { text: "top", options: { subscript: true } },
  ], { x: 0.85, y: 1.5, w: 3.6, h: 0.95, fontSize: 30, fontFace: THEME.headFontFace, valign: "middle" });
  text(s, "the loading, in noise floors: on the window's lower edge", { x: 4.3, y: 1.55, w: 2.15, h: 0.85, fontSize: 12,
    color: C.accent4, valign: "middle" });
  const pts = [
    ["Two numbers you already know", "The top of your SNR range, and your units' calibration accuracy (phase, gain, pattern error)."],
    ["No fitted constant", "ε comes from the calibration figures: within 0.13 to 0.51 dB of a Monte-Carlo average on 7 arrays."],
    ["Err on the high side", "SNR set 10 dB too low: 8 to 15 dB lost. 10 dB too high: 0.1 to 1.1 dB. Configure the top of the range."],
  ];
  pts.forEach(([head, body], i) => {
    const y = 2.75 + i * 1.12;
    dot(s, 0.6, y + 0.05, 0.32, C.accent2);
    text(s, head, { x: 1.1, y, w: 5.4, h: 0.4, fontSize: 16, bold: true });
    text(s, body, { x: 1.1, y: y + 0.4, w: 5.4, h: 0.65, fontSize: 14 });
  });
  const h = pic(s, "plot_window.png", 7.0, 1.45, 5.73, 894 / 503);
  text(s, "The loading must sit between the signal cancellation level (green) and the jammer (red). irregular_array_4 (8 elements), SNR 20 dB: L = 50.8.",
    { x: 7.0, y: 1.5 + h, w: 5.73, h: 0.55, fontSize: 12, color: C.accent4 });
  stat(s, 7.0, 5.35, 5.73, "1.2 to 6.6 dB", "lost at SNR 20 on imperfect hardware, 0.2 to 1.2 dB at SNR 5 (both arrays, every continuous jammer)", C.accent2);
  s.addNotes("Max SINR is for links with no idle time, where gap MVDR would learn the signal. Its loading has to sit in a window: above the signal cancellation level, " +
    "which grows with SNR and calibration error, and below the jammer. The rule puts it on the lower edge for the top of your SNR range, " +
    "so the deepest null is kept for the weakest jammer worth nulling. The Loading calculator tab computes it for your array and checks the formula by Monte Carlo.");
}

// ================================================================ 8. three calls after testing
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Decisions" });
  s.addText("Three calls we made after testing", { placeholder: "title" });
  const cols = [
    ["Automatic fallback", "switch to max SINR when no quiet gap is seen.",
      "a jammer present in some gaps and not others locked it into a cycle: up to 42 dB lost.",
      "the link's idle time is a setting. 0 means a continuous link, which runs max SINR."],
    ["A jammer that avoids the gaps", "gap MVDR alone.",
      "a jammer keyed to the packets never reaches the gap, so it is never learned.",
      "a per-packet check gives a packet max SINR's weights when gap MVDR leaves 2 dB more jammer. No false switch in 322,272 packets."],
    ["Releasing the null", "drop the null as soon as the gap comes back clean.",
      "intermittent jammers came back into an open beam: up to 19.8 dB lost.",
      "keep it. It fades in about 9 ms; its cost was 1.6 dB at worst."],
  ];
  cols.forEach(([head, planned, measured, decided], i) => {
    const x = 0.6 + i * 4.14;
    card(s, x, 1.45, 3.85, 5.25);
    dot(s, x + 0.25, 1.65, 0.45, C.text2, String(i + 1));
    text(s, head, { x: x + 0.85, y: 1.62, w: 2.85, h: 0.55, fontSize: 17, bold: true, valign: "middle" });
    const block = (label, body, y, col) => {
      text(s, label, { x: x + 0.25, y, w: 3.35, h: 0.3, fontSize: 13, bold: true, color: col });
      text(s, body, { x: x + 0.25, y: y + 0.32, w: 3.35, h: 1.05, fontSize: 14 });
    };
    block("Planned", planned, 2.4, C.accent4);
    block("Measured", measured, 3.75, C.accent3);
    block("Decided", decided, 5.1, C.accent5);
  });
  s.addNotes("These three are where testing changed the plan you approved, and the revised plan page told you so. " +
    "The automatic fallback in the first flow chart failed on a jammer that visits some gaps and not others. " +
    "The per-packet check is what covers a jammer that avoids the gaps; its 2 dB threshold has a 0.74 dB margin over every packet that must not switch. " +
    "And keeping the null after a jammer stops is deliberate insurance against its return.");
}

// ================================================================ 9. limits
pres.addSection({ title: "Delivery" });
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Delivery" });
  s.addText("Where it is weak, said up front", { placeholder: "title" });
  const hd = (t) => ({ text: t, options: { bold: true, color: HEX.lt1, fill: { color: HEX.dk2 } } });
  const tbl = [
    [hd("Case (loss to the best weights)"), hd("Gap MVDR"), hd("Max SINR")],
    ["A jammer that stays out of the idle time (keyed to the packets), SNR 20, JNR 10 to 20", "1.4 to 16.6 dB", "2.0 to 6.4 dB"],
    ["The same from JNR 40, or at SNR 5 from JNR 20: the per-packet check catches it", "1.5 dB at most", "2.5 dB at most"],
    ["Slow pulses (10 ms apart, duty 0.1), SNR 20, JNR 20", "2.2 to 3.8 dB", "about as much or more"],
    ["No idle time on the link (a continuous link), SNR 20", "not usable: 18 to 28 dB", "2.3 to 5.0 dB: use it"],
    ["A jammer inside the main beam", { text: "no method can null it without losing the signal; the bench warns and runs", options: { colspan: 2 } }],
  ];
  s.addTable(tbl, { x: 0.6, y: 1.45, w: 12.13, colW: [6.53, 2.8, 2.8], fontSize: 14, fontFace: THEME.bodyFontFace, color: HEX.dk1,
    border: { type: "solid", pt: 0.75, color: "D5DCE2" }, rowH: 0.62, valign: "middle", margin: [0.06, 0.12, 0.06, 0.12],
    fill: { color: HEX.lt1 }, objectName: nm("limits") });
  card(s, 0.6, 5.55, 12.13, 1.15);
  text(s, [
    { text: "Not in scope  ", options: { bold: true } },
    { text: "several jammers · frequency hopping · jammers outside the channel · packet timing and frequency sync (assumed perfect) · " +
      "multipath · a real-time or hardware implementation" },
  ], { x: 0.85, y: 5.65, w: 11.7, h: 0.95, fontSize: 15, valign: "middle" });
  s.addNotes("Say the first row before anyone finds it: a jammer that never transmits in the idle time is never learned by gap MVDR. " +
    "On a strong link at moderate jammer power the check cannot see it either, and max SINR does better there. From JNR 40, or at SNR 5, the check catches it. " +
    "The bench lets you measure each of these rows on your own array.");
}

// ================================================================ 10. what you get
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Delivery" });
  s.addText("What you get, and how we checked it", { placeholder: "title" });
  const h = pic(s, "gui_single.png", 0.6, 1.4, 7.0, 2022 / 1188);
  text(s, "The Single run tab: each method's loss, the MER of every packet, the jammer's timing, the beam.",
    { x: 0.6, y: 1.5 + h, w: 7.0, h: 0.5, fontSize: 12, color: C.accent4 });
  stat(s, 8.2, 1.35, 4.53, "68 tests", "pass on base MATLAB R2020a: configuration, physics, the methods, the window");
  stat(s, 8.2, 3.0, 4.53, "2·10⁻⁷ dB", "largest difference over 1,728 study runs re-run through the bench");
  stat(s, 8.2, 4.65, 4.53, "0.25 dB", "at most, between the bench's MER and a receiver demodulating the packets, on both arrays");
  card(s, 0.6, 6.2, 12.13, 0.65);
  text(s, "The app (free MATLAB Runtime R2026a)  ·  the source (base MATLAB R2020a)  ·  HTML and PDF docs with search  ·  " +
    "two example arrays", { x: 0.85, y: 6.2, w: 11.7, h: 0.65, fontSize: 14, valign: "middle" });
  s.addNotes("Five tabs: Setup, the Loading calculator, Single run, Sweep and Jammer map. Every plot has a question mark that opens its own help page. " +
    "The bench is a clean rewrite, and it reproduces the research code's numbers to a ten-millionth of a dB; the calculated MER is within 0.25 dB of a receiver demodulating the simulated packets: 0.02 dB on irregular_array_4, up to 0.25 dB on patchs_with_monopoles. " +
    "Everything is simulation: the hardware test is the next step, and it is yours to plan.");
}

// ================================================================ 10b. the jammer map
{
  const s = pres.addSlide({ masterName: "Content", sectionTitle: "Delivery" });
  s.addText("Every jammer direction at once: the jammer map", { placeholder: "title" });
  const h = pic(s, "plot_map_gap.png", 0.6, 1.4, 7.0, 955 / 564);
  text(s, "Gap MVDR on irregular_array_4: the loss to no jammer for a jammer at each direction (SNR 20 dB, JNR 30 dB). " +
    "The circle is the signal, the line around it its guard sector.",
    { x: 0.6, y: 1.5 + h, w: 7.0, h: 0.6, fontSize: 12, color: C.accent4 });
  const hd = (t) => ({ text: t, options: { bold: true, color: HEX.lt1, fill: { color: HEX.dk2 } } });
  s.addTable([
    [hd("Share of the sphere"), hd(keep("within 1 dB")), hd(keep("within 3 dB")), hd("guard sector")],
    ["irregular_array_4", "80 %", "97 %", "0.9 %"],
    ["patchs_with_monopoles", "70 %", "87 %", "7.8 %"],
  ], { x: 8.0, y: 1.45, w: 4.73, colW: [2.05, 0.89, 0.89, 0.9], fontSize: 13, fontFace: THEME.bodyFontFace, color: HEX.dk1,
    border: { type: "solid", pt: 0.75, color: "D5DCE2" }, rowH: 0.5, valign: "middle", margin: [0.05, 0.08, 0.05, 0.08],
    fill: { color: HEX.lt1 }, objectName: nm("map_table") });
  text(s, "Gap MVDR's loss to no jammer, weighted by solid angle. The second array's wider beam costs it most of the difference.",
    { x: 8.0, y: 3.3, w: 4.73, h: 0.7, fontSize: 12, color: C.accent4 });
  card(s, 8.0, 4.45, 4.73, 1.75);
  text(s, [
    { text: "The oracle's map is the array's own limit.", options: { bold: true, breakLine: true } },
    { text: "No algorithm beats it; the design can. Make one map per candidate array and compare the rows." },
  ], { x: 8.2, y: 4.6, w: 4.33, h: 1.45, fontSize: 15, valign: "middle" });
  s.addNotes("For the antenna engineers: nobody knows where a real jammer will come from, so the map moves it over the whole sky " +
    "with the signal held where Setup puts it. Each direction is a preview, so a 5 degree map of the sphere takes about a minute. " +
    "Read the oracle's map first: it is what the array allows, whatever the method. Gap MVDR stays within 0.03 dB of it over 90 % of the sky on both examples. " +
    "Click any direction in the app to simulate it as a single run.");
}

// ================================================================ 11. next
{
  const s = pres.addSlide({ masterName: "Closing", sectionTitle: "Delivery" });
  s.addText("Next: run it on your arrays", { placeholder: "title" });
  const colTxt = (x, head, items) => {
    text(s, head, { x, y: 1.85, w: 5.6, h: 0.5, fontSize: 20, bold: true, color: C.background1 });
    text(s, items.map((t, i) => ({ text: t, options: { bullet: true, breakLine: i < items.length - 1 } })),
      { x, y: 2.5, w: 5.6, h: 3.6, fontSize: 16, color: C.background2, paraSpaceAfter: 10 });
  };
  colTxt(0.7, "What we need from you", [
    "Your CST exports: one folder per array, every element at the carrier and ± 10 MHz",
    "Your units' calibration figures: phase, gain, pattern error",
    "Your links: the guaranteed idle time and the top of the SNR range",
    "The jammers you care about: types, power, how many",
  ]);
  colTxt(7.0, "What could come next", [
    "A stronger check against jammers that follow the packets",
    "Several jammers, and frequency hopping",
    "A test plan for your hardware",
  ]);
  text(s, "Learn the jammer while your transmitter is quiet, and the signal can never be cancelled.",
    { x: 0.7, y: 6.25, w: 11.9, h: 0.6, fontSize: 18, italic: true, color: C.accent1, fontFace: THEME.headFontFace });
  s.addNotes("Close on what we need from them: their arrays, their calibration figures and their link's idle time and SNR range are the inputs that set the numbers. " +
    "The right-hand column is a proposal for discussion, not a commitment.");
}

// ================================================================ backup
pres.addSection({ title: "Backup" });
{
  const s = pres.addSlide({ masterName: "Backup", sectionTitle: "Backup" });
  s.addText("Backup: gap MVDR, once per packet", { placeholder: "title" });
  const steps = [
    ["Quiet blocks", "Cut the buffer into 4 µs blocks; measure each at the previous weights' output. Within 3 dB of the quietest is quiet."],
    ["The head always goes in", "The link's guaranteed idle time holds no signal."],
    ["Suspicious packet", "If the packet cannot be seen (a jammer just switched on), learn the head only."],
    ["Update and weights", "R ← λR + (1 − λ) · quiet samples, λ = 0.9; MVDR with one noise floor of loading."],
    ["Per-packet check", "If gap MVDR leaves 2 dB more power than max SINR in some block, use max SINR for this packet."],
  ];
  steps.forEach(([head, body], i) => {
    const y = 1.45 + i * 1.07;
    dot(s, 0.6, y + 0.02, 0.42, C.accent1, String(i + 1));
    text(s, head, { x: 1.2, y, w: 4.6, h: 0.35, fontSize: 15, bold: true });
    text(s, body, { x: 1.2, y: y + 0.36, w: 4.6, h: 0.66, fontSize: 13 });
  });
  const h = pic(s, "gap_buffer.png", 6.15, 1.45, 6.58, 1060 / 592);
  text(s, "One buffer: the blocks' power at the previous weights (top) and what it really held (bottom; the method is not told). " +
    "The jammer is already nulled, so the jammed gap stays quiet and the packet stands 29 dB above it.",
    { x: 6.15, y: 1.55 + h, w: 6.58, h: 0.9, fontSize: 12, color: C.accent4 });
}
{
  const s = pres.addSlide({ masterName: "Backup", sectionTitle: "Backup" });
  s.addText("Backup: choosing max SINR's loading", { placeholder: "title" });
  const h = pic(s, "max_sinr_loading.png", 0.6, 1.45, 7.6, 1017 / 501);
  text(s, "Loss against the loading L, one simulated build of the 8-element array. Too little cancels the signal, too much lets the jammer through; " +
    "the dot is the rule's L at each SNR.", { x: 0.6, y: 1.55 + h, w: 7.6, h: 0.7, fontSize: 12, color: C.accent4 });
  stat(s, 8.7, 1.35, 4.03, "1.6 dB", "the rule's median regret against the best loading of each cell (worst 4.2 dB), 7 arrays", C.accent2);
  stat(s, 8.7, 3.0, 4.03, "7.8 dB", "the worst cell for a single fixed loading constant", C.accent3);
  stat(s, 8.7, 4.65, 4.03, "3.5 to 3.9 dB", "the rule's worst cell at half or twice the assumed calibration error", C.accent2);
}
{
  const s = pres.addSlide({ masterName: "Backup", sectionTitle: "Backup" });
  s.addText("Backup: what the earlier campaigns closed", { placeholder: "title" });
  const hd = (t) => ({ text: t, options: { bold: true, color: HEX.lt1, fill: { color: HEX.dk2 } } });
  s.addTable([
    [hd("Measured (Sept 2026, 7 arrays)"), hd("Result"), hd("What we kept")],
    ["One memory, λ = 0.9 (about 10 updates)", "explained most of the behaviour seen across three campaigns", "λ = 0.9 in both methods"],
    ["Graded release of the null", "worse on 45 of 90 cells; even a perfect switching rule added under 1 point in 100", "a simple, held null"],
    ["Data-driven adaptive loading", "+0.00 on all 90 cells", "the loading rule"],
    ["Re-tuning λ for a drifting jammer", "no value passes: the lag is in angle, not in smoothing", "a fixed λ"],
    ["Direction finding + prediction", "+35 points on a drifting jammer, at 42 to 126 times the compute", "no direction finding: R carries the jammer"],
  ], { x: 0.6, y: 1.45, w: 12.13, colW: [3.9, 5.13, 3.1], fontSize: 14, fontFace: THEME.bodyFontFace, color: HEX.dk1,
    border: { type: "solid", pt: 0.75, color: "D5DCE2" }, rowH: 0.72, valign: "middle", margin: [0.06, 0.12, 0.06, 0.12],
    fill: { color: HEX.lt1 }, objectName: nm("campaigns") });
  text(s, "Scores here are the campaigns' tracking score: the share of a run within 3 dB of the oracle, out of 100.",
    { x: 0.6, y: 6.2, w: 12.13, h: 0.4, fontSize: 12, color: C.accent4 });
}
{
  const s = pres.addSlide({ masterName: "Backup", sectionTitle: "Backup" });
  s.addText("Backup: terms used in this deck", { placeholder: "title" });
  const terms = [
    ["Oracle", "the best single weight vector, computed from the truth; the yardstick, not a method"],
    ["Loss to the oracle", "how far a method's MER is below the oracle's, in dB"],
    ["Plain beam", "the beam toward the signal with no nulling"],
    ["MER", "what an EVM meter reads after the receiver; the rate follows from it"],
    ["Output SINR", "the flat SINR with the same capacity as the subcarriers"],
    ["Port SNR, JNR", "what one element receives over the noise, averaged over the elements"],
    ["Loading L", "the noise-floor multiple added to R; protects the signal in max SINR"],
    ["ε", "the steering mismatch: the share of the signal outside the model's look direction"],
    ["Minimum idle time", "the quiet time the link guarantees before each packet (16 µs for Wi-Fi)"],
    ["Guard sector", "half the beamwidth around the signal; a jammer inside it cannot be nulled"],
  ];
  const tbl = terms.map(([t, d]) => [{ text: t, options: { bold: true } }, d]);
  s.addTable(tbl, { x: 0.6, y: 1.45, w: 12.13, colW: [2.6, 9.53], fontSize: 14, fontFace: THEME.bodyFontFace, color: HEX.dk1,
    border: { type: "solid", pt: 0.75, color: "D5DCE2" }, rowH: 0.48, valign: "middle", margin: [0.04, 0.12, 0.04, 0.12],
    fill: { color: HEX.lt1 }, objectName: nm("terms") });
}

// ---------------------------------------------------------------- write
(async () => {
  await pres.writeFile({ fileName: OUT });
  if (process.env.APPLY_THEME) {
    const { applyTheme } = require(process.env.APPLY_THEME);
    await applyTheme(OUT, THEME);
  }
  console.log("written", OUT);
})();
