/**
 * CubeModel — 3x3 魔方状态模型（纯逻辑，与 UI 无关，可独立测试）
 *
 * 面序（facelets 字符串 54 位）：U(0-8) R(9-17) F(18-26) D(27-35) L(36-44) B(45-53)
 * 每面按行主序 0..8。配色约定：U=白 R=红 F=绿 D=黄 L=橙 B=蓝（白顶绿前）。
 * 内部用 3D 坐标建模每个贴纸槽位，转动为几何旋转，避免手写索引循环出错。
 */

export interface Coord {
  x: number;
  y: number;
  z: number;
}

export interface ValidateResult {
  ok: boolean;
  error: string;
}

export const FACE_LETTERS: string[] = ['U', 'R', 'F', 'D', 'L', 'B'];

export const OPPOSITE_FACE: Record<string, string> = {
  'U': 'D', 'D': 'U', 'R': 'L', 'L': 'R', 'F': 'B', 'B': 'F'
};

const FACE_BASE: Record<string, number> = {
  'U': 0, 'R': 9, 'F': 18, 'D': 27, 'L': 36, 'B': 45
};

/** 面法向量（外侧方向） */
const FACE_NORMAL: Record<string, Coord> = {
  'U': { x: 0, y: 1, z: 0 },
  'R': { x: 1, y: 0, z: 0 },
  'F': { x: 0, y: 0, z: 1 },
  'D': { x: 0, y: -1, z: 0 },
  'L': { x: -1, y: 0, z: 0 },
  'B': { x: 0, y: 0, z: -1 }
};

/** 转动轴与顺时针方向（从该面外侧看顺时针为 -90°，对面为 +90°） */
const FACE_AXIS: Record<string, string> = {
  'U': 'y', 'D': 'y', 'R': 'x', 'L': 'x', 'F': 'z', 'B': 'z'
};

/** 各面顺时针 90° 的旋转符号：-1 表示 -90°，+1 表示 +90° */
const FACE_CW_SIGN: Record<string, number> = {
  'U': -1, 'R': -1, 'F': -1, 'D': 1, 'L': 1, 'B': 1
};

const SLOT_POS: Coord[] = [];
const SLOT_NORMAL: Coord[] = [];
const SLOT_FACE: string[] = [];
const SLOT_LOOKUP: Record<string, number> = {};
const POS_SLOTS: Record<string, number[]> = {};

function posKey(c: Coord): string {
  return `${c.x},${c.y},${c.z}`;
}

function norKey(c: Coord): string {
  return `${c.x},${c.y},${c.z}`;
}

/** 绕轴 90° 单步旋转（dir=+1/-1 决定方向） */
function rotateStep(c: Coord, axis: string, dir: number): Coord {
  const r: Coord = { x: c.x, y: c.y, z: c.z };
  if (axis === 'y') {
    if (dir < 0) {
      r.x = -c.z;
      r.z = c.x;
    } else {
      r.x = c.z;
      r.z = -c.x;
    }
  } else if (axis === 'x') {
    if (dir < 0) {
      r.y = c.z;
      r.z = -c.y;
    } else {
      r.y = -c.z;
      r.z = c.y;
    }
  } else {
    if (dir < 0) {
      r.x = c.y;
      r.y = -c.x;
    } else {
      r.x = -c.y;
      r.y = c.x;
    }
  }
  return r;
}

