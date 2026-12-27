/**
 * FastSolver — Kociemba 两阶段算法（极速模式，目标 ≤22 步）
 * 纯逻辑，无 UI/SDK 依赖；坐标/剪枝表首次使用时生成（内存约 6MB）。
 *
 * 约定：facelets 54 位 U(0-8) R(9-17) F(18-26) D(27-35) L(36-44) B(45-53)，
 * 白顶绿前，字母 U/R/F/D/L/B 与标准 Kociemba 配色一致。
 */

export interface FastSolutionResult {
  ok: boolean;
  error: string;
  moves: string[];
}

// ---------- 命名常量 ----------
const URF = 0, UFL = 1, ULB = 2, UBR = 3, DFR = 4, DLF = 5, DBL = 6, DRB = 7;
const UR = 0, UF = 1, UL = 2, UB = 3, DR = 4, DF = 5, DL = 6, DB = 7, FR = 8, FL = 9, BL = 10, BR = 11;

/** 角块贴纸位置（0-based，对应 54 位 facelets） */
const CORNER_FACELET: number[][] = [
  [8, 9, 20],    // URF: U9 R1 F3
  [6, 18, 38],   // UFL: U7 F1 L3
  [0, 36, 47],   // ULB: U1 L1 B3
  [2, 45, 11],   // UBR: U3 B1 R3
  [29, 26, 15],  // DFR: D3 F9 R7
  [27, 44, 24],  // DLF: D1 L9 F7
  [33, 53, 42],  // DBL: D7 B9 L7
  [35, 17, 51]   // DRB: D9 R9 B7
];

/** 角块在还原态下的三个贴纸颜色（按上面贴纸位置顺序） */
const CORNER_COLOR: string[][] = [
  ['U', 'R', 'F'], ['U', 'F', 'L'], ['U', 'L', 'B'], ['U', 'B', 'R'],
  ['D', 'F', 'R'], ['D', 'L', 'F'], ['D', 'B', 'L'], ['D', 'R', 'B']
];

/** 棱块贴纸位置 */
const EDGE_FACELET: number[][] = [
  [5, 10],   // UR: U6 R2
  [7, 19],   // UF: U8 F2
  [3, 37],   // UL: U4 L2
  [1, 46],   // UB: U2 B2
  [32, 16],  // DR: D6 R8
  [28, 25],  // DF: D2 F8
  [30, 43],  // DL: D4 L8
  [34, 52],  // DB: D8 B8
  [23, 12],  // FR: F6 R4
  [21, 41],  // FL: F4 L6
  [50, 39],  // BL: B6 L4
  [48, 14]   // BR: B4 R6
];

/** 棱块还原态颜色 */
const EDGE_COLOR: string[][] = [
  ['U', 'R'], ['U', 'F'], ['U', 'L'], ['U', 'B'],
  ['D', 'R'], ['D', 'F'], ['D', 'L'], ['D', 'B'],
  ['F', 'R'], ['F', 'L'], ['B', 'L'], ['B', 'R']
];

export interface CubieCube {
  cp: number[]; // 位置 → 角块
  co: number[]; // 角块朝向
  ep: number[]; // 位置 → 棱块
  eo: number[]; // 棱块朝向
}

// ---------- 六个基本转动（Kociemba 标准表：位置 i 的来源） ----------
const CP_BASE: number[][] = [
  [UBR, URF, UFL, ULB, DFR, DLF, DBL, DRB], // U
  [DFR, UFL, ULB, URF, DRB, DLF, DBL, UBR], // R
  [UFL, DLF, ULB, UBR, URF, DFR, DBL, DRB], // F
  [URF, UFL, ULB, UBR, DLF, DBL, DRB, DFR], // D
  [URF, ULB, DBL, UBR, DFR, UFL, DLF, DRB], // L
  [URF, UFL, UBR, DRB, DFR, DLF, ULB, DBL]  // B
];

