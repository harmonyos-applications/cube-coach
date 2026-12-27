/**
 * PictureCube — 图案魔方（Picture Cube）中心朝向算法（纯逻辑，与 UI/SDK 无关）
 *
 * 中心朝向串：6 位 '0'-'3'，面序 U R F D L B（与 facelets 面序一致）；
 * 数值 = 该面中心图案相对已解位、从该面外侧看顺时针转过的四分之一圈数（mod 4）。
 * 转动 X 使 X 面中心 +1（X2 → +2，X' → +3），其余面中心不变。
 *
 * 可达约束（T001 离线实证：solveCube/solveFast 两侧共 20,019 例颜色复原
 * 恒等序列，六中心朝向和全部为偶数、0 例奇和）：颜色复原态下可达的中心
 * 朝向构成偶和子群（Supercube 状态数 = 标准态 × 4^6/2）。
 * 注意：偶和约束作用于「残差」（输入朝向叠加颜色解 delta 后的朝向），
 * 而非原始输入——原始输入的奇偶取决于该状态的角块排列奇偶，录入页无法
 * 静态判定，故录入页仅做格式校验，SolvePage 对残差做权威校验。
 *
 * 归正：buildCenterFix(residual) 生成恒等转动段使六中心归零——
 * 奇值面最小代价配对（优先对面对：OPP_NE=14 / OPP_EQ=17，相邻=19），
 * 2 值面优先相邻配对（P180_ADJ=10 / P180_OPP=11），落单走 S180=13，
 * 末尾相邻同面化简。T001 穷举 4096：2048 偶和全部成功且逐块恒等，
 * 2048 奇和全部拦截；步数 mean≈36.6 / p50=38 / p90=47 / p95=48 / max=51。
 */

export interface OrientCheckResult {
  ok: boolean;
  error: string;
}

export interface CenterFixResult {
  ok: boolean;
  error: string;
  moves: string[];
}

/** 面序（与 CubeModel.FACE_LETTERS 一致；朝向串按此序索引） */
export const FACE_ORDER: string[] = ['U', 'R', 'F', 'D', 'L', 'B'];

const OPPOSITE: Record<string, string> = {
  'U': 'D', 'D': 'U', 'R': 'L', 'L': 'R', 'F': 'B', 'B': 'F'
};

// —— 冻结公式表（T001 三轮采样最短，逐条 isSolved + delta 签名验证）——
// 声明 delta（面序 U R F D L B）：
//   S180 002000(F:2) | ADJ_EQ 003300(F:3,D:3) | ADJ_NE 000013(L:1,B:3)
//   OPP_EQ 003003(F:3,B:3) | OPP_NE 010030(R:1,L:3)
//   P180_ADJ 022000(R:2,F:2) | P180_OPP 200200(U:2,D:2)
const F_S180: string[] = "F' D U F2 U' D' F U D F2 U' D' F2".split(' ');
const F_ADJ_EQ: string[] = 'F D2 F2 D B2 U2 F U U B2 D F2 D2 F U2 B2 D B2 U2'.split(' ');
const F_ADJ_NE: string[] = "U L' R B' L' R D U' F B' L F B F2 U D' R2 L2 U'".split(' ');
const F_OPP_EQ: string[] = "F' U' D L2 U D R2 U2 B U D B2 U2 R2 L2 U' D".split(' ');
const F_OPP_NE: string[] = "L' D' U B2 F2 U D' R U D' F2 B2 U D'".split(' ');
const F_P180_ADJ: string[] = "F2 U D' L2 B2 R2 U' D B2 L2".split(' ');
const F_P180_OPP: string[] = 'D2 L2 B2 F2 R R U2 R2 F2 B2 L2'.split(' ');