function buildGeometry(): void {
  for (const f of FACE_LETTERS) {
    const base = FACE_BASE[f];
    const normal = FACE_NORMAL[f];
    for (let i = 0; i < 9; i++) {
      const row = Math.floor(i / 3);
      const col = i % 3;
      let x = 0;
      let y = 0;
      let z = 0;
      if (f === 'U') {
        x = col - 1;
        y = 1;
        z = row - 1;
      } else if (f === 'R') {
        x = 1;
        y = 1 - row;
        z = 1 - col;
      } else if (f === 'F') {
        x = col - 1;
        y = 1 - row;
        z = 1;
      } else if (f === 'D') {
        x = col - 1;
        y = -1;
        z = 1 - row;
      } else if (f === 'L') {
        x = -1;
        y = 1 - row;
        z = col - 1;
      } else {
        x = 1 - col;
        y = 1 - row;
        z = -1;
      }
      const p: Coord = { x: x, y: y, z: z };
      const slot = base + i;
      SLOT_POS.push(p);
      SLOT_NORMAL.push(normal);
      SLOT_FACE.push(f);
      SLOT_LOOKUP[`${posKey(p)}|${norKey(normal)}`] = slot;
      const key = posKey(p);
      if (POS_SLOTS[key] === undefined) {
        POS_SLOTS[key] = [];
      }
      POS_SLOTS[key].push(slot);
    }
  }
}
buildGeometry();

function quarterPerm(face: string): number[] {
  const perm: number[] = [];
  for (let s = 0; s < 54; s++) {
    perm.push(s);
  }
  const axis = FACE_AXIS[face];
  const dir = FACE_CW_SIGN[face];
  const layerAxis = axis === 'y' ? 'y' : (axis === 'x' ? 'x' : 'z');
  const layerVal = face === 'U' || face === 'R' || face === 'F' ? 1 : -1;
  for (let s = 0; s < 54; s++) {
    const p = SLOT_POS[s];
    const onLayer = layerAxis === 'y' ? p.y === layerVal : (layerAxis === 'x' ? p.x === layerVal : p.z === layerVal);
    if (!onLayer) {
      continue;
    }
    const rp = rotateStep(p, axis, dir);
    const rn = rotateStep(SLOT_NORMAL[s], axis, dir);
    const dest = SLOT_LOOKUP[`${posKey(rp)}|${norKey(rn)}`];
    if (dest !== undefined) {
      perm[s] = dest;
    }
  }
  return perm;
}

function composePerm(a: number[], b: number[]): number[] {
  const r: number[] = [];
  for (let s = 0; s < 54; s++) {
    r.push(b[a[s]]);
  }
  return r;
}

/** 18 种基本转动的槽位置换表：perm[s] = s 处贴纸的目的槽位 */
export const MOVE_PERMS: Record<string, number[]> = {};
(function buildMovePerms(): void {
  for (const f of FACE_LETTERS) {
    const q = quarterPerm(f);
    const q2 = composePerm(q, q);
    const q3 = composePerm(q2, q);
    MOVE_PERMS[f] = q;
    MOVE_PERMS[`${f}2`] = q2;
    MOVE_PERMS[`${f}'`] = q3;
  }
})();

export function isKnownMove(m: string): boolean {
  return MOVE_PERMS[m] !== undefined;
}

export function slotPosition(s: number): Coord {
  return SLOT_POS[s];
}

export function slotFaceOf(s: number): string {
  return SLOT_FACE[s];
}

export function slotsAtPosition(p: Coord): number[] {
  const arr = POS_SLOTS[posKey(p)];
  if (arr === undefined) {
    return [];
  }
  return arr;
}

export function faceSlot(face: string, idx: number): number {
  return FACE_BASE[face] + idx;
}

export function solvedFacelets(): string {
  let s = '';
  for (let i = 0; i < 54; i++) {
    s += SLOT_FACE[i];
  }
  return s;
}

export class CubeState {
  private colors: string[];

  constructor(colors?: string[]) {
    if (colors !== undefined) {
      this.colors = colors.slice();
    } else {
      this.colors = [];
      for (let i = 0; i < 54; i++) {
        this.colors.push(SLOT_FACE[i]);
      }
    }
  }

  getColors(): string[] {
    return this.colors.slice();
  }

  colorAt(slot: number): string {
    return this.colors[slot];
  }

  facelets(): string {
    let s = '';
    for (let i = 0; i < 54; i++) {
      s += this.colors[i];
    }
    return s;
  }