const CO_BASE: number[][] = [
  [0, 0, 0, 0, 0, 0, 0, 0], // U
  [2, 0, 0, 1, 1, 0, 0, 2], // R
  [1, 2, 0, 0, 2, 1, 0, 0], // F
  [0, 0, 0, 0, 0, 0, 0, 0], // D
  [0, 1, 2, 0, 0, 2, 1, 0], // L
  [0, 0, 1, 2, 0, 0, 2, 1]  // B
];

const EP_BASE: number[][] = [
  [UB, UR, UF, UL, DR, DF, DL, DB, FR, FL, BL, BR], // U
  [FR, UF, UL, UB, BR, DF, DL, DB, DR, FL, BL, UR], // R
  [UR, FL, UL, UB, DR, FR, DL, DB, UF, DF, BL, BR], // F
  [UR, UF, UL, UB, DF, DL, DB, DR, FR, FL, BL, BR], // D
  [UR, UF, BL, UB, DR, DF, FL, DB, FR, UL, DL, BR], // L
  [UR, UF, UL, BR, DR, DF, DL, BL, FR, FL, UB, DB]  // B
];

const EO_BASE: number[][] = [
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], // U
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], // R
  [0, 1, 0, 0, 0, 1, 0, 0, 1, 1, 0, 0], // F
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], // D
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], // L
  [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 1]  // B
];

const FACES = ['U', 'R', 'F', 'D', 'L', 'B'];
const POWERS = ['', '2', "'"];

/** 18 个转动的立方体表：索引 f*3+p（U,U2,U',R,...） */
let MOVE_CUBE: CubieCube[] = [];

function newCubie(): CubieCube {
  return {
    cp: [URF, UFL, ULB, UBR, DFR, DLF, DBL, DRB],
    co: [0, 0, 0, 0, 0, 0, 0, 0],
    ep: [UR, UF, UL, UB, DR, DF, DL, DB, FR, FL, BL, BR],
    eo: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  };
}

/** c 应用基本转动 m（new[i] = c[m[i]]，朝向叠加） */
function applyBase(c: CubieCube, m: CubieCube): CubieCube {
  const out = newCubie();
  for (let i = 0; i < 8; i++) {
    out.cp[i] = c.cp[m.cp[i]];
    out.co[i] = (c.co[m.cp[i]] + m.co[i]) % 3;
  }
  for (let i = 0; i < 12; i++) {
    out.ep[i] = c.ep[m.ep[i]];
    out.eo[i] = (c.eo[m.ep[i]] + m.eo[i]) % 2;
  }
  return out;
}

function buildMoveCubes(): void {
  MOVE_CUBE = [];
  for (let f = 0; f < 6; f++) {
    const m1: CubieCube = {
      cp: CP_BASE[f].slice(), co: CO_BASE[f].slice(),
      ep: EP_BASE[f].slice(), eo: EO_BASE[f].slice()
    };
    const m2 = applyBase(m1, m1);
    const m3 = applyBase(m2, m1);
    MOVE_CUBE.push(m1, m2, m3);
  }
}

/** 转动索引 → 记谱字符串 */
export function moveName(idx: number): string {
  return FACES[(idx / 3) | 0] + POWERS[idx % 3];
}

/** 对立方体状态应用转动索引 */
export function applyMoveIdx(c: CubieCube, idx: number): CubieCube {
  if (MOVE_CUBE.length === 0) {
    buildMoveCubes();
  }
  return applyBase(c, MOVE_CUBE[idx]);
}

