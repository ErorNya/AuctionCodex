// Auction Codex UI Studio (addon): the page. Edits stay in the browser (and its localStorage) as
// drafts of whole files; every render sends the drafts, the server runs the addon with them in place
// of the files on disk and sends back the picture and every widget it drew. Save writes the drafts.
"use strict";
const $ = s => document.querySelector(s);
const el = (tag, attrs, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (v === true) e.setAttribute(k, "");
    else if (v != null && v !== false) e.setAttribute(k, v);
  }
  for (const c of kids.flat()) if (c != null) e.append(c);
  return e;
};
const api = async (path, body) => (await fetch(path, body === undefined ? {} : {method:"POST", body:JSON.stringify(body)})).json();
const THEME = "AuctionCodex/UI/UITheme.lua", LOCALE = "AuctionCodex/Locale/Locale.lua";

const S = {
  scene: localStorage.studioScene || "expert", page: localStorage.studioPage || "deals:all",
  lang: localStorage.studioLang || "en", zoom: localStorage.studioZoom || "",
  drafts: JSON.parse(localStorage.studioDrafts || "{}"), disk: {}, files: [], loaded: [],
  shot: null, sel: null, hover: null, hits: [], mark: null, file: null, seq: 0,
};

// Files and drafts ---------------------------------------------------------------------------------
async function disk(path) {
  if (!(path in S.disk)) S.disk[path] = (await api("/api/file?path=" + encodeURIComponent(path))).text ?? "";
  return S.disk[path];
}
const text = path => S.drafts[path] ?? S.disk[path];
function setText(path, value, quiet) {
  if (value === S.disk[path]) delete S.drafts[path]; else S.drafts[path] = value;
  localStorage.studioDrafts = JSON.stringify(S.drafts);
  dirtyMarks();
  if (S.loaded.includes(path)) later();
  if (!quiet && path === S.file && $("#code").value !== value) { $("#code").value = value; gutter(); }
  if (path === THEME && !quiet) colours();
}
function dirtyMarks() {
  const n = Object.keys(S.drafts).length;
  $("#saveAll").disabled = !n;
  $("#saveAll").textContent = n ? `Save ${n} file${n > 1 ? "s" : ""}` : "Saved";
  $("#fileBox").classList.toggle("dirty", !!S.drafts[S.file]);
}
async function saveAll() {
  if (!Object.keys(S.drafts).length) return;
  const r = await api("/api/save", {files: S.drafts});
  for (const p of r.saved) { S.disk[p] = S.drafts[p]; delete S.drafts[p]; }
  localStorage.studioDrafts = JSON.stringify(S.drafts);
  dirtyMarks();
  const errs = Object.entries(r.errors || {});
  status(errs.length ? "not saved: " + errs.map(([p, e]) => p + " — " + e).join("; ") : "saved " + r.saved.join(", "));
  if (errs.length) showError(errs.map(([, e]) => e).join("\n"));
}