  applyMove(m: string): void {
    const perm = MOVE_PERMS[m];
    if (perm === undefined) {
      return;
    }
    const old = this.colors.slice();
    for (let s = 0; s < 54; s++) {
      this.colors[perm[s]] = old[s];
    }
  }

  applyMoves(ms: string[]): void {
    for (const m of ms) {
      this.applyMove(m);
    }
  }

  isSolved(): boolean {
    for (let s = 0; s < 54; s++) {
      if (this.colors[s] !== SLOT_FACE[s]) {
        return false;
      }
    }
    return true;
  }
}

/** 颜色所属轴对：U/D=0, R/L=1, F/B=2 */
function colorAxis(c: string): number {
  if (c === 'U' || c === 'D') {
    return 0;
  }
  if (c === 'R' || c === 'L') {
    return 1;
  }
  return 2;
}

const COLOR_CN: Record<string, string> = {
  'U': '白色', 'D': '黄色', 'R': '红色', 'L': '橙色', 'F': '绿色', 'B': '蓝色'
};

export function colorCn(c: string): string {
  const n = COLOR_CN[c];
  return n === undefined ? c : n;
}

/** 结构校验：计数、中心块、棱块/角块组成（完整可解性由求解器兜底） */
export function validateFacelets(f: string): ValidateResult {
  if (f.length !== 54) {
    return { ok: false, error: '状态数据不完整，应为 54 个色块' };
  }
  const counts: Record<string, number> = {};
  for (const c of FACE_LETTERS) {
    counts[c] = 0;
  }
  for (let i = 0; i < 54; i++) {
    const ch = f.charAt(i);
    if (counts[ch] === undefined) {
      return { ok: false, error: `第 ${i + 1} 个色块颜色不合法` };
    }
    counts[ch] += 1;
  }
  for (const c of FACE_LETTERS) {
    if (counts[c] !== 9) {
      return { ok: false, error: `${COLOR_CN[c]}只有 ${counts[c]} 块，应为 9 块，请检查` };
    }
  }
  for (const f2 of FACE_LETTERS) {
    if (f.charAt(FACE_BASE[f2] + 4) !== f2) {
      return { ok: false, error: '中心块颜色被修改，请重新录入' };
    }
  }
  // 棱角组成校验
  for (let x = -1; x <= 1; x++) {
    for (let y = -1; y <= 1; y++) {
      for (let z = -1; z <= 1; z++) {
        const zero = (x === 0 ? 1 : 0) + (y === 0 ? 1 : 0) + (z === 0 ? 1 : 0);
        if (zero === 0 || zero > 1) {
          continue;
        }
        const p: Coord = { x: x, y: y, z: z };
        const slots = slotsAtPosition(p);
        const axes: number[] = [];
        for (const s of slots) {
          const ax = colorAxis(f.charAt(s));
          if (axes.indexOf(ax) >= 0) {
            return { ok: false, error: '存在颜色组合不合法的棱块或角块，请检查' };
          }
          axes.push(ax);
        }
      }
    }
  }
  return { ok: true, error: '' };
}

/** 随机打乱（WCA 风格：避免同面相邻重复，避免同轴三连） */
export function randomScramble(len: number): string[] {
  const faces = ['U', 'D', 'L', 'R', 'F', 'B'];
  const suffixes = ['', '2', "'"];
  const seq: string[] = [];
  let last = -1;
  let last2 = -1;
  while (seq.length < len) {
    const fi = Math.floor(Math.random() * 6);
    if (fi === last) {
      continue;
    }
    if (last2 >= 0 && last >= 0 && fi === last2 &&
      OPPOSITE_FACE[faces[fi]] === faces[last]) {
      continue;
    }
    const suf = suffixes[Math.floor(Math.random() * 3)];
    seq.push(faces[fi] + suf);
    last2 = last;
    last = fi;
  }
  return seq;
}
