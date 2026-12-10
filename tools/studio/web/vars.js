// Variables: text that the addon makes from data is drawn over the picture as {name} chips, and a
// format such as "Deals: %d" as its template with the gaps named. Fixed text (a literal or L("...")
// with a translation) is left alone. Named from the SetText line the patch records for each text.
"use strict";
const VZ = {on: localStorage.studioVars === "1", for: null, info: new Map()};

// Lua helpers that only dress a figure: the figure is what the chip names.
const DRESS = /^(U\.money|F\.Util\.money|UI\.pctText|UI\.money\w*|tostring|tonumber|signed|money|coins|L|math\.floor|math\.ceil|math\.abs|string\.upper|string\.lower)$/;
const STR = /^("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')$/;
const COLOUR = /^(UI\.C\.\w+|"\|c\w{8}"|"\|r")$/;

// Split a Lua expression at the top-level operator `op` ("..", " or ", " and ").
function topSplit(e, op) {
  const out = [];
  let depth = 0, start = 0;
  for (let i = 0; i < e.length; i++) {
    const c = e[i];
    if (c === '"' || c === "'") { i = skipString(e, i); continue; }
    if ("([{".includes(c)) depth++;
    else if (")]}".includes(c)) depth--;
    else if (!depth && e.startsWith(op, i) && (op !== ".." || e[i + 2] !== ".")) { out.push(e.slice(start, i).trim()); start = i + op.length; i += op.length - 1; }
  }
  out.push(e.slice(start).trim());
  return out;
}
const unwrap = e => { while (/^\(.*\)$/s.test(e) && topSplit(e.slice(1, -1), ",").length === 1 && callAt(e, 0)?.close === e.length - 1) e = e.slice(1, -1).trim(); return e; };
function luaName(e) {
  e = unwrap(e.trim());
  for (let i = 0; i < 6; i++) {
    const or = topSplit(e, " or ");
    if (or.length > 1) { e = or.find(p => !STR.test(p)) || or[0]; continue; }   // x or "-"
    const and = topSplit(e, " and ");
    if (and.length > 1) { e = and[and.length - 1]; continue; }                    // n > 0 and tostring(n)
    const m = /^([\w.:]+)\s*\(/.exec(e), c = m && callAt(e, m[0].length - 1);
    if (c && c.close === e.length - 1 && DRESS.test(m[1]) && c.args[0]) { e = unwrap(c.args[0].text); continue; }
    // sellsAtText(d, history) -> sellsAt: a helper that makes the text is named by what it makes
    if (c && c.close === e.length - 1) { const n = m[1].split(/[.:]/).pop().replace(/(Text|Label|Line|String)$/, ""); if (n) e = n; }
    break;
  }
  e = e.replace(/^-/, "");
  return e.length > 24 ? e.slice(0, 23) + "…" : e;
}
const isFixed = e => STR.test(e) || /^L\s*\(\s*("(?:[^"\\]|\\.)*"|'[^']*')\s*\)$/.test(e) ||
  /^L\s*\(.*\band\s+"[^"]*"\s+or\s+"[^"]*"\s*\)$/.test(e);
// The pieces of a format string: text, and a gap for each %s/%d.
function gaps(fmt) {
  const out = [], re = /%-?\d*(?:\.\d+)?[sdif]/g;
  let at = 0;
  for (let m; (m = re.exec(fmt));) { out.push(fmt.slice(at, m.index).replace(/%%/g, "%")); out.push(null); at = re.lastIndex; }
  out.push(fmt.slice(at).replace(/%%/g, "%"));
  return out;
}
// The values given to a format(...) inside the SetText argument, if there is one.
function formatArgs(expr, call) {
  if (call.name === "SetFormattedText") return call.args.slice(1).map(a => a.text);
  const m = /(?:string\.)?format\s*\(|:format\s*\(/.exec(expr);
  if (!m) return [];
  const c = callAt(expr, m.index + m[0].length - 1);
  return c ? c.args.slice(m[0].startsWith(":") ? 0 : 1).map(a => a.text) : [];
}

// The Lua function around `pos` that has `param` as a parameter: its short name and the index.
function luaFunction(src, pos, param) {
  const head = src.slice(0, pos), re = /(?:function\s+([\w.:]+)\s*\(([^)]*)\)|([\w.:]+)\s*=\s*function\s*\(([^)]*)\))/g;
  let last = null;
  for (let m; (m = re.exec(head));) last = m;
  if (!last) return null;
  const name = (last[1] || last[3]).split(/[.:]/).pop(), params = (last[2] ?? last[4]).split(",").map(x => x.trim());
  if ((last[1] || "").includes(":")) params.unshift("self");
  const index = params.indexOf(param);
  return index < 0 ? null : {name, params, index};
}
// A call of `name` on a line: name(...), x.name(...) or x:name(...).
function callNamed(file, line, name) {
  const src = text(file), s = lineAt(src, line), e = lineEnd(src, s);
  const re = new RegExp("(^|[^\\w])([\\w.]*?)([:.]?)" + name + "\\s*\\(", "g");
  re.lastIndex = s;
  for (let m; (m = re.exec(src)) && m.index < e;) {
    const c = callAt(src, m.index + m[0].length - 1);
    if (c) { c.method = m[3] === ":"; c.args = c.args.map(a => ({...a, text:a.text})); return c; }
  }
  return null;
}
async function analyse(w) {
  const plain = w.text.trim();
  if (!plain) return null;
  const entries = LOC.entries;
  if (entries.some(e => e.en === plain || e.uk === plain)) return {kind:"fixed"};
  let at = w.tsrc && w.tsrc[0] && where(w.tsrc[0]);
  let call = null, expr = "";
  if (at) { await disk(at.file); call = findCall(at.file, at.line, ["SetText", "SetFormattedText"]);
    // a wrapper that keeps the original: setText(self, value)
    if (!call) { call = callNamed(at.file, at.line, "setText"); if (call) call.args = call.args.slice(1); }
    expr = call && call.args[0] ? call.args[0].text : ""; }
  // fs:SetText(line) inside a helper: the caller (the next recorded line) gives what `line` is
  for (let i = 1; call && /^[A-Za-z_]\w*$/.test(expr) && w.tsrc[i]; i++) {
    const fn = luaFunction(text(at.file), lineAt(text(at.file), at.line), expr);
    if (!fn) break;
    const up = where(w.tsrc[i]);
    await disk(up.file);
    const c = callNamed(up.file, up.line, fn.name);
    const arg = c && c.args[fn.index - (c.method && fn.params[0] === "self" ? 1 : 0)];
    if (!arg) break;
    at = up; expr = arg.text;
  }
  const code = at ? `${at.file.replace("AuctionCodex/", "")}:${at.line}` : "";
  const fmt = entries.find(e => pattern(e.en).test(plain) || pattern(e.uk).test(plain));
  if (fmt) {
    const names = call ? formatArgs(expr, call).map(luaName) : [];
    let k = 0;
    const parts = gaps(S.lang === "uk" && pattern(fmt.uk).test(plain) ? fmt.uk : fmt.en).map(p => p === null ? {name:names[k++] || "%" + k} : p);
    return {kind:"tpl", parts, code, expr, line:at};
  }
  if (!call) return /\d/.test(plain) ? {kind:"var", parts:[{name:"?"}], code:"", expr:"(set outside the addon)"} : {kind:"fixed"};
  if (isFixed(expr)) return {kind:"fixed"};
  const pieces = topSplit(expr, "..").filter(p => !COLOUR.test(p));
  if (pieces.every(isFixed)) return {kind:"fixed"};
  const parts = pieces.map(p => STR.test(p) ? luaUnquote(p) : isFixed(p) ? (entries.find(e => p.includes(luaQuote(e.en)))?.[S.lang] ?? luaUnquote(p.replace(/^L\s*\(\s*|\s*\)$/g, ""))) : {name:luaName(p)});
  return {kind:parts.length > 1 ? "tpl" : "var", parts, code, expr, line:at};
}
async function analyseShot() {
  const shot = S.shot;
  VZ.for = shot; VZ.info = new Map();
  await locale();
  for (const w of shot.widgets) {
    if (w.text == null || VZ.for !== shot) continue;
    try { const a = await analyse(w); if (a && a.kind !== "fixed") VZ.info.set(w.id, a); } catch (e) { console.warn("vars", w.id, e); }
  }
  if (VZ.for === shot) paint();
}
const shown = a => a.parts.map(p => typeof p === "string" ? p : "{" + p.name + "}").join("");

// Chips over the picture, under the handles.
const plainDesignPaint = designPaint;
designPaint = function (g) {
  if (VZ.on && S.shot) {
    if (VZ.for !== S.shot) analyseShot();
    for (const [id, a] of VZ.info) {
      const w = S.byId[id];
      if (!w || area(w) <= 0) continue;
      const [x0, y0, x1, y1] = w.box, h = y1 - y0;
      let size = Math.max(9, Math.min(15, h * .78));
      const s = shown(a);
      g.font = `600 ${size}px ui-monospace, Consolas, monospace`;
      const width = g.measureText(s).width + 8;
      const right = /RIGHT/.test(w.justify || "") || (w.points[0] && /RIGHT/.test(w.points[0].point));
      const x = right ? Math.max(0, x1 - width) : x0, y = y0 + h / 2;
      g.fillStyle = "rgba(24,12,44,.92)"; g.fillRect(x, y - size * .72, width, size * 1.44);
      g.strokeStyle = "rgba(170,120,255,.85)"; g.setLineDash([3, 2]); g.lineWidth = 1;
      g.strokeRect(x + .5, y - size * .72 + .5, width - 1, size * 1.44 - 1); g.setLineDash([]);
      g.textBaseline = "middle";
      let cx = x + 4;
      for (const p of a.parts) {
        const t = typeof p === "string" ? p : "{" + p.name + "}";
        g.fillStyle = typeof p === "string" ? "#b9b4c8" : "#d6b8ff";
        g.fillText(t, cx, y); cx += g.measureText(t).width;
      }
    }
  }
  plainDesignPaint(g);
};

// Inspect: where the changing text of the selected widget comes from.
const plainTextEditors = textEditors;
textEditors = function (w) {
  const out = plainTextEditors(w), a = VZ.info.get(w.id);
  if (a) out.prepend(el("h3", null, a.kind === "tpl" ? "Changing text (template)" : "Changing text"),
    el("div", {class:"list vars"}, el("a", {onclick:() => a.line && openAt(a.line.file + ":" + a.line.line)},
      el("b", null, shown(a)), el("span", null, a.code + "  " + a.expr.replace(/\s+/g, " ").slice(0, 90)))));
  return out;
};

// Texts: the gaps of each format, red where one language lost one.
const plainLocaleRow = localeRow;
localeRow = function (e, short) {
  const row = plainLocaleRow(e, short);
  const specs = s => (s.match(/%-?\d*(?:\.\d+)?[sdif]/g) || []);
  const draw = () => {
    const en = specs(e.en), uk = specs(e.uk);
    row.querySelector(".vchips")?.remove();
    if (!en.length && !uk.length) return;
    const left = [...uk];
    const chips = en.map(k => { const i = left.indexOf(k), lost = i < 0; if (!lost) left.splice(i, 1); return el("span", {class:"vchip" + (lost ? " lost" : ""), title:lost ? "missing in the Ukrainian text" : "filled from data"}, "{" + k + "}"); });
    for (const k of left) chips.push(el("span", {class:"vchip lost", title:"not in the English text"}, "{" + k + "}"));
    row.querySelector(".key").after(el("div", {class:"vchips"}, ...chips));
  };
  draw();
  row.querySelector("textarea").addEventListener("input", draw);
  return row;
};

function setVars(on) {
  VZ.on = on; localStorage.studioVars = on ? "1" : "0";
  $("#vars").checked = on;
  paint();
  if (S.sel != null && tab() === "inspect") inspect();
}
$("#vars").checked = VZ.on;
$("#vars").addEventListener("change", e => setVars(e.target.checked));
document.addEventListener("keydown", e => {
  if (e.target.closest && e.target.closest("input, textarea, select, #code")) return;
  if (e.key.toLowerCase() === "x" && !e.ctrlKey && !e.metaKey && !e.altKey) setVars(!VZ.on);
});
