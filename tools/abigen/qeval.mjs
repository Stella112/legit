// vm/qeval decoder for the MCP server. Same grammar as qeval.go and the TS SDK prelude;
// qeval.test.mjs runs all three JS-side copies against the same vectors.

const utf8 = new TextEncoder();
const simple = { a: 7, b: 8, f: 12, n: 10, r: 13, t: 9, v: 11, "\\": 92, '"': 34, "'": 39 };

// Reads a Go-quoted string starting at s[i]; returns the text and the index after it.
function goString(s, i) {
  const bytes = [];
  for (i++; i < s.length; ) {
    const c = s[i];
    if (c === '"') return [new TextDecoder().decode(new Uint8Array(bytes)), i + 1];
    if (c !== "\\") {
      const cp = s.codePointAt(i);
      bytes.push(...utf8.encode(String.fromCodePoint(cp)));
      i += cp > 0xffff ? 2 : 1;
      continue;
    }
    const e = s[i + 1];
    if (e in simple) { bytes.push(simple[e]); i += 2; continue; }
    const hex = { x: 2, u: 4, U: 8 }[e];
    if (hex) {
      const n = parseInt(s.slice(i + 2, i + 2 + hex), 16);
      if (Number.isNaN(n)) throw new Error("qeval: bad escape");
      if (e === "x") bytes.push(n); else bytes.push(...utf8.encode(String.fromCodePoint(n)));
      i += 2 + hex;
      continue;
    }
    if (/[0-7]/.test(e)) { bytes.push(parseInt(s.slice(i + 1, i + 4), 8)); i += 4; continue; }
    throw new Error("qeval: bad escape");
  }
  throw new Error("qeval: unterminated string");
}

/** Parses vm/qeval output into [{type, lit, fields?, nil?}], one per result. */
export function parseQEval(s) {
  let i = 0;
  const skip = () => { while (i < s.length && " \t\r\n,".includes(s[i])) i++; };
  const item = () => {
    if (s[i] !== "(") throw new Error("qeval: expected ( at " + i);
    i++;
    const v = { type: "", lit: "" };
    const rest = s.slice(i, i + 7);
    if (s[i] === '"') {
      [v.lit, i] = goString(s, i);
    } else if (rest.startsWith("struct{") || rest.startsWith("slice[") || rest.startsWith("array[")) {
      const open = s.slice(i).search(/[{[]/);
      const close = s[i + open] === "{" ? "}" : "]";
      i += open + 1;
      v.fields = [];
      for (;;) {
        skip();
        if (i >= s.length) throw new Error("qeval: unterminated composite");
        if (s[i] === close) { i++; break; }
        v.fields.push(item());
      }
    } else {
      const end = s.indexOf(" ", i);
      if (end < 0) throw new Error("qeval: missing type");
      v.lit = s.slice(i, end);
      v.nil = v.lit === "" || v.lit === "nil";
      i = end;
    }
    if (s[i] !== " ") throw new Error("qeval: expected space at " + i);
    const start = ++i;
    for (let depth = 0; i < s.length; i++) {
      const c = s[i];
      if ("([{".includes(c)) depth++;
      else if ("]}".includes(c)) depth--;
      else if (c === ")") {
        if (depth === 0) { v.type = s.slice(start, i++); return v; }
        depth--;
      }
    }
    throw new Error("qeval: unterminated value");
  };
  const out = [];
  for (skip(); i < s.length; skip()) out.push(item());
  return out;
}
