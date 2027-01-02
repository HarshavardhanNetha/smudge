// A small copy of Smudge's decoder (Sources/SmudgeCore/Decoder.swift) for the try-it box.
// It knows the 24,000 commonest words. The app knows 84,000 and also looks at the word before.
const Engine = (() => {
  const list = s => new Map(s.split(',').map(x => { const [w, c] = x.split(' '); return [w, +c]; }));
  const words = list(WORDS), telugu = list(TELUGU), at = {};
  [['qwertyuiop', 0], ['asdfghjkl', .25], ['zxcvbnm', .75]].forEach(([r, o], y) => [...r].forEach((c, i) => at[c] = [i + o, y]));
  at["'"] = [10.25, 1];
  const code = c => c === "'" ? 26 : c.charCodeAt(0) - 97, codes = w => Uint8Array.from(w, code);
  const keys = "abcdefghijklmnopqrstuvwxyz'", N = 27, FIRST = 2.5, SWAP = 1.9;
  const D = new Float64Array(N * N), S = new Float64Array(N * N), PATH = new Uint8Array(N * N * N);
  const vowel = c => 'aeiou'.includes(keys[c]), near = (a, b) => a !== b && D[a * N + b] < 1.3;
  for (let a = 0; a < N; a++) for (let b = 0; b < N; b++) {
    const [p, q] = [at[keys[a]], at[keys[b]]], d = D[a * N + b] = Math.hypot(p[0] - q[0], p[1] - q[1]);
    const s = a === b ? 0 : Math.min(6.5, 1.6 + 1.1 * d * d);
    S[a * N + b] = vowel(a) && vowel(b) ? Math.min(s, 3.6) : s;
  }
  for (let a = 0; a < N; a++) for (let m = 0; m < N; m++) for (let b = 0; b < N; b++)
    PATH[(a * N + m) * N + b] = a !== b && D[a * N + m] + D[m * N + b] - D[a * N + b] < .45;
  const all = [...words].map(([word, rare]) => ({ word, rare: rare / 2, c: codes(word) }));
  const R = [0, 1, 2, 3].map(() => new Float64Array(32));

  const extras = k => Array.from(k, (x, i) => (i && k[i - 1] === x ? 1.7 : [k[i - 1], k[i + 1]].some(o => o !== undefined && near(x, o)) ? 3.5 : 4.7) + (i ? 0 : FIRST));
  // Cost of having hit keys `k` while meaning `w`, or Infinity once it passes `limit`.
  function slips(k, extra, w, limit) {
    const n = k.length; let [up3, up2, up, row] = R;
    up[0] = 0; for (let i = 0; i < n; i++) up[i + 1] = up[i] + extra[i];
    for (let d = 0; d < w.length; d++) {
      const c = w[d], prev = d ? w[d - 1] : -1; let least = Infinity;
      for (let i = 0; i <= n; i++) {
        let v = up[i] + (d ? 0 : FIRST) + (c === 26 ? .6 : c === prev ? 1.1 : d && i < n && PATH[(prev * N + k[i]) * N + c] ? 1.8 : 1.9);
        if (i) {
          const x = k[i - 1]; let s = S[x * N + c];
          if (!d && s) s += n === 2 ? 1 : FIRST;
          v = Math.min(v, up[i - 1] + s, row[i - 1] + extra[i - 1]);
          if (i > 1 && d && x === prev && k[i - 2] === c && x !== c) v = Math.min(v, up2[i - 2] + SWAP + (d === 1 ? FIRST / 2 : 0));
          // swapped around a letter that was skipped: "thi" typed as "it"
          if (i > 1 && d > 1 && x === w[d - 2] && k[i - 2] === c && x !== c) v = Math.min(v, up3[i - 2] + SWAP + 1.9 + (d === 2 ? FIRST / 2 : 0));
        }
        row[i] = v; least = Math.min(least, v, up[i] + SWAP, d ? up2[i] + SWAP + 1.9 : Infinity);
      }
      if (least > limit) return Infinity;
      [up3, up2, up, row] = [up2, up, row, up3];
    }
    return up[n];
  }

  const fold = w => w.replace(/w/g, 'v').replace(/z/g, 'j').replace(/aa+/g, 'a').replace(/ee+|ii+/g, 'i').replace(/oo+|uu+/g, 'u')
    .replace(/([tdbgkpcj])h/g, '$1').replace(/sh/g, 's').replace(/([^aeiou])\1+/g, '$1');
  const isTelugu = before => before.slice(-6).some(w => w.length > 2 && !words.has(w) && (telugu.get(fold(w)) ?? 99) < 11);
  const twoLetters = (hit, word, cost) => {
    const m = word.replace(/'/g, '');
    if ([...m].sort().join('') === [...hit].sort().join('')) return true;
    if (m.length === 3 && cost < 4.5) return [0, 1, 2].some(i => m.slice(0, i) + m.slice(i + 1) === hit);
    if (m.length !== 2 || cost >= 6.2) return false;
    const moved = [0, 1].filter(i => m[i] !== hit[i]);
    return moved.length === 1 && near(code(m[moved[0]]), code(hit[moved[0]]));
  };
  const BEGIN = Object.entries({ re: 8, un: 8, pre: 8, mis: 8, sub: 8, non: 6, multi: 6, auto: 6, over: 6, under: 6, micro: 6, anti: 6 });
  const say = w => /^i('|$)/.test(w) ? 'I' + w.slice(1) : w;

  // -> { fixed: word or null, best: [[word, slips, rarity], ...] }
  function read(typed, before = []) {
    const w = typed.toLowerCase(), n = w.length, capital = typed !== w;
    if (!/^[a-z][a-z']*$/.test(w) || n > 24 || n < 2 || /[A-Z]/.test(typed.slice(1)) || /(.)\1\1/.test(w) || w.endsWith("'")) return { fixed: null, best: [] };
    const most = Math.max(1.6 + 1.1 * n, 4.5), k = codes(w), extra = extras(k), best = [];
    for (const { word, rare, c } of all) {
      if (Math.abs(c.length - n) > 5) continue;
      const room = Math.min(most, best.length > 2 ? best[2][1] + best[2][2] - rare : most);
      if (room <= 0) break;                     // commonest first: nothing further down can beat these
      const s = slips(k, extra, c, room);
      if (s >= room || n === 2 && !twoLetters(w, word, rare * 2)) continue;
      best.push([say(word), s, rare]);
      best.sort((a, b) => a[1] + a[2] - b[1] - b[2]); best.length = Math.min(best.length, 3);
    }
    const own = words.get(w), inTelugu = isTelugu(before);
    let keep = own !== undefined ? own / 2 - Math.max(0, 6.5 - (capital || own === 18 ? 0 : 1.5 * Math.max(0, own - 13))) : 14.6 - 1.1 * Math.max(0, 5 - n) + .8 * Math.max(0, n - 9) - (capital ? 5.9 + (before.length ? 3 : 0) : 0);
    const te = telugu.get(fold(w));
    // "misattribution" is a real word with a beginning put in front
    if (own === undefined && (BEGIN.some(([b, least]) => w.startsWith(b) && n - b.length >= least && words.get(w.slice(b.length)) < 14) || ['able', 'ables', 'edly', 'ness', 'less'].some(e => w.endsWith(e) && n - e.length > 3 && !/(y|[^gcl]e|[aeiou]le)$/.test(w.slice(0, -e.length)) && words.get(w.slice(0, -e.length)) < 14))) return { fixed: null, best: [] };
    if (own !== undefined && (n === 2 || inTelugu && te !== undefined)) keep = -1;
    if (own === undefined && te !== undefined) keep = te < 6 ? -1 : Math.min(keep, te / 2 + (inTelugu ? 0 : 2));
    if (n === 2) keep = Math.min(keep, 7);
    const top = best[0], win = top && top[1] + top[2] < keep && top[0].toLowerCase() !== w;
    const fixed = win ? (capital ? top[0][0].toUpperCase() + top[0].slice(1) : top[0]) : null;
    return { fixed, best };
  }
  return { read, say, knows: w => words.has(w.toLowerCase()) || telugu.has(fold(w.toLowerCase())) };
})();
if (typeof module !== 'undefined') module.exports = Engine;
