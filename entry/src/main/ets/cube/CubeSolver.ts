/**
 * CubeSolver — 层先法（LBL）七阶段求解器（纯逻辑，与 UI 无关，可独立测试）
 *
 * 阶段：1 底面十字（小花法） 2 底面角块 3 中层棱块
 *       4 顶面十字 5 顶面棱块归位 6 顶面角块归位 7 顶面角块朝向
 * 依赖 CubeModel 的置换表与状态类；确定性输出，无随机源。
 */
import { Coord, CubeState, FACE_LETTERS, slotFaceOf, slotsAtPosition, validateFacelets } from './CubeModel';

export interface EdgeLoc {
  pos: Coord;
  a: number;
  b: number;
}

export interface CornerLoc {
  pos: Coord;
  a: number;
  b: number;
  c: number;
}

export interface SolutionStep {
  move: string;
  phase: number;
}

export interface SolutionResult {
  ok: boolean;
  error: string;
  steps: SolutionStep[];
}

export const PHASE_NAMES: string[] = [
  '', '底面十字', '底面角块', '中层棱块', '顶面十字',
  '顶角朝向', '顶棱归位', '顶角归位', '中心归正'
];

const SIDE_FACES: string[] = ['F', 'R', 'B', 'L'];

/** 有序邻接面对（X=前向，Y=右向），顺 U 层方向 */
const PAIRS: string[][] = [['F', 'R'], ['R', 'B'], ['B', 'L'], ['L', 'F']];

const RIGHT_OF: Record<string, string> = { 'F': 'R', 'R': 'B', 'B': 'L', 'L': 'F' };

/** 面法向量（与 CubeModel 一致） */
const NORMAL: Record<string, Coord> = {
  'U': { x: 0, y: 1, z: 0 },
  'D': { x: 0, y: -1, z: 0 },
  'R': { x: 1, y: 0, z: 0 },
  'L': { x: -1, y: 0, z: 0 },
  'F': { x: 0, y: 0, z: 1 },
  'B': { x: 0, y: 0, z: -1 }
};

const EDGE_POSITIONS: Coord[] = [];
const CORNER_POSITIONS: Coord[] = [];
(function buildPositions(): void {
  for (let x = -1; x <= 1; x++) {
    for (let y = -1; y <= 1; y++) {
      for (let z = -1; z <= 1; z++) {
        const zero = (x === 0 ? 1 : 0) + (y === 0 ? 1 : 0) + (z === 0 ? 1 : 0);
        const p: Coord = { x: x, y: y, z: z };
        if (zero === 1) {
          EDGE_POSITIONS.push(p);
        } else if (zero === 0) {
          CORNER_POSITIONS.push(p);
        }
      }
    }
  }
})();

/** 公式常量 */
const ALG_EDGE_ORIENT: string[] = ['F', 'R', 'U', "R'", "U'", "F'"];
const ALG_EDGE_ORIENT2: string[] = ['F', 'U', 'R', "U'", "R'", "F'"];
const ALG_EDGE_PERM: string[] = ['R', "U'", 'R', 'U', 'R', 'U', 'R', "U'", "R'", "U'", 'R2'];
const ALG_EDGE_PERM_INV: string[] = ['R2', 'U', 'R', 'U', "R'", "U'", "R'", "U'", "R'", 'U', "R'"];
const ALG_SUNE: string[] = ['R', 'U', "R'", 'U', 'R', 'U2', "R'"];
const ALG_ANTI_SUNE: string[] = ['R', 'U2', "R'", "U'", 'R', "U'", "R'"];
const ALG_OLL_PI: string[] = ['R', 'U2', 'R2', "U'", 'R2', "U'", 'R2', 'U2', 'R'];
const ALG_OLL_H: string[] = ['R', 'U', "R'", 'U', 'R', "U'", "R'", 'U', 'R', 'U2', "R'"];
const ALG_A_PERM: string[] = ["R'", 'F', "R'", 'B2', 'R', "F'", "R'", 'B2', 'R2'];
const ALG_A_PERM_INV: string[] = ['R2', 'B2', 'R', 'F', "R'", 'B2', 'R', "F'", 'R'];

