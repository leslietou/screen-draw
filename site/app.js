/* Screen Draw tutorial: a scroll-driven demo on a pinned Mac screen.
   Every frame the scene is rebuilt from scroll position alone, so scrolling back rewinds it. */
(() => {
  "use strict";

  const SVGNS = "http://www.w3.org/2000/svg";
  const C = { red: "#FF453A", yellow: "#FFD60A", green: "#32D74B", blue: "#0A84FF", white: "#F5F5F7" };
  const INK = "#2B2A2F";
  const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
  const seg = (t, a, b) => clamp((t - a) / (b - a));
  const easeOut = (t) => 1 - Math.pow(1 - t, 3);
  const easeInOut = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
  const lerp = (a, b, t) => a + (b - a) * t;

  function el(tag, attrs = {}, parent) {
    const n = document.createElementNS(SVGNS, tag);
    for (const k in attrs) n.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(n);
    return n;
  }

  /* ---------- hand-drawn geometry (seeded, so it never jitters between frames) ---------- */
  function rng(seed) {
    let a = seed >>> 0;
    return () => {
      a |= 0; a = (a + 0x6d2b79f5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  function wobble(pts, amp, seed) {
    if (!amp) return pts;
    const r = rng(seed);
    const p1 = r() * 6.28, p2 = r() * 6.28, p3 = r() * 6.28, p4 = r() * 6.28;
    return pts.map(([x, y], i) => [
      x + amp * (Math.sin(i * 0.31 + p1) * 0.65 + Math.sin(i * 0.83 + p2) * 0.35),
      y + amp * (Math.sin(i * 0.29 + p3) * 0.65 + Math.sin(i * 0.77 + p4) * 0.35),
    ]);
  }
  function smooth(pts) {
    if (pts.length < 2) return "";
    let d = `M${pts[0][0].toFixed(1)} ${pts[0][1].toFixed(1)}`;
    for (let i = 0; i < pts.length - 1; i++) {
      const p0 = pts[i - 1] || pts[i], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2] || p2;
      const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6];
      const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6];
      d += `C${c1[0].toFixed(1)} ${c1[1].toFixed(1)} ${c2[0].toFixed(1)} ${c2[1].toFixed(1)} ${p2[0].toFixed(1)} ${p2[1].toFixed(1)}`;
    }
    return d;
  }
  function sample(a, b, step = 24) {
    const n = Math.max(2, Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / step));
    const out = [];
    for (let i = 0; i <= n; i++) out.push([lerp(a[0], b[0], i / n), lerp(a[1], b[1], i / n)]);
    return out;
  }
  function polyline(corners, closed) {
    const pts = [];
    const cs = closed ? [...corners, corners[0]] : corners;
    for (let i = 0; i < cs.length - 1; i++) {
      const s = sample(cs[i], cs[i + 1]);
      pts.push(...(i ? s.slice(1) : s));
    }
    return pts;
  }
  function roughRect(x, y, w, h, seed, amp = 2.2, passes = 2) {
    let d = "";
    for (let p = 0; p < passes; p++) {
      const o = p * 1.6;
      const pts = polyline([[x - 4 + o, y + o], [x + w + o, y - o], [x + w - o, y + h + o], [x + o, y + h - o], [x + 6, y - 2 + o]], false);
      d += smooth(wobble(pts, amp, seed + p * 97));
    }
    return d;
  }
  function roughEllipse(cx, cy, rx, ry, seed, amp = 3, turns = 1.12) {
    const pts = [];
    const n = 44;
    const start = -2.2;
    for (let i = 0; i <= n * turns; i++) {
      const a = start + (i / n) * Math.PI * 2;
      const grow = 1 + 0.05 * (i / (n * turns));
      pts.push([cx + Math.cos(a) * rx * grow, cy + Math.sin(a) * ry * grow]);
    }
    return smooth(wobble(pts, amp, seed));
  }
  function roughLine(a, b, seed, amp = 1.6) {
    return smooth(wobble(sample(a, b, 30), amp, seed));
  }
  function roughDiamond(cx, cy, w, h, seed, amp = 2.2) {
    let d = "";
    for (let p = 0; p < 2; p++) {
      const o = p * 1.6;
      const pts = polyline([[cx + o, cy - h / 2 - 3], [cx + w / 2 + o, cy], [cx - o, cy + h / 2], [cx - w / 2, cy + o], [cx + 4, cy - h / 2 + 1]], false);
      d += smooth(wobble(pts, amp, seed + p * 31));
    }
    return d;
  }
  function head(tip, from, size = 22) {
    const ang = Math.atan2(tip[1] - from[1], tip[0] - from[0]);
    const l = [tip[0] - size * Math.cos(ang - 0.5), tip[1] - size * Math.sin(ang - 0.5)];
    const r = [tip[0] - size * Math.cos(ang + 0.5), tip[1] - size * Math.sin(ang + 0.5)];
    return `M${l[0].toFixed(1)} ${l[1].toFixed(1)}L${tip[0].toFixed(1)} ${tip[1].toFixed(1)}L${r[0].toFixed(1)} ${r[1].toFixed(1)}`;
  }
  function arrowD(pts, seed, amp = 1.6, size = 22) {
    const dense = polyline(pts, false);
    const w = wobble(dense, amp, seed);
    w[w.length - 1] = pts[pts.length - 1];
    return smooth(w) + head(pts[pts.length - 1], dense[dense.length - 3] || pts[0], size);
  }
  function bezierPts(p0, c1, c2, p3, n = 30) {
    const out = [];
    for (let i = 0; i <= n; i++) {
      const t = i / n, u = 1 - t;
      out.push([
        u * u * u * p0[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t * t * t * p3[0],
        u * u * u * p0[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t * t * t * p3[1],
      ]);
    }
    return out;
  }

  /* ---------- build the scene ---------- */
  const svg = document.getElementById("scene");
  const defs = el("defs", {}, svg);
  defs.innerHTML = `
    <linearGradient id="grad-ink" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="${C.yellow}"/><stop offset="1" stop-color="${C.red}"/>
    </linearGradient>
    <linearGradient id="slide-bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#17171D"/><stop offset="1" stop-color="#0F0F13"/>
    </linearGradient>
    <pattern id="grid" width="40" height="40" patternUnits="userSpaceOnUse">
      <circle cx="20" cy="20" r="1.6" fill="#C9C3B5"/>
    </pattern>
    <pattern id="hatch" width="14" height="14" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
      <line x1="0" y1="0" x2="0" y2="14" stroke="${C.blue}" stroke-width="2.4" opacity="0.55"/>
    </pattern>
    <clipPath id="board-clip"><rect id="board-wipe" x="0" y="0" width="0" height="900"/></clipPath>
    <clipPath id="shot-clip"><rect x="0" y="0" width="1440" height="900" rx="39"/></clipPath>
    <clipPath id="lens-clip"><circle id="lens-clip-c" cx="0" cy="0" r="170"/></clipPath>
    <filter id="lens-bend" filterUnits="userSpaceOnUse" x="-2000" y="-2000" width="6000" height="6000" color-interpolation-filters="sRGB">
      <feImage id="lens-map" result="map" preserveAspectRatio="none" x="0" y="0" width="340" height="340"/>
      <feDisplacementMap in="SourceGraphic" in2="map" scale="30" xChannelSelector="R" yChannelSelector="G"/>
    </filter>
    <radialGradient id="lens-shade"><stop offset="0.72" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.45"/></radialGradient>
    <linearGradient id="lens-glint" x1="0.15" y1="0" x2="0.85" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0.6"/><stop offset="0.32" stop-color="#fff" stop-opacity="0"/><stop offset="0.75" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity="0.18"/></linearGradient>
    <filter id="lens-soft" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="1.6"/></filter>`;

  const T = (x, y, txt, size, attrs = {}, parent) => {
    const n = el("text", { x, y, "font-size": size, "font-family": "-apple-system, BlinkMacSystemFont, 'Helvetica Neue', Arial, sans-serif", ...attrs }, parent);
    n.textContent = txt;
    return n;
  };

  // Everything the zoom lens can magnify lives in "world".
  const world = el("g", { id: "world" }, svg);
  el("rect", { x: 0, y: 0, width: 1440, height: 900, fill: "url(#slide-bg)" }, world);

  // Slide 1
  const slide1 = el("g", {}, world);
  T(120, 190, "Q3 launch", 78, { fill: "#F3F1EC", "font-weight": 700, "letter-spacing": "-2" }, slide1);
  T(122, 246, "Signups since the redesign", 30, { fill: "#8E8E96" }, slide1);
  T(112, 520, "+42%", 156, { fill: "#F3F1EC", "font-weight": 700, "letter-spacing": "-5" }, slide1);
  T(124, 576, "week over week", 28, { fill: "#8E8E96" }, slide1);
  T(122, 702, "Activation is up across every cohort.", 32, { fill: "#C9C7C1" }, slide1);
  const bars = [[760, 150, "Jun"], [900, 230, "Jul"], [1040, 300, "Aug"], [1180, 470, "Sep"]];
  bars.forEach(([x, h, m], i) => {
    el("rect", { x, y: 760 - h, width: 104, height: h, rx: 8, fill: i === 3 ? "#E9E6DF" : "#2F2F37" }, slide1);
    T(x + 52, 806, m, 24, { fill: "#77777F", "text-anchor": "middle" }, slide1);
  });
  const nextBtn = el("g", {}, slide1);
  const nextRect = el("rect", { x: 1222, y: 838, width: 150, height: 44, rx: 22, fill: "#2A2A31" }, nextBtn);
  T(1297, 867, "Next  →", 20, { fill: "#D9D7D1", "text-anchor": "middle", "font-weight": 600 }, nextBtn);

  // Slide 2
  const slide2 = el("g", { opacity: 0 }, world);
  T(120, 190, "What's next", 78, { fill: "#F3F1EC", "font-weight": 700, "letter-spacing": "-2" }, slide2);
  T(122, 246, "Q4 priorities", 30, { fill: "#8E8E96" }, slide2);
  [["Onboarding v2", 390], ["Team plans", 500], ["Mobile app", 610]].forEach(([s, y], i) => {
    T(170, y, `${i + 1}.`, 44, { fill: "#77777F", "font-weight": 600 }, slide2);
    T(230, y, s, 52, { fill: "#E9E6DF", "font-weight": 600, "letter-spacing": "-1" }, slide2);
  });

  // Menu bar
  const menubar = el("g", {}, world);
  el("rect", { x: 0, y: 0, width: 1440, height: 32, fill: "#1B1B21" }, menubar);
  el("circle", { cx: 26, cy: 16, r: 7, fill: "#C9C7C1" }, menubar);
  T(48, 22, "Slides", 15, { fill: "#E9E6DF", "font-weight": 700 }, menubar);
  ["File", "Edit", "View", "Play"].forEach((s, i) => T(112 + i * 52, 22, s, 15, { fill: "#B9B7B1" }, menubar));
  T(1410, 22, "9:41", 15, { fill: "#C9C7C1", "text-anchor": "end" }, menubar);
  const appIcon = el("g", { transform: "translate(1340 16)" }, menubar);
  el("path", { d: "M-7 6 L5 -6 L8 -3 L-4 9 Z", fill: "#C9C7C1" }, appIcon);
  el("circle", { cx: -9, cy: 8, r: 2, fill: C.red }, appIcon);

  // Whiteboard
  const board = el("g", { "clip-path": "url(#board-clip)" }, world);
  el("rect", { x: 0, y: 0, width: 1440, height: 900, fill: "#FBF8F1" }, board);
  const gridLayer = el("rect", { x: 0, y: 0, width: 1440, height: 900, fill: "url(#grid)", opacity: 0 }, board);
  const boardMarks = el("g", {}, board);

  // Marks on top of the screen
  const marks = el("g", { fill: "none", "stroke-linecap": "round", "stroke-linejoin": "round" }, world);
  const highlights = el("g", {}, marks);

  const M = {};
  function mark(id, attrs, parent = marks) {
    const p = el("path", { pathLength: 1, "stroke-dasharray": 1, "stroke-dashoffset": 1, opacity: 0, ...attrs }, parent);
    M[id] = p;
    return p;
  }

  // Annotation chapter marks
  mark("circle", { d: roughEllipse(302, 458, 238, 92, 11, 4), stroke: C.red, "stroke-width": 7 });
  const ARROW = [[548, 420], [1140, 272]];
  mark("arrow", { d: arrowD(ARROW, 21, 2.4, 26), stroke: C.red, "stroke-width": 7 });
  mark("box", { d: roughRect(96, 118, 392, 102, 31, 2.6), stroke: C.red, "stroke-width": 6, "vector-effect": "non-scaling-stroke" });
  mark("under", { d: roughLine([124, 268], [520, 262], 41, 2), stroke: C.blue, "stroke-width": 6 });
  const wavePts = [];
  for (let i = 0; i <= 40; i++) wavePts.push([124 + i * 7, 612 + Math.sin(i * 0.9) * 7]);
  mark("wave", { d: smooth(wavePts), stroke: "url(#grad-ink)", "stroke-width": 7 });
  mark("hi", { d: "M114 690 L652 690", stroke: C.yellow, "stroke-width": 44, "stroke-linecap": "butt", opacity: 0 }, highlights);
  M.hi.dataset.max = "0.42";
  const shipText = T(1150, 222, "", 46, { fill: C.yellow, "font-weight": 700, opacity: 0 }, marks);
  shipText.style.fontFamily = "'Instrument Serif', Georgia, serif";
  shipText.style.fontStyle = "italic";
  shipText.setAttribute("font-weight", 400);
  shipText.setAttribute("font-size", 60);

  // Modifier chapter marks
  mark("sline", { d: "M760 832 L1300 832", stroke: C.yellow, "stroke-width": 6 });
  const fillRect = el("g", { opacity: 0 }, marks);
  const fillShape = el("rect", { x: 1166, y: 270, width: 132, height: 500, rx: 4, fill: C.yellow, "fill-opacity": 0.22, stroke: C.yellow, "stroke-width": 6 }, fillRect);
  const band = el("rect", { x: 0, y: 0, width: 0, height: 0, fill: "rgba(10,132,255,0.10)", stroke: C.blue, "stroke-width": 2, "stroke-dasharray": "8 6", opacity: 0 }, svg);
  const selOutline = el("rect", { x: 1156, y: 260, width: 152, height: 520, fill: "none", stroke: C.blue, "stroke-width": 2.5, "stroke-dasharray": "9 7", opacity: 0 }, marks);

  // Slide 2 marks
  mark("check", { d: smooth(wobble([[520, 372], [540, 392], [556, 402], [575, 380], [600, 345], [625, 318]], 1, 5)), stroke: C.green, "stroke-width": 8 });
  mark("teamUnder", { d: roughLine([228, 520], [520, 516], 51, 2), stroke: C.green, "stroke-width": 7 });
  mark("mobileRing", { d: roughEllipse(380, 592, 190, 62, 61, 3), stroke: C.green, "stroke-width": 7 });

  // Board marks (geometry recomputed every frame, so the hand-drawn look can morph to clean)
  const B = {};
  ["boxA", "boxB", "boxC", "diamond", "ab", "bc", "ad"].forEach((k) => {
    B[k] = el("path", { pathLength: 1, "stroke-dasharray": 1, "stroke-dashoffset": 1, opacity: 0, fill: "none",
      ...(k.length > 2 ? { "vector-effect": "non-scaling-stroke" } : {}),
      stroke: k === "diamond" ? C.red : k.length === 2 ? INK : C.blue, "stroke-width": 5, "stroke-linecap": "round", "stroke-linejoin": "round" }, boardMarks);
  });
  const hatchC = el("rect", { x: 0, y: 0, width: 0, height: 0, fill: "url(#hatch)", opacity: 0 }, boardMarks);
  boardMarks.insertBefore(hatchC, boardMarks.firstChild);
  const labels = {};
  [["A", "Idea", C.blue], ["B", "Build", C.blue], ["C", "Ship", C.blue], ["D", "Ready?", C.red]].forEach(([k, s, c]) => {
    labels[k] = T(0, 0, "", 40, { fill: c, "text-anchor": "middle", "font-weight": 600 }, boardMarks);
    labels[k].dataset.full = s;
  });
  const snapDot = el("circle", { cx: 0, cy: 0, r: 9, fill: "none", stroke: C.blue, "stroke-width": 3, opacity: 0 }, boardMarks);
  const boardSel = [0, 1].map(() => el("rect", { x: 0, y: 0, width: 0, height: 0, rx: 6, fill: "none", stroke: C.blue, "stroke-width": 2.5, "stroke-dasharray": "9 7", opacity: 0 }, boardMarks));

  // Zoom chapter: a mark drawn while the whole screen is zoomed in
  mark("zoomUnder", { d: roughLine([228, 414], [596, 409], 71, 2), stroke: C.blue, "stroke-width": 6 });

  // Spotlight, flash
  const overlay = el("g", {}, svg);
  const spot = el("path", { "fill-rule": "evenodd", fill: "rgba(4,4,8,0.7)", opacity: 0 }, overlay);
  const flash = el("rect", { x: 0, y: 0, width: 1440, height: 900, fill: "#fff", opacity: 0 }, overlay);

  // Zoom lens: a scaled copy of the world, clipped to a circle
  const lens = el("g", { opacity: 0 }, svg);
  const lensInner = el("g", { "clip-path": "url(#lens-clip)" }, lens);
  el("rect", { x: -2000, y: -2000, width: 6000, height: 6000, fill: "#0E0E12" }, lensInner);
  // The rim bends the picture like thick glass: a displacement map that pulls the sample point inward near the edge.
  const bendWrap = el("g", { filter: "url(#lens-bend)" }, lensInner);
  const lensUse = el("use", { href: "#world" }, bendWrap);
  (() => {
    const N = 512, cv = document.createElement("canvas");
    cv.width = cv.height = N;
    const ctx = cv.getContext("2d"), img = ctx.createImageData(N, N);
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
      const dx = (x + 0.5) / N * 2 - 1, dy = (y + 0.5) / N * 2 - 1, r = Math.hypot(dx, dy);
      const t = Math.min(Math.max((r - 0.72) / 0.28, 0), 1), b = t * t;
      const nx = r > 0 ? dx / r : 0, ny = r > 0 ? dy / r : 0;
      const i = (y * N + x) * 4;
      img.data[i] = 128 - nx * b * 127; img.data[i + 1] = 128 - ny * b * 127; img.data[i + 2] = 128; img.data[i + 3] = 255;
    }
    ctx.putImageData(img, 0, 0);
    document.getElementById("lens-map").setAttribute("href", cv.toDataURL());
  })();
  // Glass: darker edges inside and light caught on the rim (no outline), floating on a soft shadow.
  const lensShade = el("circle", { cx: 0, cy: 0, r: 170, fill: "url(#lens-shade)" }, lensInner);
  const lensGlint = el("circle", { cx: 0, cy: 0, r: 167, fill: "none", stroke: "url(#lens-glint)", "stroke-width": 6, filter: "url(#lens-soft)" }, lensInner);
  lens.style.filter = "drop-shadow(0 10px 22px rgba(0,0,0,0.45))";

  // Toolbar
  const toolbar = el("g", { opacity: 0 }, svg);
  el("rect", { x: 448, y: 52, width: 544, height: 54, rx: 14, fill: "rgba(28,28,34,0.92)", stroke: "rgba(255,255,255,0.08)" }, toolbar);
  const toolPill = el("rect", { x: 0, y: 59, width: 40, height: 40, rx: 9, fill: "#F3F1EC" }, toolbar);
  const tools = ["pen", "highlighter", "line", "arrow", "rect", "ellipse", "text", "eraser"];
  const toolX = (i) => 480 + i * 44;
  const toolIcons = {};
  tools.forEach((t, i) => {
    const g = el("g", { transform: `translate(${toolX(i)} 79)`, fill: "none", stroke: "#D9D7D1", "stroke-width": 2.4, "stroke-linecap": "round", "stroke-linejoin": "round" }, toolbar);
    toolIcons[t] = g;
    const icon = {
      pen: "M-8 6 C-4 -4, 0 8, 4 -2 S 8 -6, 9 -7",
      highlighter: "M-8 7 L8 7 M-5 3 L3 -7 L7 -3 L-1 7",
      line: "M-8 8 L8 -8",
      arrow: "M-8 8 L8 -8 M0 -8 L8 -8 L8 0",
      rect: "M-9 -7 H9 V7 H-9 Z",
      ellipse: "M9 0 A9 7.5 0 1 1 -9 0 A9 7.5 0 1 1 9 0",
      text: "M-8 7 L-3 -7 L2 7 M-6 2 H0 M5 7 V0 M5 3 C5 0 9 0 9 3 V7",
      eraser: "M-8 3 L1 -6 L8 1 L1 8 H-3 Z M-4 -1 L4 7",
    }[t];
    el("path", { d: icon }, g);
  });
  const swatches = [C.red, C.yellow, C.green, C.blue, C.white];
  const swX = (i) => 852 + i * 24;
  const swRing = el("circle", { cx: 0, cy: 79, r: 11, fill: "none", stroke: "#fff", "stroke-width": 2 }, toolbar);
  swatches.forEach((c, i) => el("circle", { cx: swX(i), cy: 79, r: 7.5, fill: c }, toolbar));
  el("circle", { cx: swX(5), cy: 79, r: 7.5, fill: "url(#grad-ink)" }, toolbar);

  // Whiteboard toolbar: the app's second row, under the main one, only on the board.
  const boardBar = el("g", { opacity: 0 }, toolbar);
  el("rect", { x: 448, y: 112, width: 446, height: 54, rx: 14, fill: "rgba(28,28,34,0.92)", stroke: "rgba(255,255,255,0.08)" }, boardBar);
  const BBX = { diamond: 480, elbow: 524, fill: 568, look: 612, grid: 656, align: 714, group: 758, ungroup: 802, export: 860 };
  const BB_ICON = {
    diamond: ["M0 -9 L9 0 L0 9 L-9 0 Z"],
    elbow: ["M-9 0 H8 M3 -5 L8 0 L3 5", "M-8 -8 V2 H8 M3 -3 L8 2 L3 7"],
    fill: ["M-8 -8 H8 V8 H-8 Z M-8 2 L2 -8 M-3 8 L8 -3"],
    look: ["M-7 -7 H7 V7 H-7 Z", "M-9 6 C-5 -8, 0 10, 4 -4 S 9 -2, 9 -6"],
    grid: ["M-9 -9 H9 V9 H-9 Z M-3 -9 V9 M3 -9 V9 M-9 -3 H9 M-9 3 H9"],
    align: ["M-9 -9 V9 M-5 -7 H8 V-2 H-5 Z M-5 2 H3 V7 H-5 Z"],
    group: ["M-9 -4 H4 V9 H-9 Z M-4 -4 V-9 H9 V4 H4"],
    ungroup: ["M-9 -4 H4 V9 H-9 Z M-4 -4 V-9 H9 V4 H4"],
    export: ["M-7 -1 V8 H7 V-1 M0 4 V-9 M-4 -5 L0 -9 L4 -5"],
  };
  const bb = {};
  Object.entries(BBX).forEach(([k, x]) => {
    const pill = el("rect", { x: x - 20, y: 119, width: 40, height: 40, rx: 9, fill: "#F3F1EC", opacity: 0 }, boardBar);
    const g = el("g", { transform: `translate(${x} 139)`, fill: "none", stroke: "#D9D7D1", "stroke-width": 2.2, "stroke-linecap": "round", "stroke-linejoin": "round" }, boardBar);
    const icons = BB_ICON[k].map((d) => el("path", { d, ...(k === "ungroup" ? { "stroke-dasharray": "3 3" } : {}) }, g));
    bb[k] = { pill, g, icons };
  });
  // A dropdown, like the fill, align and export menus in the app.
  const menu = el("g", { opacity: 0 }, svg);
  const menuBg = el("rect", { x: 0, y: 0, width: 0, height: 0, rx: 10, fill: "rgba(40,40,46,0.97)", stroke: "rgba(255,255,255,0.1)" }, menu);
  menuBg.style.filter = "drop-shadow(0 10px 24px rgba(0,0,0,0.3))";
  const menuHi = el("rect", { x: 0, y: 0, width: 0, height: 30, rx: 6, fill: "#0A84FF", opacity: 0 }, menu);
  const menuItems = Array.from({ length: 8 }, () => T(0, 0, "", 19, { fill: "#F3F1EC" }, menu));

  // Toast
  const toast = el("g", { opacity: 0 }, svg);
  const toastBg = el("rect", { x: 0, y: 790, width: 300, height: 52, rx: 26, fill: "rgba(28,28,34,0.94)", stroke: "rgba(255,255,255,0.1)" }, toast);
  const toastText = T(720, 823, "", 20, { fill: "#F3F1EC", "text-anchor": "middle", "font-weight": 600 }, toast);

  // Copy: the preview card in the corner, a live miniature of the world
  const CARD = { x: 1016, y: 562, w: 392, h: 306, k: 368 / 1440 };
  const shot = el("g", { display: "none" }, svg);
  const shotBg = el("rect", { x: CARD.x, y: CARD.y, width: CARD.w, height: CARD.h, rx: 20, fill: "#1F1F1F", stroke: "rgba(255,255,255,0.12)", "stroke-width": 1.5 }, shot);
  shotBg.style.filter = "drop-shadow(0 12px 28px rgba(0,0,0,0.45))";
  const shotPic = el("g", { transform: `translate(${CARD.x + 12} ${CARD.y + 12}) scale(${CARD.k})`, "clip-path": "url(#shot-clip)" }, shot);
  el("use", { href: "#world" }, shotPic);
  el("rect", { x: CARD.x + 12, y: CARD.y + 12, width: 368, height: 230, rx: 10, fill: "none", stroke: "rgba(255,255,255,0.12)", "stroke-width": 1.5 }, shot);
  T(CARD.x + 20, CARD.y + 280, "Copied", 21, { fill: "#C9C7C1", "font-weight": 500 }, shot);
  const CROP_BTN = [CARD.x + CARD.w - 66, CARD.y + 273];
  const cropPill = el("rect", { x: CROP_BTN[0] - 54, y: CROP_BTN[1] - 20, width: 108, height: 40, rx: 11 }, shot);
  const cropLabel = el("g", { transform: `translate(${CROP_BTN[0]} ${CROP_BTN[1]})` }, shot);
  el("path", { d: "M-36 -11 V5 H-20 M-41 -6 H-25 V10", fill: "none", "stroke-width": 2.4, "stroke-linecap": "round", "stroke-linejoin": "round" }, cropLabel);
  T(-10, 7, "Crop", 21, { "font-weight": 500 }, cropLabel);

  // Crop screen: dimmed picture, a selection with handles, and the bar
  const crop = el("g", { display: "none" }, svg);
  const cropDim = el("path", { "fill-rule": "evenodd", fill: "rgba(0,0,0,0.5)" }, crop);
  const cropBox = el("rect", { fill: "none", stroke: "#fff", "stroke-width": 2.5 }, crop);
  const cropKnobs = Array.from({ length: 8 }, () => el("circle", { r: 7, fill: "#fff" }, crop));
  // Bars are drawn around 0,0 and moved into place.
  function cropBar(w, parts) {
    const g = el("g", { display: "none" }, crop);
    el("rect", { x: -w / 2, y: -31, width: w, height: 62, rx: 18, fill: "#1F1F1F", stroke: "rgba(255,255,255,0.12)", "stroke-width": 1.5 }, g);
    parts(g);
    return g;
  }
  function barButton(g, x, w, label, key, filled) {
    el("rect", { x, y: -22, width: w, height: 44, rx: 11, fill: filled ? "rgba(255,255,255,0.9)" : "rgba(255,255,255,0.1)" }, g);
    const t = T(x + w / 2, 7, label, 21, { fill: filled ? "#000" : "#fff", "text-anchor": "middle", "font-weight": 500 }, g);
    const k = el("tspan", { dx: 9, "fill-opacity": filled ? 0.6 : 0.7 }, t);
    k.textContent = key;
  }
  const cropHint = cropBar(470, (g) => {
    T(-211, 7, "Drag over the part you want", 21, { fill: "#fff", "font-weight": 500 }, g);
    barButton(g, 76, 150, "Cancel", "Esc", false);
  });
  const cropDone = cropBar(294, (g) => {
    barButton(g, -138, 117, "Copy", "↩", true);
    barButton(g, -12, 150, "Cancel", "Esc", false);
  });

  // Link chapter: a little button pad and a link being typed
  const pad = el("g", { opacity: 0 }, svg);
  el("rect", { x: 1060, y: 560, width: 300, height: 220, rx: 22, fill: "#1A1A20", stroke: "rgba(255,255,255,0.1)", "stroke-width": 2 }, pad);
  const padKeys = [];
  const padIcons = ["pen", "spot", "zoom", "board", "halo", "clear"];
  padIcons.forEach((k, i) => {
    const x = 1084 + (i % 3) * 88, y = 584 + Math.floor(i / 3) * 88;
    const g = el("g", { transform: `translate(${x} ${y})` }, pad);
    const r = el("rect", { x: 0, y: 0, width: 76, height: 76, rx: 14, fill: "#26262D" }, g);
    padKeys.push({ g, r, k });
    const ic = el("g", { transform: "translate(38 38)", fill: "none", stroke: "#E9E6DF", "stroke-width": 3, "stroke-linecap": "round" }, g);
    const d = {
      pen: "M-12 10 C-6 -6, 0 12, 6 -2 S 12 -10, 13 -11",
      spot: "M14 0 A14 14 0 1 1 -14 0 A14 14 0 1 1 14 0",
      zoom: "M9 0 A9 9 0 1 1 -9 0 A9 9 0 1 1 9 0 M7 7 L15 15",
      board: "M-14 -10 H14 V10 H-14 Z M-6 16 H6",
      halo: "M12 0 A12 12 0 1 1 -12 0 A12 12 0 1 1 12 0 M0 -3 V3",
      clear: "M-10 -10 L10 10 M10 -10 L-10 10",
    }[k];
    el("path", { d }, ic);
    if (k === "spot") el("circle", { r: 5, fill: "#E9E6DF", stroke: "none" }, ic);
  });
  const link = el("g", { opacity: 0 }, svg);
  el("rect", { x: 380, y: 120, width: 680, height: 76, rx: 38, fill: "rgba(28,28,34,0.95)", stroke: "rgba(255,255,255,0.12)" }, link);
  const linkText = T(420, 170, "", 34, { fill: "#F3F1EC", "font-family": "ui-monospace, 'SF Mono', Menlo, monospace" }, link);

  // Cursor highlight ring and click ripples
  const halo = el("circle", { cx: 0, cy: 0, r: 34, fill: "rgba(255,214,10,0.10)", stroke: C.yellow, "stroke-width": 4, opacity: 0 }, svg);
  const ripples = [0, 1].map((i) => el("circle", { cx: 0, cy: 0, r: 0, fill: "none", stroke: i ? C.blue : C.red, "stroke-width": 4, "stroke-dasharray": i ? "10 8" : "none", opacity: 0 }, svg));

  // Cursor
  const cursor = el("g", {}, svg);
  const pointer = el("path", { d: "M0 0 L0 30 L8 23 L13 35 L18 33 L13 21 L24 21 Z", fill: "#fff", stroke: "#111", "stroke-width": 2, "stroke-linejoin": "round" }, cursor);
  const indicator = el("circle", { cx: 26, cy: 30, r: 7, fill: C.red, stroke: "rgba(0,0,0,0.4)", "stroke-width": 1.5, opacity: 0 }, cursor);
  const hand = el("g", { opacity: 0 }, cursor);
  el("path", { d: "M8 34 C2 26 0 20 4 18 C7 17 9 20 11 23 L11 4 C11 0 17 0 17 4 L17 15 C17 11 23 11 23 15 L23 17 C23 13 29 13 29 17 L29 19 C29 16 35 16 35 20 L35 30 C35 38 30 42 24 42 L16 42 C13 42 10 38 8 34 Z", fill: "#fff", stroke: "#111", "stroke-width": 2, "stroke-linejoin": "round" }, hand);

  const cross = el("g", { opacity: 0, fill: "none", "stroke-linecap": "round" }, cursor);
  ["#111", "#fff"].forEach((c, i) => el("path", { d: "M-16 0 H16 M0 -16 V16", stroke: c, "stroke-width": i ? 2.5 : 6 }, cross));

  /* ---------- per-frame scene state helpers ---------- */
  let state;
  function resetScene() {
    state = { cursor: [720, 520], cursorMode: "pointer", color: C.red, tool: "pen", toolbar: 0, toast: null, glow: C.red, theme: "night" };
    for (const k in M) { M[k].setAttribute("opacity", 0); M[k].setAttribute("stroke-dashoffset", 1); M[k].removeAttribute("transform"); }
    for (const k in B) { B[k].setAttribute("opacity", 0); B[k].setAttribute("stroke-dashoffset", 1); B[k].removeAttribute("transform"); }
    for (const k in labels) { labels[k].textContent = ""; }
    shipText.textContent = ""; shipText.setAttribute("opacity", 0);
    slide1.setAttribute("opacity", 1); slide1.removeAttribute("transform");
    slide2.setAttribute("opacity", 0); slide2.removeAttribute("transform");
    nextRect.setAttribute("fill", "#2A2A31");
    fillRect.setAttribute("opacity", 0); fillRect.removeAttribute("transform");
    band.setAttribute("opacity", 0); selOutline.setAttribute("opacity", 0); selOutline.removeAttribute("transform");
    document.getElementById("board-wipe").setAttribute("width", 0);
    gridLayer.setAttribute("opacity", 0); hatchC.setAttribute("opacity", 0); snapDot.setAttribute("opacity", 0);
    spot.setAttribute("opacity", 0); flash.setAttribute("opacity", 0); lens.setAttribute("opacity", 0);
    halo.setAttribute("opacity", 0); ripples.forEach((r) => r.setAttribute("opacity", 0));
    pad.setAttribute("opacity", 0); link.setAttribute("opacity", 0); linkText.textContent = "";
    padKeys.forEach((p) => p.r.setAttribute("fill", "#26262D"));
    marks.setAttribute("opacity", 1);
  }
  function draw(id, p) {
    const m = M[id] || B[id];
    m.setAttribute("opacity", p > 0 ? (m.dataset.max || 1) : 0);
    m.setAttribute("stroke-dasharray", 1);
    m.setAttribute("stroke-dashoffset", 1 - p);
  }
  function fade(id, o) { const m = M[id]; if (+m.getAttribute("opacity") > 0) m.setAttribute("opacity", o * (m.dataset.max || 1)); }
  function along(path, p) {
    const len = path.getTotalLength();
    const pt = path.getPointAtLength(len * clamp(p));
    return [pt.x, pt.y];
  }
  function moveCursor(from, to, p) {
    const e = easeInOut(clamp(p));
    state.cursor = [lerp(from[0], to[0], e), lerp(from[1], to[1], e)];
  }
  function drawWithCursor(id, p) {
    draw(id, p);
    if (p > 0 && p < 1) state.cursor = along(M[id] || B[id], p);
  }
  // Shapes are dragged corner to corner in the app, so they grow from the
  // press point instead of being traced like a pen stroke.
  function growShape(node, p, x0, y0) {
    node.setAttribute("opacity", p > 0 ? 1 : 0);
    node.setAttribute("stroke-dasharray", "none");
    const k = Math.max(0.001, p);
    node.setAttribute("transform", p >= 1 ? "" : `translate(${x0} ${y0}) scale(${k}) translate(${-x0} ${-y0})`);
  }
  function dragBox(id, p, from, to) {
    growShape(M[id], p, from[0], from[1]);
    if (p > 0 && p < 1) state.cursor = [lerp(from[0], to[0], p), lerp(from[1], to[1], p)];
  }
  // Arrows are dragged from tail to tip; the head rides the cursor.
  function dragArrow(p) {
    const [a, b] = ARROW;
    const e = [lerp(a[0], b[0], Math.max(p, 0.02)), lerp(a[1], b[1], Math.max(p, 0.02))];
    M.arrow.setAttribute("d", arrowD([a, e], 21, 2.4, 26 * Math.min(1, 0.4 + p)));
    M.arrow.setAttribute("opacity", p > 0 ? 1 : 0);
    M.arrow.setAttribute("stroke-dashoffset", 0);
    if (p > 0 && p < 1) state.cursor = e;
  }
  // Glides through a list of points, pausing briefly on each.
  function tour(pts, p) {
    const n = pts.length - 1;
    const x = clamp(p) * n, i = Math.min(n - 1, Math.floor(x)), f = x - i;
    const e = easeInOut(seg(f, 0.3, 0.7));
    state.cursor = [lerp(pts[i][0], pts[i + 1][0], e), lerp(pts[i][1], pts[i + 1][1], e)];
  }
  // Moves through legs [start, end, from, to]; later legs take over once they begin.
  function route(t, legs) {
    state.cursor = legs[0][2];
    legs.forEach(([a, b, from, to]) => { if (t >= a) moveCursor(from, to, seg(t, a, b)); });
  }
  // A click: a ripple where the pointer is, and a pressed board-bar button if named.
  function click(t, at, x, y, key) {
    const q = seg(t, at, at + 0.08);
    if (q > 0 && q < 1) { state.dblclick = [x, y, q]; if (key) state.bbPress = [key, q]; }
  }
  const BBY = 139;
  // The part of slide 2 that gets cropped: the list and everything drawn on it.
  const CROP_FROM = [120, 312], CROP_TO = [640, 676];
  // Whole-screen zoom keeps the point under the pointer still.
  const ZF = [400, 400];
  const zoomPt = (p, s) => [ZF[0] + (p[0] - ZF[0]) * s, ZF[1] + (p[1] - ZF[1]) * s];
  function typeInto(node, full, p) { node.textContent = full.slice(0, Math.round(full.length * clamp(p))); }
  function showToast(text, o) { state.toast = { text, o }; }
  function wobbleAmp() { return state.sketch ?? 2.4; }

  /* ---------- board geometry ---------- */
  function boardGeometry(moveB, amp, elbow, bd = {}) {
    const part = (k, a, b) => { const q = bd[k]; return q > 0 && q < 1 ? [lerp(a[0], b[0], q), lerp(a[1], b[1], q)] : b; };
    const A = { x: 220, y: 300, w: 260, h: 130 };
    const Bx = { x: 640, y: lerp(300, 520, moveB), w: 260, h: 130 };
    const Cx = { x: 1040, y: 520, w: 260, h: 130 };
    // Drawn a little off-center; the align step lines it up under Idea.
    const D = { cx: 394 - 44 * (state.alignD || 0), cy: 660, w: 250, h: 170 };
    const a1 = [A.x + A.w + 10, A.y + A.h / 2];
    const b1 = [Bx.x - 10, Bx.y + Bx.h / 2];
    let ab;
    if (elbow > 0) {
      const mx = lerp((a1[0] + b1[0]) / 2, 560, elbow);
      const pts = [a1, [mx, a1[1]], [mx, b1[1]], b1];
      ab = arrowD(pts, 7, amp * 0.6, 20);
    } else {
      ab = arrowD([a1, part("ab", a1, b1)], 7, amp * 0.6, 20);
    }
    const c0 = [Bx.x + Bx.w + 10, Bx.y + Bx.h / 2], c1 = [Cx.x - 10, Cx.y + Cx.h / 2];
    const d0 = [A.x + A.w / 2, A.y + A.h + 10], d1 = [D.cx, D.cy - D.h / 2 - 10];
    return {
      A, B: Bx, C: Cx, D,
      boxA: roughRect(A.x, A.y, A.w, A.h, 101, amp),
      boxB: roughRect(Bx.x, Bx.y, Bx.w, Bx.h, 202, amp),
      boxC: roughRect(Cx.x, Cx.y, Cx.w, Cx.h, 303, amp),
      diamond: roughDiamond(D.cx, D.cy, D.w, D.h, 404, amp),
      ab,
      bc: arrowD([c0, part("bc", c0, c1)], 8, amp * 0.6, 20),
      ad: arrowD([d0, part("ad", d0, d1)], 9, amp * 0.6, 20),
      bEnd: b1, aStart: a1,
      ends: { ab: part("ab", a1, b1), bc: part("bc", c0, c1), ad: part("ad", d0, d1) },
      corners: {
        boxA: [[A.x - 4, A.y], [A.x + A.w, A.y + A.h]],
        boxB: [[Bx.x - 4, Bx.y], [Bx.x + Bx.w, Bx.y + Bx.h]],
        boxC: [[Cx.x - 4, Cx.y], [Cx.x + Cx.w, Cx.y + Cx.h]],
        diamond: [[D.cx - D.w / 2, D.cy - D.h / 2], [D.cx + D.w / 2, D.cy + D.h / 2]],
      },
    };
  }
  function placeLabel(k, box, p) {
    const l = labels[k];
    l.setAttribute("x", box.cx ?? box.x + box.w / 2);
    l.setAttribute("y", (box.cy ?? box.y + box.h / 2) + 14);
    typeInto(l, l.dataset.full, p);
  }

  /* ---------- the story ---------- */
  const K = (...k) => k;
  const steps = [
    // 1. Start
    { ch: [1, "Start <em>drawing</em>"], say: "This is your screen. Slides, a demo, a doc. Anything you'd record.",
      run(t) { moveCursor([900, 600], [720, 470], t); } },
    { say: "Press <kbd>⌥⇧D</kbd>. Your whole screen is now a canvas.", keys: [[0.05, K("option", "shift", "d")]],
      run(t) { state.toolbar = easeOut(seg(t, 0.2, 0.55)); state.cursorMode = t > 0.3 ? "draw" : "pointer"; moveCursor([720, 470], [480, 390], seg(t, 0.5, 1)); } },
    { say: "Just draw. Lines come out smooth, like a good marker.", aside: "Even a shaky trackpad stroke lands clean.",
      run(t) { state.cursorMode = "draw"; state.cursor = [480, 390]; drawWithCursor("circle", easeInOut(seg(t, 0.1, 0.8))); } },

    // 2. Tools and colors
    { ch: [2, "Tools and <em>colors</em>"], say: "<kbd>A</kbd> for an arrow.", keys: [[0.05, K("a")]],
      run(t) { state.cursorMode = "draw"; state.tool = "arrow"; moveCursor([480, 390], [548, 420], seg(t, 0, 0.25)); dragArrow(easeInOut(seg(t, 0.25, 0.8))); } },
    { say: "<kbd>R</kbd> for a box.\n<kbd>C</kbd> for a circle.\n<kbd>D</kbd> for a diamond.", keys: [[0.05, K("r")]],
      run(t) { state.cursorMode = "draw"; state.tool = "rect"; moveCursor([1140, 272], [92, 118], seg(t, 0, 0.25)); dragBox("box", easeInOut(seg(t, 0.3, 0.8)), [92, 118], [488, 220]); } },
    { say: "<kbd>1</kbd> to <kbd>5</kbd> switch colors.\n<kbd>G</kbd> rolls a random gradient.", keys: [[0.02, K("4")], [0.5, K("g")]],
      run(t) {
        state.cursorMode = "draw"; state.tool = "pen";
        state.color = t > 0.04 ? C.blue : C.red; if (t > 0.52) state.color = "grad";
        moveCursor([488, 220], [124, 268], seg(t, 0, 0.12));
        drawWithCursor("under", easeInOut(seg(t, 0.12, 0.45)));
        if (t > 0.45) moveCursor([520, 262], [124, 612], seg(t, 0.45, 0.58));
        drawWithCursor("wave", easeInOut(seg(t, 0.58, 0.92)));
      } },
    { say: "<kbd>H</kbd> highlights.\n<kbd>T</kbd> types.", keys: [[0.02, K("2", "h")], [0.5, K("t")]],
      run(t) {
        state.cursorMode = "draw"; state.color = C.yellow; state.tool = t > 0.5 ? "text" : "highlighter";
        moveCursor([404, 612], [114, 690], seg(t, 0, 0.12));
        drawWithCursor("hi", easeInOut(seg(t, 0.12, 0.45)));
        if (t > 0.48) { moveCursor([652, 690], [1150, 222], seg(t, 0.48, 0.6)); shipText.setAttribute("opacity", 1); typeInto(shipText, "Ship it!", seg(t, 0.62, 0.9)); }
      } },
    { say: "<kbd>E</kbd> erases a whole mark in one swipe.\n<kbd>⌘⌫</kbd> clears the lot.", aside: "<kbd>[</kbd> and <kbd>]</kbd> make lines thinner and wider.", keys: [[0.02, K("e")], [0.55, K("command", "delete")]],
      run(t) {
        state.cursorMode = "draw"; state.tool = "eraser"; state.color = C.yellow;
        moveCursor([1150, 222], [830, 280], seg(t, 0, 0.18));
        if (t > 0.18) { moveCursor([830, 280], [890, 410], seg(t, 0.18, 0.42)); fade("arrow", 1 - seg(t, 0.25, 0.4)); }
        if (t > 0.57) { const o = 1 - easeOut(seg(t, 0.57, 0.8)); marks.setAttribute("opacity", o); }
      } },

    // 3. Modifiers and selection
    { ch: [3, "Hold a key, <em>change</em> the mark"], say: "Hold <kbd>⇧</kbd> and lines go perfectly straight. Squares stay square.", keys: [[0.02, K("l")], [0.25, K("shift")]],
      clearsBefore: true,
      run(t) {
        state.toolbar = 1; state.cursorMode = "draw"; state.tool = "line"; state.color = C.yellow;
        moveCursor([890, 410], [760, 832], seg(t, 0, 0.2));
        const p = easeInOut(seg(t, 0.25, 0.75));
        draw("sline", p); if (p > 0 && p < 1) state.cursor = [lerp(760, 1300, p), 832];
      } },
    { say: "Hold <kbd>⌥</kbd> to fill a shape.", keys: [[0.02, K("r", "option")]],
      run(t) {
        state.cursorMode = "draw"; state.tool = "rect"; state.color = C.yellow;
        moveCursor([1300, 832], [1166, 270], seg(t, 0, 0.2));
        const p = easeInOut(seg(t, 0.22, 0.75));
        if (p > 0) {
          fillRect.setAttribute("opacity", 1);
          fillShape.setAttribute("width", Math.max(1, 132 * p)); fillShape.setAttribute("height", Math.max(1, 500 * p));
          state.cursor = [1166 + 132 * p, 270 + 500 * p];
        }
      } },
    { say: "Hold <kbd>⌘</kbd> and drag to select. Then move it anywhere.", keys: [[0.02, K("command")]],
      run(t) {
        state.cursorMode = "pointer"; state.tool = "rect";
        fillShape.setAttribute("width", 132); fillShape.setAttribute("height", 500); fillRect.setAttribute("opacity", 1);
        moveCursor([1298, 770], [1130, 240], seg(t, 0, 0.15));
        const b = easeInOut(seg(t, 0.15, 0.42));
        if (b > 0 && b < 1) {
          band.setAttribute("opacity", 1);
          band.setAttribute("x", 1130); band.setAttribute("y", 240);
          band.setAttribute("width", 200 * b); band.setAttribute("height", 570 * b);
          state.cursor = [1130 + 200 * b, 240 + 570 * b];
        }
        if (t > 0.42) {
          selOutline.setAttribute("opacity", 1);
          const mv = easeInOut(seg(t, 0.5, 0.85));
          const dx = -280 * mv;
          fillRect.setAttribute("transform", `translate(${dx} 0)`);
          selOutline.setAttribute("transform", `translate(${dx} 0)`);
          moveCursor([1330, 810], [1232, 520], seg(t, 0.42, 0.5));
          if (t > 0.5) state.cursor = [1232 + dx, 520];
        }
      } },
    { say: "<kbd>⌘Z</kbd> undoes. Nothing you draw is permanent.", keys: [[0.05, K("command", "z")]],
      run(t) {
        state.cursorMode = "pointer";
        fillShape.setAttribute("width", 132); fillShape.setAttribute("height", 500); fillRect.setAttribute("opacity", 1);
        selOutline.setAttribute("opacity", 1);
        const dx = -280 * (1 - easeInOut(seg(t, 0.2, 0.55)));
        fillRect.setAttribute("transform", `translate(${dx} 0)`); selOutline.setAttribute("transform", `translate(${dx} 0)`);
        state.cursor = [952, 520];
        if (t > 0.7) selOutline.setAttribute("opacity", 1 - seg(t, 0.7, 0.85));
      } },

    // 4. Click through
    { ch: [4, "Click <em>through</em>"], say: "Need to click your slides? Hold <kbd>fn</kbd>. Clicks pass right through to the app below.", aside: "Your drawings stay put.", keys: [[0.05, K("fn")]],
      run(t) {
        fillRect.setAttribute("opacity", 1);
        state.cursorMode = t > 0.08 ? "hand" : "draw";
        moveCursor([952, 520], [1290, 856], seg(t, 0.1, 0.45));
        if (t > 0.5) nextRect.setAttribute("fill", t < 0.6 ? "#4A4A55" : "#2A2A31");
        const out = easeInOut(seg(t, 0.58, 0.7)), inn = easeOut(seg(t, 0.7, 0.88));
        slide1.setAttribute("opacity", 1 - out); slide1.setAttribute("transform", `translate(${-40 * out} 0)`);
        slide2.setAttribute("opacity", inn); slide2.setAttribute("transform", `translate(${40 * (1 - inn)} 0)`);
        if (t > 0.5) { const r = ripples[0]; const q = seg(t, 0.5, 0.75); r.setAttribute("cx", 1290); r.setAttribute("cy", 856); r.setAttribute("r", 8 + 40 * q); r.setAttribute("opacity", (1 - q) * 0.9); r.setAttribute("stroke", "#F3F1EC"); }
      } },
    { say: "Let go, and you're drawing again.", keys: [[0.05, K("3")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1); fillRect.setAttribute("opacity", 1);
        state.cursorMode = "draw"; state.color = C.green; state.tool = "pen";
        moveCursor([1290, 856], [520, 372], seg(t, 0, 0.25));
        drawWithCursor("check", easeInOut(seg(t, 0.28, 0.6)));
      } },
    { say: "Or flip it with <kbd>I</kbd> for click-through mode.\nClick as usual, hold <kbd>fn</kbd> to draw.", keys: [[0.05, K("i")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1); fillRect.setAttribute("opacity", 1);
        state.cursorMode = t > 0.1 ? "pointer" : "draw"; state.color = C.green;
        moveCursor([625, 318], [900, 430], seg(t, 0.1, 0.7));
        if (t > 0.1) showToast("Click-through mode on", Math.min(seg(t, 0.1, 0.2), 1 - seg(t, 0.8, 0.95)));
      } },

    // 5. Fade
    { ch: [5, "Let it <em>fade</em>"], say: "Press <kbd>F</kbd> and marks melt away a few seconds after you stop.", aside: "Perfect for pointing at things without cleaning up after.", keys: [[0.03, K("f")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.cursorMode = "draw"; state.color = C.green;
        if (t > 0.05) showToast("Fade on (3s)", Math.min(seg(t, 0.05, 0.12), 1 - seg(t, 0.25, 0.32)));
        moveCursor([900, 430], [228, 520], seg(t, 0.05, 0.25));
        drawWithCursor("teamUnder", easeInOut(seg(t, 0.28, 0.5)));
        const f = 1 - easeOut(seg(t, 0.6, 0.9));
        fillRect.setAttribute("opacity", f); fade("check", f); fade("teamUnder", f); fade("sline", f);
      } },
    { say: "Hold <kbd>⌃</kbd> while you draw to keep a mark.", keys: [[0.03, K("control")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        fillRect.setAttribute("opacity", 0); ["check", "teamUnder", "sline"].forEach((k) => M[k].setAttribute("opacity", 0));
        state.cursorMode = "draw"; state.color = C.green;
        moveCursor([520, 516], [380, 530], seg(t, 0, 0.2));
        drawWithCursor("mobileRing", easeInOut(seg(t, 0.22, 0.7)));
        if (t > 0.75) showToast("Kept", Math.min(seg(t, 0.75, 0.82), 1 - seg(t, 0.92, 1)));
      } },

    // 6. Cursor highlight
    { ch: [6, "Find the <em>cursor</em>"], say: "<kbd>⌥⇧H</kbd> puts a ring around your cursor, so nobody loses it.", keys: [[0.05, K("option", "shift", "h")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1); draw("mobileRing", 1);
        state.cursorMode = "draw"; state.color = C.green; state.halo = easeOut(seg(t, 0.12, 0.3));
        const a = seg(t, 0.15, 1) * Math.PI * 2;
        state.cursor = [880 + Math.cos(a) * 180, 420 + Math.sin(a * 2) * 90];
      } },
    { say: "Every click ripples. Right clicks get their own.", keys: [],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1); draw("mobileRing", 1);
        state.cursorMode = "pointer"; state.halo = 1;
        moveCursor([1060, 420], [1000, 330], seg(t, 0, 0.2));
        if (t > 0.4) moveCursor([1000, 330], [1160, 470], seg(t, 0.4, 0.55));
        [[0.22, 1000, 330, 0], [0.6, 1160, 470, 1]].forEach(([at, x, y, i]) => {
          const q = seg(t, at, at + 0.25);
          if (q > 0 && q < 1) { const r = ripples[i]; r.setAttribute("cx", x); r.setAttribute("cy", y); r.setAttribute("r", 20 + 60 * easeOut(q)); r.setAttribute("opacity", 1 - q); r.setAttribute("stroke", i ? C.blue : C.red); }
        });
      } },
    { say: "Done? One press of <kbd>esc</kbd> and your screen is yours again.", keys: [[0.05, K("esc")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.cursorMode = "pointer";
        const o = 1 - easeOut(seg(t, 0.12, 0.4));
        M.mobileRing.setAttribute("opacity", o); M.mobileRing.setAttribute("stroke-dashoffset", 0);
        state.toolbar = o; state.cursor = [1160, 470];
      } },

    // 7. Spotlight, zoom, screenshots (on your regular screen)
    { ch: [7, "Show what <em>matters</em>"], say: "<kbd>⌥⇧S</kbd> turns on the spotlight. Everything else steps back.", aside: "Works any time, drawing or not.", keys: [[0.05, K("option", "shift", "s")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.cursorMode = "pointer";
        state.spot = easeOut(seg(t, 0.12, 0.3));
        tour([[1160, 470], [420, 372], [380, 482], [370, 592]], seg(t, 0.2, 0.95));
      } },
    { say: "<kbd>⌥⇧M</kbd> brings a magnifier that follows your cursor.", aside: "<kbd>⌃[</kbd> and <kbd>⌃]</kbd> resize it. <kbd>⌃−</kbd> and <kbd>⌃=</kbd> magnify more or less.", keys: [[0.02, K("option", "shift", "s")], [0.25, K("option", "shift", "m")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.cursorMode = "pointer";
        state.spot = 1 - easeOut(seg(t, 0.04, 0.2));
        state.lens = easeOut(seg(t, 0.3, 0.45));
        tour([[370, 592], [380, 482], [420, 372], [330, 190]], seg(t, 0.35, 0.95));
      } },
    { say: "<kbd>⌥⇧Z</kbd> zooms the whole screen.\nPinch or <kbd>⌘</kbd> + scroll to zoom. Drag or scroll to move around.", aside: "Keep drawing while zoomed. <kbd>Esc</kbd> exits.", dur: 4200,
      keys: [[0.06, K("option", "shift", "z")], [0.42, K("option", "shift", "d")], [0.5, []]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.color = C.blue;
        state.lens = 1 - easeOut(seg(t, 0.02, 0.1));
        state.wz = easeInOut(seg(t, 0.14, 0.38));
        state.toolbar = easeOut(seg(t, 0.44, 0.56));
        state.cursorMode = t > 0.46 ? "draw" : "pointer";
        const s = 1 + state.wz;
        const p = easeInOut(seg(t, 0.56, 0.9));
        draw("zoomUnder", p);
        const start = zoomPt([228, 414], 2);
        if (p > 0 && p < 1) state.cursor = zoomPt(along(M.zoomUnder, p), s);
        else if (p >= 1) state.cursor = zoomPt([596, 409], 2);
        else route(t, [[0, 0.1, [330, 190], ZF], [0.4, 0.54, ZF, start]]);
      } },
    { say: "<kbd>⌥⇧C</kbd> copies your whole screen.\nDrawings in, toolbar out.", aside: "Works any time, drawing or not. While drawing, <kbd>S</kbd> saves a file instead.", dur: 4200,
      keys: [[0.01, K("option", "shift", "z")], [0.12, []], [0.46, K("option", "shift", "c")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.cursorMode = "draw"; state.color = C.green;
        state.wz = 1 - easeInOut(seg(t, 0.02, 0.12));
        state.toolbar = 1;
        moveCursor(zoomPt([596, 409], 2), along(M.mobileRing, 0), seg(t, 0.04, 0.15));
        drawWithCursor("mobileRing", easeInOut(seg(t, 0.15, 0.34)));
        if (t > 0.34) moveCursor(along(M.mobileRing, 1), [1160, 470], seg(t, 0.34, 0.46));
        state.flash = seg(t, 0.5, 0.54) * (1 - seg(t, 0.54, 0.68));
        state.shot = easeOut(seg(t, 0.62, 0.7));
      } },
    { say: "Only need part of it? Click the preview, drag over what you want, press <kbd>return</kbd>.", aside: "Now paste it anywhere.", dur: 5600,
      keys: [[0.66, K("return")], [0.78, []]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        const open = t >= 0.2 && t < 0.77;
        // The crop screen covers the toolbar and the cursor ring.
        state.halo = open ? 0 : 1; state.toolbar = open ? 0 : 1;
        state.color = C.green; state.cursorMode = open ? "cross" : t < 0.2 ? "pointer" : "draw";
        state.shot = t < 0.2 ? 1 : 0; state.shotHover = t > 0.12;
        const drag = easeInOut(seg(t, 0.42, 0.6));
        state.crop = open ? { o: Math.min(seg(t, 0.2, 0.23), 1 - seg(t, 0.74, 0.77)), drag, bar: t < 0.42 ? "hint" : t >= 0.62 ? "done" : null } : null;
        const at = [CARD.x + 262, CARD.y + 128];
        route(t, [[0.02, 0.14, [1160, 470], at], [0.27, 0.4, at, CROP_FROM], [0.8, 0.95, CROP_TO, [1160, 470]]]);
        if (t >= 0.42 && t < 0.8) state.cursor = [lerp(CROP_FROM[0], CROP_TO[0], drag), lerp(CROP_FROM[1], CROP_TO[1], drag)];
        const q = seg(t, 0.15, 0.2);
        if (q > 0 && q < 1) { const r = ripples[0]; r.setAttribute("cx", at[0]); r.setAttribute("cy", at[1]); r.setAttribute("r", 20 + 40 * easeOut(q)); r.setAttribute("opacity", 1 - q); r.setAttribute("stroke", C.red); }
        if (t > 0.77) showToast("Cropped screenshot copied", Math.min(seg(t, 0.78, 0.82), 1 - seg(t, 0.96, 1)));
      } },

    // 8. Whiteboard
    { ch: [8, "The <em>whiteboard</em>"], theme: "paper", say: "<kbd>⌥⇧W</kbd> swaps your screen for a clean board.", keys: [[0.05, K("option", "shift", "w")]],
      run(t) {
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1);
        state.halo = 1; state.board = easeInOut(seg(t, 0.15, 0.6)); state.toolbar = 1; state.cursorMode = "draw"; state.color = C.blue;
        M.mobileRing.setAttribute("opacity", 1 - state.board);
        M.zoomUnder.setAttribute("opacity", 1 - state.board);
        moveCursor([1160, 470], [220, 300], seg(t, 0.5, 0.95));
      } },
    { theme: "paper", say: "Draw two boxes. Join them with an arrow, and it sticks.", keys: [[0.02, K("r")], [0.6, K("a")]],
      run(t) {
        state.halo = 1; state.board = 1; state.toolbar = 1; state.cursorMode = "draw"; state.color = C.blue; state.tool = "rect";
        state.boardDraw = { boxA: easeInOut(seg(t, 0.05, 0.3)), boxB: easeInOut(seg(t, 0.36, 0.6)), ab: easeInOut(seg(t, 0.68, 0.9)) };
        state.boardCursor = t < 0.33 ? ["boxA", seg(t, 0.05, 0.3)] : t < 0.64 ? ["boxB", seg(t, 0.36, 0.6)] : ["ab", seg(t, 0.68, 0.9)];
        if (t > 0.6) { state.tool = "arrow"; state.color = INK; }
        state.snap = seg(t, 0.86, 0.9) * (1 - seg(t, 0.95, 1));
      } },
    { theme: "paper", say: "Move a box. The arrow follows.", keys: [[0.05, K("command")]],
      run(t) {
        state.halo = 1; state.board = 1; state.toolbar = 1; state.cursorMode = "pointer";
        state.boardDraw = { boxA: 1, boxB: 1, ab: 1 };
        state.moveB = easeInOut(seg(t, 0.25, 0.8));
        state.boardCursor = ["moveB", seg(t, 0, 0.25)];
      } },
    { theme: "paper", say: "Double-click a shape to write in it.", keys: [],
      run(t) {
        state.halo = 1; state.board = 1; state.toolbar = 1; state.cursorMode = "pointer"; state.moveB = 1;
        state.boardDraw = { boxA: 1, boxB: 1, ab: 1 };
        state.typeA = seg(t, 0.2, 0.45); state.typeB = seg(t, 0.6, 0.85);
        state.boardCursor = ["labels", t];
        if (t > 0.08 && t < 0.2) state.dblclick = [350, 365, seg(t, 0.08, 0.2)];
        if (t > 0.48 && t < 0.6) state.dblclick = [770, 585, seg(t, 0.48, 0.6)];
      } },
    { theme: "paper", say: "<kbd>⌘→</kbd> adds the next step for you, already linked.", keys: [[0.05, K("command", "right")]],
      run(t) {
        state.halo = 1; state.board = 1; state.toolbar = 1; state.cursorMode = "pointer"; state.moveB = 1; state.typeA = 1; state.typeB = 1;
        const p = easeOut(seg(t, 0.15, 0.5));
        state.boardDraw = { boxA: 1, boxB: 1, ab: 1, boxC: p > 0 ? 1 : 0, bc: p > 0 ? 1 : 0 };
        state.boardPop = { boxC: p, bc: p };
        state.boardCursor = ["static", [900, 700]];
        state.typeC = seg(t, 0.55, 0.8);
      } },
    { theme: "paper", say: "<kbd>D</kbd> draws a diamond for the big decisions.", keys: [[0.02, K("d")], [0.6, K("a")]],
      run(t) {
        state.halo = 1; state.board = 1; state.toolbar = 1; state.cursorMode = "draw"; state.color = C.red; state.tool = t < 0.6 ? "diamond" : "arrow";
        state.moveB = 1; state.typeA = 1; state.typeB = 1; state.typeC = 1;
        state.boardDraw = { boxA: 1, boxB: 1, ab: 1, boxC: 1, bc: 1, diamond: easeInOut(seg(t, 0.08, 0.45)), ad: easeInOut(seg(t, 0.62, 0.85)) };
        state.boardCursor = t < 0.5 ? ["diamond", seg(t, 0.08, 0.45)] : ["ad", seg(t, 0.62, 0.85)];
        state.typeD = seg(t, 0.46, 0.6);
      } },
    { theme: "paper", say: "<kbd>⌘'</kbd> snaps to a grid.\nThe arrow button bends the selected arrow into an elbow.\nThe fill button hatches the selected shape.",
      aside: "<kbd>⌘</kbd>-click to select.", dur: 5600,
      keys: [[0.03, K("command", "'")], [0.16, []], [0.29, K("command")], [0.37, []], [0.66, K("command")], [0.74, []]],
      run(t) {
        boardBase(); state.cursorMode = "pointer";
        state.grid = easeOut(seg(t, 0.05, 0.18));
        const arrowMid = [560, 475], ship = [1170, 585];
        const hatch = [BBX.fill + 40, 229];
        route(t, [[0, 0.01, [1170, 760], [1170, 760]], [0.17, 0.29, [1170, 760], arrowMid], [0.36, 0.45, arrowMid, [BBX.elbow, BBY]],
          [0.6, 0.68, [BBX.elbow, BBY], ship], [0.72, 0.79, ship, [BBX.fill, BBY]], [0.82, 0.87, [BBX.fill, BBY], hatch]]);
        click(t, 0.31, ...arrowMid); click(t, 0.47, BBX.elbow, BBY, "elbow");
        click(t, 0.69, ...ship); click(t, 0.8, BBX.fill, BBY, "fill"); click(t, 0.88, ...hatch);
        state.elbow = easeInOut(seg(t, 0.49, 0.6));
        if (t > 0.31 && t < 0.69) state.bsel = { keys: ["ab"] };
        if (t > 0.69) state.bsel = { keys: ["boxC"] };
        if (t > 0.8 && t < 0.89) state.menu = { x: BBX.fill - 20, items: ["No fill", "Hatched", "Cross-hatched", "Solid"], hi: t > 0.85 ? 1 : -1 };
        state.hatch = easeOut(seg(t, 0.89, 0.97));
      } },
    { theme: "paper", say: "<kbd>⌘</kbd>-drag to select a few shapes.\nThe align button lines them up.\n<kbd>⌘G</kbd> groups them.", dur: 5000,
      keys: [[0.1, K("command")], [0.36, []], [0.8, K("command", "g")]],
      run(t) {
        boardBase(); state.cursorMode = "pointer"; state.grid = 1; state.elbow = 1; state.hatch = 1;
        const from = [BBX.fill + 40, 229], b0 = [170, 270], b1 = [540, 770];
        const item = [BBX.align + 40, 229];
        route(t, [[0, 0.1, from, b0], [0.12, 0.34, b0, b1], [0.4, 0.5, b1, [BBX.align, BBY]], [0.55, 0.6, [BBX.align, BBY], item], [0.7, 0.8, item, [720, 560]]]);
        if (t > 0.12 && t < 0.36) state.band = [b0, [lerp(b0[0], b1[0], easeInOut(seg(t, 0.12, 0.34))), lerp(b0[1], b1[1], easeInOut(seg(t, 0.12, 0.34)))]];
        click(t, 0.52, BBX.align, BBY, "align"); click(t, 0.62, ...item);
        if (t > 0.52 && t < 0.63) state.menu = { x: BBX.align - 20, items: ["Align left", "Align centers", "Align right", "Align top", "Align middles", "Align bottom", "Distribute horizontally", "Distribute vertically"], hi: t > 0.59 ? 1 : -1 };
        state.alignD = easeInOut(seg(t, 0.63, 0.76));
        if (t > 0.35) state.bsel = { keys: ["boxA", "diamond"], group: t > 0.82 };
      } },
    { theme: "paper", say: "The look button switches hand&#8209;drawn and clean.\nThe share button exports a PNG or SVG.", dur: 4600,
      run(t) {
        boardBase(); state.cursorMode = "pointer"; state.grid = 1; state.elbow = 1; state.hatch = 1; state.alignD = 1;
        const look = [BBX.look, BBY], exp = [BBX.export, BBY], png = [BBX.export + 40, 195];
        route(t, [[0, 0.12, [720, 560], look], [0.56, 0.66, look, exp], [0.7, 0.76, exp, png], [0.84, 0.95, png, [1060, 760]]]);
        click(t, 0.14, ...look, "look"); click(t, 0.42, ...look, "look");
        state.sketch = 2.4 * (1 - easeInOut(seg(t, 0.16, 0.36))) + 2.4 * easeInOut(seg(t, 0.44, 0.6));
        click(t, 0.68, ...exp, "export"); click(t, 0.78, ...png);
        if (t > 0.68 && t < 0.79) state.menu = { x: BBX.export - 20, items: ["Export as PNG…", "Export as SVG…"], hi: t > 0.75 ? 0 : -1 };
        if (t > 0.8) showToast("Board saved as Whiteboard.png", Math.min(seg(t, 0.8, 0.86), 1 - seg(t, 0.95, 1)));
      } },

    // 9. Links
    { ch: [9, "One <em>tap</em>"], say: "Every action has its own link, like <code>screendraw://spotlight</code>.", aside: "Put them on a Stream Deck, in Raycast, or in Apple Shortcuts. One tap, nothing to remember.",
      run(t) {
        state.board = 0; state.halo = 1; state.cursorMode = "pointer"; state.toolbar = 1;
        slide1.setAttribute("opacity", 0); slide2.setAttribute("opacity", 1); M.mobileRing.setAttribute("opacity", 1); M.mobileRing.setAttribute("stroke-dashoffset", 0);
        link.setAttribute("opacity", easeOut(seg(t, 0.05, 0.18)));
        typeInto(linkText, "screendraw://spotlight", seg(t, 0.12, 0.45));
        pad.setAttribute("opacity", easeOut(seg(t, 0.3, 0.45)));
        const press = t > 0.55 && t < 0.62;
        padKeys[1].r.setAttribute("fill", press ? C.yellow : t > 0.62 ? "#3A3A44" : "#26262D");
        moveCursor([720, 500], [1210, 650], seg(t, 0.35, 0.55));
        state.spot = easeOut(seg(t, 0.6, 0.75));
        if (state.spot > 0) moveCursor([1210, 650], [400, 592], seg(t, 0.65, 0.95));
      } },
  ];

  // The finished flowchart, before the board-bar steps change it.
  function boardBase() {
    Object.assign(state, { halo: 1, board: 1, toolbar: 1, moveB: 1, typeA: 1, typeB: 1, typeC: 1, typeD: 1 });
    state.boardDraw = { boxA: 1, boxB: 1, ab: 1, boxC: 1, bc: 1, diamond: 1, ad: 1 };
    state.boardCursor = null; state.bsel = null; state.menu = null; state.band = null;
  }

  /* ---------- render the narration column ---------- */
  const stepsEl = document.getElementById("steps");
  let chapterStart = 0;
  steps.forEach((s, i) => {
    const d = document.createElement("section");
    d.className = "step" + (s.ch ? " first" : "");
    d.setAttribute("aria-label", `Step ${i + 1}`);
    let html = "";
    if (s.ch) html += `<h2 class="chapter"><span class="n num">${s.ch[0]}</span><span>${s.ch[1]}</span></h2>`;
    html += `<p class="say">${s.say.split("\n").map((l) => `<span class="ln">${l}</span>`).join("")}</p>`;
    if (s.aside) html += `<p class="aside">${s.aside}</p>`;
    d.innerHTML = html;
    stepsEl.appendChild(d);
    s.node = d;
    if (s.ch) chapterStart = i;
    s.theme = s.theme || "night";
  });

  /* ---------- keyboard ---------- */
  const kb = document.getElementById("keyboard");
  const rows = [
    { fn: true, keys: [["esc", "esc", 1.5], ...Array.from({ length: 12 }, (_, i) => [`f${i + 1}`, `F${i + 1}`, 1]), ["power", "", 1]] },
    { keys: [["`", "`"], ["1", "1"], ["2", "2"], ["3", "3"], ["4", "4"], ["5", "5"], ["6", "6"], ["7", "7"], ["8", "8"], ["9", "9"], ["0", "0"], ["-", "-"], ["=", "="], ["delete", "delete", 1.5]] },
    { keys: [["tab", "tab", 1.5], ..."QWERTYUIOP".split("").map((c) => [c.toLowerCase(), c]), ["[", "["], ["]", "]"], ["\\", "\\"]] },
    { keys: [["caps", "caps lock", 1.8], ..."ASDFGHJKL".split("").map((c) => [c.toLowerCase(), c]), [";", ";"], ["'", "'"], ["return", "return", 1.75]] },
    { keys: [["shift", "shift", 2.3], ..."ZXCVBNM".split("").map((c) => [c.toLowerCase(), c]), [",", ","], [".", "."], ["/", "/"], ["shift-r", "shift", 2.3]] },
    { keys: [["fn", "fn"], ["control", "⌃"], ["option", "⌥"], ["command", "⌘", 1.3], ["space", "", 5.25], ["command-r", "⌘", 1.3], ["option-r", "⌥"], ["arrows", "", 3.1]] },
  ];
  const keyEls = {};
  rows.forEach((r) => {
    const row = document.createElement("div");
    row.className = "krow" + (r.fn ? " fn" : "");
    r.keys.forEach(([id, label, w = 1]) => {
      const k = document.createElement("div");
      k.className = "key";
      k.style.setProperty("--w", w);
      if (id === "arrows") {
        k.classList.add("arrows");
        k.innerHTML = `<div class="ar-top"><i></i><span data-k="up">↑</span><i></i></div><div class="ar-bot"><span data-k="left">←</span><span data-k="down">↓</span><span data-k="right">→</span></div>`;
        k.querySelectorAll("[data-k]").forEach((s) => (keyEls[s.dataset.k] = s));
      } else {
        k.textContent = label;
        keyEls[id] = k;
      }
      row.appendChild(k);
    });
    kb.appendChild(row);
  });
  const keyLabel = { option: "⌥", shift: "⇧", command: "⌘", control: "⌃", fn: "fn", esc: "esc", right: "→", "'": "'" };
  const keycast = document.getElementById("keycast");
  let litSig = "";
  function lightKeys(list, glow) {
    const sig = list.join(",") + glow;
    if (sig === litSig) return;
    litSig = sig;
    document.documentElement.style.setProperty("--glow", glow);
    for (const id in keyEls) keyEls[id].classList.remove("on", "down", "dark-text");
    list.forEach((id) => {
      const e = keyEls[id];
      if (!e) return;
      e.classList.add("on", "down");
      if (glow === C.yellow || glow === C.white || glow === C.green) e.classList.add("dark-text");
    });
    keycast.innerHTML = list.map((id) => `<kbd>${keyLabel[id] || id.toUpperCase()}</kbd>`).join("");
  }

  /* ---------- per-frame render ---------- */
  function renderBoard() {
    const amp = wobbleAmp();
    const bd = state.boardDraw || {};
    const g = boardGeometry(state.moveB || 0, amp, state.elbow || 0, bd);
    const pop = state.boardPop || {};
    for (const k of ["boxA", "boxB", "boxC", "diamond", "ab", "bc", "ad"]) {
      B[k].setAttribute("d", g[k]);
      const q = bd[k] || 0;
      if (g.corners[k] && q > 0 && q < 1) growShape(B[k], q, g.corners[k][0][0], g.corners[k][0][1]);
      else draw(k, q > 0 ? 1 : 0);
      if (pop[k] !== undefined && q > 0) B[k].setAttribute("opacity", pop[k]);
    }
    placeLabel("A", g.A, state.typeA || 0);
    placeLabel("B", g.B, state.typeB || 0);
    placeLabel("C", g.C, state.typeC || 0);
    placeLabel("D", g.D, state.typeD || 0);
    gridLayer.setAttribute("opacity", (state.grid || 0) * 0.9);
    hatchC.setAttribute("x", g.C.x + 4); hatchC.setAttribute("y", g.C.y + 4);
    hatchC.setAttribute("width", g.C.w - 8); hatchC.setAttribute("height", g.C.h - 8);
    hatchC.setAttribute("opacity", state.hatch || 0);
    snapDot.setAttribute("cx", g.bEnd[0]); snapDot.setAttribute("cy", g.bEnd[1]);
    snapDot.setAttribute("opacity", state.snap || 0);
    snapDot.setAttribute("r", 9 + 10 * (state.snap || 0));

    // selection outlines: one per shape, or one around a group
    const selBox = (k) => {
      if (k === "ab") { const [a, b] = [g.aStart, g.bEnd]; return [Math.min(a[0], b[0]) - 12, Math.min(a[1], b[1]) - 12, Math.max(a[0], b[0]) + 12, Math.max(a[1], b[1]) + 12]; }
      const [a, b] = g.corners[k]; return [a[0] - 10, a[1] - 10, b[0] + 10, b[1] + 10];
    };
    let boxes = [];
    if (state.bsel) {
      boxes = state.bsel.keys.map(selBox);
      if (state.bsel.group) boxes = [boxes.reduce((u, r) => [Math.min(u[0], r[0]) - 4, Math.min(u[1], r[1]) - 4, Math.max(u[2], r[2]) + 4, Math.max(u[3], r[3]) + 4])];
    }
    boardSel.forEach((r, i) => {
      const bx = boxes[i];
      r.setAttribute("opacity", bx ? 1 : 0);
      if (bx) { r.setAttribute("x", bx[0]); r.setAttribute("y", bx[1]); r.setAttribute("width", bx[2] - bx[0]); r.setAttribute("height", bx[3] - bx[1]); }
    });
    if (state.band) {
      const [[x0, y0], [x1, y1]] = state.band;
      band.setAttribute("x", Math.min(x0, x1)); band.setAttribute("y", Math.min(y0, y1));
      band.setAttribute("width", Math.abs(x1 - x0)); band.setAttribute("height", Math.abs(y1 - y0)); band.setAttribute("opacity", 1);
    }

    const bc = state.boardCursor;
    if (bc) {
      const [what, p] = bc;
      if (what === "static") state.cursor = p;
      else if (what === "moveB") state.cursor = [770, lerp(365, 585, state.moveB || 0)];
      else if (what === "labels") state.cursor = p < 0.47 ? [350, 365] : [770, 585];
      else if (g.corners[what]) { const [a, b] = g.corners[what]; const q = clamp(p); state.cursor = [lerp(a[0], b[0], q), lerp(a[1], b[1], q)]; }
      else if (g.ends[what]) state.cursor = p > 0 ? g.ends[what] : along(B[what], 0);
      if (what === "moveB" && p < 1) state.cursor = [lerp(1160, 770, easeInOut(p)), 365];
    }
    if (state.dblclick) {
      const [x, y, q] = state.dblclick;
      const r = ripples[0];
      r.setAttribute("cx", x); r.setAttribute("cy", y); r.setAttribute("r", 10 + 30 * q); r.setAttribute("opacity", 1 - q); r.setAttribute("stroke", INK);
    }
  }

  function render(stepIndex, t) {
    resetScene();
    const active = steps[stepIndex];
    // Steps that start from a cleared screen don't replay earlier marks.
    let from = 0;
    for (let i = stepIndex; i >= 0; i--) if (steps[i].clearsBefore) { from = i; break; }
    for (let i = from; i < stepIndex; i++) steps[i].run(1);
    active.run(t);

    // whole-screen zoom
    const wz = state.wz || 0;
    world.setAttribute("transform", wz > 0 ? `translate(${ZF[0]} ${ZF[1]}) scale(${1 + wz}) translate(${-ZF[0]} ${-ZF[1]})` : "");

    // board
    const boardOn = state.board ?? 0;
    document.getElementById("board-wipe").setAttribute("width", 1440 * boardOn);
    if (boardOn > 0) renderBoard();

    // toolbar
    const tb = state.toolbar;
    toolbar.setAttribute("opacity", tb);
    toolbar.setAttribute("transform", `translate(0 ${-24 * (1 - tb)})`);
    const ti = tools.indexOf(state.tool);
    toolPill.setAttribute("x", toolX(ti) - 20);
    Object.entries(toolIcons).forEach(([k, g]) => g.setAttribute("stroke", k === state.tool ? "#1C1B1F" : "#D9D7D1"));
    const ci = state.color === "grad" ? 5 : swatches.indexOf(state.color);
    swRing.setAttribute("cx", swX(ci < 0 ? 0 : ci));
    swRing.setAttribute("opacity", ci < 0 ? 0 : 1);
    toolPill.setAttribute("opacity", ti < 0 ? 0 : 1);

    // whiteboard toolbar
    const bo = (state.board || 0) * tb;
    boardBar.setAttribute("opacity", bo);
    if (bo > 0) {
      const on = { grid: (state.grid || 0) > 0.5, diamond: state.tool === "diamond" };
      const [pk, pq] = state.bbPress || [];
      for (const k in bb) {
        const press = k === pk && pq > 0 && pq < 1 ? 1 - 0.5 * pq : 0;
        const o = Math.max(on[k] ? 1 : 0, press);
        bb[k].pill.setAttribute("opacity", o);
        bb[k].g.setAttribute("stroke", o > 0.5 ? "#1C1B1F" : "#D9D7D1");
      }
      const swap = { elbow: (state.elbow || 0) > 0.5 ? 1 : 0, look: wobbleAmp() > 1.2 ? 1 : 0 };
      for (const k in swap) bb[k].icons.forEach((ic, i) => ic.setAttribute("opacity", i === swap[k] ? 1 : 0));
    }
    const mn = bo > 0 ? state.menu : null;
    menu.setAttribute("opacity", mn ? 1 : 0);
    if (mn) {
      const w = Math.max(...mn.items.map((s) => s.length)) * 10 + 44;
      menuBg.setAttribute("x", mn.x); menuBg.setAttribute("y", 170); menuBg.setAttribute("width", w); menuBg.setAttribute("height", 16 + 34 * mn.items.length);
      menuItems.forEach((n, i) => {
        n.textContent = mn.items[i] || "";
        n.setAttribute("x", mn.x + 22); n.setAttribute("y", 202 + 34 * i);
        n.setAttribute("fill", "#F3F1EC");
      });
      menuHi.setAttribute("opacity", mn.hi >= 0 ? 1 : 0);
      menuHi.setAttribute("x", mn.x + 8); menuHi.setAttribute("y", 180 + 34 * mn.hi); menuHi.setAttribute("width", w - 16);
    }

    // spotlight
    const [cx, cy] = state.cursor;
    if (state.spot > 0) {
      const r = 150;
      spot.setAttribute("d", `M0 0H1440V900H0Z M${cx + r} ${cy} A${r} ${r} 0 1 0 ${cx - r} ${cy} A${r} ${r} 0 1 0 ${cx + r} ${cy}Z`);
      spot.setAttribute("opacity", state.spot);
    }
    // lens
    if (state.lens > 0) {
      lens.setAttribute("opacity", state.lens);
      const s = 2.2;
      const lr = 170 * (0.6 + 0.4 * state.lens);
      document.getElementById("lens-clip-c").setAttribute("cx", cx);
      document.getElementById("lens-clip-c").setAttribute("cy", cy);
      document.getElementById("lens-clip-c").setAttribute("r", lr);
      lensGlint.setAttribute("cx", cx); lensGlint.setAttribute("cy", cy); lensGlint.setAttribute("r", lr - 3);
      lensShade.setAttribute("cx", cx); lensShade.setAttribute("cy", cy); lensShade.setAttribute("r", lr);
      const lm = document.getElementById("lens-map");
      lm.setAttribute("x", cx - lr); lm.setAttribute("y", cy - lr);
      lm.setAttribute("width", lr * 2); lm.setAttribute("height", lr * 2);
      lensUse.setAttribute("transform", `translate(${cx} ${cy}) scale(${s}) translate(${-cx} ${-cy})`);
    }
    flash.setAttribute("opacity", (state.flash || 0) * 0.85);

    // halo
    if (state.halo > 0) {
      halo.setAttribute("cx", cx); halo.setAttribute("cy", cy);
      halo.setAttribute("opacity", state.halo);
      halo.setAttribute("r", 34 * (0.6 + 0.4 * state.halo));
    }

    // cursor
    const mode = state.cursorMode;
    cursor.setAttribute("transform", `translate(${cx} ${cy})`);
    pointer.setAttribute("opacity", mode === "hand" || mode === "cross" ? 0 : 1);
    cross.setAttribute("opacity", mode === "cross" ? 1 : 0);
    hand.setAttribute("opacity", mode === "hand" ? 1 : 0);
    hand.setAttribute("transform", "translate(-12 -2)");
    indicator.setAttribute("opacity", mode === "draw" ? 1 : 0);
    indicator.setAttribute("fill", state.color === "grad" ? "url(#grad-ink)" : state.color);

    // toast
    if (state.toast && state.toast.o > 0) {
      toast.setAttribute("opacity", state.toast.o);
      toastText.textContent = state.toast.text;
      const w = state.toast.text.length * 10.5 + 64;
      toastBg.setAttribute("x", 720 - w / 2); toastBg.setAttribute("width", w);
      toast.setAttribute("transform", `translate(0 ${8 * (1 - state.toast.o)})`);
    } else {
      toast.setAttribute("opacity", 0);
    }

    // copy preview and crop screen
    const sh = state.shot || 0;
    shot.setAttribute("display", sh > 0 ? "inline" : "none");
    shot.setAttribute("opacity", sh);
    shot.setAttribute("transform", `translate(0 ${18 * (1 - sh)})`);
    cropPill.setAttribute("fill", state.shotHover ? "#fff" : "rgba(255,255,255,0.16)");
    cropLabel.setAttribute("fill", state.shotHover ? "#000" : "#fff");
    cropLabel.setAttribute("stroke", "none");
    cropLabel.firstChild.setAttribute("stroke", state.shotHover ? "#000" : "#fff");
    const cr = state.crop;
    crop.setAttribute("display", cr ? "inline" : "none");
    if (cr) {
      crop.setAttribute("opacity", cr.o);
      const q = cr.drag;
      const [x0, y0] = CROP_FROM, x1 = lerp(x0, CROP_TO[0], q), y1 = lerp(y0, CROP_TO[1], q);
      cropDim.setAttribute("d", "M0 0H1440V900H0Z" + (q > 0 ? `M${x0} ${y0}H${x1}V${y1}H${x0}Z` : ""));
      cropBox.setAttribute("opacity", q > 0 ? 1 : 0);
      cropBox.setAttribute("x", x0); cropBox.setAttribute("y", y0);
      cropBox.setAttribute("width", x1 - x0); cropBox.setAttribute("height", y1 - y0);
      const mx = (x0 + x1) / 2, my = (y0 + y1) / 2;
      [[x0, y0], [mx, y0], [x1, y0], [x0, my], [x1, my], [x0, y1], [mx, y1], [x1, y1]].forEach(([x, y], i) => {
        cropKnobs[i].setAttribute("cx", x); cropKnobs[i].setAttribute("cy", y); cropKnobs[i].setAttribute("opacity", q > 0 ? 1 : 0);
      });
      // Like the app, the bar stays out of the way during the drag.
      cropHint.setAttribute("display", cr.bar === "hint" ? "inline" : "none");
      cropHint.setAttribute("transform", "translate(720 450)");
      cropDone.setAttribute("display", cr.bar === "done" ? "inline" : "none");
      cropDone.setAttribute("transform", `translate(${mx} ${y1 + 49})`);
    }

    // keys
    let lit = [];
    (active.keys || []).forEach(([at, ks]) => { if (t >= at && t < 0.92) lit = ks; });
    const glow = state.color === "grad" ? C.red : state.color === INK ? C.blue : state.color;
    lightKeys(lit, glow);

    // theme
    const theme = active.theme;
    if (document.documentElement.dataset.theme !== theme) {
      document.documentElement.dataset.theme = theme;
      document.querySelector('meta[name="theme-color"]').setAttribute("content", theme === "paper" ? "#F3EFE6" : "#0C0C0F");
    }
  }

  /* ---------- scroll driver ---------- */
  const display = document.querySelector(".display");
  const stageCol = document.querySelector(".stage-col");
  const hero = document.querySelector(".hero");
  const wm = document.querySelector(".wordmark-line path");
  const mq = window.matchMedia("(max-width: 999px)");
  const tourEl = document.getElementById("tour");
  const rail = document.getElementById("rail");
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)");
  let ticking = false;

  /* Each step plays on its own once it lands. Scrolling only picks the step. */
  let activeIdx = -2, playStart = 0, raf = 0;
  const stepDur = (s) => s.dur || 3000;
  function setActive(idx) {
    activeIdx = idx;
    cancelAnimationFrame(raf);
    steps.forEach((s, i) => s.node.classList.toggle("active", i === idx));
    railBtns.forEach((b) => (b.chIdx === chapterOf(idx) ? b.setAttribute("aria-current", "step") : b.removeAttribute("aria-current")));
    updateChapterBar(idx);
    if (idx < 0) { render(0, 0); return; }
    playStart = performance.now();
    raf = requestAnimationFrame(play);
  }
  // Lets the screenshot script freeze a step at a given moment.
  window.__sdFreeze = (i, t) => { cancelAnimationFrame(raf); render(i, t); };
  function play(now) {
    const t = reduce.matches ? 1 : clamp((now - playStart) / stepDur(steps[activeIdx]));
    render(activeIdx, t);
    if (t < 1) raf = requestAnimationFrame(play);
  }

  /* Chapter rail: jump straight to any chapter, or to the playground. */
  const chapters = [];
  steps.forEach((s, i) => { if (s.ch) chapters.push(i); });
  const chapterOf = (i) => { let c = -1; chapters.forEach((ci) => { if (i >= ci) c = ci; }); return c; };
  const railBtns = [];
  const railEl = document.getElementById("rail");
  chapters.forEach((ci) => {
    const s = steps[ci];
    const name = s.ch[1].replace(/<[^>]+>/g, "");
    const b = document.createElement("button");
    b.type = "button"; b.chIdx = ci;
    b.setAttribute("aria-label", `Chapter ${s.ch[0]}: ${name}`);
    b.innerHTML = `<span>${name}</span><i></i>`;
    b.addEventListener("click", () => s.node.scrollIntoView({ behavior: reduce.matches ? "auto" : "smooth", block: "start" }));
    railEl.appendChild(b);
    railBtns.push(b);
  });
  // Phone chapter bar: name, "3 of 9", progress line, and a native picker to jump.
  const chName = document.getElementById("chname");
  const chCount = document.getElementById("chcount");
  const chPick = document.getElementById("chpick");
  const chBar = document.querySelector(".chbar");
  chapters.forEach((ci, n) => {
    const o = document.createElement("option");
    o.value = ci; o.textContent = `${n + 1}. ${steps[ci].ch[1].replace(/<[^>]+>/g, "")}`;
    chPick.appendChild(o);
  });
  const pgOpt = document.createElement("option");
  pgOpt.value = "playground"; pgOpt.textContent = "Try it yourself";
  chPick.appendChild(pgOpt);
  chPick.addEventListener("change", () => {
    const v = chPick.value;
    const target = v === "playground" ? document.getElementById("playground") : steps[+v].node;
    target.scrollIntoView({ behavior: reduce.matches ? "auto" : "smooth", block: "start" });
  });
  function updateChapterBar(idx) {
    const ci = Math.max(0, chapterOf(Math.max(0, idx)));
    const n = chapters.indexOf(ci);
    chName.innerHTML = steps[ci].ch[1];
    chCount.textContent = `${n + 1} of ${chapters.length}`;
    chPick.value = ci;
    chBar.style.setProperty("--prog", idx < 0 ? 0 : ((idx + 1) / steps.length).toFixed(4));
  }
  updateChapterBar(-1);
  const tryBtn = document.createElement("button");
  tryBtn.type = "button"; tryBtn.setAttribute("aria-label", "Try it yourself");
  tryBtn.innerHTML = `<span>Try it</span><i></i>`;
  tryBtn.addEventListener("click", () => document.getElementById("playground").scrollIntoView({ behavior: reduce.matches ? "auto" : "smooth", block: "start" }));
  railEl.appendChild(tryBtn);

  function frame() {
    ticking = false;
    const vh = window.innerHeight;
    const narrow = mq.matches;

    // Screen rises into place as the hero scrolls away.
    const heroP = clamp(window.scrollY / (hero.offsetHeight * 0.8));
    display.style.setProperty("--intro-scale", (0.9 + 0.1 * easeOut(heroP)).toFixed(4));
    display.style.setProperty("--intro-y", `${(1 - easeOut(heroP)) * (narrow ? 0 : 40)}px`);

    // Which step sits in the middle of the reading area.
    let anchor;
    if (narrow) {
      const sh = stageCol.getBoundingClientRect().height;
      document.documentElement.style.setProperty("--stageh", `${Math.round(sh)}px`);
      anchor = sh + (vh - sh) / 2;
    } else {
      anchor = vh * 0.5;
    }
    let idx = -1;
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].node.getBoundingClientRect().top <= anchor) idx = i;
    }
    if (idx !== activeIdx) setActive(idx);

    const tr = tourEl.getBoundingClientRect();
    rail.classList.toggle("on", tr.top < vh * 0.5 && tr.bottom > vh * 0.5);

    // Footer underline draws as the footer arrives.
    const fr = document.getElementById("footer").getBoundingClientRect();
    wm.style.setProperty("--wm", (1 - easeOut(clamp((vh - fr.top) / (vh * 0.7)))).toFixed(4));
  }
  /* Wheel and trackpad: one gesture moves exactly one step.
     Browsers' own snapping can skip steps on a hard flick or bounce back on a
     soft one, so the tour takes over the wheel between the top and the playground. */
  const playgroundEl = document.getElementById("playground");
  const stops = () => [0, ...steps.map((s) => s.node.getBoundingClientRect().top + window.scrollY), playgroundEl.getBoundingClientRect().top + window.scrollY];
  let wheelLock = 0, lastWheel = 0;
  function nearestStop(list) {
    let best = 0;
    list.forEach((y, i) => { if (Math.abs(y - window.scrollY) < Math.abs(list[best] - window.scrollY)) best = i; });
    return best;
  }
  function goTo(y) {
    window.scrollTo({ top: Math.round(y), behavior: reduce.matches ? "auto" : "smooth" });
  }
  window.addEventListener("wheel", (e) => {
    if (e.ctrlKey || Math.abs(e.deltaY) < Math.abs(e.deltaX)) return; // pinch zoom, sideways
    const list = stops();
    const pgTop = list[list.length - 1];
    const now = performance.now();
    const quiet = now - lastWheel > 220;
    lastWheel = now;
    // Inside the playground and footer, scroll normally (except scrolling back up into the tour),
    // but swallow the leftover momentum of the flick that brought you here.
    if (window.scrollY > pgTop + 2 || (window.scrollY >= pgTop - 2 && e.deltaY > 0)) {
      if (now < wheelLock && !quiet) { e.preventDefault(); wheelLock = Math.max(wheelLock, now + 120); }
      return;
    }
    e.preventDefault();
    // Ignore the rest of a gesture, including trackpad momentum.
    if (now < wheelLock && !quiet) { wheelLock = Math.max(wheelLock, now + 120); return; }
    if (now < wheelLock - 400) return;
    if (Math.abs(e.deltaY) < 3) return;
    const i = nearestStop(list);
    const next = Math.max(0, Math.min(list.length - 1, i + (e.deltaY > 0 ? 1 : -1)));
    if (next === i) return;
    wheelLock = now + 650;
    goTo(list[next]);
  }, { passive: false });

  function request() { if (!ticking) { ticking = true; requestAnimationFrame(frame); } }
  window.addEventListener("scroll", request, { passive: true });
  window.addEventListener("resize", request);
  mq.addEventListener("change", request);
  if (document.fonts) document.fonts.ready.then(request);
  request();

  /* ---------- playground ---------- */
  const canvas = document.getElementById("pg-canvas");
  const ctx = canvas.getContext("2d");
  const empty = document.getElementById("pg-empty");
  const pgCast = document.getElementById("pg-keycast");
  const pgTools = [["pen", "Pen", "P"], ["highlighter", "Highlighter", "H"], ["line", "Line", "L"], ["arrow", "Arrow", "A"], ["rect", "Box", "R"], ["ellipse", "Circle", "C"]];
  const pgColors = [["Red", C.red], ["Yellow", C.yellow], ["Green", C.green], ["Blue", C.blue], ["White", C.white]];
  const pg = { tool: "pen", color: C.red, items: [], live: null };
  const toolset = document.getElementById("pg-toolset");
  const colorset = document.getElementById("pg-colors");
  const PG_ICON = {
    pen: "M-8 6 C-4 -4, 0 8, 4 -2 S 8 -6, 9 -7",
    highlighter: "M-8 7 L8 7 M-5 3 L3 -7 L7 -3 L-1 7",
    line: "M-8 8 L8 -8",
    arrow: "M-8 8 L8 -8 M0 -8 L8 -8 L8 0",
    rect: "M-9 -7 H9 V7 H-9 Z",
    ellipse: "M9 0 A9 7.5 0 1 1 -9 0 A9 7.5 0 1 1 9 0",
  };
  pgTools.forEach(([id, label, key]) => {
    const b = document.createElement("button");
    b.type = "button"; b.className = "pg-btn"; b.dataset.tool = id;
    b.setAttribute("aria-label", `${label} (${key})`); b.title = `${label} (${key})`;
    b.innerHTML = `<svg viewBox="-12 -12 24 24" aria-hidden="true"><path d="${PG_ICON[id]}"/></svg><span class="k">${key}</span>`;
    b.addEventListener("click", () => setTool(id));
    toolset.appendChild(b);
  });
  pgColors.forEach(([name, c], i) => {
    const b = document.createElement("button");
    b.type = "button"; b.className = "pg-btn pg-color"; b.style.setProperty("--c", c); b.dataset.color = c;
    b.setAttribute("aria-label", `${name} (${i + 1})`); b.title = `${name} (${i + 1})`;
    b.innerHTML = `<span class="dot" aria-hidden="true"></span><span class="k">${i + 1}</span>`;
    b.addEventListener("click", () => setColor(c));
    colorset.appendChild(b);
  });
  function setTool(id) { pg.tool = id; toolset.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b.dataset.tool === id)); }
  function setColor(c) { pg.color = c; colorset.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b.dataset.color === c)); }
  setTool("pen"); setColor(C.red);
  document.getElementById("pg-clear").addEventListener("click", () => clearPg());
  function clearPg() { pg.items = []; paint(); empty.classList.remove("gone"); }

  function sizeCanvas() {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const r = canvas.getBoundingClientRect();
    canvas.width = Math.round(r.width * dpr); canvas.height = Math.round(r.height * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    paint();
  }
  function strokeItem(it) {
    ctx.save();
    ctx.lineCap = "round"; ctx.lineJoin = "round";
    ctx.strokeStyle = it.color; ctx.fillStyle = it.color;
    ctx.lineWidth = it.tool === "highlighter" ? 26 : 6;
    if (it.tool === "highlighter") { ctx.globalAlpha = 0.38; ctx.lineCap = "butt"; }
    const p = it.pts, a = p[0], b = p[p.length - 1];
    ctx.beginPath();
    if (it.tool === "pen" || it.tool === "highlighter") {
      ctx.moveTo(a[0], a[1]);
      for (let i = 1; i < p.length - 1; i++) ctx.quadraticCurveTo(p[i][0], p[i][1], (p[i][0] + p[i + 1][0]) / 2, (p[i][1] + p[i + 1][1]) / 2);
      ctx.lineTo(b[0], b[1]);
      if (p.length === 1) { ctx.arc(a[0], a[1], 0.1, 0, 7); }
    } else if (it.tool === "line" || it.tool === "arrow") {
      ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]);
      if (it.tool === "arrow" && Math.hypot(b[0] - a[0], b[1] - a[1]) > 8) {
        const ang = Math.atan2(b[1] - a[1], b[0] - a[0]);
        ctx.moveTo(b[0] - 20 * Math.cos(ang - 0.5), b[1] - 20 * Math.sin(ang - 0.5));
        ctx.lineTo(b[0], b[1]);
        ctx.lineTo(b[0] - 20 * Math.cos(ang + 0.5), b[1] - 20 * Math.sin(ang + 0.5));
      }
    } else if (it.tool === "rect") {
      ctx.roundRect ? ctx.roundRect(a[0], a[1], b[0] - a[0], b[1] - a[1], 4) : ctx.rect(a[0], a[1], b[0] - a[0], b[1] - a[1]);
    } else if (it.tool === "ellipse") {
      ctx.ellipse((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, Math.abs(b[0] - a[0]) / 2, Math.abs(b[1] - a[1]) / 2, 0, 0, Math.PI * 2);
    }
    ctx.stroke();
    ctx.restore();
  }
  function paint() {
    const r = canvas.getBoundingClientRect();
    ctx.clearRect(0, 0, r.width, r.height);
    pg.items.filter((i) => i.tool === "highlighter").forEach(strokeItem);
    pg.items.filter((i) => i.tool !== "highlighter").forEach(strokeItem);
    if (pg.live) strokeItem(pg.live);
  }
  function pos(e) { const r = canvas.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; }
  canvas.addEventListener("pointerdown", (e) => {
    canvas.setPointerCapture(e.pointerId);
    pg.live = { tool: pg.tool, color: pg.color, pts: [pos(e)] };
    empty.classList.add("gone");
    paint();
  });
  canvas.addEventListener("pointermove", (e) => {
    if (!pg.live) return;
    const p = pos(e);
    if (pg.live.tool === "pen" || pg.live.tool === "highlighter") {
      const last = pg.live.pts[pg.live.pts.length - 1];
      if (Math.hypot(p[0] - last[0], p[1] - last[1]) < 2) return;
      if (pg.live.tool === "highlighter" && e.shiftKey) p[1] = pg.live.pts[0][1];
      pg.live.pts.push(p);
    } else {
      if (e.shiftKey && pg.live.tool !== "line" && pg.live.tool !== "arrow") {
        const a = pg.live.pts[0]; const s = Math.max(Math.abs(p[0] - a[0]), Math.abs(p[1] - a[1]));
        p[0] = a[0] + Math.sign(p[0] - a[0]) * s; p[1] = a[1] + Math.sign(p[1] - a[1]) * s;
      }
      pg.live.pts = [pg.live.pts[0], p];
    }
    paint();
  });
  const endStroke = () => { if (pg.live) { pg.items.push(pg.live); pg.live = null; paint(); } };
  canvas.addEventListener("pointerup", endStroke);
  canvas.addEventListener("pointercancel", endStroke);

  // Drawing keys work while the playground is on screen.
  let pgVisible = false;
  new IntersectionObserver(([e]) => (pgVisible = e.isIntersecting), { threshold: 0.35 }).observe(canvas);
  const keyMap = { p: "pen", x: "pen", h: "highlighter", l: "line", a: "arrow", r: "rect", c: "ellipse", o: "ellipse" };
  window.addEventListener("keydown", (e) => {
    if (pgVisible && e.metaKey && (e.key === "Backspace" || e.key === "Delete")) {
      e.preventDefault(); clearPg();
      const kbd = document.createElement("kbd"); kbd.textContent = "⌘⌫"; pgCast.replaceChildren(kbd);
      return;
    }
    if (!pgVisible || e.metaKey || e.ctrlKey || e.altKey) return;
    if (e.target.closest && e.target.closest("input, textarea")) return;
    const k = e.key.toLowerCase();
    let handled = true;
    if (keyMap[k]) setTool(keyMap[k]);
    else if (k >= "1" && k <= "5") setColor(pgColors[+k - 1][1]);
    else handled = false;
    if (handled) {
      e.preventDefault();
      const kbd = document.createElement("kbd");
      kbd.textContent = e.key.toUpperCase();
      pgCast.replaceChildren(kbd);
    }
  });
  new ResizeObserver(sizeCanvas).observe(canvas);
})();

// Corner logo: slides in once the hero's big logo has scrolled out of view.
(function brandDock() {
  const brand = document.querySelector(".brand");
  const hero = document.getElementById("hero-brand");
  if (!brand || !hero || !("IntersectionObserver" in window)) { brand && brand.classList.add("docked"); return; }
  new IntersectionObserver(([e]) => {
    brand.classList.toggle("docked", !e.isIntersecting && e.boundingClientRect.top < 0);
  }).observe(hero);
})();

// Copy buttons: data-copy names the element whose text to copy.
(function copyButtons() {
  document.querySelectorAll("[data-copy]").forEach((btn) => {
    const text = document.getElementById(btn.dataset.copy);
    if (!text) return;
    btn.addEventListener("click", async () => {
      try { await navigator.clipboard.writeText(text.textContent); }
      catch { const r = document.createRange(); r.selectNodeContents(text); const s = getSelection(); s.removeAllRanges(); s.addRange(r); document.execCommand("copy"); }
      btn.textContent = "Copied";
      clearTimeout(btn._t); btn._t = setTimeout(() => (btn.textContent = "Copy"), 1600);
    });
  });
})();