// —— 24 真旋转面映射（map[i] = FACE_ORDER[i] 经旋转后的面；后缀保持）——
const PROPER_ROTS: string[][] = [
  ['U', 'R', 'F', 'D', 'L', 'B'],
  ['D', 'L', 'F', 'U', 'R', 'B'],
  ['U', 'L', 'B', 'D', 'R', 'F'],
  ['D', 'R', 'B', 'U', 'L', 'F'],
  ['F', 'L', 'U', 'B', 'R', 'D'],
  ['F', 'R', 'D', 'B', 'L', 'U'],
  ['B', 'R', 'U', 'F', 'L', 'D'],
  ['B', 'L', 'D', 'F', 'R', 'U'],
  ['L', 'U', 'F', 'R', 'D', 'B'],
  ['R', 'D', 'F', 'L', 'U', 'B'],
  ['R', 'U', 'B', 'L', 'D', 'F'],
  ['L', 'D', 'B', 'R', 'U', 'F'],
  ['R', 'F', 'U', 'L', 'B', 'D'],
  ['L', 'F', 'D', 'R', 'B', 'U'],
  ['L', 'B', 'U', 'R', 'F', 'D'],
  ['R', 'B', 'D', 'L', 'F', 'U'],
  ['F', 'U', 'R', 'B', 'D', 'L'],
  ['F', 'D', 'L', 'B', 'U', 'R'],
  ['B', 'U', 'L', 'F', 'D', 'R'],
  ['B', 'D', 'R', 'F', 'U', 'L'],
  ['U', 'F', 'L', 'D', 'B', 'R'],
  ['D', 'F', 'R', 'U', 'B', 'L'],
  ['U', 'B', 'R', 'D', 'F', 'L'],
  ['D', 'B', 'L', 'U', 'F', 'R']
];

function isOrientFormat(orient: string): boolean {
  return /^[0-3]{6}$/.test(orient);
}

function orientDigits(orient: string): number[] {
  const d: number[] = [];
  for (let i = 0; i < 6; i++) {
    d.push(orient.charCodeAt(i) - 48);
  }
  return d;
}

/** 单个转动对转动面中心的 delta：X→1 X2→2 X'→3（mod 4 顺时针四分之一转数）；非法→0 */
export function moveCenterDelta(move: string): number {
  if (move.length < 1 || move.length > 2) {
    return 0;
  }
  const suf = move.substring(1);
  if (suf === '2') {
    return 2;
  }
  if (suf === "'") {
    return 3;
  }
  if (suf === '') {
    return 1;
  }
  return 0;
}

/** 序列累计到朝向串（mod 4）；未知转动跳过；格式非法原样返回 */
export function applyMovesToOrient(orient: string, moves: string[]): string {
  if (!isOrientFormat(orient)) {
    return orient;
  }
  const d: number[] = orientDigits(orient);
  for (const m of moves) {
    const fi = FACE_ORDER.indexOf(m.charAt(0));
    if (fi >= 0) {
      d[fi] = (d[fi] + moveCenterDelta(m)) % 4;
    }
  }
  let out = '';
  for (let i = 0; i < 6; i++) {
    out += d[i];
  }
  return out;
}

/** 格式校验（录入页用）：6 位 '0'-'3' */
export function validateCenterOrientFormat(orient: string): OrientCheckResult {
  if (!isOrientFormat(orient)) {
    return { ok: false, error: '中心朝向格式错误' };
  }
  return { ok: true, error: '' };
}

/** 权威校验（SolvePage 对残差用）：格式 + 偶和可达约束 */
export function validateCenterOrient(orient: string): OrientCheckResult {
  if (!isOrientFormat(orient)) {
    return { ok: false, error: '中心朝向格式错误' };
  }
  let sum = 0;
  for (let i = 0; i < 6; i++) {
    sum += orient.charCodeAt(i) - 48;
  }
  if (sum % 2 !== 0) {
    return { ok: false, error: '中心朝向组合不成立，请检查各面中心的图案方向' };
  }
  return { ok: true, error: '' };
}

function facesAdjacent(a: string, b: string): boolean {
  if (a === b) {
    return false;
  }
  return OPPOSITE[a] !== b;
}

function relabelMovesByMap(moves: string[], map: string[]): string[] {
  const out: string[] = [];
  for (const m of moves) {
    const idx = FACE_ORDER.indexOf(m.charAt(0));
    if (idx < 0) {
      out.push(m);
    } else {
      out.push(map[idx] + m.substring(1));
    }
  }
  return out;
}

