// Builds reports/presentation/archive/citation_forecast.pptx from the numbers in
// outputs/preliminary/tables/share_lot_hour_daytype.csv and the three repo charts.
// Run from the repo root:  node reports/presentation/archive/build_deck.js
// Needs: npm install pptxgenjs react-icons react react-dom sharp
const fs = require("fs");
const path = require("path");
const pptxgen = require("pptxgenjs");
const React = require("react");
const ReactDOMServer = require("react-dom/server");
const sharp = require("sharp");
const W = require("react-icons/wi");
const F = require("react-icons/fa");

const ROOT = path.resolve(__dirname, "../../..");
const OUT = path.join(__dirname, "citation_forecast.pptx");
const APPLY_THEME = process.env.APPLY_THEME_JS; // path to the pptx skill's apply_theme.js (optional)

// ---------- data (all numbers on the slides come from this CSV) ----------
const rows = fs.readFileSync(path.join(ROOT, "outputs/preliminary/tables/share_lot_hour_daytype.csv"), "utf8")
  .trim().split("\n").slice(1).map(l => {
    const [lot, daytype, hour, k, n, share] = l.split(",");
    return { lot, daytype, hour: +hour, k: +k, n: +n, share: +share };
  });
const pct = s => Math.round(s * 100);
const get = (lot, daytype, hour) => rows.find(r => r.lot === lot && r.daytype === daytype && r.hour === hour);
const hourLabel = h => (h === 12 ? "12pm" : h > 12 ? `${h - 12}pm` : `${h}am`);
const HOURS = [...Array(14).keys()].map(i => i + 7); // 7am .. 8pm
const LOTS = [...new Set(rows.map(r => r.lot))];

// Per lot, weekdays: riskiest hour (7am-8pm) and calmest hour inside the 8am-4pm school day.
const cheat = LOTS.map(lot => {
  const wk = rows.filter(r => r.lot === lot && r.daytype === "Weekday");
  const peak = wk.reduce((a, b) => (b.share > a.share ? b : a));
  const day = wk.filter(r => r.hour >= 8 && r.hour <= 16);
  const calm = day.reduce((a, b) => (b.share < a.share ? b : a));
  return { lot, peak, calm };
}).sort((a, b) => b.peak.share - a.peak.share);

const royalNoon = get("Royal St.", "Weekday", 12);
const royal3 = get("Royal St.", "Weekday", 15);
const royal9 = get("Royal St.", "Weekday", 9);
const royal8pm = get("Royal St.", "Weekday", 20);
const royalSat10 = get("Royal St.", "Weekend", 10);
const downey8 = get("Downey Way", "Weekday", 8);
const downey9 = get("Downey Way", "Weekday", 9);
const downeyNoon = get("Downey Way", "Weekday", 12);
const downey5 = get("Downey Way", "Weekday", 17);
const downey8pm = get("Downey Way", "Weekday", 20);
const share = dt => { const r = rows.filter(x => x.daytype === dt); return r.reduce((s, x) => s + x.k, 0) / r.reduce((s, x) => s + x.n, 0); };

// ---------- theme ----------
const THEME = {
  name: "Ticket Forecast",
  headFontFace: "Arial",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "14213D", lt1: "FFFFFF", dk2: "3D4A63", lt2: "EEF1F6",
    accent1: "FCA311", // ticket-envelope yellow
    accent2: "2563EB", // weekday blue (matches the R charts)
    accent3: "F97316", // weekend orange (matches the R charts)
    accent4: "D62839", // storm red
    accent5: "2A9D8F", // clear-sky teal
    accent6: "8D99AE", // fog grey
    hlink: "2563EB", folHlink: "6D28D9",
  },
};
const HEX = THEME.colors;

// Forecast "weather" for a share of days with a ticket.
function weather(s) {
  const p = pct(s);
  if (p >= 40) return { Icon: W.WiThunderstorm, color: HEX.accent4, word: "Storm" };
  if (p >= 25) return { Icon: W.WiCloudy, color: HEX.dk2, word: "Cloudy" };
  if (p >= 10) return { Icon: W.WiDayCloudy, color: HEX.accent6, word: "Patchy" };
  return { Icon: W.WiDaySunny, color: HEX.accent1, word: "Clear" };
}

const iconCache = {};
async function icon(Comp, color, size = 256) {
  const key = Comp.name + color;
  if (iconCache[key]) return iconCache[key];
  const svg = ReactDOMServer.renderToStaticMarkup(React.createElement(Comp, { color: "#" + color, size: String(size) }));
  const buf = await sharp(Buffer.from(svg)).png().toBuffer();
  return (iconCache[key] = "image/png;base64," + buf.toString("base64"));
}