// ---------- facelets ↔ cubie ----------
export function cubieFromFacelets(f: string): CubieCube {
  if (f.length !== 54) {
    throw new Error('状态数据不完整，应为 54 个色块');
  }
  const c = newCubie();
  for (let i = 0; i < 8; i++) {
    let ori = -1;
    for (let o = 0; o < 3; o++) {
      const v = f[CORNER_FACELET[i][o]];
      if (v === 'U' || v === 'D') {
        ori = o;
        break;
      }
    }
    if (ori < 0) {
      throw new Error('角块缺少顶/底色，状态非法');
    }
    const col1 = f[CORNER_FACELET[i][(ori + 1) % 3]];
    const col2 = f[CORNER_FACELET[i][(ori + 2) % 3]];
    let found = -1;
    for (let j = 0; j < 8; j++) {
      if (col1 === CORNER_COLOR[j][1] && col2 === CORNER_COLOR[j][2]) {
        found = j;
        break;
      }
    }
    if (found < 0) {
      throw new Error('角块颜色组合非法');
    }
    c.cp[i] = found;
    c.co[i] = ori % 3;
  }
  for (let i = 0; i < 12; i++) {
    let found = -1;
    for (let j = 0; j < 12; j++) {
      if (f[EDGE_FACELET[i][0]] === EDGE_COLOR[j][0] && f[EDGE_FACELET[i][1]] === EDGE_COLOR[j][1]) {
        found = j;
        c.eo[i] = 0;
        break;
      }
      if (f[EDGE_FACELET[i][0]] === EDGE_COLOR[j][1] && f[EDGE_FACELET[i][1]] === EDGE_COLOR[j][0]) {
        found = j;
        c.eo[i] = 1;
        break;
      }
    }
    if (found < 0) {
      throw new Error('棱块颜色组合非法');
    }
    c.ep[i] = found;
  }
  return c;
}

export function faceletsFromCubie(c: CubieCube): string {
  const arr: string[] = new Array(54).fill('?');
  arr[4] = 'U';
  arr[13] = 'R';
  arr[22] = 'F';
  arr[31] = 'D';
  arr[40] = 'L';
  arr[49] = 'B';
  for (let i = 0; i < 8; i++) {
    for (let o = 0; o < 3; o++) {
      arr[CORNER_FACELET[i][(c.co[i] + o) % 3]] = CORNER_COLOR[c.cp[i]][o];
    }
  }
  for (let i = 0; i < 12; i++) {
    arr[EDGE_FACELET[i][0]] = EDGE_COLOR[c.ep[i]][c.eo[i]];
    arr[EDGE_FACELET[i][1]] = EDGE_COLOR[c.ep[i]][1 - c.eo[i]];
  }
  return arr.join('');
}

export function isCubieSolved(c: CubieCube): boolean {
  for (let i = 0; i < 8; i++) {
    if (c.cp[i] !== i || c.co[i] !== 0) {
      return false;
    }
  }
  for (let i = 0; i < 12; i++) {
    if (c.ep[i] !== i || c.eo[i] !== 0) {
      return false;
    }
  }
  return true;
}

// ============ 坐标系与查表（第二部分） ============

const TWIST_N = 2187;
const FLIP_N = 2048;
const SLICE_N = 495;
const PERM8_N = 40320;
const SP_N = 24;
/** 还原态的中层棱位置组合编码 {8,9,10,11} = C(8,1)+C(9,2)+C(10,3)+C(11,4) */
const SLICE_SOLVED = 494;
/** 阶段二允许的转动索引：U,U2,U' D,D2,D' R2,L2,F2,B2 */
const PHASE2_MOVES: number[] = [0, 1, 2, 9, 10, 11, 4, 13, 7, 16];

const BINOM: number[][] = [];
(function initBinom(): void {
  for (let n = 0; n <= 13; n++) {
    BINOM.push([]);
    for (let k = 0; k <= 5; k++) {
      if (k === 0 || k === n) {
        BINOM[n][k] = 1;
      } else if (k > n) {
        BINOM[n][k] = 0;
      } else {
        BINOM[n][k] = BINOM[n - 1][k - 1] + BINOM[n - 1][k];
      }
    }
  }
})();

const FACT: number[] = [1, 1, 2, 6, 24, 120, 720, 5040, 40320];

/** 排列 Lehmer 编码（任意长度） */
function permEncode(p: number[]): number {
  let idx = 0;
  const n = p.length;
  for (let i = 0; i < n; i++) {
    let smaller = 0;
    for (let j = i + 1; j < n; j++) {
      if (p[j] < p[i]) {
        smaller++;
      }
    }
    idx = idx * (n - i) + smaller;
  }
  return idx;
}

function permDecode(idx: number, n: number): number[] {
  const avail: number[] = [];
  for (let i = 0; i < n; i++) {
    avail.push(i);
  }
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    const f = FACT[n - 1 - i];
    const k = (idx / f) | 0;
    idx = idx % f;
    out.push(avail[k]);
    avail.splice(k, 1);
  }
  return out;
}

