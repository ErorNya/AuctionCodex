// Auction Codex UI Studio (addon): editing the picture as in a layout editor. Drag a widget to move
// it, drag its handles to resize it, draw a new one with a tool from the strip on the left. Every
// change is written into the Lua line that placed or sized the widget (or a new line after the line
// that anchors it), and the picture is drawn again from the changed code. Ctrl+Z takes it back.
"use strict";
const D = {tool:"move", undo:[], redo:[], drag:null, nudge:null, guides:[], snap:localStorage.studioSnap !== "0", after:null};
const REGIONS = new Set(["FontString", "Texture"]);
const TOOLS = [
  ["move", "V", "✥", "Move and resize (V): drag a widget or its handles; arrows nudge by 1, Shift+arrows by 10"],
  ["button", "B", "▭", "Button (B): drag a box where it goes"],
  ["text", "T", "T", "Text (T)"],
  ["editbox", "E", "⌶", "Edit box (E)"],
  ["check", "C", "☑", "Check box (C)"],
  ["panel", "P", "▢", "Panel (P)"],
  ["colour", "R", "■", "Colour box (R)"],
];
const SIZES = {button:[110, 22], text:[80, 14], editbox:[120, 20], check:[26, 26], panel:[180, 110], colour:[40, 40]};
const NAMES = {button:"button", text:"text", editbox:"edit box", check:"check box", panel:"panel", colour:"colour box"};