/** y 轴 +90° 旋转的面重标映射（共轭用） */
const ROT_Y: Record<string, string> = {
  'U': 'U', 'D': 'D', 'F': 'R', 'R': 'B', 'B': 'L', 'L': 'F'
};

function addPos(a: Coord, b: Coord): Coord {
  return { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z };
}

function cornerPos3(a: Coord, b: Coord, c: Coord): Coord {
  return addPos(addPos(a, b), c);
}

function samePos(a: Coord, b: Coord): boolean {
  return a.x === b.x && a.y === b.y && a.z === b.z;
}

/** 位置上属于 face 面的槽位（无则 -1） */
function slotOnFace(pos: Coord, face: string): number {
  const slots = slotsAtPosition(pos);
  for (const s of slots) {
    if (slotFaceOf(s) === face) {
      return s;
    }
  }
  return -1;
}

/** 位置所贴的各面（棱 2 个 / 角 3 个 / 中心 1 个） */
function facesOfPos(p: Coord): string[] {
  const out: string[] = [];
  for (const f of FACE_LETTERS) {
    const n = NORMAL[f];
    if (n.x !== 0 && p.x === n.x) {
      out.push(f);
    } else if (n.y !== 0 && p.y === n.y) {
      out.push(f);
    } else if (n.z !== 0 && p.z === n.z) {
      out.push(f);
    }
  }
  return out;
}

/** D 层棱位所在的侧面 */
function sideFaceAt(p: Coord): string {
  for (const f of SIDE_FACES) {
    const n = NORMAL[f];
    if (n.x !== 0 && p.x === n.x) {
      return f;
    }
    if (n.y !== 0 && p.y === n.y) {
      return f;
    }
    if (n.z !== 0 && p.z === n.z) {
      return f;
    }
  }
  throw new Error('位置不在任何侧面上');
}

/** 位置的有序侧面邻接对 [X, Y]（角位/中层棱位用） */
function orderedPairAt(p: Coord): string[] {
  const fs: string[] = [];
  for (const f of facesOfPos(p)) {
    if (f !== 'U' && f !== 'D') {
      fs.push(f);
    }
  }
  for (const pr of PAIRS) {
    if (fs.indexOf(pr[0]) >= 0 && fs.indexOf(pr[1]) >= 0) {
      return pr;
    }
  }
  throw new Error('位置无对应侧面邻接对');
}

/** 定位颜色为 {c1, c2} 的棱块；a=c1 槽位，b=c2 槽位 */
function findEdgeOf(colors: string[], c1: string, c2: string): EdgeLoc {
  for (const p of EDGE_POSITIONS) {
    const slots = slotsAtPosition(p);
    const s1 = slots[0];
    const s2 = slots[1];
    if (colors[s1] === c1 && colors[s2] === c2) {
      return { pos: p, a: s1, b: s2 };
    }
    if (colors[s1] === c2 && colors[s2] === c1) {
      return { pos: p, a: s2, b: s1 };
    }
  }
  throw new Error(`未找到棱块 {${c1},${c2}}`);
}

/** 定位颜色为 {c1, c2, c3} 的角块；a=c1 槽位，依此类推 */
function findCornerOf(colors: string[], c1: string, c2: string, c3: string): CornerLoc {
  for (const p of CORNER_POSITIONS) {
    const slots = slotsAtPosition(p);
    const ia: number[] = [];
    const ib: number[] = [];
    const ic: number[] = [];
    for (const s of slots) {
      if (colors[s] === c1) {
        ia.push(s);
      } else if (colors[s] === c2) {
        ib.push(s);
      } else if (colors[s] === c3) {
        ic.push(s);
      }
    }
    if (ia.length === 1 && ib.length === 1 && ic.length === 1) {
      return { pos: p, a: ia[0], b: ib[0], c: ic[0] };
    }
  }
  throw new Error(`未找到角块 {${c1},${c2},${c3}}`);
}

function invertMove(m: string): string {
  const face = m.charAt(0);
  const suf = m.substring(1);
  if (suf === '') {
    return face + "'";
  }
  if (suf === "'") {
    return face;
  }
  return m;
}

