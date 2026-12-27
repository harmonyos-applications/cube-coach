/**
 * Cube3DScene — 3D 渲染用魔方场景模型（纯逻辑，与 UI 无关，可独立测试）
 *
 * 与 CubeModel 的贴纸槽位模型不同，这里按 26 个小块（cubie）建模：
 * 每个小块有整数网格坐标 (x,y,z ∈ {-1,0,1}) 和 6 个朝向的贴色
 * （'' 表示无贴纸的内表面，渲染为深色塑料）。
 * 转动 = 旋转该层的 9 个小块坐标 + 重排朝向贴色。
 * 槽位 ↔ 小块映射复用 CubeModel 导出的 slotPosition/slotFaceOf，保证与求解层一致。
 */
import { Coord, slotPosition, slotFaceOf } from './CubeModel';
import { FACE_ORDER } from './PictureCube';

/** 6 个朝向向量（索引 0..5）：+x -x +y -y +z -z */
export const DIR_VECS: Coord[] = [
  { x: 1, y: 0, z: 0 },
  { x: -1, y: 0, z: 0 },
  { x: 0, y: 1, z: 0 },
  { x: 0, y: -1, z: 0 },
  { x: 0, y: 0, z: 1 },
  { x: 0, y: 0, z: -1 }
];

/** 面字母 → 外法向量 */
const FACE_DIR: Record<string, Coord> = {
  'U': { x: 0, y: 1, z: 0 },
  'D': { x: 0, y: -1, z: 0 },
  'R': { x: 1, y: 0, z: 0 },
  'L': { x: -1, y: 0, z: 0 },
  'F': { x: 0, y: 0, z: 1 },
  'B': { x: 0, y: 0, z: -1 }
};

/** 面 → 旋转轴 */
const FACE_AXIS: Record<string, string> = {
  'U': 'y', 'D': 'y', 'R': 'x', 'L': 'x', 'F': 'z', 'B': 'z'
};

/** 面顺时针 90° 的旋转角符号（-90° 为 -1，+90° 为 +1），与 CubeModel.FACE_CW_SIGN 一致 */
const FACE_CW_SIGN: Record<string, number> = {
  'U': -1, 'R': -1, 'F': -1, 'D': 1, 'L': 1, 'B': 1
};

const FACE_CN: Record<string, string> = {
  'U': '顶面', 'D': '底面', 'R': '右面', 'L': '左面', 'F': '前面', 'B': '后面'
};

function dirIndexOf(c: Coord): number {
  for (let i = 0; i < 6; i++) {
    if (DIR_VECS[i].x === c.x && DIR_VECS[i].y === c.y && DIR_VECS[i].z === c.z) {
      return i;
    }
  }
  return -1;
}

function cubieIndexOf(x: number, y: number, z: number): number {
  return (x + 1) * 9 + (y + 1) * 3 + (z + 1);
}