// Rendering ----------------------------------------------------------------------------------------
let timer;
function later(ms = 220) { clearTimeout(timer); timer = setTimeout(draw, ms); }
function status(s, busy) { const st = $("#status"); st.textContent = s; st.classList.toggle("busy", !!busy); }
function showError(msg) {
  const box = $("#error");
  box.hidden = !msg;
  if (!msg) return;
  box.replaceChildren();
  // Every "AuctionCodex/...lua:123" in the message opens that line.
  const parts = msg.split(/(AuctionCodex\/[\w/]+\.lua:\d+)/);
  for (const p of parts) box.append(/^AuctionCodex\//.test(p) ? el("a", {href:"#", onclick:e => { e.preventDefault(); openAt(p); }}, p) : p);
}
async function draw() {
  const seq = ++S.seq;
  status("rendering…", true);
  const r = await api("/api/render", {scene:S.scene, page:S.page, lang:S.lang, zoom:S.zoom ? Number(S.zoom) : null, overrides:S.drafts});
  if (seq !== S.seq) return; // a newer render is on its way
  if (r.error) { showError(r.error); status("error"); return; }
  showError(null);
  const keep = S.sel != null && S.shot ? sig(S.shot.widgets[S.sel]) : null;
  S.shot = r;
  S.byId = r.widgets;
  $("#shot").src = "data:image/png;base64," + r.png;
  const cv = $("#overlay"); cv.width = r.width; cv.height = r.height;
  status(`${r.ms} ms · ${r.widgets.length} widgets`);
  pages(r.groups);
  // The selection survives a render when the same widget (made at the same line, same text) is there.
  S.sel = keep ? (r.widgets.find(w => sig(w) === keep) || {}).id ?? null : null;
  S.hover = null;
  paint();
  inspect();
  afterDraw();
  if ($("#textVisible").checked && tab() === "texts") texts();
}
const sig = w => w ? w.kind + "|" + w.src.join(",") + "|" + (w.text || "") : null;

function pages(groups) {
  const sel = $("#page");
  const want = groups.flatMap(g => g.pages.map(p => p[0])).join();
  if (sel.dataset.v !== want) {
    sel.replaceChildren(...groups.map(g => el("optgroup", {label:g.label}, ...g.pages.map(([id, label]) => el("option", {value:id}, label + "  (" + id + ")")))));
    sel.dataset.v = want;
  }
  sel.value = S.page;
}

// The overlay: hover, selection, outlines and the colour being looked at --------------------------
function paint() {
  const cv = $("#overlay"), g = cv.getContext("2d");
  g.clearRect(0, 0, cv.width, cv.height);
  if (!S.shot) return;
  const box = (w, colour, width = 1, fill) => {
    const [x0, y0, x1, y1] = w.box;
    if (fill) { g.fillStyle = fill; g.fillRect(x0, y0, x1 - x0, y1 - y0); }
    g.strokeStyle = colour; g.lineWidth = width; g.strokeRect(x0 + .5, y0 + .5, x1 - x0 - 1, y1 - y0 - 1);
  };
  if ($("#outlines").checked) for (const w of S.shot.widgets) if (area(w) > 0) box(w, "rgba(90,124,240,.35)");
  if (S.mark) for (const w of S.shot.widgets) if (S.mark(w)) box(w, "#ff3df0", 2, "rgba(255,61,240,.12)");
  if (S.hover != null && S.hover !== S.sel) box(S.byId[S.hover], "#5a7cf0", 1, "rgba(90,124,240,.12)");
  if (S.sel != null) box(S.byId[S.sel], "#efdc92", 2);
  designPaint(g);
}
const area = w => Math.max(0, w.box[2] - w.box[0]) * Math.max(0, w.box[3] - w.box[1]);
function under(x, y) {
  return S.shot.widgets.filter(w => area(w) > 0 && x >= w.box[0] && x < w.box[2] && y >= w.box[1] && y < w.box[3])
    .sort((a, b) => area(a) - area(b) || b.id - a.id);
}
let cycle = 0;
$("#overlay").addEventListener("mouseleave", () => { S.hover = null; paint(); });
const label = w => w.kind + (w.name ? " " + w.name : "") + (w.text ? ` “${w.text.slice(0, 40)}”` : w.tex ? " " + w.tex : "");
function select(id, hits) {
  S.sel = id;
  if (hits) S.lastHits = hits;
  paint(); inspect();
  if (id == null) return;
  if (tab() === "layers") layers();
  else if (!["inspect", "code"].includes(tab())) showTab("inspect");
}

// Inspect -----------------------------------------------------------------------------------------
function inspect() {
  const box = $("#inspect");
  if (!S.shot || S.sel == null) {
    box.replaceChildren(el("p", {class:"empty"}, "Click a widget in the picture, then drag it or its handles. Alt+click picks the one under it, Ctrl+click a caption or texture itself. Draw new widgets with the tools on the left of the picture."));
    return;
  }
  const w = S.byId[S.sel], z = S.shot.zoom;
  const chain = [];
  for (let p = w.parent; p != null; p = S.byId[p].parent) chain.unshift(S.byId[p]);
  const kids = S.shot.widgets.filter(c => c.parent === w.id);
  const link = c => el("a", {onclick:() => select(c.id)}, label(c));
  const sw = hex => hex ? [el("span", {class:"sw", style:"background:" + hex}), hex, paletteName(hex) ? ` (${paletteName(hex)})` : ""] : "—";
  const dims = `${Math.round((w.box[2] - w.box[0]) / z)} × ${Math.round((w.box[3] - w.box[1]) / z)}` +
    (w.size[0] || w.size[1] ? `  (set ${w.size[0] ?? "—"} × ${w.size[1] ?? "—"})` : "");
  const kv = [["Kind", w.kind + (w.layer ? " · " + w.layer : "")], ["Name", w.name || "—"], ["Size", dims],
    ["At", `${Math.round((w.box[0] - (S.shot.origin || [0, 0])[0]) / z)}, ${Math.round((w.box[1] - (S.shot.origin || [0, 0])[1]) / z)}`]];
  if (w.text != null) kv.push(["Text", w.text]);
  if (w.font) kv.push(["Font", [w.font.file + " " + Math.round(w.font.size) + " · ", ...sw(w.font.colour)]]);
  if (w.tex) kv.push(["Texture", w.tex]);
  if (w.colour) kv.push(["Colour", sw(w.colour)]);
  if (w.vertex) kv.push(["Tint", sw(w.vertex)]);
  if (w.gradient) kv.push(["Gradient", [...sw(w.gradient[1]), " → ", ...sw(w.gradient[0])]]);
  box.replaceChildren(...[
    el("h3", null, label(w)),
    el("div", {class:"crumbs"}, ...chain.flatMap(c => [link(c), " › "]), el("b", null, w.kind)),
    el("dl", {class:"kv"}, ...kv.flatMap(([k, v]) => [el("dt", null, k), el("dd", null, v)])),
    el("h3", null, "Made at"),
    el("div", {class:"list"}, ...(w.src.length ? w.src.map((s, i) => el("a", {onclick:() => openAt(s)}, el("b", {class:"src"}, s), el("span", null, i ? "called from" : "")))
      : [el("span", {class:"hint"}, "not in the addon's code (the simulated client or a template)")])),
    el("h3", null, "Place"), placeBox(w),
    w.text ? textEditors(w) : null,
    kids.length ? el("h3", null, `Children (${kids.length})`) : null,
    kids.length ? el("div", {class:"list"}, ...kids.slice(0, 60).map(c => link(c))) : null,
    S.lastHits && S.lastHits.length > 1 ? el("h3", null, "Under the pointer") : null,
    S.lastHits && S.lastHits.length > 1 ? el("div", {class:"list"}, ...S.lastHits.map(c => el("a", {class:c.id === w.id ? "on" : "", onclick:() => select(c.id)}, label(c), el("span", null, c.src[0] || "")))) : null,
  ].filter(x => x != null));
}

// The text of a clicked widget, edited where it lives: the Ukrainian line of Locale.lua, or the
// English string literal in the code.
function textEditors(w) {
  const out = el("div");
  (async () => {
    await locale();
    const plain = w.text.trim();
    const entries = LOC.entries.filter(e => e.uk === plain || e.en === plain || (pattern(e.en).test(plain)) || (pattern(e.uk).test(plain)));
    out.append(el("h3", null, "Text"));
    for (const e of entries.slice(0, 4)) out.append(localeRow(e, true));
    const hits = (await api("/api/search", {q:'"' + (entries[0] ? entries[0].en : plain) + '"', overrides:S.drafts})).hits
      .filter(h => h.path !== LOCALE).slice(0, 6);
    for (const h of hits) out.append(literalRow(h, entries[0] ? entries[0].en : plain));
    if (!entries.length && !hits.length) out.append(el("p", {class:"hint"}, "Made from figures or a format: find a part of it on the Find tab."),
      el("button", {onclick:() => { showTab("find"); $("#findBox").value = plain.replace(/[\d.,:%]+/g, " ").trim().split(/\s{2,}/)[0]; find(); }}, "Find in code"));
  })();
  return out;
}
// A format string ("Deals: %d") as a pattern that its filled text matches.
function pattern(s) {
  if (!/%[sd]/.test(s)) return /(?!)/;
  return new RegExp("^" + s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/%%/g, "%").replace(/%\\?\.?\d*[sd]/g, ".+?") + "$");
}
function literalRow(hit, literal) {
  const input = el("textarea", {class:"inline", rows:1});
  input.value = literal;
  input.addEventListener("input", async () => {
    const src = (await disk(hit.path), text(hit.path)).split("\n");
    const line = src[hit.line - 1], at = line.indexOf('"' + hit.cur + '"');
    if (at < 0) return;
    const value = luaQuote(input.value);
    src[hit.line - 1] = line.slice(0, at) + value + line.slice(at + hit.cur.length + 2);
    hit.cur = input.value;
    setText(hit.path, src.join("\n"));
  });
  hit.cur = literal;
  return el("div", {class:"trow"}, el("div", {class:"key"}, "English, ", el("a", {href:"#", onclick:e => { e.preventDefault(); openAt(hit.path + ":" + hit.line); }}, hit.path.replace("AuctionCodex/", "") + ":" + hit.line)), input);
}