function invertSeq(ms: string[]): string[] {
  const out: string[] = [];
  for (let i = ms.length - 1; i >= 0; i--) {
    out.push(invertMove(ms[i]));
  }
  return out;
}

function relabelMove(m: string, k: number): string {
  let face = m.charAt(0);
  for (let i = 0; i < k; i++) {
    face = ROT_Y[face];
  }
  return face + m.substring(1);
}

function relabelSeq(ms: string[], k: number): string[] {
  const out: string[] = [];
  for (const m of ms) {
    out.push(relabelMove(m, k));
  }
  return out;
}

/** U^k 的动作序列 */
function uPower(k: number): string[] {
  if (k === 1) {
    return ['U'];
  }
  if (k === 2) {
    return ['U2'];
  }
  if (k === 3) {
    return ["U'"];
  }
  return [];
}

class LblSolver {
  private state: CubeState;
  private steps: SolutionStep[] = [];

  constructor(facelets: string) {
    this.state = new CubeState(facelets.split(''));
  }

  private colors(): string[] {
    return this.state.getColors();
  }

  private play(m: string, phase: number): void {
    this.state.applyMove(m);
    this.steps.push({ move: m, phase: phase });
  }

  private playSeq(ms: string[], phase: number): void {
    for (const m of ms) {
      this.play(m, phase);
    }
  }

  /** 有界 DFS：单元序列搜索至目标状态（失败分支原样回退，不记录步骤） */
  private dfsUnits(units: string[][], goal: (colors: string[]) => boolean,
    depth: number, phase: number): boolean {
    if (goal(this.colors())) {
      return true;
    }
    if (depth <= 0) {
      return false;
    }
    for (const u of units) {
      this.playSeq(u, phase);
      if (this.dfsUnits(units, goal, depth - 1, phase)) {
        return true;
      }
      this.state.applyMoves(invertSeq(u));
      this.steps.splice(this.steps.length - u.length, u.length);
    }
    return false;
  }

  /** 迭代加深：由浅到深搜索，保证单元数最少 */
  private dfsUnitsID(units: string[][], goal: (colors: string[]) => boolean,
    maxDepth: number, phase: number): boolean {
    for (let d = 1; d <= maxDepth; d++) {
      if (this.dfsUnits(units, goal, d, phase)) {
        return true;
      }
    }
    return false;
  }

  // ---------- 阶段 1：底面十字（小花法） ----------

  private crossEdgePlaced(sFace: string): boolean {
    const pos = addPos(NORMAL['D'], NORMAL[sFace]);
    const ds = slotOnFace(pos, 'D');
    const ss = slotOnFace(pos, sFace);
    return this.state.colorAt(ds) === 'D' && this.state.colorAt(ss) === sFace;
  }

  private isPetalAt(face: string): boolean {
    const pos = addPos(NORMAL['U'], NORMAL[face]);
    const s = slotOnFace(pos, 'U');
    return this.state.colorAt(s) === 'D';
  }

  private rotateUUntilNoPetal(face: string): void {
    let n = 0;
    while (this.isPetalAt(face) && n < 3) {
      this.play('U', 1);
      n++;
    }
  }

  /** 单条 D 色棱：送入 U 层形成花瓣（D 贴纸朝上） */
  private solveCrossEdge(sFace: string): void {
    let guard = 0;
    while (guard < 24) {
      guard++;
      if (this.crossEdgePlaced(sFace)) {
        return;
      }
      const loc = findEdgeOf(this.colors(), 'D', sFace);
      const p = loc.pos;
      if (p.y === 1) {
        if (slotFaceOf(loc.a) === 'U') {
          return;
        }
        // 翻在 U 层：D 贴纸所在侧面 A，A2 压到 D 层后重新处理
        this.play(slotFaceOf(loc.a) + '2', 1);
        continue;
      }
      if (p.y === -1) {
        // 在 D 层（位置/朝向不对）：护花后转到中层
        const x = sideFaceAt(p);
        this.rotateUUntilNoPetal(x);
        this.play(x, 1);
        continue;
      }
      // 中层：护花后，转非 D 贴纸所在面 B，把棱提到 U 层且 D 朝上
      const b = slotFaceOf(loc.b);
      this.rotateUUntilNoPetal(b);
      if (this.crossEdgePlaced(b)) {
        // D∩b 已放置：b2 先把它变回花瓣（insertPetal 阶段可复原），目标棱换到另一侧中层
        this.play(b + '2', 1);
        continue;
      }
      const up = this.edgeGoesUp(sFace, b);
      if (up === 0) {
        this.play(b + "'", 1);
      } else if (up === 1) {
        this.play(b, 1);
      } else {
        throw new Error('底面十字：中层棱无法提升');
      }
    }
    throw new Error('底面十字：步骤数超限');
  }