// Reading the Lua: lines, calls and their arguments ------------------------------------------------
const where = s => { const m = /^(.*\.lua):(\d+)$/.exec(s || ""); return m ? {file:m[1], line:Number(m[2])} : null; };
function lineAt(src, line) {
  let i = 0;
  for (let n = 1; n < line; n++) { const j = src.indexOf("\n", i); if (j < 0) return -1; i = j + 1; }
  return i;
}
const lineEnd = (src, i) => { const j = src.indexOf("\n", i); return j < 0 ? src.length : j; };
function skipString(src, i) {
  const q = src[i];
  for (i++; i < src.length; i++) { if (src[i] === "\\") i++; else if (src[i] === q || src[i] === "\n") return i; }
  return i;
}
// The arguments of the call whose "(" is at `open`, each with where it starts and ends.
function callAt(src, open) {
  const args = [];
  let depth = 0, start = open + 1;
  const push = end => {
    const raw = src.slice(start, end), t = raw.trim();
    if (t) { const s = start + raw.length - raw.trimStart().length; args.push({start:s, end:s + t.length, text:t}); }
  };
  for (let i = open; i < src.length; i++) {
    const c = src[i];
    if (c === '"' || c === "'") i = skipString(src, i);
    else if (c === "-" && src[i + 1] === "-") i = lineEnd(src, i);
    else if (c === "(" || c === "{" || c === "[") depth++;
    else if (c === ")" || c === "}" || c === "]") { if (--depth === 0) { push(i); return {open, close:i, args}; } }
    else if (c === "," && depth === 1) { push(i); start = i + 1; }
  }
  return null;
}
// A method call on a line ("w:SetPoint(..."), with what it is called on and the line's indent. With
// several on the line, the one whose first argument is `first`.
function findCall(file, line, names, first) {
  const src = text(file);
  if (src == null) return null;
  const s = lineAt(src, line);
  if (s < 0) return null;
  const e = lineEnd(src, s), found = [], re = new RegExp("[:.](" + names.join("|") + ")\\s*\\(", "g");
  re.lastIndex = s;
  for (let m; (m = re.exec(src)) && m.index < e;) {
    const c = callAt(src, m.index + m[0].length - 1);
    if (!c) continue;
    c.name = m[1];
    c.recv = (src.slice(s, m.index).match(/([\w.]+(?:\[[^\]]+\])*)\s*$/) || [])[1];
    c.indent = src.slice(s).match(/^[ \t]*/)[0];
    found.push(c);
  }
  return found.find(c => first && c.args[0] && c.args[0].text === '"' + first + '"') || found[0] || null;
}
const num = n => String(Math.round(n * 100) / 100);
const isNum = t => /^-?\d+(\.\d+)?$/.test(t);
const isStr = t => /^["']/.test(t);
// An offset written as a figure gets the new figure; an expression gets the difference added
// ("x + 4" becomes "x + 9"), so a value worked out in code stays worked out.
function shift(arg, delta) {
  if (!delta) return arg;
  if (isNum(arg)) return num(Number(arg) + delta);
  const m = /^([\s\S]*?\S)\s*([+-])\s*(\d+(?:\.\d+)?)$/.exec(arg);
  if (m && !/[=<>~]|\band\b|\bor\b|\.\./.test(m[1])) {
    const k = (m[2] === "-" ? -1 : 1) * Number(m[3]) + delta;
    return k === 0 ? m[1] : m[1] + (k < 0 ? " - " : " + ") + num(Math.abs(k));
  }
  const base = /^-?[\w.]+$/.test(arg) ? arg : "(" + arg + ")";
  return base + (delta < 0 ? " - " : " + ") + num(Math.abs(delta));
}

// Writing: a change is a list of edits (file, range, new text), applied together -------------------
function pushUndo() {
  D.undo.push(JSON.stringify(S.drafts));
  if (D.undo.length > 150) D.undo.shift();
  D.redo = [];
  toolState();
}
function undoRedo(from, to) {
  if (!from.length) return;
  to.push(JSON.stringify(S.drafts));
  const d = JSON.parse(from.pop());
  for (const p of new Set([...Object.keys(S.drafts), ...Object.keys(d)])) setText(p, d[p] ?? S.disk[p]);
  if (tab() === "colours") colours();
  later(0);
  toolState();
  status(from === D.undo ? "undone" : "redone");
}
function apply(edits, what) {
  if (!edits.length) return false;
  pushUndo();
  const byFile = {};
  edits.forEach((e, i) => (byFile[e.file] ||= []).push({...e, i}));
  for (const [file, list] of Object.entries(byFile)) {
    let src = text(file);
    list.sort((a, b) => b.start - a.start || b.i - a.i);
    for (const e of list) src = src.slice(0, e.start) + e.text + src.slice(e.end);
    setText(file, src);
  }
  later(0);
  status(what);
  return true;
}
async function loadFor(w) {
  const all = [...w.src, ...w.wsrc, ...w.hsrc, ...w.points.flatMap(p => p.src)];
  await Promise.all([...new Set(all.map(s => (where(s) || {}).file).filter(Boolean))].map(disk));
}
const placedBy = s => S.shot.widgets.filter(o => o.points.some(p => p.src[0] === s)).length;
function sharedNote(w) {
  const n = Math.max(0, ...w.points.map(p => placedBy(p.src[0])));
  return n > 1 ? ` · that line places ${n} widgets, all of them changed` : "";
}

// Anchors -----------------------------------------------------------------------------------------
// Moves one anchor by dx, dy in the game's units (y up), in the SetPoint call that set it.
function pointEdit(p, dx, dy, out) {
  if (!dx && !dy) return null;
  const a = where(p.src[0]);
  if (!a) return `its ${p.point} anchor is set outside the addon's code`;
  const c = findCall(a.file, a.line, ["SetPoint"], p.point);
  if (!c) return `no SetPoint call at ${p.src[0]}`;
  const A = c.args, n = A.length;
  const put = (arg, d) => { if (d) out.push({file:a.file, start:arg.start, end:arg.end, text:shift(arg.text, d)}); };
  if (n >= 5) { put(A[3], dx); put(A[4], dy); return null; }
  if (n === 3 && !isStr(A[2].text) && (isNum(A[1].text) || /^-/.test(A[1].text) || isNum(A[2].text))) { put(A[1], dx); put(A[2], dy); return null; }
  if (n === 4) { put(A[3], dx); out.push({file:a.file, start:A[3].end, end:A[3].end, text:", " + num(dy)}); return null; }
  const tail = n === 1 || n === 3 ? `, ${num(dx)}, ${num(dy)}` : n === 2 ? `, ${A[0].text}, ${num(dx)}, ${num(dy)}` : null;
  if (!tail) return `the SetPoint call at ${p.src[0]} has no point`;
  out.push({file:a.file, start:A[n - 1].end, end:A[n - 1].end, text:tail});
  return null;
}
const split = point => [/LEFT/.test(point) ? "LEFT" : /RIGHT/.test(point) ? "RIGHT" : "CENTER", /TOP/.test(point) ? "TOP" : /BOTTOM/.test(point) ? "BOTTOM" : "CENTER"];
const hpos = (b, h) => h === "LEFT" ? b[0] : h === "RIGHT" ? b[2] : (b[0] + b[2]) / 2;
const vpos = (b, v) => v === "TOP" ? b[1] : v === "BOTTOM" ? b[3] : (b[1] + b[3]) / 2;
const gameBox = w => w.box.map(v => v / S.shot.zoom);
function fixed(w) {
  if (w.points.some(p => p.point === "ALL")) return "it fills its parent (SetAllPoints) and moves with it";
  if (!w.points.length) return "it has no anchor of its own: move its parent";
  return null;
}
// The last line in the addon's code that anchors the widget, with what it is called on there.
function anchorLine(w) {
  for (const p of [...w.points].reverse()) {
    const a = where(p.src[0]);
    if (!a) continue;
    const c = findCall(a.file, a.line, ["SetPoint", "SetAllPoints"], p.point);
    if (c && c.recv) return {...a, c};
  }
  return null;
}
function insertAfter(w, call, out) {
  const a = anchorLine(w);
  if (!a) return "no line in the addon's code anchors this widget";
  const end = lineEnd(text(a.file), a.c.close);
  out.push({file:a.file, start:end, end, text:"\n" + a.c.indent + a.c.recv + ":" + call});
  return null;
}

// Sizes -------------------------------------------------------------------------------------------
// Where a width or height is changed: the call that set it when that call is the widget's own; else a
// figure equal to it in a call further out (button(bar, "Cancel", 106, ...)); else a new line.
function sizeEdit(w, dim, value, out) {
  const list = dim === "w" ? w.wsrc : w.hsrc, cur = w.size[dim === "w" ? 0 : 1], others = S.shot.widgets.filter(o => o !== w);
  const own = new Set(w.points.map(p => { const a = where(p.src[0]); const c = a && findCall(a.file, a.line, ["SetPoint"], p.point); return c && c.recv; }).filter(Boolean));
  const a = where(list[0]);
  if (a) {
    const c = findCall(a.file, a.line, ["SetSize", "SetWidth", "SetHeight"]);
    const shared = others.some(o => (dim === "w" ? o.wsrc : o.hsrc)[0] === list[0]);
    if (c && !shared && (own.has(c.recv) || !own.size)) {
      const arg = c.name === "SetSize" ? c.args[dim === "w" ? 0 : 1] : c.args[0];
      if (arg) { out.push({file:a.file, start:arg.start, end:arg.end, text:isNum(arg.text) ? num(value) : shift(arg.text, value - (cur ?? value))}); return null; }
    }
    if (cur != null) for (const s of list.slice(1)) {
      const b = where(s), src = b && text(b.file);
      if (!src || others.some(o => (dim === "w" ? o.wsrc : o.hsrc).includes(s))) continue;
      const ls = lineAt(src, b.line), line = src.slice(ls, lineEnd(src, ls));
      const hits = [...line.matchAll(/(?<![\w.])\d+(?:\.\d+)?(?![\w.])/g)].filter(m => Number(m[0]) === cur);
      if (hits.length === 1) { out.push({file:b.file, start:ls + hits[0].index, end:ls + hits[0].index + hits[0][0].length, text:num(value)}); return null; }
    }
  }
  return insertAfter(w, `${dim === "w" ? "SetWidth" : "SetHeight"}(${num(value)})`, out);
}

// The changes the picture asks for ------------------------------------------------------------------
async function moveBy(w, dx, dy) {
  await loadFor(w);
  const no = fixed(w);
  if (no) return status("cannot move: " + no);
  const out = [];
  for (const p of w.points) { const err = pointEdit(p, dx, -dy, out); if (err) return status("cannot move: " + err); }
  apply(out, `moved ${label(w)} by ${num(dx)}, ${num(-dy)}` + sharedNote(w));
}
// nb: the new box in the game's units, top-left origin as in the picture.
async function resizeTo(w, nb) {
  await loadFor(w);
  if (w.points.some(p => p.point === "ALL")) return status("cannot resize: it fills its parent (SetAllPoints)");
  const ob = gameBox(w), out = [], hs = new Set(), vs = new Set();
  for (const p of w.points) {
    const [h, v] = split(p.point);
    hs.add(h); vs.add(v);
    const err = pointEdit(p, Math.round(hpos(nb, h) - hpos(ob, h)), -Math.round(vpos(nb, v) - vpos(ob, v)), out);
    if (err) return status("cannot resize: " + err);
  }
  const W = Math.round(nb[2] - nb[0]), H = Math.round(nb[3] - nb[1]);
  for (const [dim, val, old, both] of [["w", W, Math.round(ob[2] - ob[0]), hs.has("LEFT") && hs.has("RIGHT")], ["h", H, Math.round(ob[3] - ob[1]), vs.has("TOP") && vs.has("BOTTOM")]]) {
    if (both || val === old) continue;
    const err = sizeEdit(w, dim, val, out);
    if (err) return status("cannot resize: " + err);
  }
  apply(out, `${label(w)} is now ${W} × ${H}` + sharedNote(w));
}
// A new anchor point that leaves the widget where it is: the offsets are worked out again.
async function setAnchor(w, p, point, relPoint) {
  await loadFor(w);
  const a = where(p.src[0]), c = a && findCall(a.file, a.line, ["SetPoint"], p.point);
  if (!c || c.args.length < 3 || !isStr(c.args[0].text) || !isStr(c.args[2].text)) return status("this anchor is not written as SetPoint(point, relative, relativePoint, x, y)");
  const rel = p.rel != null ? S.byId[p.rel] : S.byId[w.parent];
  if (!rel) return status("the widget it hangs on is not in the picture");
  const own = gameBox(w), rb = gameBox(rel), [h, v] = split(point), [rh, rv] = split(relPoint);
  const x = Math.round(hpos(own, h) - hpos(rb, rh)), y = -Math.round(vpos(own, v) - vpos(rb, rv));
  const A = c.args, out = [{file:a.file, start:A[0].start, end:A[0].end, text:`"${point}"`}, {file:a.file, start:A[2].start, end:A[2].end, text:`"${relPoint}"`}];
  if (A.length >= 5) out.push({file:a.file, start:A[3].start, end:A[3].end, text:num(x)}, {file:a.file, start:A[4].start, end:A[4].end, text:num(y)});
  else out.push({file:a.file, start:A[2].end, end:A[2].end, text:`, ${num(x)}, ${num(y)}`});
  apply(out, `${label(w)}: ${point} on ${relPoint}`);
}
// A new widget, written after the line that anchors the frame it is drawn in.
async function addWidget(kind, r) {
  const z = S.shot.zoom;
  let host = under(r[0] + 1, r[1] + 1).find(w => !REGIONS.has(w.kind)) || null;
  for (; host; host = host.parent != null ? S.byId[host.parent] : null) {
    if (REGIONS.has(host.kind)) continue;
    await loadFor(host);
    if (anchorLine(host)) break;
  }
  if (!host) return status("draw it inside a window or panel of the addon");
  const a = anchorLine(host), src = text(a.file);
  let n = 1;
  while (new RegExp("\\bstudio" + n + "\\b").test(src)) n++;
  const v = "studio" + n, P = a.c.recv;
  if ((r[2] - r[0]) < 6 && (r[3] - r[1]) < 6) { r[2] = r[0] + SIZES[kind][0] * z; r[3] = r[1] + SIZES[kind][1] * z; }
  const x = Math.round((r[0] - host.box[0]) / z), y = -Math.round((r[1] - host.box[1]) / z);
  const W = Math.max(8, Math.round((r[2] - r[0]) / z)), H = Math.max(8, Math.round((r[3] - r[1]) / z));
  const at = `${v}:SetPoint("TOPLEFT", ${P}, "TOPLEFT", ${x}, ${y})`;
  const lines = {
    button: [`local ${v} = AuctionCodex.UI.shared.button(${P}, "Button", ${W}, function() end)`, at],
    text: [`local ${v} = AuctionCodex.UI.shared.text(${P}, "GameFontNormal")`, at, `${v}:SetText("Text")`],
    editbox: [`local ${v} = AuctionCodex.UI.shared.editbox(${P}, ${W})`, at],
    check: [`local ${v} = CreateFrame("CheckButton", nil, ${P}, "UICheckButtonTemplate")`, `AuctionCodex.UI.skin("check", ${v})`, `${v}:SetSize(26, 26)`, at],
    panel: [`local ${v} = CreateFrame("Frame", nil, ${P})`, `${v}:SetSize(${W}, ${H})`, at, `AuctionCodex.UI.theme.panel(${v})`],
    colour: [`local ${v} = ${P}:CreateTexture(nil, "ARTWORK")`, `${v}:SetColorTexture(0.94, 0.86, 0.57, 1)`, `${v}:SetSize(${W}, ${H})`, at],
  }[kind];
  const end = lineEnd(src, a.c.close);
  const line = src.slice(0, end).split("\n").length + 2;
  D.after = () => { const w = S.shot.widgets.find(o => o.src.includes(`${a.file}:${line}`)); if (w) select(w.id); };
  apply([{file:a.file, start:end, end, text:["", "-- Added in the studio.", ...lines].join("\n" + a.c.indent)}],
    `added a ${NAMES[kind]} to ${label(host)} (${a.file.replace("AuctionCodex/", "")}:${line})`);
}
// Delete: a widget added here goes with its lines; one of the addon's own is hidden after its anchor.
async function removeWidget(w) {
  await loadFor(w);
  for (const s of w.src) {
    const a = where(s), src = a && text(a.file);
    if (!src) continue;
    const ls = lineAt(src, a.line), m = src.slice(ls, lineEnd(src, ls)).match(/\blocal (studio\d+)\b/);
    if (!m) continue;
    const re = new RegExp("\\b" + m[1] + "\\b"), out = [];
    let i = 0;
    for (const l of src.split("\n")) {
      const start = i, end = i + l.length;
      if (re.test(l) || (l.trim() === "-- Added in the studio." && re.test(src.slice(end + 1, lineEnd(src, end + 1)))))
        out.push({file:a.file, start:start - 1 < 0 ? 0 : start - 1, end, text:""});
      i = end + 1;
    }
    S.sel = null;
    return apply(out, "removed " + label(w));
  }
  if (!confirm(`${label(w)} is part of the addon's own code.\n\nHide it (a :Hide() line after the line that anchors it)?`)) return;
  const out = [], err = insertAfter(w, "Hide()", out);
  if (err) return status("cannot hide: " + err);
  S.sel = null;
  apply(out, "hid " + label(w));
}

// The picture: picking, dragging, handles, guides ------------------------------------------------------
const cv = $("#overlay");
const pos = e => { const r = cv.getBoundingClientRect(); return {x:(e.clientX - r.left) * cv.width / r.width, y:(e.clientY - r.top) * cv.height / r.height}; };
const inside = (w, p) => p.x >= w.box[0] && p.x < w.box[2] && p.y >= w.box[1] && p.y < w.box[3];
const descends = (w, of) => { for (let p = w; p; p = p.parent != null ? S.byId[p.parent] : null) if (p === of) return true; return false; };
// A click on a button's caption or art means the button.
function pickOf(hits, exact) {
  const w = hits[0];
  if (exact || !REGIONS.has(w.kind) || w.parent == null) return w;
  const p = S.byId[w.parent];
  return p && /Button|EditBox/.test(p.kind) ? p : w;
}
const HANDLES = ["nw", "n", "ne", "e", "se", "s", "sw", "w"];
function handlePos(b, h) {
  return [h.includes("w") ? b[0] : h.includes("e") ? b[2] : (b[0] + b[2]) / 2, h.includes("n") ? b[1] : h.includes("s") ? b[3] : (b[1] + b[3]) / 2];
}
function handleAt(w, p) {
  return HANDLES.find(h => { const [x, y] = handlePos(w.box, h); return Math.abs(p.x - x) <= 5 && Math.abs(p.y - y) <= 5; }) || null;
}
const CURSORS = {n:"ns-resize", s:"ns-resize", e:"ew-resize", w:"ew-resize", ne:"nesw-resize", sw:"nesw-resize", nw:"nwse-resize", se:"nwse-resize"};
// Edges and centres of the parent and the siblings, for the moving edges to stick to.
function snapLines(w) {
  const par = w.parent != null ? S.byId[w.parent] : null;
  const near = S.shot.widgets.filter(o => o.parent === w.parent && o !== w && area(o) > 0 && !descends(o, w));
  const xs = [], ys = [];
  for (const o of par ? [par, ...near] : near) { const b = o.box; xs.push(b[0], (b[0] + b[2]) / 2, b[2]); ys.push(b[1], (b[1] + b[3]) / 2, b[3]); }
  return {xs, ys};
}
function stick(values, lines, lim = 5) {
  let best = null;
  for (const t of lines) for (const v of values) { const d = t - v; if (Math.abs(d) <= lim && (!best || Math.abs(d) < Math.abs(best.d))) best = {d, at:t}; }
  return best;
}
cv.addEventListener("mousedown", e => {
  if (!S.shot || e.button !== 0) return;
  e.preventDefault();
  const p = pos(e);
  if (D.tool !== "move") { D.drag = {mode:"draw", x0:p.x, y0:p.y, x1:p.x, y1:p.y}; return; }
  const sel = S.sel != null ? S.byId[S.sel] : null, h = sel && handleAt(sel, p);
  if (h) { D.drag = {mode:"resize", h, w:sel, x0:p.x, y0:p.y, nb:[...sel.box], lines:snapLines(sel)}; return; }
  const hits = under(p.x, p.y);
  if (!hits.length) { select(null); return; }
  cycle = e.altKey ? (cycle + 1) % hits.length : 0;
  const hit = e.altKey ? hits[cycle] : pickOf(hits, e.ctrlKey);
  // A press inside what is selected drags it; a click without a drag then picks what is under it.
  const w = sel && inside(sel, p) && !e.altKey && !e.ctrlKey ? sel : hit;
  if (w !== sel) select(w.id, hits);
  D.drag = {mode:"move", w, hit, hits, x0:p.x, y0:p.y, dx:0, dy:0, moved:false, lines:snapLines(w)};
});
addEventListener("mousemove", e => {
  const d = D.drag;
  if (!d) {
    if (!S.shot || e.target !== cv) return;
    const p = pos(e), sel = S.sel != null ? S.byId[S.sel] : null, h = D.tool === "move" && sel && handleAt(sel, p);
    cv.style.cursor = D.tool !== "move" ? "crosshair" : h ? CURSORS[h] : sel && inside(sel, p) ? "move" : "default";
    const hits = under(p.x, p.y), w = hits.length ? pickOf(hits, e.ctrlKey) : null;
    if ((w && w.id) !== S.hover) { S.hover = w ? w.id : null; paint(); }
    $("#foot").textContent = `${Math.round(p.x / S.shot.zoom)}, ${Math.round(p.y / S.shot.zoom)}` + (w ? ` · ${label(w)} · ${w.src[0] || ""}` : "");
    return;
  }
  const p = pos(e);
  let dx = p.x - d.x0, dy = p.y - d.y0;
  D.guides = [];
  if (d.mode === "draw") { d.x1 = p.x; d.y1 = p.y; paint(); return; }
  if (d.mode === "move") {
    if (!d.moved && Math.abs(dx) + Math.abs(dy) < 4) return;
    d.moved = true;
    if (e.shiftKey) { if (Math.abs(dx) > Math.abs(dy)) dy = 0; else dx = 0; }
    if (D.snap && !e.altKey) {
      const b = d.w.box;
      const sx = stick([b[0], (b[0] + b[2]) / 2, b[2]].map(v => v + dx), d.lines.xs);
      const sy = stick([b[1], (b[1] + b[3]) / 2, b[3]].map(v => v + dy), d.lines.ys);
      if (sx && !(e.shiftKey && !dx)) { dx += sx.d; D.guides.push({x:sx.at}); }
      if (sy && !(e.shiftKey && !dy)) { dy += sy.d; D.guides.push({y:sy.at}); }
    }
    d.dx = dx; d.dy = dy;
    $("#foot").textContent = `moving ${label(d.w)} by ${Math.round(dx / S.shot.zoom)}, ${-Math.round(dy / S.shot.zoom)} · Shift keeps to one line · Alt turns off sticking`;
  } else {
    const b = d.w.box, nb = [...b];
    if (d.h.includes("w")) nb[0] = Math.min(b[2] - 4, b[0] + dx);
    if (d.h.includes("e")) nb[2] = Math.max(b[0] + 4, b[2] + dx);
    if (d.h.includes("n")) nb[1] = Math.min(b[3] - 4, b[1] + dy);
    if (d.h.includes("s")) nb[3] = Math.max(b[1] + 4, b[3] + dy);
    if (D.snap && !e.altKey) {
      for (const [i, axis] of [[0, "x"], [2, "x"], [1, "y"], [3, "y"]]) {
        if (nb[i] === b[i]) continue;
        const s = stick([nb[i]], axis === "x" ? d.lines.xs : d.lines.ys);
        if (s) { nb[i] += s.d; D.guides.push({[axis]:s.at}); }
      }
    }
    d.nb = nb;
    const z = S.shot.zoom;
    $("#foot").textContent = `${label(d.w)}: ${Math.round((nb[2] - nb[0]) / z)} × ${Math.round((nb[3] - nb[1]) / z)}`;
  }
  paint();
});
addEventListener("mouseup", () => {
  const d = D.drag;
  if (!d) return;
  D.drag = null;
  D.guides = [];
  const z = S.shot.zoom;
  if (d.mode === "draw") {
    const r = [Math.min(d.x0, d.x1), Math.min(d.y0, d.y1), Math.max(d.x0, d.x1), Math.max(d.y0, d.y1)];
    addWidget(D.tool, r);
    setTool("move");
  } else if (d.mode === "move") {
    if (!d.moved) { if (d.hit !== d.w) select(d.hit.id, d.hits); }
    else {
      const dx = Math.round(d.dx / z), dy = Math.round(d.dy / z);
      if (dx || dy) { D.ghost = {w:d.w, dx:d.dx, dy:d.dy}; moveBy(d.w, dx, dy); }
    }
  } else {
    const nb = d.nb.map(v => Math.round(v / z));
    if (nb.some((v, i) => v !== Math.round(d.w.box[i] / z))) { D.ghost = {w:d.w, nb:d.nb}; resizeTo(d.w, nb); }
  }
  paint();
});

// Drawn over the picture after the outlines: handles, the widget being dragged, guides.
function designPaint(g) {
  const d = D.drag, shot = $("#shot");
  const label_ = (s, x, y) => {
    g.font = "11px system-ui, sans-serif";
    const w = g.measureText(s).width + 8;
    g.fillStyle = "#efdc92"; g.fillRect(x, y - 15, w, 15);
    g.fillStyle = "#1a1408"; g.fillText(s, x + 4, y - 4);
  };
  const ghost = (w, dx, dy) => {
    const [x0, y0, x1, y1] = w.box;
    g.save(); g.globalAlpha = .9;
    g.drawImage(shot, x0, y0, x1 - x0, y1 - y0, x0 + dx, y0 + dy, x1 - x0, y1 - y0);
    g.restore();
    g.strokeStyle = "#efdc92"; g.lineWidth = 1; g.setLineDash([4, 3]);
    g.strokeRect(x0 + dx + .5, y0 + dy + .5, x1 - x0 - 1, y1 - y0 - 1); g.setLineDash([]);
  };
  const z = S.shot ? S.shot.zoom : 1;
  if (d && d.mode === "move" && d.moved) {
    ghost(d.w, d.dx, d.dy);
    label_(`${Math.round(d.dx / z) >= 0 ? "+" : ""}${Math.round(d.dx / z)}, ${-Math.round(d.dy / z) >= 0 ? "+" : ""}${-Math.round(d.dy / z)}`, d.w.box[0] + d.dx, d.w.box[1] + d.dy);
  } else if (D.nudge && S.sel != null) {
    ghost(S.byId[S.sel], D.nudge.dx * z, D.nudge.dy * z);
  } else if (d && d.mode === "resize") {
    const b = d.nb;
    g.strokeStyle = "#efdc92"; g.lineWidth = 1; g.setLineDash([4, 3]);
    g.strokeRect(b[0] + .5, b[1] + .5, b[2] - b[0] - 1, b[3] - b[1] - 1); g.setLineDash([]);
    label_(`${Math.round((b[2] - b[0]) / z)} × ${Math.round((b[3] - b[1]) / z)}`, b[0], b[1]);
  } else if (d && d.mode === "draw") {
    const x = Math.min(d.x0, d.x1), y = Math.min(d.y0, d.y1), w = Math.abs(d.x1 - d.x0), h = Math.abs(d.y1 - d.y0);
    g.fillStyle = "rgba(239,220,146,.15)"; g.fillRect(x, y, w, h);
    g.strokeStyle = "#efdc92"; g.setLineDash([4, 3]); g.strokeRect(x + .5, y + .5, w, h); g.setLineDash([]);
    label_(`${NAMES[D.tool]} ${Math.round(w / z)} × ${Math.round(h / z)}`, x, y);
  } else if (S.sel != null && D.tool === "move") {
    const w = S.byId[S.sel];
    if (D.ghost && D.ghost.w === w) {
      // The change is written; the new picture is on its way.
      if (D.ghost.nb) { const b = D.ghost.nb; g.strokeStyle = "#efdc92"; g.setLineDash([4, 3]); g.strokeRect(b[0] + .5, b[1] + .5, b[2] - b[0] - 1, b[3] - b[1] - 1); g.setLineDash([]); }
      else ghost(w, D.ghost.dx, D.ghost.dy);
    } else {
      g.fillStyle = "#efdc92"; g.strokeStyle = "#1a1408"; g.lineWidth = 1;
      for (const h of HANDLES) { const [x, y] = handlePos(w.box, h); g.fillRect(x - 3.5, y - 3.5, 7, 7); g.strokeRect(x - 3.5, y - 3.5, 7, 7); }
    }
  }
  g.strokeStyle = "#ff3df0"; g.lineWidth = 1;
  for (const l of D.guides) {
    g.beginPath();
    if (l.x != null) { g.moveTo(l.x + .5, 0); g.lineTo(l.x + .5, cv.height); } else { g.moveTo(0, l.y + .5); g.lineTo(cv.width, l.y + .5); }
    g.stroke();
  }
}
// Called by draw() once a new picture is in.
function afterDraw() {
  D.ghost = null;
  if (D.after) { const f = D.after; D.after = null; f(); }
  if (tab() === "layers") layers();
}

// Tools -------------------------------------------------------------------------------------------
function setTool(t) {
  D.tool = t;
  for (const b of $("#tools").querySelectorAll("[data-tool]")) b.classList.toggle("on", b.dataset.tool === t);
  cv.style.cursor = t === "move" ? "default" : "crosshair";
  if (t !== "move") status(`${NAMES[t]}: drag a box on the picture where it goes (a click gives the usual size) · Esc cancels`);
  paint();
}
function toolState() {
  $("#undo").disabled = !D.undo.length;
  $("#redo").disabled = !D.redo.length;
  $("#snap").classList.toggle("on", D.snap);
}
$("#tools").replaceChildren(
  ...TOOLS.map(([t, key, glyph, tip]) => el("button", {"data-tool":t, title:tip, onclick:() => setTool(t)}, glyph, el("small", null, key))),
  el("hr"),
  el("button", {id:"undo", title:"Undo (Ctrl+Z)", onclick:() => undoRedo(D.undo, D.redo)}, "↶"),
  el("button", {id:"redo", title:"Redo (Ctrl+Y)", onclick:() => undoRedo(D.redo, D.undo)}, "↷"),
  el("button", {id:"snap", title:"Stick to the edges and centres of the parent and its other children (Alt while dragging turns it off)",
    onclick:() => { D.snap = !D.snap; localStorage.studioSnap = D.snap ? "1" : "0"; toolState(); }}, "⌗"),
  el("button", {id:"del", title:"Delete the selected widget (Del): one added here goes; one of the addon's own is hidden",
    onclick:() => S.sel != null && removeWidget(S.byId[S.sel])}, "🗑"),
);
setTool("move");
toolState();

let nudgeTimer;
document.addEventListener("keydown", e => {
  if (e.target.closest && e.target.closest("input, textarea, select")) return;
  const k = e.key.toLowerCase();
  if ((e.ctrlKey || e.metaKey) && k === "z") { e.preventDefault(); undoRedo(e.shiftKey ? D.redo : D.undo, e.shiftKey ? D.undo : D.redo); return; }
  if ((e.ctrlKey || e.metaKey) && k === "y") { e.preventDefault(); undoRedo(D.redo, D.undo); return; }
  if (e.ctrlKey || e.metaKey || e.altKey) return;
  const t = TOOLS.find(([, key]) => key.toLowerCase() === k);
  if (t) { setTool(t[0]); return; }
  if (e.key === "Escape") { if (D.drag) { D.drag = null; D.guides = []; paint(); } else if (D.tool !== "move") setTool("move"); else select(null); return; }
  if (S.sel == null) return;
  if (e.key === "Delete" || e.key === "Backspace") { e.preventDefault(); removeWidget(S.byId[S.sel]); return; }
  const step = e.shiftKey ? 10 : 1, arrow = {ArrowLeft:[-step, 0], ArrowRight:[step, 0], ArrowUp:[0, -step], ArrowDown:[0, step]}[e.key];
  if (!arrow) return;
  e.preventDefault();
  // Presses close together become one change and one new picture.
  D.nudge = D.nudge || {dx:0, dy:0};
  D.nudge.dx += arrow[0]; D.nudge.dy += arrow[1];
  paint();
  $("#foot").textContent = `nudging by ${D.nudge.dx}, ${-D.nudge.dy}`;
  clearTimeout(nudgeTimer);
  nudgeTimer = setTimeout(() => {
    const n = D.nudge, w = S.byId[S.sel];
    D.nudge = null;
    if (!w) return;
    D.ghost = {w, dx:n.dx * S.shot.zoom, dy:n.dy * S.shot.zoom};
    moveBy(w, n.dx, n.dy);
  }, 450);
});

// Layers: every widget of the picture as a tree -------------------------------------------------------
const GLYPH = {Frame:"▢", Button:"▭", CheckButton:"☑", EditBox:"⌶", FontString:"T", Texture:"■", ScrollFrame:"↕", Slider:"⇿", StatusBar:"▬"};
function layers() {
  if (!S.shot) return;
  const q = $("#layerFilter").value.toLowerCase(), kids = new Map();
  for (const w of S.shot.widgets) { const k = w.parent ?? -1; if (!kids.has(k)) kids.set(k, []); kids.get(k).push(w); }
  const rows = [];
  const walk = (w, depth) => {
    const hide = area(w) <= 0;
    if ((!q || label(w).toLowerCase().includes(q) || (w.src[0] || "").toLowerCase().includes(q)) && !($("#layerEmpty").checked && hide))
      rows.push(el("div", {class:"layer" + (w.id === S.sel ? " on" : "") + (hide ? " none" : ""), style:`padding-left:${4 + depth * 12}px`,
        onclick:() => { select(w.id); scrollToWidget(w); },
        onmouseenter:() => { S.hover = w.id; paint(); }, onmouseleave:() => { S.hover = null; paint(); }},
      el("i", null, GLYPH[w.kind] || "·"), el("span", null, w.text ? `“${w.text.slice(0, 40)}”` : w.name || w.tex || w.kind),
      el("small", null, (w.src.find(s => /^AuctionCodex\/UI\//.test(s) && !/\/UI\.lua:/.test(s)) || w.src[0] || "").replace("AuctionCodex/UI/", ""))));
    for (const c of kids.get(w.id) || []) walk(c, depth + 1);
  };
  for (const w of kids.get(-1) || []) walk(w, 0);
  $("#layers").replaceChildren(...rows);
  const on = $("#layers .on");
  if (on) on.scrollIntoView({block:"nearest"});
}
function scrollToWidget(w) {
  const wrap = $("#stageWrap"), r = cv.getBoundingClientRect(), k = r.width / cv.width;
  const x = w.box[0] * k, y = w.box[1] * k;
  if (x < wrap.scrollLeft || x > wrap.scrollLeft + wrap.clientWidth - 40) wrap.scrollLeft = x - 40;
  if (y < wrap.scrollTop || y > wrap.scrollTop + wrap.clientHeight - 40) wrap.scrollTop = y - 40;
}
$("#layerFilter").addEventListener("input", layers);
$("#layerEmpty").addEventListener("change", layers);

// Inspect: the place of the selected widget as fields ------------------------------------------------
const POINTS = ["TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT"];
function placeBox(w) {
  const b = gameBox(w), box = el("div", {class:"place"});
  const field = (value, onSet, title) => {
    const i = el("input", {type:"number", value:Math.round(value * 100) / 100, step:1, title});
    i.addEventListener("change", () => { if (i.value !== "" && !isNaN(Number(i.value))) onSet(Number(i.value)); });
    i.addEventListener("keydown", e => { if (e.key === "Enter") i.blur(); });
    return i;
  };
  const W = Math.round(b[2] - b[0]), H = Math.round(b[3] - b[1]);
  box.append(el("div", {class:"wh"},
    el("label", null, "W", field(W, v => resizeTo(w, [b[0], b[1], b[0] + v, b[3]].map(Math.round)), "Width in the game's units")),
    el("label", null, "H", field(H, v => resizeTo(w, [b[0], b[1], b[2], b[1] + v].map(Math.round)), "Height")),
    el("button", {title:"Delete (Del)", onclick:() => removeWidget(w)}, "Delete")));
  for (const p of w.points) {
    if (p.point === "ALL") { box.append(el("div", {class:"hint"}, "Fills ", p.relName || "its parent", " (SetAllPoints)")); continue; }
    const rel = p.rel != null ? S.byId[p.rel] : null;
    const pick = (v, on) => { const s = el("select", null, ...POINTS.map(o => el("option", {value:o}, o))); s.value = v; s.addEventListener("change", () => on(s.value)); return s; };
    const src = p.src[0];
    box.append(el("div", {class:"anchor"},
      pick(p.point, v => setAnchor(w, p, v, p.relPoint)), " on ",
      rel ? el("a", {onclick:() => select(rel.id)}, p.relName || label(rel).slice(0, 28)) : (p.relName || "parent"), " ",
      pick(p.relPoint, v => setAnchor(w, p, p.point, v)),
      el("label", null, "x", field(p.x, v => loadFor(w).then(() => { const out = [], e = pointEdit(p, v - p.x, 0, out); e ? status(e) : apply(out, `x of ${label(w)}: ${v}`); }), "x offset")),
      el("label", null, "y", field(p.y, v => loadFor(w).then(() => { const out = [], e = pointEdit(p, 0, v - p.y, out); e ? status(e) : apply(out, `y of ${label(w)}: ${v}`); }), "y offset (up is more)")),
      src ? el("a", {class:"src", onclick:() => openAt(src)}, src.replace("AuctionCodex/", "") + (placedBy(src) > 1 ? ` · places ${placedBy(src)}` : "")) : el("span", {class:"hint"}, "set outside the addon")));
  }
  if (!w.points.length) box.append(el("div", {class:"hint"}, "No anchor of its own."));
  return box;
}
