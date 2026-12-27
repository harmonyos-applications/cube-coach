/**
 * Cube3DGeometry — 3D 渲染几何纯逻辑（块体立体感增强 cube-3d-realism）
 *
 * 零 UI/SDK 依赖，可被离线夹具（Node --experimental-strip-types）直接导入验证：
 *   - boxFacesOf：完整收缩六面体面生成（D1：块间缝隙/剪影侧壁/转层切割面统一来源）
 *   - roundedRectPath：圆角矩形闭合折线（D3：圆角贴纸路径）
 *   - stableDepthCompare：深度主键 + 序号次键的稳定全序（D4：帧间确定性防闪烁）
 *   - convexHull2D：二维凸包（正对视角缝隙贯穿通道的深色剪影底板，T006 修复）
 *   - VisualTunables 常量集（D5：视觉参数集中管理，微调仅改常量）
 * 离线断言见 cubetest/test-geometry.ts 与 test-geometry2.ts（T001/T003 硬门禁）。
 */
import type { Coord } from './CubeModel';

/** 小块边长收缩比（1.0=无缝隙；缝隙宽=(1-比)×投影scale，夹具断言 2~8px@参考scale） */
export const CUBIE_SCALE: number = 0.94;
/** 贴纸内缩比（沿用现状 0.8） */
export const STICKER_INSET: number = 0.80;
/** 圆角半径 ÷ 贴纸半宽（夹具断言 0.10~0.30 且标记模板不出圆角界） */
export const STICKER_RADIUS_RATIO: number = 0.18;
/** 每角折线段数（夹具断言 ≥3 且径向偏差 <5%） */
export const CORNER_SEGMENTS: number = 4;

/** 6 个朝向向量（索引 0..5）：+x -x +y -y +z -z——与 Cube3DScene.DIR_VECS 同序（贴色索引映射契约，夹具断言一致） */
export const GEO_DIR_VECS: Coord[] = [
  { x: 1, y: 0, z: 0 },
  { x: -1, y: 0, z: 0 },
  { x: 0, y: 1, z: 0 },
  { x: 0, y: -1, z: 0 },
  { x: 0, y: 0, z: 1 },
  { x: 0, y: 0, z: -1 }
];

/** 世界空间几何面（收缩六面体的一个面） */
export interface GeoFace {
  /** 面四角点（世界坐标，从面外看逆时针序） */
  corners: Coord[];
  /** 外法向（单位轴向量，= GEO_DIR_VECS[dirIndex]） */
  normal: Coord;
  /** 面局部右手基 u（单位、⊥法向；u×v = 法向）——圆角贴纸折线的 (u,v) 坐标系 */
  basisU: Coord;
  /** 面局部右手基 v */
  basisV: Coord;
  /** 面中心（世界坐标，四角均值） */
  center: Coord;
  /** 朝向索引 0..5（对应 GEO_DIR_VECS / Cube3DScene.DIR_VECS，供贴色映射） */
  dirIndex: number;
}

/** 参与深度排序的面（深度主键 + 生成序号次键，D4） */
export interface SortableFace {
  /** 面平均视深（越小越远，画家算法先画） */
  depth: number;
  /** 生成序号（同深度时的稳定次键） */
  seq: number;
}

/** 稳定深度比较器：主键视深升序、次键生成序号升序（D4：同输入必同序，近共面不帧间翻转） */
export function stableDepthCompare(a: SortableFace, b: SortableFace): number {
  if (a.depth !== b.depth) {
    return a.depth - b.depth;
  }
  return a.seq - b.seq;
}

function crossVec(a: Coord, b: Coord): Coord {
  return { x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x };
}

/**
 * 生成以 center 为中心、边长 2·half 的轴对齐六面体全部 6 个面（D1 完整收缩六面体）。
 * 面序 = GEO_DIR_VECS 序（dirIndex 即贴色索引，与 Cube3DScene.DIR_VECS 一致）；
 * 每面 4 角点从面外看逆时针；basisU×basisV = 外法向（面局部右手 (u,v) 基）；
 * 角点序 (-u-v)(+u-v)(+u+v)(-u+v)（夹具逐项断言）。
 */