  /** 试算转 b 或 b' 后该棱是否升到 U 层（0 逆 / 1 顺 / -1 都不行） */
  private edgeGoesUp(sFace: string, b: string): number {
    const tmp = new CubeState(this.colors());
    tmp.applyMove(b + "'");
    const l2 = findEdgeOf(tmp.getColors(), 'D', sFace);
    if (l2.pos.y === 1) {
      return 0;
    }
    const tmp1 = new CubeState(this.colors());
    tmp1.applyMove(b);
    const l1 = findEdgeOf(tmp1.getColors(), 'D', sFace);
    if (l1.pos.y === 1) {
      return 1;
    }
    return -1;
  }

  /** 单条 D 色棱：把花瓣旋到与中心同色后压入十字 */
  private insertPetal(sFace: string): void {
    let guard = 0;
    while (guard < 8) {
      guard++;
      if (this.crossEdgePlaced(sFace)) {
        return;
      }
      const loc = findEdgeOf(this.colors(), 'D', sFace);
      if (loc.pos.y !== 1 || slotFaceOf(loc.a) !== 'U') {
        return;
      }
      if (slotFaceOf(loc.b) === sFace) {
        this.play(sFace + '2', 1);
        return;
      }
      this.play('U', 1);
    }
    throw new Error('底面十字插入：步骤数超限');
  }

  private solveCross(): void {
    for (const s of SIDE_FACES) {
      this.solveCrossEdge(s);
    }
    for (const s of SIDE_FACES) {
      this.insertPetal(s);
    }
  }

  // ---------- 阶段 2：底面角块 ----------

  private cornerPlaced(x: string, y: string): boolean {
    const pos = cornerPos3(NORMAL['D'], NORMAL[x], NORMAL[y]);
    return this.state.colorAt(slotOnFace(pos, 'D')) === 'D'
      && this.state.colorAt(slotOnFace(pos, x)) === x
      && this.state.colorAt(slotOnFace(pos, y)) === y;
  }

  /** 单个底面角块 {D,x,y}：目标槽 D∩x∩y（x 前向，y 右向） */
  private solveCorner(x: string, y: string): void {
    const target = cornerPos3(NORMAL['U'], NORMAL[x], NORMAL[y]);
    let guard = 0;
    while (guard < 30) {
      guard++;
      if (this.cornerPlaced(x, y)) {
        return;
      }
      const loc = findCornerOf(this.colors(), 'D', x, y);
      if (loc.pos.y === -1) {
        // 底层错误槽位/朝向：按所在槽的 "Y U Y'" 弹出到 U 层
        const pr = orderedPairAt(loc.pos);
        this.playSeq([pr[1], 'U', pr[1] + "'"], 2);
        continue;
      }
      // U 层：转到目标槽正上方
      let t = 0;
      let cur = findCornerOf(this.colors(), 'D', x, y);
      while (!samePos(cur.pos, target) && t < 4) {
        this.play('U', 2);
        cur = findCornerOf(this.colors(), 'D', x, y);
        t++;
      }
      if (!samePos(cur.pos, target)) {
        throw new Error('底面角块：无法对准目标槽位');
      }
      // 按 D 贴纸朝向三分向插入
      const f = slotFaceOf(cur.a);
      if (f === y) {
        this.playSeq([y, 'U', y + "'"], 2);
      } else if (f === x) {
        this.playSeq([x + "'", "U'", x], 2);
      } else {
        this.playSeq([y, 'U2', y + "'", "U'", y, 'U', y + "'"], 2);
      }
    }
    throw new Error('底面角块：步骤数超限');
  }