// Colours: the palette of UITheme.lua ----------------------------------------------------------------
const PAL_RE = /^(\s*)(\w+)(\s*=\s*hex\(")#([0-9a-fA-F]{6})("\),?)\s*(?:--\s*(.*))?$/;
function palette() {
  const src = text(THEME) || "", lines = src.split("\n"), out = [];
  const start = lines.findIndex(l => /^local C = \{/.test(l));
  for (let i = start + 1; start >= 0 && i < lines.length && !/^\}/.test(lines[i]); i++) {
    const m = lines[i].match(PAL_RE);
    if (m) out.push({line:i, name:m[2], hex:"#" + m[4].toLowerCase(), note:m[6] || ""});
  }
  return out;
}
const paletteName = hex => { const p = palette().find(c => c.hex === hex); return p && p.name; };
function setColour(line, hex) {
  const lines = text(THEME).split("\n");
  lines[line] = lines[line].replace(PAL_RE, (all, ind, name, eq, _old, end, note) => ind + name + eq + hex + end + (note ? " -- " + note : ""));
  setText(THEME, lines.join("\n"), true);
}
function colours() {
  const disk0 = (S.disk[THEME] || "").split("\n");
  $("#colours").replaceChildren(...palette().map(c => {
    const picker = el("input", {type:"color", value:c.hex}), hexBox = el("input", {class:"hex", value:c.hex});
    const set = v => { if (!/^#[0-9a-f]{6}$/i.test(v)) return; picker.value = hexBox.value = v.toLowerCase(); setColour(c.line, v.toLowerCase()); row.classList.toggle("changed", disk0[c.line] !== text(THEME).split("\n")[c.line]); };
    picker.addEventListener("input", () => set(picker.value));
    hexBox.addEventListener("change", () => set(hexBox.value));
    const row = el("div", {class:"prow" + (disk0[c.line] !== text(THEME).split("\n")[c.line] ? " changed" : ""),
      onmouseenter:() => { S.mark = w => [w.colour, w.vertex, w.font && w.font.colour, ...(w.gradient || [])].includes(picker.value); paint(); },
      onmouseleave:() => { S.mark = null; paint(); }},
    picker, hexBox, el("b", null, c.name), el("small", null, c.note));
    return row;
  }));
}

// Layout: number constants at the top of the UI files ----------------------------------------------
const CONST_RE = /^local ([A-Z][A-Z0-9_]*)(\s*=\s*)(-?\d+(?:\.\d+)?)(.*)$/;
async function layout() {
  const files = S.loaded.filter(f => f.includes("/UI/"));
  await Promise.all(files.map(disk));
  const q = $("#layoutFilter").value.toLowerCase(), out = [];
  for (const f of files) {
    const lines = text(f).split("\n"), base = S.disk[f].split("\n"), rows = [];
    lines.forEach((l, i) => {
      const m = l.match(CONST_RE);
      if (!m || (q && !(m[1].toLowerCase().includes(q) || f.toLowerCase().includes(q)))) return;
      const note = (lines[i - 1] || "").match(/^--\s*(.*)/);
      const input = el("input", {type:"number", value:m[3], step:m[3].includes(".") ? "0.05" : "1"});
      const row = el("div", {class:"lrow" + (base[i] !== l ? " changed" : ""),
        onmouseenter:() => { S.mark = w => w.src.some(s => s === f + ":" + (i + 1)); paint(); }, onmouseleave:() => { S.mark = null; paint(); }},
      el("b", null, m[1]), input,
      el("small", null, el("a", {href:"#", onclick:e => { e.preventDefault(); openAt(f + ":" + (i + 1)); }}, "line " + (i + 1)), (m[4].match(/--\s*(.*)/) || note || [, ""])[1] ? " · " + ((m[4].match(/--\s*(.*)/) || note)[1]) : ""));
      input.addEventListener("input", () => {
        if (input.value === "" || isNaN(Number(input.value))) return;
        const now = text(f).split("\n");
        now[i] = now[i].replace(CONST_RE, (all, n, eq, _v, rest) => "local " + n + eq + input.value + rest);
        setText(f, now.join("\n"));
        row.classList.toggle("changed", base[i] !== now[i]);
      });
      rows.push(row);
    });
    if (rows.length) out.push(el("div", {class:"file"}, f.replace("AuctionCodex/UI/", "")), ...rows);
  }
  $("#layout").replaceChildren(...(out.length ? out : [el("p", {class:"empty"}, "No constants match.")]));
}

// Texts: the Ukrainian lines of Locale.lua ---------------------------------------------------------
const LOC_RE = /^(\s*\[)("(?:[^"\\]|\\.)*")(\]\s*=\s*)("(?:[^"\\]|\\.)*")(.*)$/;
const LOC = {entries: [], for: null};
const luaUnquote = s => s.slice(1, -1).replace(/\\(n|"|\\|')/g, (_, c) => c === "n" ? "\n" : c);
const luaQuote = s => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
async function locale() {
  await disk(LOCALE);
  const src = text(LOCALE);
  if (LOC.for === src) return LOC;
  LOC.entries = [];
  src.split("\n").forEach((l, i) => {
    const m = l.match(LOC_RE);
    if (m) LOC.entries.push({line:i, en:luaUnquote(m[2]), uk:luaUnquote(m[4])});
  });
  LOC.for = src;
  return LOC;
}
function localeRow(e, short) {
  const input = el("textarea", {class:"inline", rows:Math.min(4, Math.ceil(e.uk.length / 52) || 1)});
  input.value = e.uk;
  const base = (S.disk[LOCALE] || "").split("\n")[e.line];
  const row = el("div", {class:"trow" + (base !== text(LOCALE).split("\n")[e.line] ? " changed" : "")},
    el("div", {class:"key" + (onPicture(e) ? " on" : "")}, short ? "Ukrainian · " : "", e.en), input);
  input.addEventListener("input", () => {
    const lines = text(LOCALE).split("\n");
    lines[e.line] = lines[e.line].replace(LOC_RE, (all, a, en, eq, _uk, rest) => a + en + eq + luaQuote(input.value) + rest);
    e.uk = input.value;
    setText(LOCALE, lines.join("\n"));
    row.classList.toggle("changed", base !== lines[e.line]);
    if (S.lang !== "uk") status("Ukrainian text changed: switch to UK to see it");
  });
  return row;
}
function onPicture(e) {
  if (!S.shot) return false;
  const shown = S.shotTexts || (S.shotTexts = new Map());
  if (shown.shot !== S.shot) { shown.clear(); shown.shot = S.shot; shown.all = S.shot.widgets.filter(w => w.text).map(w => w.text.trim()); }
  const p = pattern(e.uk), q = pattern(e.en);
  return shown.all.some(t => t === e.uk || t === e.en || p.test(t) || q.test(t));
}
async function texts() {
  await locale();
  const q = $("#textFilter").value.toLowerCase(), vis = $("#textVisible").checked;
  const list = LOC.entries.filter(e => (!q || e.en.toLowerCase().includes(q) || e.uk.toLowerCase().includes(q)) && (!vis || onPicture(e)));
  $("#textHint").textContent = `${list.length} of ${LOC.entries.length} texts` + (S.lang === "uk" ? "" : " · the picture is in English: switch to UK to see these");
  $("#texts").replaceChildren(...list.slice(0, 300).map(e => localeRow(e)), list.length > 300 ? el("p", {class:"hint"}, "Only the first 300: filter for more.") : "");
}

// Find ---------------------------------------------------------------------------------------------
async function find() {
  const q = $("#findBox").value;
  const hits = (await api("/api/search", {q, overrides:S.drafts})).hits;
  $("#hits").replaceChildren(el("div", {class:"list"}, ...hits.map(h => el("a", {onclick:() => openAt(h.path + ":" + h.line)},
    el("b", null, h.path.replace("AuctionCodex/", "") + ":" + h.line), el("span", null, h.text)))),
  hits.length ? "" : el("p", {class:"empty"}, q ? "Nothing found." : ""));
}

// Code ---------------------------------------------------------------------------------------------
const code = $("#code");
function gutter() {
  const n = code.value.split("\n").length;
  const g = $("#gutter");
  if (g.dataset.n != n) { g.textContent = Array.from({length:n}, (_, i) => i + 1).join("\n"); g.dataset.n = n; }
  g.scrollTop = code.scrollTop;
}
async function openFile(path) {
  await disk(path);
  S.file = path;
  $("#fileBox").value = path;
  code.value = text(path);
  gutter();
  dirtyMarks();
}
async function openAt(where) {
  const m = where.match(/^(.*\.lua):(\d+)/);
  if (!m) return;
  showTab("code");
  await openFile(m[1]);
  goLine(Number(m[2]));
}
function goLine(n) {
  const lines = code.value.split("\n");
  const at = lines.slice(0, n - 1).reduce((a, l) => a + l.length + 1, 0);
  code.focus();
  code.setSelectionRange(at, at + (lines[n - 1] || "").length);
  code.scrollTop = Math.max(0, (n - 8) * 18);
  gutter();
}
code.addEventListener("input", () => { if (S.file) setText(S.file, code.value, true); gutter(); });
code.addEventListener("scroll", gutter);
code.addEventListener("keydown", e => {
  if (e.key === "Tab") {
    e.preventDefault();
    const s = code.selectionStart;
    code.setRangeText("    ", s, code.selectionEnd, "end");
    code.dispatchEvent(new Event("input"));
  } else if (e.key === "g" && e.ctrlKey) {
    e.preventDefault();
    const n = Number(prompt("Line"));
    if (n) goLine(n);
  }
});
$("#fileBox").addEventListener("change", () => { if (S.files.includes($("#fileBox").value)) openFile($("#fileBox").value); });
$("#revert").addEventListener("click", () => { if (S.file && S.drafts[S.file] && confirm("Drop the changes to " + S.file + "?")) setText(S.file, S.disk[S.file]); });

// Tabs, the bar, keys ------------------------------------------------------------------------------
const tab = () => localStorage.studioTab || "inspect";
function showTab(name) {
  localStorage.studioTab = name;
  for (const b of document.querySelectorAll("#tabs button")) b.classList.toggle("on", b.dataset.tab === name);
  for (const s of document.querySelectorAll("aside section")) s.classList.toggle("on", s.dataset.pane === name);
  if (name === "colours") colours();
  if (name === "layout") layout();
  if (name === "texts") texts();
  if (name === "layers") layers();
  if (name === "code" && !S.file) openFile(THEME);
  if (name === "code" && $("#side").offsetWidth < 560) $("#side").style.width = "46vw";
}
$("#tabs").addEventListener("click", e => { if (e.target.dataset.tab) showTab(e.target.dataset.tab); });
document.addEventListener("click", e => { const a = e.target.closest("[data-open]"); if (a) { e.preventDefault(); openAt(a.dataset.open); } });
$("#saveAll").addEventListener("click", saveAll);
document.addEventListener("keydown", e => { if (e.key === "s" && (e.ctrlKey || e.metaKey)) { e.preventDefault(); saveAll(); } });
$("#scene").addEventListener("change", () => { S.scene = localStorage.studioScene = $("#scene").value; S.sel = null; $("#pageBox").hidden = S.scene !== "expert"; draw(); });
$("#page").addEventListener("change", () => { S.page = localStorage.studioPage = $("#page").value; S.sel = null; draw(); });
$("#zoom").addEventListener("change", () => { S.zoom = localStorage.studioZoom = $("#zoom").value; draw(); });
$("#outlines").addEventListener("change", paint);
$("#lang").addEventListener("click", e => {
  if (!e.target.dataset.v) return;
  S.lang = localStorage.studioLang = e.target.dataset.v;
  for (const b of $("#lang").children) b.classList.toggle("on", b.dataset.v === S.lang);
  draw();
  if (tab() === "texts") texts();
});
$("#layoutFilter").addEventListener("input", layout);
$("#textFilter").addEventListener("input", texts);
$("#textVisible").addEventListener("change", texts);
$("#findBox").addEventListener("keydown", e => { if (e.key === "Enter") find(); });
// The sidebar is as wide as it is dragged.
$("#split").addEventListener("mousedown", e => {
  e.preventDefault();
  const move = m => { $("#side").style.width = Math.max(260, m.clientX) + "px"; };
  addEventListener("mousemove", move);
  addEventListener("mouseup", () => removeEventListener("mousemove", move), {once:true});
});

(async () => {
  const f = await api("/api/files");
  S.files = f.files; S.loaded = f.loaded;
  $("#scene").replaceChildren(...Object.entries(f.scenes).map(([v, l]) => el("option", {value:v}, l)));
  $("#scene").value = S.scene; $("#pageBox").hidden = S.scene !== "expert";
  $("#zoom").value = S.zoom;
  $("#fileList").replaceChildren(...S.files.map(p => el("option", {value:p})));
  for (const b of $("#lang").children) b.classList.toggle("on", b.dataset.v === S.lang);
  // Drafts kept from an earlier visit are measured against the files as they are now.
  await Promise.all([THEME, LOCALE, ...Object.keys(S.drafts)].map(disk));
  for (const p of Object.keys(S.drafts)) if (S.drafts[p] === S.disk[p]) delete S.drafts[p];
  dirtyMarks();
  showTab(tab());
  draw();
})();
