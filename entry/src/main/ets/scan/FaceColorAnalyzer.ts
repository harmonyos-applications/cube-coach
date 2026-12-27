/**
 * FaceColorAnalyzer — 照片取色与六色分类（纯逻辑，无 UI/SDK 依赖）
 * 像素缓冲格式：BGRA_8888（对应 PixelMap.readPixels 的输出格式）
 */

export interface Rgb {
  r: number;
  g: number;
  b: number;
}

export interface Hsv {
  h: number;
  s: number;
  v: number;
}

/** 拍摄/录入顺序，与 CubeModel 的 facelet 布局一致：U R F D L B */
export const FACE_SCAN_ORDER: string[] = ['U', 'R', 'F', 'D', 'L', 'B'];

/** 色相锚点（度）：红/橙/黄/绿/蓝 */
const HUE_ANCHORS: { hue: number; face: string }[] = [
  { hue: 5, face: 'R' },
  { hue: 28, face: 'L' },
  { hue: 55, face: 'D' },
  { hue: 120, face: 'F' },
  { hue: 220, face: 'B' }
];

const WHITE_S_MAX = 0.18;
const WHITE_V_MIN = 0.2;

/** 色相环上的最短角距离 */
export function hueDistance(a: number, b: number): number {
  const d = Math.abs(a - b) % 360;
  return d > 180 ? 360 - d : d;
}

export function rgbToHsv(r: number, g: number, b: number): Hsv {
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const v = max / 255;
  const s = max <= 0 ? 0 : (max - min) / max;
  let h = 0;
  if (max > min) {
    if (max === r) {
      h = 60 * (((g - b) / (max - min)) % 6);
    } else if (max === g) {
      h = 60 * (((b - r) / (max - min)) + 2);
    } else {
      h = 60 * (((r - g) / (max - min)) + 4);
    }
    if (h < 0) {
      h += 360;
    }
  }
  return { h: h, s: s, v: v };
}

/** 单个色块 → 面字母（U 白 / R 红 / F 绿 / D 黄 / L 橙 / B 蓝） */
export function classifyFacelet(c: Rgb): string {
  if (c.r <= 0 && c.g <= 0 && c.b <= 0) {
    return 'U';
  }
  const hsv = rgbToHsv(c.r, c.g, c.b);
  if (hsv.s < WHITE_S_MAX && hsv.v > WHITE_V_MIN) {
    return 'U';
  }
  let best = 'R';
  let bestD = 999;
  for (let i = 0; i < HUE_ANCHORS.length; i++) {
    const d = hueDistance(hsv.h, HUE_ANCHORS[i].hue);
    if (d < bestD) {
      bestD = d;
      best = HUE_ANCHORS[i].face;
    }
  }
  return best;
}

export function classifyCells(cells: Rgb[]): string[] {
  const out: string[] = [];
  for (let i = 0; i < cells.length; i++) {
    out.push(classifyFacelet(cells[i]));
  }
  return out;
}

/**
 * 从整幅 BGRA 缓冲中采样中央 80% 正方形区域的 3×3 色块。
 * 每个色块取其中心 50%×50% 区域的 RGB 均值，避免边缘与反光干扰。
 */
export function sampleCellsBgra(buf: ArrayBuffer, width: number, height: number): Rgb[] {
  const bytes = new Uint8Array(buf);
  const side = Math.floor(Math.min(width, height) * 0.8);
  const x0 = (width - side) >> 1;
  const y0 = (height - side) >> 1;
  const cell = side / 3;
  const sampleSize = Math.max(1, Math.floor(cell * 0.5));
  const out: Rgb[] = [];
  for (let i = 0; i < 3; i++) {
    for (let j = 0; j < 3; j++) {
      const sx = Math.floor(x0 + j * cell + cell * 0.25);
      const sy = Math.floor(y0 + i * cell + cell * 0.25);
      let r = 0;
      let g = 0;
      let b = 0;
      let n = 0;
      for (let y = sy; y < sy + sampleSize; y++) {
        for (let x = sx; x < sx + sampleSize; x++) {
          if (x < 0 || x >= width || y < 0 || y >= height) {
            continue;
          }
          const idx = (y * width + x) * 4;
          b += bytes[idx];
          g += bytes[idx + 1];
          r += bytes[idx + 2];
          n++;
        }
      }
      if (n === 0) {
        n = 1;
      }
      out.push({ r: Math.round(r / n), g: Math.round(g / n), b: Math.round(b / n) });
    }
  }
  return out;
}

/** 曝光检测：过暗/过曝提示，正常返回空串 */
export function exposureHint(cells: Rgb[]): string {
  if (cells.length === 0) {
    return '';
  }
  let sv = 0;
  let ss = 0;
  for (let i = 0; i < cells.length; i++) {
    const c = cells[i];
    const max = Math.max(c.r, c.g, c.b);
    const min = Math.min(c.r, c.g, c.b);
    sv += max / 255;
    ss += max > 0 ? (max - min) / max : 0;
  }
  const v = sv / cells.length;
  const s = ss / cells.length;
  if (v < 0.15) {
    return '照片太暗，请在明亮处重拍';
  }
  if (v > 0.96 && s < 0.08) {
    return '照片可能过曝，请调整角度或距离重拍';
  }
  return '';
}

/** 六面结果（按 FACE_SCAN_ORDER 顺序，每面 9 字母）→ 54 位 facelets */
export function buildFacelets(byFace: string[]): string {
  let out = '';
  for (let i = 0; i < FACE_SCAN_ORDER.length; i++) {
    out += byFace[i];
  }
  return out;
}