function invertMoveStr(m: string): string {
  const suf = m.substring(1);
  if (suf === '2') {
    return m;
  }
  if (suf === "'") {
    return m.charAt(0);
  }
  return m.charAt(0) + "'";
}

function invertMoves(moves: string[]): string[] {
  const out: string[] = [];
  for (let i = moves.length - 1; i >= 0; i--) {
    out.push(invertMoveStr(moves[i]));
  }
  return out;
}

/** 找将有序面对 (f1,f2) 映到 (t1,t2) 的真旋转映射（相邻/相对面对均单传递） */
function symMapping(f1: string, t1: string, f2: string, t2: string): string[] {
  const i1 = FACE_ORDER.indexOf(f1);
  const i2 = FACE_ORDER.indexOf(f2);
  for (const map of PROPER_ROTS) {
    if (map[i1] === t1 && map[i2] === t2) {
      return map;
    }
  }
  throw new Error(`PictureCube: no proper rotation ${f1}->${t1}, ${f2}->${t2}`);
}

function formulaS180(a: string): string[] {
  const fi = FACE_ORDER.indexOf('F');
  for (const map of PROPER_ROTS) {
    if (map[fi] === a) {
      return relabelMovesByMap(F_S180, map);
    }
  }
  throw new Error(`PictureCube: no rotation for face ${a}`);
}

/** 奇值对（va,vb ∈ {1,3}）：EQ 取反得 (1,1)；NE 取反得 (3,1) */
function formulaOddPair(a: string, b: string, va: number, vb: number): string[] {
  const adj = facesAdjacent(a, b);
  let out: string[];
  if (va === vb) {
    const base = adj ? F_ADJ_EQ : F_OPP_EQ;
    const f2 = adj ? 'D' : 'B';
    out = relabelMovesByMap(base, symMapping('F', a, f2, b));  // → (a:3, b:3)
    if (va === 1) {
      out = invertMoves(out);                                   // → (a:1, b:1)
    }
  } else {
    const base = adj ? F_ADJ_NE : F_OPP_NE;
    const f1 = adj ? 'L' : 'R';
    const f2 = adj ? 'B' : 'L';
    out = relabelMovesByMap(base, symMapping(f1, a, f2, b));   // → (a:1, b:3)
    if (va === 3) {
      out = invertMoves(out);                                   // → (a:3, b:1)
    }
  }
  return out;
}

/** 2 值对（2≡-2 无需取反；基 P180_ADJ (R:2,F:2) / P180_OPP (U:2,D:2)） */
function formulaTwoPair(a: string, b: string): string[] {
  if (facesAdjacent(a, b)) {
    return relabelMovesByMap(F_P180_ADJ, symMapping('R', a, 'F', b));
  }
  return relabelMovesByMap(F_P180_OPP, symMapping('U', a, 'D', b));
}

function oddPairCost(i: number, j: number, t: number[]): number {
  if (!facesAdjacent(FACE_ORDER[i], FACE_ORDER[j])) {
    return t[i] === t[j] ? 17 : 14;
  }
  return 19;
}

function twoPairCost(i: number, j: number): number {
  return facesAdjacent(FACE_ORDER[i], FACE_ORDER[j]) ? 10 : 11;
}

function pairCost(i: number, j: number, t: number[], oddMode: boolean): number {
  if (oddMode) {
    return oddPairCost(i, j, t);
  }
  return twoPairCost(i, j);
}

function matchingCost(pairs: number[][], t: number[], oddMode: boolean): number {
  let c = 0;
  for (const p of pairs) {
    c += pairCost(p[0], p[1], t, oddMode);
  }
  return c;
}

/** 最小代价完美匹配（暴力递归，≤6 项；items 为面索引） */
function bestMatching(items: number[], t: number[], oddMode: boolean): number[][] {
  if (items.length === 2) {
    return [[items[0], items[1]]];
  }
  let best: number[][] = [];
  let bestCost = -1;
  const first = items[0];
  for (let j = 1; j < items.length; j++) {
    const rest: number[] = [];
    for (let k = 1; k < items.length; k++) {
      if (k !== j) {
        rest.push(items[k]);
      }
    }
    const pairs: number[][] = [[first, items[j]]].concat(bestMatching(rest, t, oddMode));
    const cost = matchingCost(pairs, t, oddMode);
    if (bestCost < 0 || cost < bestCost) {
      bestCost = cost;
      best = pairs;
    }
  }
  return best;
}