/** 绕轴 90° 单步旋转（dir=+1/-1），与 CubeModel.rotateStep 语义一致 */
function rot90(c: Coord, axis: string, dir: number): Coord {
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

/** 绕轴任意角度旋转（弧度，右手法则），用于动画插值 */
export function rotateAny(c: Coord, axis: string, radians: number): Coord {
  const s = Math.sin(radians);
  const co = Math.cos(radians);
  const r: Coord = { x: c.x, y: c.y, z: c.z };
  if (axis === 'x') {
    r.y = c.y * co - c.z * s;
    r.z = c.y * s + c.z * co;
  } else if (axis === 'y') {
    r.x = c.x * co + c.z * s;
    r.z = -c.x * s + c.z * co;
  } else {
    r.x = c.x * co - c.y * s;
    r.y = c.x * s + c.y * co;
  }
  return r;
}

export interface SceneCubie {
  x: number;
  y: number;
  z: number;
  /** 6 个朝向贴色，索引对应 DIR_VECS；'' 为内表面 */
  colors: string[];
}

/** 解析后的转动信息（动画用） */
export interface CubeMoveInfo {
  face: string;
  suffix: string;
  axis: string;
  layerVal: number;
  cwSign: number;
  /** 离散 90° 次数：'' → 1，'2' → 2，"'" → 3 */
  quarters: number;
  /** 动画等价角数：'' → 1，'2' → 2，"'" → -1（-90° 反向 90°） */
  animQuarters: number;
}

export function isLegalMove(m: string): boolean {
  if (m.length < 1 || m.length > 2) {
    return false;
  }
  if (FACE_DIR[m.charAt(0)] === undefined) {
    return false;
  }
  if (m.length === 1) {
    return true;
  }
  const suf = m.charAt(1);
  return suf === '2' || suf === "'";
}

export function moveInfoOf(m: string): CubeMoveInfo {
  const face = m.charAt(0);
  const suffix = m.length > 1 ? m.charAt(1) : '';
  const quarters = suffix === '2' ? 2 : (suffix === "'" ? 3 : 1);
  const animQuarters = suffix === '2' ? 2 : (suffix === "'" ? -1 : 1);
  const info: CubeMoveInfo = {
    face: face,
    suffix: suffix,
    axis: FACE_AXIS[face],
    layerVal: face === 'U' || face === 'R' || face === 'F' ? 1 : -1,
    cwSign: FACE_CW_SIGN[face],
    quarters: quarters,
    animQuarters: animQuarters
  };
  return info;
}

export function inverseMove(m: string): string {
  const suffix = m.length > 1 ? m.charAt(1) : '';
  if (suffix === '2') {
    return m;
  }
  return m.charAt(0) + (suffix === "'" ? '' : "'");
}

/** 转动中文描述，如 R → 「右面顺时针 90°」 */
export function moveCn(m: string): string {
  const face = m.charAt(0);
  const suffix = m.length > 1 ? m.charAt(1) : '';
  const faceCn = FACE_CN[face] !== undefined ? FACE_CN[face] : face;
  let desc = '';
  if (suffix === '2') {
    desc = '转 180°';
  } else if (suffix === "'") {
    desc = '逆时针 90°';
  } else {
    desc = '顺时针 90°';
  }
  return `${faceCn}${desc}`;
}

/** 语音播报文本（数字转汉字，适合 TTS 朗读），如 R → 「右面顺时针转九十度」 */
export function moveSpeech(m: string): string {
  const face = m.charAt(0);
  const suffix = m.length > 1 ? m.charAt(1) : '';
  const faceCn = FACE_CN[face] !== undefined ? FACE_CN[face] : face;
  if (suffix === '2') {
    return `${faceCn}转一百八十度`;
  }
  if (suffix === "'") {
    return `${faceCn}逆时针转九十度`;
  }
  return `${faceCn}顺时针转九十度`;
}

/**
 * 26 小块场景。cubies 固定 27 项（含中心块，渲染时跳过全内表面块），
 * 小块在数组中的下标由其坐标决定，转动后重新放回对应下标。
 */
export class Cube3DScene {
  cubies: SceneCubie[] = [];
  /** 六面中心朝向（6 位 '0'-'3'，面序 U R F D L B；'000000'=标准魔方无标记） */
  centerOrient: string = '000000';

  constructor(facelets: string, centerOrient: string = '000000') {
    this.centerOrient = centerOrient;
    for (let x = -1; x <= 1; x++) {
      for (let y = -1; y <= 1; y++) {
        for (let z = -1; z <= 1; z++) {
          const colors: string[] = ['', '', '', '', '', ''];
          const c: SceneCubie = { x: x, y: y, z: z, colors: colors };
          this.cubies[cubieIndexOf(x, y, z)] = c;
        }
      }
    }
    if (facelets.length === 54) {
      for (let s = 0; s < 54; s++) {
        const pos = slotPosition(s);
        const dir = FACE_DIR[slotFaceOf(s)];
        const cubie = this.cubies[cubieIndexOf(pos.x, pos.y, pos.z)];
        cubie.colors[dirIndexOf(dir)] = facelets.charAt(s);
      }
    }
  }

  /** 指定面字母（U/R/F/D/L/B）的中心朝向数字 0-3；非法面或非法位返回 0 */
  centerOrientOf(face: string): number {
    const idx = FACE_ORDER.indexOf(face);
    if (idx < 0 || idx >= this.centerOrient.length) {
      return 0;
    }
    const ch = this.centerOrient.charAt(idx);
    if (ch < '0' || ch > '3') {
      return 0;
    }
    return ch.charCodeAt(0) - 48;
  }

  /** 离散转动（quarters 次 90°） */
  applyMove(m: string): void {
    if (!isLegalMove(m)) {
      return;
    }
    const info = moveInfoOf(m);
    for (let q = 0; q < info.quarters; q++) {
      this.turnOnce(info.axis, info.layerVal, info.cwSign);
    }
  }

  private turnOnce(axis: string, layerVal: number, dir: number): void {
    const next: SceneCubie[] = this.cubies.slice();
    for (const cubie of this.cubies) {
      const coord: Coord = { x: cubie.x, y: cubie.y, z: cubie.z };
      const onLayer = axis === 'x' ? coord.x === layerVal :
        (axis === 'y' ? coord.y === layerVal : coord.z === layerVal);
      if (!onLayer) {
        continue;
      }
      const rp = rot90(coord, axis, dir);
      const colors: string[] = ['', '', '', '', '', ''];
      for (let i = 0; i < 6; i++) {
        const nd = rot90(DIR_VECS[i], axis, dir);
        colors[dirIndexOf(nd)] = cubie.colors[i];
      }
      const moved: SceneCubie = { x: rp.x, y: rp.y, z: rp.z, colors: colors };
      next[cubieIndexOf(rp.x, rp.y, rp.z)] = moved;
    }
    this.cubies = next;
  }

  /** 导出 54 位贴纸串（与 CubeModel 槽位顺序一致） */
  toFacelets(): string {
    let out = '';
    for (let s = 0; s < 54; s++) {
      const pos = slotPosition(s);
      const dir = FACE_DIR[slotFaceOf(s)];
      const cubie = this.cubies[cubieIndexOf(pos.x, pos.y, pos.z)];
      out += cubie.colors[dirIndexOf(dir)];
    }
    return out;
  }
}