(async () => {
  const pres = new pptxgen();
  pres.layout = "LAYOUT_WIDE"; // 13.333 x 7.5 in
  pres.title = "Cloudy with a Chance of Citations";
  pres.subject = "Econ460 final project: when is it safest to park at USC?";
  pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
  const C = pres.SchemeColor;

  // ---------- layouts ----------
  pres.defineSlideMaster({
    title: "DARK",
    background: { color: C.text1 },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.7, y: 1.5, w: 8.3, h: 2.3, fontSize: 48, bold: true, color: C.background1, valign: "bottom", align: "left", margin: 0 }, text: "" } },
    ],
    slideNumber: { x: 12.3, y: 6.95, w: 0.6, h: 0.3, fontSize: 10, color: C.accent6, align: "right" },
  });
  pres.defineSlideMaster({
    title: "DARK_TOP",
    background: { color: C.text1 },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.1, h: 0.85, fontSize: 34, bold: true, color: C.background1, valign: "middle", align: "left", margin: 0 }, text: "" } },
    ],
    slideNumber: { x: 12.3, y: 6.95, w: 0.6, h: 0.3, fontSize: 10, color: C.accent6, align: "right" },
  });
  pres.defineSlideMaster({
    title: "CONTENT",
    background: { color: C.background1 },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.1, h: 0.85, fontSize: 34, bold: true, color: C.text1, valign: "middle", align: "left", margin: 0 }, text: "" } },
    ],
    slideNumber: { x: 12.3, y: 6.95, w: 0.6, h: 0.3, fontSize: 10, color: C.accent6, align: "right" },
  });

  const T = (slide, text, opts) => slide.addText(text, { isTextBox: true, fontFace: THEME.bodyFontFace, color: C.text1, margin: 0, ...opts });
  const card = (slide, x, y, w, h, fill, name) => slide.addShape(pres.shapes.ROUNDED_RECTANGLE, {
    x, y, w, h, rectRadius: 0.12, fill: { color: fill }, line: { color: fill }, objectName: name,
  });
  const circleIcon = async (slide, Comp, x, y, d, bg, fg, name) => {
    slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: bg }, line: { color: bg }, objectName: name + " circle" });
    slide.addImage({ data: await icon(Comp, fg), x: x + d * 0.2, y: y + d * 0.2, w: d * 0.6, h: d * 0.6, altText: name });
  };

  // ======================= 1. Title =======================
  pres.addSection({ title: "Introduction" });
  let s = pres.addSlide({ masterName: "DARK", sectionTitle: "Introduction" });
  s.addText("Cloudy with a Chance of Citations", { placeholder: "title" });
  T(s, "Forecasting when parking enforcement is out at USC's main-campus lots", { x: 0.7, y: 3.95, w: 8.5, h: 0.9, fontSize: 22, color: C.accent1 });
  T(s, "Econ460 final project  ·  Fall 2026", { x: 0.7, y: 6.4, w: 8, h: 0.4, fontSize: 16, color: C.accent6 });
  s.addImage({ data: await icon(W.WiThunderstorm, HEX.accent1), x: 9.4, y: 0.5, w: 3.4, h: 3.4, altText: "storm cloud" });
  s.addImage({ data: await icon(F.FaTicketAlt, HEX.lt1), x: 10.55, y: 3.55, w: 1.1, h: 1.1, altText: "parking ticket" });
  s.addNotes(
    "SPEAKER A (about 30 seconds).\n" +
    "Hi everyone. Raise your hand if you have ever gotten a parking ticket at USC. ... Keep it up if you think it was bad luck.\n" +
    "Our project treats parking tickets like the weather. You can't stop the rain, but you can check the forecast. " +
    "We used two years of USC parking citations to forecast, for each main-campus lot and each hour of a normal school day, how likely it is that enforcement is out.");

  // ======================= 2. Hook / poll =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Introduction" });
  s.addText("Quick poll: you're parking at Royal St. on a Tuesday", { placeholder: "title" });
  T(s, "You have a gap between classes and want to study at Leavey Library. When is enforcement least likely to be around?", { x: 0.6, y: 1.35, w: 11.5, h: 0.7, fontSize: 20, color: C.text2 });
  const opts = [["A", "9am", "Beat the crowd"], ["B", "12pm", "Lunch break, officers eat too?"], ["C", "3pm", "Afternoon lull"]];
  for (let i = 0; i < 3; i++) {
    const x = 0.6 + i * 4.1;
    card(s, x, 2.45, 3.75, 3.2, HEX.lt2, `Poll option ${opts[i][0]}`);
    s.addShape(pres.shapes.OVAL, { x: x + 0.35, y: 2.8, w: 0.9, h: 0.9, fill: { color: C.text1 }, line: { color: C.text1 }, objectName: `Poll badge ${opts[i][0]}` });
    T(s, opts[i][0], { x: x + 0.35, y: 2.8, w: 0.9, h: 0.9, fontSize: 30, bold: true, color: C.accent1, align: "center", valign: "middle", fontFace: THEME.headFontFace });
    T(s, opts[i][1], { x: x + 0.35, y: 3.9, w: 3.1, h: 0.9, fontSize: 48, bold: true, fontFace: THEME.headFontFace });
    T(s, opts[i][2], { x: x + 0.35, y: 4.85, w: 3.1, h: 0.5, fontSize: 16, italic: true, color: C.text2 });
  }
  s.addImage({ data: await icon(F.FaCarSide, HEX.accent2), x: 0.6, y: 6.0, w: 0.75, h: 0.75, altText: "car" });
  T(s, "Hands up for A, B or C. We'll reveal the answer from the data in a few minutes.", { x: 1.6, y: 6.05, w: 10, h: 0.65, fontSize: 18, bold: true, valign: "middle" });
  s.addNotes(
    "SPEAKER A (about 45 seconds).\n" +
    "Let's start with a poll. Picture yourself: it's a Tuesday, you have a gap between classes, and you want to park at the Royal St. Structure to study at Leavey. " +
    "Which hour is least likely to have an officer writing tickets: 9am, noon or 3pm? Hands up for A ... B ... C.\n" +
    "Hold on to your answer. We come back to it on the Royal St. slide.\n" +
    "(Answer for the presenter only: 3pm. At Royal St. on class weekdays, a ticket was written in the 3pm hour on " + pct(royal3.share) + "% of days, versus " +
    pct(royal9.share) + "% at 9am and " + pct(royalNoon.share) + "% at noon.)");

  // ======================= 3. Research question =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Introduction" });
  s.addText("Our research question", { placeholder: "title" });
  card(s, 0.6, 1.4, 12.1, 1.75, HEX.dk1, "Question banner");
  T(s, [
    { text: "For each main-campus lot, which hour of a normal school day is ", options: { color: C.background1 } },
    { text: "safest", options: { color: C.accent1, bold: true } },
    { text: " to park, meaning the least likely to have enforcement active?", options: { color: C.background1 } },
  ], { x: 1.0, y: 1.55, w: 11.3, h: 1.45, fontSize: 26, valign: "middle", fontFace: THEME.headFontFace });
  const why = [
    [F.FaCarSide, "Why it matters", "Many students and staff drive to campus. A forecast helps them plan when and where to park, and shows how enforcement is spread over the day."],
    [W.WiUmbrella, "Prediction, not causation", "We don't ask why tickets happen. We forecast when they happen, and judge models on data they have never seen (Lectures 1 and 6)."],
    [F.FaMapMarkerAlt, "One forecast per lot", "Each of the 11 lots gets its own model, so we compare hours within a lot. Lot size can't bias that comparison."],
  ];
  for (let i = 0; i < 3; i++) {
    const x = 0.6 + i * 4.1;
    await circleIcon(s, why[i][0], x, 3.55, 0.85, HEX.lt2, HEX.accent2, why[i][1]);
    T(s, why[i][1], { x, y: 4.6, w: 3.8, h: 0.5, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
    T(s, why[i][2], { x, y: 5.15, w: 3.8, h: 1.6, fontSize: 15, color: C.text2, valign: "top" });
  }
  s.addNotes(
    "SPEAKER A (about 45 seconds).\n" +
    "Here is our question: for each main-campus lot, which hour of a normal school day is the safest to park, meaning the least likely to have enforcement active.\n" +
    "Three things to know. First, it matters to anyone who drives to campus. Second, this is a prediction question, not a causal one: we are not asking what causes tickets, " +
    "we forecast when they happen, and we judge models by how well they predict data they haven't seen. Third, we fit a separate forecast for each lot. " +
    "Bigger lots get more tickets just because they hold more cars, so we only compare hours inside the same lot, where size never changes.\n" +
    "Now SPEAKER B takes us through the data.");

  // ======================= 4. Data funnel =======================
  pres.addSection({ title: "Data" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Data" });
  s.addText("81,693 tickets in, 34,676 that tell the normal-day story", { placeholder: "title" });
  const funnel = [
    ["81,693", "Every USC citation, Nov 11 2024 to Nov 11 2026, 125 locations", 1.0],
    ["58,754", "Only the 11 main-campus (UPC) lots with at least 900 tickets", 58754 / 81693],
    ["50,608", "Remove event days: 366 lot-days with game or show tickets", 50608 / 81693],
    ["34,676", "Keep fall and spring class days (391 days), 7am to 9pm", 34676 / 81693],
  ];
  const fx = 0.6, fw = 7.4;
  for (let i = 0; i < 4; i++) {
    const y = 1.45 + i * 1.3, w = fw * funnel[i][2];
    card(s, fx, y, fw, 1.05, HEX.lt2, `Funnel track ${i + 1}`);
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: fx, y, w, h: 1.05, rectRadius: 0.12, fill: { color: C.accent1, transparency: i === 3 ? 0 : 65 }, line: { type: "none" }, objectName: `Funnel bar ${i + 1}` });
    T(s, funnel[i][0], { x: fx + 0.25, y: y + 0.08, w: 2.6, h: 0.55, fontSize: 28, bold: true, fontFace: THEME.headFontFace });
    T(s, funnel[i][1], { x: fx + 0.25, y: y + 0.6, w: 7.1, h: 0.4, fontSize: 14, color: C.text2 });
  }
  card(s, 8.5, 1.45, 4.2, 5.0, HEX.dk1, "Panel facts card");
  T(s, "From tickets to a forecast grid", { x: 8.8, y: 1.65, w: 3.7, h: 0.5, fontSize: 18, bold: true, color: C.accent1, fontFace: THEME.headFontFace });
  T(s, [
    { text: "11 lots × 391 class days × 14 hours", options: { bold: true, breakLine: true } },
    { text: "= 56,798 lot-hours (minus event days)", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "Train: Fall 2024 to Spring 2026", options: { breakLine: true } },
    { text: "Test: Fall 2026 (76 class days)", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "Columns used: lot, date and time, and the comment (only to spot event tickets).", options: {} },
  ], { x: 8.8, y: 2.2, w: 3.7, h: 3.0, fontSize: 15, color: C.background1, valign: "top" });
  s.addImage({ data: await icon(F.FaUserSecret, HEX.accent1), x: 8.8, y: 5.35, w: 0.6, h: 0.6, altText: "privacy" });
  T(s, "Plates and account IDs are never read.", { x: 9.55, y: 5.3, w: 3.0, h: 0.7, fontSize: 14, color: C.background1, bold: true, valign: "middle" });
  T(s, "Source: USC parking citations file (Nov 2024 to Nov 2026). Class-day calendar from USC academic calendars.", { x: 0.6, y: 6.75, w: 11, h: 0.35, fontSize: 11, color: C.accent6 });
  s.addNotes(
    "SPEAKER B (about 1 minute).\n" +
    "Our data is every USC parking citation from November 11, 2024 to November 11, 2026: 81,693 tickets at 125 locations.\n" +
    "We narrow it down in three steps. One: we keep the 11 main-campus lots with at least 900 tickets, which leaves 58,754. These match the University Park lots on USC's parking rates sheet. " +
    "Two: we remove event days. Football games and shows have special event parking and much heavier enforcement. Any lot-day with an event ticket is dropped, 366 lot-days. " +
    "Three: we keep only normal school days, fall and spring class days, weekends included, and the hours 7am to 9pm. That leaves 34,676 tickets.\n" +
    "Then we turn tickets into a grid: one row for every lot, class day and hour, 56,798 rows. We train on Fall 2024 to Spring 2026 and save Fall 2026 as the test set.\n" +
    "Privacy: the file has plates and account IDs. Our code never even reads those columns.");

  // ======================= 5. What does 47% mean =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Data" });
  s.addText(`What does "${pct(royalNoon.share)}% at noon" actually mean?`, { placeholder: "title" });
  // waffle: one dot per class weekday at Royal St.
  const n = royalNoon.n, k = royalNoon.k, cols = 20, d = 0.27, gap = 0.06;
  for (let i = 0; i < n; i++) {
    const r = Math.floor(i / cols), c = i % cols;
    const on = i < k;
    s.addShape(pres.shapes.OVAL, { x: 0.6 + c * (d + gap), y: 1.45 + r * (d + gap), w: d, h: d,
      fill: { color: on ? C.accent1 : C.background2 }, line: { color: on ? C.accent1 : C.background2 }, objectName: `Day dot ${i + 1}` });
  }
  const waffleBottom = 1.45 + Math.ceil(n / cols) * (d + gap);
  T(s, [
    { text: `Each dot is one class weekday at Royal St. (${n} days). `, options: {} },
    { text: `Yellow = at least one ticket between 12:00 and 12:59 (${k} days).`, options: { bold: true } },
  ], { x: 0.6, y: waffleBottom + 0.1, w: 6.6, h: 0.65, fontSize: 14, color: C.text2 });
  const rx = 7.65;
  await circleIcon(s, W.WiRain, rx, 1.45, 0.85, HEX.lt2, HEX.accent2, "rain");
  T(s, "Like a rain forecast", { x: rx + 1.05, y: 1.45, w: 4.0, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
  T(s, `"${pct(royalNoon.share)}% chance" means enforcement was out on ${pct(royalNoon.share)}% of days like this one, not that you get wet ${pct(royalNoon.share)}% of the time.`,
    { x: rx + 1.05, y: 1.95, w: 4.0, h: 1.2, fontSize: 15, color: C.text2, valign: "top" });
  await circleIcon(s, F.FaSearch, rx, 3.45, 0.85, HEX.lt2, HEX.accent4, "magnifier");
  T(s, "Not your personal odds", { x: rx + 1.05, y: 3.45, w: 4.0, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
  T(s, "We only see tickets. Cars that parked and never got one leave no trace, so we measure when officers are active.",
    { x: rx + 1.05, y: 3.95, w: 4.0, h: 1.2, fontSize: 15, color: C.text2, valign: "top" });
  await circleIcon(s, F.FaBullseye, rx, 5.45, 0.85, HEX.lt2, HEX.dk1, "target");
  T(s, "Outcome Y = 1 or 0", { x: rx + 1.05, y: 5.45, w: 4.0, h: 0.45, fontSize: 20, bold: true, fontFace: THEME.headFontFace });
  T(s, "Per lot, day and hour: 1 if any ticket was written, else 0. Predictors: hour, weekday, semester.",
    { x: rx + 1.05, y: 5.95, w: 4.0, h: 0.95, fontSize: 15, color: C.text2, valign: "top" });
  s.addNotes(
    "SPEAKER B (about 1 minute).\n" +
    `Before the results, one important point on how to read our numbers. Take Royal St. at noon on weekdays: ${pct(royalNoon.share)}%. ` +
    `Each dot here is one class weekday at Royal St., ${n} of them. The yellow ones, ${k}, are days where at least one ticket was written between 12:00 and 12:59. ${k} divided by ${n} is ${pct(royalNoon.share)}%.\n` +
    "Think of a rain forecast. 47% does not mean you personally have a 47% chance of a ticket. We only see tickets; we never see the cars that parked and got away. " +
    "So our outcome measures whether enforcement was active in that lot in that hour.\n" +
    "Formally, the outcome is 1 if any ticket was written in a lot-day-hour and 0 otherwise. Our predictors are the hour, the day of the week, and the semester.\n" +
    "Now SPEAKER C shows what the forecast map looks like.");

  // ======================= 6. Heatmap =======================
  pres.addSection({ title: "Preliminary results" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Preliminary results" });
  s.addText("Forecast map: stormy weekdays, clear weekends", { placeholder: "title" });
  const hmH = 5.85, hmW = hmH * 2200 / 1800;
  s.addImage({ path: path.join(ROOT, "outputs/preliminary/figures/1_heatmap_lot_hour_weekday_weekend.png"), x: 0.6, y: 1.3, w: hmW, h: hmH,
    altText: "Heatmap of the share of class days with at least one ticket, by lot and hour, weekdays and weekends" });
  const cx = 0.6 + hmW + 0.4, cw = 12.73 - cx;
  const stat = async (y, big, label, Comp, col) => {
    card(s, cx, y, cw, 1.7, HEX.lt2, `Stat ${big}`);
    s.addImage({ data: await icon(Comp, col), x: cx + 0.2, y: y + 0.2, w: 0.7, h: 0.7, altText: label });
    T(s, big, { x: cx + 1.0, y: y + 0.15, w: cw - 1.15, h: 0.8, fontSize: 36, bold: true, color: col, fontFace: THEME.headFontFace, valign: "middle" });
    T(s, label, { x: cx + 0.2, y: y + 0.95, w: cw - 0.35, h: 0.7, fontSize: 14, color: C.text2, valign: "top" });
  };
  await stat(1.3, `${pct(share("Weekday"))}%`, "of weekday lot-hours had a ticket", W.WiThunderstorm, HEX.accent4);
  await stat(3.2, `${pct(share("Weekend"))}%`, "of weekend lot-hours had a ticket", W.WiDaySunny, HEX.accent1);
  card(s, cx, 5.1, cw, 2.05, HEX.dk1, "Hot spots card");
  T(s, [
    { text: "Hottest cells", options: { bold: true, color: C.accent1, breakLine: true } },
    { text: `Downey Way 12pm: ${pct(downeyNoon.share)}%`, options: { breakLine: true } },
    { text: `Downey Way 8am: ${pct(downey8.share)}%`, options: { breakLine: true } },
    { text: `McCarthy Way 1pm: ${pct(get("McCarthy Way", "Weekday", 13).share)}%`, options: {} },
  ], { x: cx + 0.2, y: 5.25, w: cw - 0.35, h: 1.8, fontSize: 15, color: C.background1, valign: "top" });
  s.addNotes(
    "SPEAKER C (about 1 minute).\n" +
    "This is our forecast map, still raw data, before any model. Rows are lots, columns are hours. Each number is the share of class days with at least one ticket in that hour. " +
    "Darker blue means stormier; white means exactly zero.\n" +
    `The big pattern jumps out: weekdays are stormy, weekends are mostly clear. Across all lots, ${pct(share("Weekday"))}% of weekday lot-hours had a ticket, versus ${pct(share("Weekend"))}% on weekends. ` +
    "And evenings are the calmest time almost everywhere; on weekends almost no lot gets a ticket after 5pm.\n" +
    `The hottest cells are Downey Way at noon, ${pct(downeyNoon.share)}%, Downey at 8am, ${pct(downey8.share)}%, and McCarthy Way at 1pm. ` +
    "Remember we compare hours within a lot, not lots with each other, since bigger lots simply hold more cars.");

  // ======================= 7. Royal St. =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Preliminary results" });
  s.addText("Poll answer: at Royal St., 3pm beats noon", { placeholder: "title" });
  const chW = 8.0, chH = chW / 2;
  s.addImage({ path: path.join(ROOT, "outputs/preliminary/figures/2_royal_st_hourly_weekday_weekend.png"), x: 0.6, y: 1.3, w: chW, h: chH,
    altText: "Royal St. share of class days with a ticket by hour, weekday versus weekend" });
  // weekday forecast strip
  const stripY = 5.55, cellW = chW / 14;
  T(s, "Weekday ticket forecast, Royal St.", { x: 0.6, y: stripY - 0.25, w: 6, h: 0.3, fontSize: 12, bold: true, color: C.text2 });
  for (let i = 0; i < 14; i++) {
    const r = get("Royal St.", "Weekday", HOURS[i]), wx = weather(r.share), x = 0.6 + i * cellW;
    T(s, hourLabel(HOURS[i]), { x, y: stripY + 0.1, w: cellW, h: 0.25, fontSize: 11, align: "center", color: C.text2 });
    s.addImage({ data: await icon(wx.Icon, wx.color), x: x + cellW * 0.12, y: stripY + 0.35, w: cellW * 0.76, h: cellW * 0.76, altText: wx.word });
    T(s, `${pct(r.share)}%`, { x, y: stripY + 0.35 + cellW * 0.76, w: cellW, h: 0.3, fontSize: 12, bold: true, align: "center" });
  }
  const rcx = 9.0, rcw = 3.73;
  card(s, rcx, 1.3, rcw, 1.75, HEX.dk1, "Answer card");
  T(s, [
    { text: "C) 3pm wins", options: { bold: true, color: C.accent1, fontSize: 22, breakLine: true } },
    { text: `${pct(royal3.share)}% of weekdays vs ${pct(royal9.share)}% at 9am and ${pct(royalNoon.share)}% at noon`, options: { fontSize: 15 } },
  ], { x: rcx + 0.25, y: 1.45, w: rcw - 0.45, h: 1.5, color: C.background1, valign: "top" });
  card(s, rcx, 3.25, rcw, 1.5, HEX.lt2, "Evening card");
  T(s, [
    { text: "Evenings clear up", options: { bold: true, fontSize: 18, breakLine: true } },
    { text: `5pm on falls steadily, down to ${pct(royal8pm.share)}% at 8pm`, options: { fontSize: 15, color: C.text2 } },
  ], { x: rcx + 0.25, y: 3.4, w: rcw - 0.45, h: 1.25, valign: "top" });
  card(s, rcx, 4.95, rcw, 1.75, HEX.lt2, "Weekend card");
  T(s, [
    { text: "Weekends: one squall", options: { bold: true, fontSize: 18, breakLine: true } },
    { text: `A 10am bump (${pct(royalSat10.share)}%), then 0% from 5pm on`, options: { fontSize: 15, color: C.text2 } },
  ], { x: rcx + 0.25, y: 5.1, w: rcw - 0.45, h: 1.5, valign: "top" });
  T(s, "Icons: clear under 10%, patchy 10 to 24%, cloudy 25 to 39%, storm 40% and up. Raw shares, before modeling.", { x: 0.6, y: 7.0, w: 11, h: 0.3, fontSize: 11, color: C.accent6 });
  s.addNotes(
    "SPEAKER C (about 1 minute 15 seconds).\n" +
    "Back to our poll. Who said 3pm? Congratulations, you read the forecast right.\n" +
    `At Royal St. on class weekdays, a ticket was written in the 3pm hour on ${pct(royal3.share)}% of days, compared with ${pct(royal9.share)}% at 9am and ${pct(royalNoon.share)}% at noon, which is the peak. ` +
    "The strip at the bottom turns the blue bars into a weather forecast: storms at noon, clouds most of the day, clearing in the evening.\n" +
    `From 5pm the risk falls steadily, down to ${pct(royal8pm.share)}% at 8pm. On weekends, the orange bars, it's quiet except a 10am bump of ${pct(royalSat10.share)}%, and zero from 5pm on.\n` +
    "One honest caveat: Royal only sells hourly parking on weekends, so pay rules may shape these patterns. And these are raw shares; the models with confidence intervals come next.");

  // ======================= 8. Downey Way =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Preliminary results" });
  s.addText("Downey Way: the 8am rush and the lunch storm", { placeholder: "title" });
  s.addImage({ path: path.join(ROOT, "outputs/preliminary/figures/3_downey_way_hourly_weekday_weekend.png"), x: 4.73, y: 1.3, w: chW, h: chH,
    altText: "Downey Way share of class days with a ticket by hour, weekday versus weekend" });
  const dl = [
    [W.WiThunderstorm, HEX.accent4, `8am: ${pct(downey8.share)}%`, `Then it drops to ${pct(downey9.share)}% at 9am. Arriving one hour later halves the risk.`],
    [W.WiThunderstorm, HEX.accent4, `12pm: ${pct(downeyNoon.share)}%`, "The stormiest lot-hour in our whole data set."],
    [W.WiNightClear, HEX.dk1, `${pct(downey5.share)}% at 5pm to ${pct(downey8pm.share)}% at 8pm`, "Downey takes daily pay Mon to Thu only after 4pm, which may explain the fade."],
  ];
  for (let i = 0; i < 3; i++) {
    const y = 1.3 + i * 1.95;
    card(s, 0.6, y, 3.8, 1.75, HEX.lt2, `Downey fact ${i + 1}`);
    s.addImage({ data: await icon(dl[i][0], dl[i][1]), x: 0.75, y: y + 0.15, w: 0.75, h: 0.75, altText: "weather icon" });
    T(s, dl[i][2], { x: 1.6, y: y + 0.15, w: 2.7, h: 0.75, fontSize: 20, bold: true, valign: "middle", fontFace: THEME.headFontFace });
    T(s, dl[i][3], { x: 0.8, y: y + 0.95, w: 3.45, h: 0.75, fontSize: 14, color: C.text2, valign: "top" });
  }
  card(s, 4.73, 5.6, chW, 1.25, HEX.dk1, "Takeaway banner");
  T(s, [
    { text: "Every lot has its own weather. ", options: { bold: true, color: C.accent1 } },
    { text: "Royal peaks at noon, Downey at 8am and noon. That's why we fit one model per lot.", options: { color: C.background1 } },
  ], { x: 5.0, y: 5.7, w: chW - 0.5, h: 1.05, fontSize: 17, valign: "middle" });
  s.addNotes(
    "SPEAKER C (about 45 seconds).\n" +
    `Downey Way has a different personality. There's an 8am rush: ${pct(downey8.share)}% of class weekdays have a ticket in the 8am hour, but at 9am it drops to ${pct(downey9.share)}%. ` +
    `So showing up one hour later roughly halves the risk. Then a lunch storm at noon, ${pct(downeyNoon.share)}%, the highest lot-hour in our data.\n` +
    `After 5pm it fades from ${pct(downey5.share)}% to ${pct(downey8pm.share)}% at 8pm. Downey only takes daily pay after 4pm Monday to Thursday, which may explain part of that, though we can't test it.\n` +
    "The point: every lot has its own weather, which is exactly why we fit a separate model per lot. SPEAKER D now shows the cheat sheet for all 11 lots and how we'll model it.");

  // ======================= 9. Cheat sheet =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Preliminary results" });
  s.addText("Weekday cheat sheet for all 11 lots", { placeholder: "title" });
  const colX = [0.6, 4.1, 8.4], rowH = 0.46, top = 1.75;
  T(s, "Lot", { x: colX[0], y: 1.3, w: 3, h: 0.35, fontSize: 14, bold: true, color: C.text2 });
  T(s, "Stormiest hour", { x: colX[1], y: 1.3, w: 4, h: 0.35, fontSize: 14, bold: true, color: C.accent4 });
  T(s, "Calmest hour, 8am to 4pm", { x: colX[2], y: 1.3, w: 4.3, h: 0.35, fontSize: 14, bold: true, color: C.accent5 });
  for (let i = 0; i < cheat.length; i++) {
    const r = cheat[i], y = top + i * rowH;
    if (i % 2 === 0) s.addShape(pres.shapes.RECTANGLE, { x: 0.5, y: y - 0.04, w: 12.33, h: rowH, fill: { color: C.background2 }, line: { color: HEX.lt2 }, objectName: `Row band ${i + 1}` });
    T(s, r.lot, { x: colX[0], y, w: 3.3, h: rowH - 0.08, fontSize: 15, bold: true, valign: "middle" });
    for (const [j, cell] of [[1, r.peak], [2, r.calm]]) {
      const wx = weather(cell.share);
      s.addImage({ data: await icon(wx.Icon, wx.color), x: colX[j], y: y - 0.02, w: rowH - 0.04, h: rowH - 0.04, altText: wx.word });
      T(s, `${hourLabel(cell.hour)}  ·  ${pct(cell.share)}%`, { x: colX[j] + 0.55, y, w: 3.4, h: rowH - 0.08, fontSize: 15, valign: "middle" });
    }
  }
  const n3 = cheat.filter(r => r.calm.hour === 15).length, n8 = cheat.filter(r => r.calm.hour === 8).length;
  T(s, `Patterns: 3pm is the calmest school-day hour at ${n3} lots, 8am at ${n8}. McCarthy Way (1-hour max) never drops below ${pct(cheat.find(r => r.lot === "McCarthy Way").calm.share)}% in the school day.`,
    { x: 0.6, y: top + 11 * rowH + 0.1, w: 12.1, h: 0.4, fontSize: 14, italic: true, color: C.text2 });
  s.addNotes(
    "SPEAKER D (about 1 minute).\n" +
    "Here is a first answer to our question for every lot, using weekdays and raw shares. The left column is each lot's stormiest hour; the right column is its calmest hour during the 8am to 4pm school day.\n" +
    `A few patterns: 3pm is the calmest school-day hour at ${n3} lots, including Royal St. and Downey Way, and 8am is calmest at ${n8}, mostly the quieter lots. ` +
    `McCarthy Way, which has a one-hour limit, never gets below ${pct(cheat.find(r => r.lot === "McCarthy Way").calm.share)}% during the school day.\n` +
    "Important: these are raw shares from all five terms. Some of these differences are small, and with 11 lots some 'safe hours' will look good by luck. " +
    "That's why the next step is proper models tested on new data, with confidence intervals.");

  // ======================= 10. Methods =======================
  pres.addSection({ title: "Methods" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Methods" });
  s.addText("Six forecasters, one test: Fall 2026", { placeholder: "title" });
  const meth = [
    [F.FaChartLine, "Logit", "L3", "Built for 0/1 outcomes; clear probability per hour"],
    [F.FaTree, "Random forest", "L7", "Finds hour × weekday interactions on its own"],
    [F.FaFilter, "Lasso logit", "L4", "All interactions, then shrinks the noisy ones"],
    [F.FaListOl, "Pruned tree", "L7", "Simple rules, like \"weekday and before 5pm\""],
    [F.FaBullseye, "Linear probability", "L3", "OLS on 0/1; easy to read, can leave [0, 1]"],
    [F.FaCalendarAlt, "Baseline", "L4", "Past share of days with a ticket in that hour"],
  ];
  for (let i = 0; i < 6; i++) {
    const c = i % 3, r = Math.floor(i / 3), x = 0.6 + c * 2.75, y = 1.35 + r * 2.15;
    card(s, x, y, 2.55, 1.95, HEX.lt2, `Method ${meth[i][1]}`);
    await circleIcon(s, meth[i][0], x + 0.2, y + 0.2, 0.65, HEX.lt1, HEX.accent2, meth[i][1]);
    T(s, meth[i][2], { x: x + 1.6, y: y + 0.25, w: 0.75, h: 0.3, fontSize: 12, bold: true, color: C.text2, align: "right" });
    T(s, meth[i][1], { x: x + 0.2, y: y + 0.9, w: 2.2, h: 0.35, fontSize: 16, bold: true, fontFace: THEME.headFontFace });
    T(s, meth[i][3], { x: x + 0.2, y: y + 1.25, w: 2.2, h: 0.65, fontSize: 12, color: C.text2, valign: "top" });
  }
  card(s, 8.95, 1.35, 3.78, 4.1, HEX.dk1, "Judge card");
  s.addImage({ data: await icon(F.FaTrophy, HEX.accent1), x: 9.2, y: 1.6, w: 0.65, h: 0.65, altText: "trophy" });
  T(s, "How a winner is picked", { x: 10.0, y: 1.6, w: 2.6, h: 0.65, fontSize: 17, bold: true, color: C.accent1, valign: "middle", fontFace: THEME.headFontFace });
  T(s, [
    { text: "Train on Fall 2024 to Spring 2026", options: { bullet: true, breakLine: true } },
    { text: "Forecast Fall 2026, which no model has seen", options: { bullet: true, breakLine: true } },
    { text: "Score: out-of-sample deviance and ROC/AUC (L4, L5)", options: { bullet: true, breakLine: true } },
    { text: "Bootstrap CIs per hour (L2): is 3pm really safer than noon?", options: { bullet: true } },
  ], { x: 9.2, y: 2.4, w: 3.35, h: 2.95, fontSize: 14, color: C.background1, valign: "top", paraSpaceAfter: 6 });
  T(s, [
    { text: "Not used: ", options: { bold: true } },
    { text: "RCT, RD, DiD, IV and causal trees (there's no treatment, and we ask when, not why); multinomial logit (wrong target)." },
  ], { x: 0.6, y: 5.75, w: 12.1, h: 0.7, fontSize: 14, color: C.text2 });
  s.addNotes(
    "SPEAKER D (about 1 minute).\n" +
    "So far we've shown raw data. Next we let six forecasters compete, fitted separately for every lot. Logit, our expected winner, since the outcome is 0 or 1. " +
    "Random forest, which finds interactions like weekday times hour by itself. Lasso logit, which starts with all interactions and shrinks the noisy ones. " +
    "A pruned classification tree, which gives simple rules. A linear probability model. And a baseline that just uses the past share of days with a ticket.\n" +
    "The judge is Fall 2026. We train on Fall 2024 through Spring 2026 and score each method on a semester it has never seen, by out-of-sample deviance and AUC. " +
    "Then we bootstrap confidence intervals for each hour, to check whether 3pm is really safer than noon or just lucky.\n" +
    "We don't use causal methods like RD, DiD or IV: there's no treatment here, we're asking when, not why.");

  // ======================= 11. Fine print =======================
  pres.addSection({ title: "Discussion" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Discussion" });
  s.addText("The fine print on our forecast", { placeholder: "title" });
  const fine = [
    [F.FaSearch, "Enforcement, not your odds", "We see tickets, not every car that parked. A high share means officers are active, not that you will be ticketed."],
    [F.FaMapMarkerAlt, "Hours within a lot, not lot vs lot", "Bigger lots hold more cars, so their raw numbers are higher. We never rank lots against each other."],
    [F.FaExclamationTriangle, "Some safe hours are luck", "11 lots × 14 hours is a lot of comparisons. Bootstrap CIs will tell real gaps from noise."],
    [F.FaClock, "Pay rules change by hour", "Jefferson takes pay only after 12pm; Royal sells hourly only on weekends. Rules, not luck, may drive patterns."],
    [F.FaUsers, "If everyone parks at 3pm...", "...officers may move to 3pm. Forecasts can change behavior (the Lucas critique, Lecture 1)."],
  ];
  for (let i = 0; i < 5; i++) {
    const c = i < 3 ? i : i - 3, r = i < 3 ? 0 : 1;
    const w = r === 0 ? 3.9 : 5.95, x = r === 0 ? 0.6 + c * 4.1 : 0.6 + c * 6.15, y = 1.35 + r * 2.85;
    card(s, x, y, w, 2.6, i === 4 ? HEX.dk1 : HEX.lt2, `Caveat ${i + 1}`);
    s.addImage({ data: await icon(fine[i][0], i === 4 ? HEX.accent1 : HEX.accent4), x: x + 0.25, y: y + 0.25, w: 0.55, h: 0.55, altText: fine[i][1] });
    T(s, fine[i][1], { x: x + 0.95, y: y + 0.2, w: w - 1.15, h: 0.65, fontSize: 17, bold: true, valign: "middle", color: i === 4 ? C.accent1 : C.text1, fontFace: THEME.headFontFace });
    T(s, fine[i][2], { x: x + 0.25, y: y + 1.0, w: w - 0.5, h: 1.45, fontSize: 15, valign: "top", color: i === 4 ? C.background1 : C.text2 });
  }
  s.addNotes(
    "SPEAKER E (about 1 minute).\n" +
    "Every forecast has fine print, and here's ours.\n" +
    "One: we measure enforcement, not your personal odds, because we only see the tickets. " +
    "Two: we compare hours within a lot, never lots with each other. " +
    "Three: with 11 lots and 14 hours, some 'safe hours' will look safe by luck; bootstrap confidence intervals will tell us which gaps are real. " +
    "Four: pay rules change by hour. Jefferson only takes pay after noon, Royal sells hourly parking only on weekends. Some patterns may come from rules rather than officers' schedules.\n" +
    "And five, our favorite: if this whole class starts parking at 3pm, enforcement might move to 3pm. Forecasts can change the thing they predict. That's the Lucas critique from Lecture 1.");

  // ======================= 12. Next steps =======================
  s = pres.addSlide({ masterName: "DARK_TOP", sectionTitle: "Discussion" });
  s.addText("Next steps, and today's forecast", { placeholder: "title" });
  const steps = [
    ["Today", "Raw forecast map for 11 lots (done)"],
    ["Dec 1 to 7", "Fit six methods per lot, score on Fall 2026"],
    ["Dec 1 to 7", "Bootstrap CIs; robustness check with events kept"],
    ["Dec 14", "Report: safest and riskiest hour per lot, with CIs"],
  ];
  for (let i = 0; i < 4; i++) {
    const x = 0.7 + i * 3.0;
    s.addShape(pres.shapes.OVAL, { x: x, y: 1.75, w: 0.55, h: 0.55, fill: { color: i === 0 ? C.accent1 : C.text2 }, line: { color: C.accent1, width: 2 }, objectName: `Timeline dot ${i + 1}` });
    T(s, String(i + 1), { x, y: 1.75, w: 0.55, h: 0.55, fontSize: 16, bold: true, align: "center", valign: "middle", color: i === 0 ? C.text1 : C.background1 });
    T(s, steps[i][0], { x, y: 2.5, w: 2.7, h: 0.4, fontSize: 18, bold: true, color: C.accent1, fontFace: THEME.headFontFace });
    T(s, steps[i][1], { x, y: 2.95, w: 2.6, h: 0.9, fontSize: 15, color: C.background1, valign: "top" });
  }
  card(s, 0.7, 4.35, 11.9, 2.2, HEX.dk2, "Forecast banner");
  s.addImage({ data: await icon(W.WiNightClear, HEX.accent1), x: 0.95, y: 4.6, w: 1.6, h: 1.6, altText: "clear night" });
  T(s, [
    { text: "Today's forecast for USC drivers", options: { bold: true, color: C.accent1, fontSize: 20, breakLine: true } },
    { text: "Storms at weekday lunchtime, patchy afternoons, clear evenings and weekends. Check your lot's forecast before you park.", options: { color: C.background1, fontSize: 18 } },
  ], { x: 2.8, y: 4.55, w: 9.5, h: 1.8, valign: "middle", fontFace: THEME.headFontFace });
  T(s, "Questions?", { x: 0.7, y: 6.75, w: 6, h: 0.45, fontSize: 18, bold: true, color: C.accent6 });
  s.addNotes(
    "SPEAKER E (about 45 seconds).\n" +
    "Where we are and what's next. Today we've shown the raw forecast map for all 11 lots. This week we fit the six methods on each lot and score them on Fall 2026. " +
    "Then we add bootstrap confidence intervals and a robustness check that puts event days back in. The final report on December 14 will give, for each lot, the safest and riskiest hour with confidence intervals.\n" +
    "So, today's forecast for USC drivers: storms at weekday lunchtime, patchy afternoons, clear evenings and weekends. Check your lot's forecast before you park. Thank you, happy to take questions.");

  // ======================= 13. Team =======================
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Discussion" });
  s.addText("Who did what", { placeholder: "title" });
  const team = [
    ["A", "Question & hook", "Slides 1 to 3"],
    ["B", "Data & outcome", "Slides 4 and 5"],
    ["C", "Results", "Slides 6 to 8"],
    ["D", "Cheat sheet & methods", "Slides 9 and 10"],
    ["E", "Caveats & next steps", "Slides 11 and 12"],
  ];
  for (let i = 0; i < 5; i++) {
    const x = 0.6 + i * 2.46;
    card(s, x, 1.45, 2.25, 4.4, HEX.lt2, `Team member ${team[i][0]}`);
    s.addShape(pres.shapes.OVAL, { x: x + 0.62, y: 1.75, w: 1.0, h: 1.0, fill: { color: C.text1 }, line: { color: C.text1 }, objectName: `Speaker badge ${team[i][0]}` });
    T(s, team[i][0], { x: x + 0.62, y: 1.75, w: 1.0, h: 1.0, fontSize: 32, bold: true, color: C.accent1, align: "center", valign: "middle", fontFace: THEME.headFontFace });
    T(s, "[Name]", { x: x + 0.15, y: 2.95, w: 1.95, h: 0.45, fontSize: 18, bold: true, align: "center" });
    T(s, team[i][1], { x: x + 0.15, y: 3.5, w: 1.95, h: 0.75, fontSize: 15, align: "center", color: C.text2, valign: "top" });
    T(s, team[i][2], { x: x + 0.15, y: 4.35, w: 1.95, h: 0.4, fontSize: 13, align: "center", color: C.accent6 });
    T(s, "Analysis role: [fill in]", { x: x + 0.15, y: 4.95, w: 1.95, h: 0.6, fontSize: 13, align: "center", italic: true, color: C.text2 });
  }
  T(s, "Code, data steps and every decision are in our project repo (R scripts reproduce every number and chart).", { x: 0.6, y: 6.2, w: 12.1, h: 0.4, fontSize: 14, color: C.text2 });
  s.addNotes(
    "Show this slide during Q&A, or skip it if time is short; the course asks each group to state who did what.\n" +
    "Fill in each member's name and analysis role before presenting. With a group of 4, Speaker D also presents slides 11 and 12.");

  await pres.writeFile({ fileName: OUT });
  if (APPLY_THEME) {
    const { applyTheme } = require(APPLY_THEME);
    await applyTheme(OUT, THEME);
  }
  console.log("wrote", OUT);
})();