  private solveCorners(): void {
    for (const pr of PAIRS) {
      this.solveCorner(pr[0], pr[1]);
    }
  }

  // ---------- 阶段 3：中层棱块 ----------

  private middleEdgePlaced(x: string, y: string): boolean {
    const pos = addPos(NORMAL[x], NORMAL[y]);
    return this.state.colorAt(slotOnFace(pos, x)) === x
      && this.state.colorAt(slotOnFace(pos, y)) === y;
  }

  /** 单条中层棱 {x,y}：目标槽 x∩y（x 前向，y 右向） */
  private solveMiddleEdge(x: string, y: string): void {
    let guard = 0;
    while (guard < 30) {
      guard++;
      if (this.middleEdgePlaced(x, y)) {
        return;
      }
      const loc = findEdgeOf(this.colors(), x, y);
      if (loc.pos.y === 1) {
        // U 层：转 U 至侧贴纸与中心同色，再按顶贴纸方向左右插入
        let cur = findEdgeOf(this.colors(), x, y);
        let t = 0;
        while (t < 4) {
          const sideSlot = slotFaceOf(cur.a) === 'U' ? cur.b : cur.a;
          if (slotFaceOf(sideSlot) === this.state.colorAt(sideSlot)) {
            break;
          }
          this.play('U', 3);
          cur = findEdgeOf(this.colors(), x, y);
          t++;
        }
        const sideSlot = slotFaceOf(cur.a) === 'U' ? cur.b : cur.a;
        const topSlot = slotFaceOf(cur.a) === 'U' ? cur.a : cur.b;
        const sf = slotFaceOf(sideSlot);
        const tc = this.state.colorAt(topSlot);
        if (tc === RIGHT_OF[sf]) {
          // 右插：U T U' T' U' SF' U SF
          this.playSeq(['U', tc, "U'", tc + "'", "U'", sf + "'", 'U', sf], 3);
        } else {
          // 左插：U' T' U T U SF U' SF'
          this.playSeq(["U'", tc + "'", 'U', tc, 'U', sf, "U'", sf + "'"], 3);
        }
        continue;
      }
      // 中层错误槽/翻面：按所在槽的右插公式弹出
      const pr = orderedPairAt(loc.pos);
      this.playSeq(['U', pr[1], "U'", pr[1] + "'", "U'", pr[0] + "'", 'U', pr[0]], 3);
    }
    throw new Error('中层棱块：步骤数超限');
  }

  private solveMiddle(): void {
    for (const pr of PAIRS) {
      this.solveMiddleEdge(pr[0], pr[1]);
    }
  }

  // ---------- 阶段 4：顶面十字 ----------

  private uEdgeOriented(colors: string[]): boolean {
    for (const s of SIDE_FACES) {
      const pos = addPos(NORMAL['U'], NORMAL[s]);
      if (colors[slotOnFace(pos, 'U')] !== 'U') {
        return false;
      }
    }
    return true;
  }

  private solveUEdgeOrient(): void {
    const units: string[][] = [];
    for (let k = 0; k < 4; k++) {
      units.push(uPower(k).concat(ALG_EDGE_ORIENT));
      units.push(uPower(k).concat(ALG_EDGE_ORIENT2));
    }
    const ok = this.dfsUnitsID(units, (colors: string[]): boolean => this.uEdgeOriented(colors), 4, 4);
    if (!ok) {
      throw new Error('顶面十字：搜索失败');
    }
  }

  // ---------- 阶段 5：顶面棱块归位 ----------

  private uEdgesPermuted(colors: string[]): boolean {
    for (const s of SIDE_FACES) {
      const pos = addPos(NORMAL['U'], NORMAL[s]);
      if (colors[slotOnFace(pos, 'U')] !== 'U'
        || colors[slotOnFace(pos, s)] !== s) {
        return false;
      }
    }
    return true;
  }