export function boxFacesOf(center: Coord, half: number): GeoFace[] {
  const faces: GeoFace[] = [];
  const su: number[] = [-1, 1, 1, -1];
  const sv: number[] = [-1, -1, 1, 1];
  for (let d = 0; d < 6; d++) {
    const n: Coord = GEO_DIR_VECS[d];
    // 取与法向垂直的单位切向作 u（法向为坐标轴，按轴分支选取）
    let u: Coord = { x: 0, y: 0, z: 0 };
    if (n.x !== 0) {
      u = { x: 0, y: 1, z: 0 };
    } else if (n.y !== 0) {
      u = { x: 0, y: 0, z: 1 };
    } else {
      u = { x: 1, y: 0, z: 0 };
    }
    // v = n×u → u×v = n（右手基）
    const v: Coord = crossVec(n, u);
    const faceCenter: Coord = {
      x: center.x + n.x * half,
      y: center.y + n.y * half,
      z: center.z + n.z * half
    };
    const corners: Coord[] = [];
    for (let i = 0; i < 4; i++) {
      corners.push({
        x: faceCenter.x + (u.x * su[i] + v.x * sv[i]) * half,
        y: faceCenter.y + (u.y * su[i] + v.y * sv[i]) * half,
        z: faceCenter.z + (u.z * su[i] + v.z * sv[i]) * half
      });
    }
    const face: GeoFace = {
      corners: corners,
      normal: n,
      basisU: u,
      basisV: v,
      center: faceCenter,
      dirIndex: d
    };
    faces.push(face);
  }
  return faces;
}

/**
 * 圆角矩形闭合折线（面局部 (u,v) 坐标，D3）：[-half,half]² 四角 radius 圆角、
 * 每角 segs 段折线近似，点序逆时针；0<radius<half 时每角含两端点共 segs+1 点、
 * 整圈 4·(segs+1) 点（segs=4 → 20 点，plan.md「整圈 ~20 点」）。
 * radius 收敛到 [0,half]：radius≤0 退化为 4 尖角点；radius=half 时相邻弧共享轴点自动去重
 * （整圈 4·segs 点）。segs 收敛到 ≥1。
 */
export function roundedRectPath(half: number, radius: number, segs: number): number[][] {
  const h: number = Math.abs(half);
  const r: number = Math.min(Math.max(radius, 0), h);
  const s: number = Math.max(1, Math.round(segs));
  if (r <= 1e-9) {
    return [[h, h], [-h, h], [-h, -h], [h, -h]];
  }
  // 四角圆弧中心（TR/TL/BL/BR），角度区间各 90°（逆时针：0°→90°→180°→270°）
  const centers: number[][] = [
    [h - r, h - r], [-(h - r), h - r], [-(h - r), -(h - r)], [h - r, -(h - r)]
  ];
  const step: number = (Math.PI / 2) / s;
  const pts: number[][] = [];
  for (let k = 0; k < 4; k++) {
    const base: number = k * (Math.PI / 2);
    for (let j = 0; j <= s; j++) {
      const ang: number = base + step * j;
      const px: number = centers[k][0] + r * Math.cos(ang);
      const py: number = centers[k][1] + r * Math.sin(ang);
      if (pts.length > 0) {
        const last: number[] = pts[pts.length - 1];
        if (Math.abs(px - last[0]) < 1e-9 && Math.abs(py - last[1]) < 1e-9) {
          continue;
        }
      }
      pts.push([px, py]);
    }
  }
  // 闭环去尾（radius=half 时末点与首点重合）
  if (pts.length > 1) {
    const first: number[] = pts[0];
    const last: number[] = pts[pts.length - 1];
    if (Math.abs(first[0] - last[0]) < 1e-9 && Math.abs(first[1] - last[1]) < 1e-9) {
      pts.pop();
    }
  }
  return pts;
}

function cross2(o: number[], a: number[], b: number[]): number {
  return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
}

/**
 * 二维凸包（monotone chain）：输出逆时针顶点序列，剔除共线中间点。
 * 渲染层用于「深色剪影底板」——全部小块角点投影后的凸包先于所有块体面填充
 * （先画永不遮挡），兜底正对视角时缝隙贯穿通道露底的像素（T006 修复）。
 */
export function convexHull2D(points: number[][]): number[][] {
  const pts: number[][] = points.slice();
  pts.sort((a: number[], b: number[]): number => {
    if (a[0] !== b[0]) {
      return a[0] - b[0];
    }
    return a[1] - b[1];
  });
  const n: number = pts.length;
  if (n < 3) {
    return pts;
  }
  const lower: number[][] = [];
  for (let i = 0; i < n; i++) {
    while (lower.length >= 2 && cross2(lower[lower.length - 2], lower[lower.length - 1], pts[i]) <= 0) {
      lower.pop();
    }
    lower.push(pts[i]);
  }
  const upper: number[][] = [];
  for (let i = n - 1; i >= 0; i--) {
    while (upper.length >= 2 && cross2(upper[upper.length - 2], upper[upper.length - 1], pts[i]) <= 0) {
      upper.pop();
    }
    upper.push(pts[i]);
  }
  lower.pop();
  upper.pop();
  return lower.concat(upper);
}