function permSign(p: number[]): number {
  let sign = 1;
  for (let i = 0; i < p.length; i++) {
    for (let j = i + 1; j < p.length; j++) {
      if (p[i] > p[j]) {
        sign = -sign;
      }
    }
  }
  return sign;
}

// ---------- 状态 → 坐标 ----------
function getTwist(c: CubieCube): number {
  let t = 0;
  for (let i = 0; i < 7; i++) {
    t = t * 3 + c.co[i];
  }
  return t;
}

function getFlip(c: CubieCube): number {
  let t = 0;
  for (let i = 0; i < 11; i++) {
    t = t * 2 + c.eo[i];
  }
  return t;
}

/** 中层棱（FR/FL/BL/BR，id≥8）所在位置的组合编码 */
function getSlice(c: CubieCube): number {
  const pos: number[] = [];
  for (let i = 0; i < 12; i++) {
    if (c.ep[i] >= 8) {
      pos.push(i);
    }
  }
  return BINOM[pos[0]][1] + BINOM[pos[1]][2] + BINOM[pos[2]][3] + BINOM[pos[3]][4];
}

function sliceDecode(idx: number): number[] {
  const out: number[] = [];
  let rem = idx;
  for (let k = 4; k >= 1; k--) {
    let x = k - 1;
    while (BINOM[x + 1][k] <= rem) {
      x++;
    }
    rem -= BINOM[x][k];
    out.push(x);
  }
  return out;
}

function twistToCo(t: number): number[] {
  const co: number[] = [0, 0, 0, 0, 0, 0, 0, 0];
  let v = t;
  let sum = 0;
  for (let i = 6; i >= 0; i--) {
    co[i] = v % 3;
    sum += co[i];
    v = (v / 3) | 0;
  }
  co[7] = (3 - (sum % 3)) % 3;
  return co;
}

function flipToEo(t: number): number[] {
  const eo: number[] = new Array(12).fill(0);
  let v = t;
  let sum = 0;
  for (let i = 10; i >= 0; i--) {
    eo[i] = v % 2;
    sum += eo[i];
    v = (v / 2) | 0;
  }
  eo[11] = sum % 2;
  return eo;
}

// ---------- 转移表 ----------
let twistMove = new Int32Array(0);
let flipMove = new Int32Array(0);
let sliceMove = new Int32Array(0);
let cpMove2 = new Int32Array(0);
let udpMove2 = new Int32Array(0);
let spMove2 = new Int32Array(0);
let prunTS = new Int8Array(0);
let prunFS = new Int8Array(0);
let prunCS = new Int8Array(0);
let prunUS = new Int8Array(0);
let tablesReady = false;