function quarters(m: string): number {
  const suf = m.substring(1);
  if (suf === '2') {
    return 2;
  }
  if (suf === "'") {
    return 3;
  }
  return 1;
}

function mergeSameFace(a: string, b: string): string {
  const q = (quarters(a) + quarters(b)) % 4;
  const f = a.charAt(0);
  if (q === 0) {
    return '';
  }
  if (q === 1) {
    return f;
  }
  if (q === 2) {
    return f + '2';
  }
  return f + "'";
}

/** 相邻同面转动合并（X X→X2、X X'→消去、X2 X→X'）；置换与中心 delta 不变 */
export function simplifyMoves(moves: string[]): string[] {
  const out: string[] = [];
  for (const m of moves) {
    let cur = m;
    while (cur !== '' && out.length > 0 && out[out.length - 1].charAt(0) === cur.charAt(0)) {
      const prev = out.pop();
      if (prev === undefined) {
        break;
      }
      cur = mergeSameFace(prev, cur);
    }
    if (cur !== '') {
      out.push(cur);
    }
  }
  return out;
}

/** 核心：残差朝向 → 抵消序列。奇和残差拒绝（安全网，正常流程已被校验拦截） */
export function buildCenterFix(residual: string): CenterFixResult {
  if (!isOrientFormat(residual)) {
    return { ok: false, error: '中心朝向格式错误', moves: [] };
  }
  const t: number[] = [0, 0, 0, 0, 0, 0];
  let sum = 0;
  for (let i = 0; i < 6; i++) {
    t[i] = (4 - (residual.charCodeAt(i) - 48)) % 4;
    sum += t[i];
  }
  if (sum % 2 !== 0) {
    return { ok: false, error: '中心朝向组合不成立，请检查各面中心的图案方向', moves: [] };
  }
  if (sum === 0) {
    return { ok: true, error: '', moves: [] };
  }
  const oddIdx: number[] = [];
  const twoIdx: number[] = [];
  for (let i = 0; i < 6; i++) {
    if (t[i] === 1 || t[i] === 3) {
      oddIdx.push(i);
    } else if (t[i] === 2) {
      twoIdx.push(i);
    }
  }
  const moves: string[] = [];
  for (const p of bestMatching(oddIdx, t, true)) {
    const fi = p[0];
    const fj = p[1];
    for (const m of formulaOddPair(FACE_ORDER[fi], FACE_ORDER[fj], t[fi], t[fj])) {
      moves.push(m);
    }
  }
  if (twoIdx.length === 1) {
    for (const m of formulaS180(FACE_ORDER[twoIdx[0]])) {
      moves.push(m);
    }
  } else if (twoIdx.length % 2 === 0) {
    for (const p of bestMatching(twoIdx, t, false)) {
      for (const m of formulaTwoPair(FACE_ORDER[p[0]], FACE_ORDER[p[1]])) {
        moves.push(m);
      }
    }
  } else {
    let bestSingle = -1;
    let bestPairs: number[][] = [];
    let bestCost = -1;
    for (let s = 0; s < twoIdx.length; s++) {
      const rest: number[] = [];
      for (let k = 0; k < twoIdx.length; k++) {
        if (k !== s) {
          rest.push(twoIdx[k]);
        }
      }
      const pairs = bestMatching(rest, t, false);
      const cost = 13 + matchingCost(pairs, t, false);
      if (bestCost < 0 || cost < bestCost) {
        bestCost = cost;
        bestSingle = twoIdx[s];
        bestPairs = pairs;
      }
    }
    for (const p of bestPairs) {
      for (const m of formulaTwoPair(FACE_ORDER[p[0]], FACE_ORDER[p[1]])) {
        moves.push(m);
      }
    }
    for (const m of formulaS180(FACE_ORDER[bestSingle])) {
      moves.push(m);
    }
  }
  return { ok: true, error: '', moves: simplifyMoves(moves) };
}