  private solveUEdgePerm(): void {
    const units: string[][] = [];
    for (let k = 0; k < 4; k++) {
      units.push(uPower(k).concat(ALG_EDGE_PERM));
      units.push(uPower(k).concat(ALG_EDGE_PERM_INV));
    }
    units.push(['U']);
    units.push(['U2']);
    units.push(["U'"]);
    const ok = this.dfsUnitsID(units, (colors: string[]): boolean => this.uEdgesPermuted(colors), 5, 6);
    if (!ok) {
      throw new Error('顶面棱块归位：搜索失败');
    }
  }

  // ---------- 阶段 7：顶面角块归位 ----------

  private solveUCornerPerm(): void {
    const units: string[][] = [];
    for (let k = 0; k < 4; k++) {
      units.push(relabelSeq(ALG_A_PERM, k));
      units.push(relabelSeq(ALG_A_PERM_INV, k));
    }
    const ok = this.dfsUnitsID(units, (colors: string[]): boolean => this.state.isSolved(), 4, 7);
    if (!ok) {
      throw new Error('顶面角块归位：搜索失败');
    }
  }

  // ---------- 阶段 5：顶面角块朝向 ----------

  private uCornersOriented(colors: string[]): boolean {
    for (const pr of PAIRS) {
      const pos = cornerPos3(NORMAL['U'], NORMAL[pr[0]], NORMAL[pr[1]]);
      if (colors[slotOnFace(pos, 'U')] !== 'U') {
        return false;
      }
    }
    return true;
  }

  private solveUCornerOrient(): void {
    const units: string[][] = [];
    for (let k = 0; k < 4; k++) {
      units.push(uPower(k).concat(ALG_SUNE));
      units.push(uPower(k).concat(ALG_ANTI_SUNE));
      units.push(uPower(k).concat(ALG_OLL_PI));
      units.push(uPower(k).concat(ALG_OLL_H));
    }
    const ok = this.dfsUnitsID(units, (colors: string[]): boolean => this.uCornersOriented(colors), 5, 5);
    if (!ok) {
      throw new Error('顶面角块朝向：搜索失败');
    }
  }

  // ---------- 输出 ----------

  /** 合并相邻同面转动（U U→U2、U U'→抵消等，跨阶段也合并，保留靠前阶段标记） */
  private simplify(): void {
    const out: SolutionStep[] = [];
    for (const st of this.steps) {
      const last: SolutionStep | null = out.length > 0 ? out[out.length - 1] : null;
      if (last !== null && last.move.charAt(0) === st.move.charAt(0)) {
        const q = (quarterOf(last.move) + quarterOf(st.move)) % 4;
        out.splice(out.length - 1, 1);
        if (q !== 0) {
          out.push({ move: st.move.charAt(0) + suffixOf(q), phase: last.phase });
        }
      } else {
        out.push({ move: st.move, phase: st.phase });
      }
    }
    this.steps = out;
  }

  result(): SolutionResult {
    if (!this.state.isSolved()) {
      return { ok: false, error: '求解失败：状态不可解或算法异常', steps: [] };
    }
    this.simplify();
    return { ok: true, error: '', steps: this.steps };
  }

  run(): void {
    this.solveCross();
    this.solveCorners();
    this.solveMiddle();
    this.solveUEdgeOrient();
    this.solveUCornerOrient();
    this.solveUEdgePerm();
    this.solveUCornerPerm();
  }
}

function quarterOf(m: string): number {
  const suf = m.substring(1);
  if (suf === '2') {
    return 2;
  }
  if (suf === "'") {
    return 3;
  }
  return 1;
}

function suffixOf(q: number): string {
  if (q === 2) {
    return '2';
  }
  if (q === 3) {
    return "'";
  }
  return '';
}

/** 层先法求解入口：输入 54 位 facelets（URFDLB 行主序），输出分阶段步骤序列 */
export function solveCube(facelets: string): SolutionResult {
  const v = validateFacelets(facelets);
  if (!v.ok) {
    return { ok: false, error: v.error, steps: [] };
  }
  try {
    const solver = new LblSolver(facelets);
    solver.run();
    return solver.result();
  } catch (e) {
    const msg = e instanceof Error ? e.message : '内部错误';
    return { ok: false, error: `求解失败：${msg}`, steps: [] };
  }
}