function buildCoordTables(): void {
  if (MOVE_CUBE.length === 0) {
    buildMoveCubes();
  }
  twistMove = new Int32Array(TWIST_N * 18);
  for (let t = 0; t < TWIST_N; t++) {
    const co = twistToCo(t);
    for (let m = 0; m < 18; m++) {
      const mv = MOVE_CUBE[m];
      const nco: number[] = [];
      for (let i = 0; i < 8; i++) {
        nco.push((co[mv.cp[i]] + mv.co[i]) % 3);
      }
      let nt = 0;
      for (let i = 0; i < 7; i++) {
        nt = nt * 3 + nco[i];
      }
      twistMove[t * 18 + m] = nt;
    }
  }
  flipMove = new Int32Array(FLIP_N * 18);
  for (let t = 0; t < FLIP_N; t++) {
    const eo = flipToEo(t);
    for (let m = 0; m < 18; m++) {
      const mv = MOVE_CUBE[m];
      const neo: number[] = [];
      for (let i = 0; i < 12; i++) {
        neo.push((eo[mv.ep[i]] + mv.eo[i]) % 2);
      }
      let nt = 0;
      for (let i = 0; i < 11; i++) {
        nt = nt * 2 + neo[i];
      }
      flipMove[t * 18 + m] = nt;
    }
  }
  sliceMove = new Int32Array(SLICE_N * 18);
  const invEp: number[][] = [];
  for (let m = 0; m < 18; m++) {
    const inv: number[] = new Array(12).fill(0);
    for (let i = 0; i < 12; i++) {
      inv[MOVE_CUBE[m].ep[i]] = i;
    }
    invEp.push(inv);
  }
  for (let s = 0; s < SLICE_N; s++) {
    const pos = sliceDecode(s);
    for (let m = 0; m < 18; m++) {
      const np: number[] = [];
      for (let k = 0; k < 4; k++) {
        np.push(invEp[m][pos[k]]);
      }
      np.sort((x: number, y: number): number => x - y);
      sliceMove[s * 18 + m] = BINOM[np[0]][1] + BINOM[np[1]][2] + BINOM[np[2]][3] + BINOM[np[3]][4];
    }
  }
  cpMove2 = new Int32Array(PERM8_N * 10);
  udpMove2 = new Int32Array(PERM8_N * 10);
  spMove2 = new Int32Array(SP_N * 10);
  for (let p = 0; p < PERM8_N; p++) {
    const cp = permDecode(p, 8);
    const ep8 = permDecode(p, 8);
    for (let j = 0; j < 10; j++) {
      const mv = MOVE_CUBE[PHASE2_MOVES[j]];
      const ncp: number[] = [];
      for (let i = 0; i < 8; i++) {
        ncp.push(cp[mv.cp[i]]);
      }
      cpMove2[p * 10 + j] = permEncode(ncp);
      const nep: number[] = [];
      for (let i = 0; i < 8; i++) {
        nep.push(ep8[mv.ep[i]]);
      }
      udpMove2[p * 10 + j] = permEncode(nep);
    }
  }
  for (let p = 0; p < SP_N; p++) {
    const ep4 = permDecode(p, 4);
    for (let j = 0; j < 10; j++) {
      const mv = MOVE_CUBE[PHASE2_MOVES[j]];
      const nep: number[] = [];
      for (let i = 0; i < 4; i++) {
        nep.push(ep4[mv.ep[8 + i] - 8]);
      }
      spMove2[p * 10 + j] = permEncode(nep);
    }
  }
}

/** 双坐标 BFS 剪枝表：dist[a*nB+b]，起点 (startA,startB)，步数 moveCount */
function bfsPair(dist: Int8Array, nA: number, moveA: Int32Array, nB: number, moveB: Int32Array,
  moveCount: number, startA: number, startB: number): void {
  const start = startA * nB + startB;
  dist[start] = 0;
  const queue = new Int32Array(dist.length);
  let head = 0;
  let tail = 0;
  queue[tail++] = start;
  while (head < tail) {
    const s = queue[head++];
    const a = (s / nB) | 0;
    const b = s % nB;
    const d = dist[s];
    for (let m = 0; m < moveCount; m++) {
      const a2 = moveA[a * moveCount + m];
      const b2 = moveB[b * moveCount + m];
      const s2 = a2 * nB + b2;
      if (dist[s2] === -1) {
        dist[s2] = d + 1;
        queue[tail++] = s2;
      }
    }
  }
}

function buildPruningTables(): void {
  prunTS = new Int8Array(TWIST_N * SLICE_N).fill(-1);
  prunFS = new Int8Array(FLIP_N * SLICE_N).fill(-1);
  prunCS = new Int8Array(PERM8_N * SP_N).fill(-1);
  prunUS = new Int8Array(PERM8_N * SP_N).fill(-1);
  bfsPair(prunTS, TWIST_N, twistMove, SLICE_N, sliceMove, 18, 0, SLICE_SOLVED);
  bfsPair(prunFS, FLIP_N, flipMove, SLICE_N, sliceMove, 18, 0, SLICE_SOLVED);
  bfsPair(prunCS, PERM8_N, cpMove2, SP_N, spMove2, 10, 0, 0);
  bfsPair(prunUS, PERM8_N, udpMove2, SP_N, spMove2, 10, 0, 0);
}

/** 初始化全部查表（首次调用耗时数秒，内存约 6MB） */
export function initFastSolver(): void {
  if (tablesReady) {
    return;
  }
  buildCoordTables();
  buildPruningTables();
  tablesReady = true;
}

export function isFastSolverReady(): boolean {
  return tablesReady;
}

// ============ 两阶段搜索（第三部分） ============

// ---------- 阶段一：IDA* 枚举指定深度的全部（上限内）解 ----------
let p1Tw = 0;
let p1Fl = 0;
let p1Sl = 0;
let p1Bound = 0;
let p1MaxCount = 0;
let p1Seq: number[] = [];
let p1Results: number[][] = [];

function p1Dfs(depth: number, lastFace: number): void {
  const h1 = prunTS[p1Tw * SLICE_N + p1Sl];
  const h2 = prunFS[p1Fl * SLICE_N + p1Sl];
  const h = h1 > h2 ? h1 : h2;
  if (h > depth) {
    return;
  }
  if (depth === 0) {
    if (p1Tw === 0 && p1Fl === 0 && p1Sl === SLICE_SOLVED) {
      p1Results.push(p1Seq.slice());
    }
    return;
  }
  for (let m = 0; m < 18; m++) {
    const f = (m / 3) | 0;
    if (f === lastFace) {
      continue;
    }
    if (lastFace >= 0 && f % 3 === lastFace % 3 && f < lastFace) {
      continue;
    }
    const oTw = p1Tw;
    const oFl = p1Fl;
    const oSl = p1Sl;
    p1Tw = twistMove[p1Tw * 18 + m];
    p1Fl = flipMove[p1Fl * 18 + m];
    p1Sl = sliceMove[p1Sl * 18 + m];
    p1Seq.push(m);
    p1Dfs(depth - 1, f);
    p1Seq.pop();
    p1Tw = oTw;
    p1Fl = oFl;
    p1Sl = oSl;
    if (p1Results.length >= p1MaxCount) {
      return;
    }
  }
}

/** 返回恰好 depth 步进入 G1 的解（至多 maxCount 个，按发现顺序） */
function phase1AtDepth(cube: CubieCube, depth: number, maxCount: number): number[][] {
  p1Tw = getTwist(cube);
  p1Fl = getFlip(cube);
  p1Sl = getSlice(cube);
  p1Bound = depth;
  p1MaxCount = maxCount;
  p1Seq = [];
  p1Results = [];
  p1Dfs(depth, -1);
  return p1Results;
}

// ---------- 阶段二：IDA* 最优解 ----------
let p2Cp = 0;
let p2Udp = 0;
let p2Sp = 0;
let p2Seq: number[] = [];

function p2Dfs(depth: number, lastFace: number): boolean {
  const h1 = prunCS[p2Cp * SP_N + p2Sp];
  const h2 = prunUS[p2Udp * SP_N + p2Sp];
  const h = h1 > h2 ? h1 : h2;
  if (h > depth) {
    return false;
  }
  if (depth === 0) {
    return p2Cp === 0 && p2Udp === 0 && p2Sp === 0;
  }
  for (let j = 0; j < 10; j++) {
    const m = PHASE2_MOVES[j];
    const f = (m / 3) | 0;
    if (f === lastFace) {
      continue;
    }
    if (lastFace >= 0 && f % 3 === lastFace % 3 && f < lastFace) {
      continue;
    }
    const oCp = p2Cp;
    const oUdp = p2Udp;
    const oSp = p2Sp;
    p2Cp = cpMove2[p2Cp * 10 + j];
    p2Udp = udpMove2[p2Udp * 10 + j];
    p2Sp = spMove2[p2Sp * 10 + j];
    p2Seq.push(m);
    const found = p2Dfs(depth - 1, f);
    if (found) {
      return true;
    }
    p2Seq.pop();
    p2Cp = oCp;
    p2Udp = oUdp;
    p2Sp = oSp;
  }
  return false;
}

/** 阶段二限界解（≤ maxDepth 步的首个解），失败返回 null */
function solvePhase2(cube: CubieCube, maxDepth: number): number[] | null {
  p2Cp = permEncode(cube.cp);
  const ep8: number[] = [];
  for (let i = 0; i < 8; i++) {
    ep8.push(cube.ep[i]);
  }
  p2Udp = permEncode(ep8);
  const ep4: number[] = [];
  for (let i = 8; i < 12; i++) {
    ep4.push(cube.ep[i] - 8);
  }
  p2Sp = permEncode(ep4);
  for (let b = 0; b <= maxDepth; b++) {
    p2Seq = [];
    if (p2Dfs(b, -1)) {
      return p2Seq.slice();
    }
  }
  return null;
}

// ---------- 对外入口 ----------
const solveCache = new Map<string, string[]>();
const CACHE_MAX = 128;

const PHASE1_DEPTH_MAX = 12;
/** 极速模式步数目标（PRD：Kociemba ≤ 22 步） */
const FAST_TARGET = 22;

/**
 * 极速模式求解（Kociemba 两阶段，目标 ≤22 步）。
 * 非法/不可还原状态返回 ok=false；同状态直接命中缓存。
 */
export function solveFast(facelets: string): FastSolutionResult {
  const cached = solveCache.get(facelets);
  if (cached !== undefined) {
    return { ok: true, error: '', moves: cached.slice() };
  }
  initFastSolver();
  let cube: CubieCube;
  try {
    cube = cubieFromFacelets(facelets);
  } catch (e) {
    return { ok: false, error: (e as Error).message, moves: [] };
  }
  let coSum = 0;
  for (let i = 0; i < 8; i++) {
    coSum += cube.co[i];
  }
  if (coSum % 3 !== 0) {
    return { ok: false, error: '角块朝向不合法，此状态不可还原', moves: [] };
  }
  let eoSum = 0;
  for (let i = 0; i < 12; i++) {
    eoSum += cube.eo[i];
  }
  if (eoSum % 2 !== 0) {
    return { ok: false, error: '棱块朝向不合法，此状态不可还原', moves: [] };
  }
  if (permSign(cube.cp) !== permSign(cube.ep)) {
    return { ok: false, error: '排列奇偶性不一致，此状态不可还原', moves: [] };
  }
  if (isCubieSolved(cube)) {
    solveCache.set(facelets, []);
    return { ok: true, error: '', moves: [] };
  }
  let best: number[] | null = null;
  let fallback: number[] | null = null;
  for (let d1 = 0; d1 <= PHASE1_DEPTH_MAX; d1++) {
    const bound2 = FAST_TARGET - d1;
    if (bound2 < 0) {
      break;
    }
    const sols = phase1AtDepth(cube, d1, d1 < 10 ? 128 : 2048);
    if (sols.length > 0 && fallback === null) {
      // 最小 d1 首候选的最优阶段二解，作为兜底（可能 > 22 步）
      let c0 = cube;
      const s0 = sols[0];
      for (let k = 0; k < s0.length; k++) {
        c0 = applyMoveIdx(c0, s0[k]);
      }
      const s0b = solvePhase2(c0, 18);
      if (s0b !== null) {
        fallback = s0.concat(s0b);
      }
    }
    for (let si = 0; si < sols.length; si++) {
      let c2 = cube;
      const s1 = sols[si];
      for (let k = 0; k < s1.length; k++) {
        c2 = applyMoveIdx(c2, s1[k]);
      }
      const s2 = solvePhase2(c2, bound2);
      if (s2 === null) {
        continue;
      }
      const total = s1.concat(s2);
      if (best === null || total.length < best.length) {
        best = total;
      }
      if (best.length <= FAST_TARGET) {
        break;
      }
    }
    if (best !== null && best.length <= FAST_TARGET) {
      break;
    }
    if (best !== null && d1 + 1 > FAST_TARGET) {
      break;
    }
  }
  if (best === null) {
    best = fallback;
  }
  if (best === null) {
    return { ok: false, error: '求解失败，请检查录入是否正确', moves: [] };
  }
  const moves: string[] = [];
  for (let i = 0; i < best.length; i++) {
    moves.push(moveName(best[i]));
  }
  if (solveCache.size >= CACHE_MAX) {
    const first = solveCache.keys().next();
    if (!first.done) {
      solveCache.delete(first.value);
    }
  }
  solveCache.set(facelets, moves);
  return { ok: true, error: '', moves };
}
