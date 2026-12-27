/**
 * Cube3DView — Canvas 伪 3D 魔方渲染组件（F3 分步引导）
 *
 * 正交投影 + 画家算法（稳定深度排序）：26 个小块各绘制完整收缩六面体（D1），
 * 塑料壁面按法向明暗着色（D2/D6）+ 共享模板圆角贴纸（D3/D5），
 * 块间缝隙/剪影侧壁/转层切割面由自遮挡统一呈现（D4 排序稳定不帧间翻转）；
 * 深色剪影底板先于全部面绘制，正对视角缝隙通道透出深色而非画布背景。
 * 视角 yaw/pitch 手势旋转；转动动画：转层 9 块整面随插值角旋转，
 * 结束后离散落位并回调 onMoveDone，父组件随后更新 facelets（与动画末帧一致，无缝切换）。
 */
import { CUBE_FACE_COLORS } from '../common/CubeConstants';
import { Coord } from '../cube/CubeModel';
import { Cube3DScene, CubeMoveInfo, SceneCubie, moveInfoOf, isLegalMove, rotateAny, DIR_VECS } from '../cube/Cube3DScene';
import {
  boxFacesOf, roundedRectPath, stableDepthCompare, convexHull2D,
  CUBIE_SCALE, STICKER_INSET, STICKER_RADIUS_RATIO, CORNER_SEGMENTS,
  GeoFace, SortableFace
} from '../cube/Cube3DGeometry';

/** 父组件通过 controller 触发动画/复位 */
export class Cube3DController {
  requestMove: (move: string, durationMs: number) => void = (m: string, d: number) => {};
  isBusy: () => boolean = (): boolean => false;
  resetView: () => void = () => {};
}

interface DrawFace extends SortableFace {
  xs: number[];
  ys: number[];
  color: string;
  bright: number;
  /** 圆角贴纸折线屏幕坐标（D3）；空数组 = 无贴纸（纯塑料面） */
  pathXs: number[];
  pathYs: number[];
  /** 中心贴纸朝向标记（图案魔方）；空数组 = 无标记，长度 3 = 三角形 */
  markerXs: number[];
  markerYs: number[];
}

/** 中心贴纸朝向标记的屏幕坐标结果 */
interface MarkerResult {
  xs: number[];
  ys: number[];
}

interface Rgb {
  r: number;
  g: number;
  b: number;
}

const PLASTIC_COLOR: string = '#1A1A22';
const DEFAULT_YAW: number = -0.62;
const DEFAULT_PITCH: number = 0.46;
const LIGHT_DIR: Coord = { x: -0.35, y: 0.55, z: 0.76 };

/** 图案魔方：各面贴纸平面的右手 (u,v) 基（u×v = 外法向），用于中心朝向标记的平面定位 */
const FACE_U: Record<string, Coord> = {
  'U': { x: 1, y: 0, z: 0 },
  'D': { x: 1, y: 0, z: 0 },
  'R': { x: 0, y: 1, z: 0 },
  'L': { x: 0, y: 0, z: 1 },
  'F': { x: 1, y: 0, z: 0 },
  'B': { x: 0, y: 1, z: 0 }
};

const FACE_V: Record<string, Coord> = {
  'U': { x: 0, y: 0, z: -1 },
  'D': { x: 0, y: 0, z: 1 },
  'R': { x: 0, y: 0, z: 1 },
  'L': { x: 0, y: 1, z: 0 },
  'F': { x: 0, y: 1, z: 0 },
  'B': { x: 1, y: 0, z: 0 }
};

/** 中心朝向标记模板（(u,v) 平面坐标的箭头三角形；圆角贴纸折线半宽 STICKER_HALF≈0.376，模板 ≤0.28 不出界） */
const MARKER_TEMPLATE: number[][] = [[0, 0.28], [-0.16, -0.12], [0.16, -0.12]];

/** 圆角贴纸半宽（面局部 (u,v) 单位；= 0.5·CUBIE_SCALE·STICKER_INSET，夹具断言标记 ⊆ 圆角贴纸） */
const STICKER_HALF: number = 0.5 * CUBIE_SCALE * STICKER_INSET;
/** 圆角贴纸折线（面局部 (u,v)；D3/D5——由 VisualTunables 派生，模块加载时一次生成，全部贴纸共用） */
const STICKER_PATH: number[][] = roundedRectPath(STICKER_HALF, STICKER_RADIUS_RATIO * STICKER_HALF, CORNER_SEGMENTS);

function hexToRgb(hex: string): Rgb {
  const r = parseInt(hex.substring(1, 3), 16);
  const g = parseInt(hex.substring(3, 5), 16);
  const b = parseInt(hex.substring(5, 7), 16);
  const c: Rgb = { r: r, g: g, b: b };
  return c;
}

/** 任意十六进制基色按亮度系数着色（贴纸色与塑料壁面共用） */
function shadeHex(hex: string, brightness: number): string {
  const base: Rgb = hexToRgb(hex);
  const r = Math.min(255, Math.round(base.r * brightness));
  const g = Math.min(255, Math.round(base.g * brightness));
  const b = Math.min(255, Math.round(base.b * brightness));
  return `rgb(${r},${g},${b})`;
}

function shade(letter: string, brightness: number): string {
  const hex = CUBE_FACE_COLORS[letter];
  return shadeHex(hex !== undefined ? hex : '#888888', brightness);
}

@Component
export struct Cube3DView {
  @Prop @Watch('onFaceletsChanged') facelets: string = '';
  @Prop @Watch('onCenterOrientChanged') centerOrient: string = '000000';
  controller: Cube3DController = new Cube3DController();
  onMoveDone: () => void = () => {};
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private scene: Cube3DScene = new Cube3DScene('');
  private yaw: number = DEFAULT_YAW;
  private pitch: number = DEFAULT_PITCH;
  private zoom: number = 1;
  private baseYaw: number = DEFAULT_YAW;
  private basePitch: number = DEFAULT_PITCH;
  private baseZoom: number = 1;
  private animInfo: CubeMoveInfo | undefined = undefined;
  private animProgress: number = 0;
  private animDuration: number = 700;
  private animTimer: number = -1;
  private pendingMove: string = '';
  private pendingRebuild: boolean = false;
  private canvasReady: boolean = false;
  private canvasW: number = 0;
  private canvasH: number = 0;

  aboutToAppear(): void {
    this.rebuildScene();
    this.controller.requestMove = (move: string, durationMs: number): void => {
      this.startMove(move, durationMs);
    };
    this.controller.isBusy = (): boolean => this.animTimer >= 0;
    this.controller.resetView = (): void => {
      this.yaw = DEFAULT_YAW;
      this.pitch = DEFAULT_PITCH;
      this.zoom = 1;
      this.redraw();
    };
  }

  aboutToDisappear(): void {
    this.stopAnim();
  }

  private onFaceletsChanged(): void {
    if (this.animTimer >= 0) {
      this.pendingRebuild = true;
      return;
    }
    this.rebuildScene();
    this.redraw();
  }

  private onCenterOrientChanged(): void {
    if (this.animTimer >= 0) {
      this.pendingRebuild = true;
      return;
    }
    this.rebuildScene();
    this.redraw();
  }

  private rebuildScene(): void {
    if (this.facelets.length === 54) {
      this.scene = new Cube3DScene(this.facelets, this.centerOrient);
    }
  }

  private startMove(move: string, durationMs: number): void {
    if (this.animTimer >= 0) {
      return;
    }
    if (!isLegalMove(move)) {
      this.onMoveDone();
      return;
    }
    this.animInfo = moveInfoOf(move);
    this.animProgress = 0;
    this.animDuration = Math.max(80, durationMs);
    this.pendingMove = move;
    this.animTimer = setInterval(() => {
      this.animTick();
    }, 16);
  }

  private animTick(): void {
    this.animProgress += 16 / this.animDuration;
    if (this.animProgress >= 1) {
      this.stopAnim();
      this.scene.applyMove(this.pendingMove);
      this.animInfo = undefined;
      if (this.pendingRebuild) {
        this.pendingRebuild = false;
        this.rebuildScene();
      }
      this.redraw();
      this.onMoveDone();
      return;
    }
    this.redraw();
  }

  private stopAnim(): void {
    if (this.animTimer >= 0) {
      clearInterval(this.animTimer);
      this.animTimer = -1;
    }
  }

  /** 世界坐标 → 视图坐标（先绕 y 偏航，再绕 x 俯仰） */
  private toView(p: Coord): Coord {
    const afterYaw = rotateAny(p, 'y', this.yaw);
    const afterPitch = rotateAny(afterYaw, 'x', this.pitch);
    return afterPitch;
  }

  private brightnessOf(n: Coord): number {
    const len = Math.sqrt(LIGHT_DIR.x * LIGHT_DIR.x + LIGHT_DIR.y * LIGHT_DIR.y + LIGHT_DIR.z * LIGHT_DIR.z);
    const dot = (n.x * LIGHT_DIR.x + n.y * LIGHT_DIR.y + n.z * LIGHT_DIR.z) / len;
    return 0.58 + 0.42 * Math.max(0, dot);
  }

  private redraw(): void {
    if (!this.canvasReady) {
      return;
    }
    const ctx = this.canvasCtx;
    ctx.clearRect(0, 0, this.canvasW, this.canvasH);
    const faces: DrawFace[] = [];
    const hullPts: number[][] = [];
    let angle = 0;
    let axis = 'x';
    let layerVal = 0;
    if (this.animInfo !== undefined && this.animTimer >= 0) {
      const e = this.animProgress * this.animProgress * (3 - 2 * this.animProgress);
      angle = this.animInfo.animQuarters * this.animInfo.cwSign * (Math.PI / 2) * e;
      axis = this.animInfo.axis;
      layerVal = this.animInfo.layerVal;
    }
    const scale = Math.min(this.canvasW, this.canvasH) / 4.7 * this.zoom;
    const cx = this.canvasW / 2;
    const cy = this.canvasH / 2;
    const cubieHalf: number = 0.5 * CUBIE_SCALE;
    let seq = 0;
    for (const cubie of this.scene.cubies) {
      if (cubie.x === 0 && cubie.y === 0 && cubie.z === 0) {
        continue;
      }
      const onMovingLayer = this.animInfo !== undefined && (
        (axis === 'x' && cubie.x === layerVal) ||
        (axis === 'y' && cubie.y === layerVal) ||
        (axis === 'z' && cubie.z === layerVal));
      // 完整收缩六面体（D1）：全部 6 面进入画家算法，块间缝隙/剪影侧壁/转层切割面由自遮挡统一呈现
      const geoFaces: GeoFace[] = boxFacesOf({ x: cubie.x, y: cubie.y, z: cubie.z }, cubieHalf);
      for (let d = 0; d < 6; d++) {
        const gf: GeoFace = geoFaces[d];
        const color: string = cubie.colors[d];
        let wn: Coord = gf.normal;
        let wu: Coord = gf.basisU;
        let wv: Coord = gf.basisV;
        let wc: Coord = gf.center;
        let corners: Coord[] = gf.corners;
        if (onMovingLayer) {
          // 转层动画：小块整面（角点/法向/基/中心）随层插值旋转（现有 rotateAny 通道）
          wn = rotateAny(wn, axis, angle);
          wu = rotateAny(wu, axis, angle);
          wv = rotateAny(wv, axis, angle);
          wc = rotateAny(wc, axis, angle);
          const rotated: Coord[] = [];
          for (let i = 0; i < corners.length; i++) {
            rotated.push(rotateAny(corners[i], axis, angle));
          }
          corners = rotated;
        }
        const vn: Coord = this.toView(wn);
        if (vn.z <= 0.001) {
          continue;
        }
        const xs: number[] = [];
        const ys: number[] = [];
        let depth = 0;
        for (let i = 0; i < 4; i++) {
          const vc: Coord = this.toView(corners[i]);
          xs.push(cx + vc.x * scale);
          ys.push(cy - vc.y * scale);
          depth += vc.z;
          hullPts.push([xs[xs.length - 1], ys[ys.length - 1]]);
        }
        // 圆角贴纸折线（D3）：面局部 (u,v) 折线逐点随面基投影（正交仿射下与先投影后内缩等价）
        const pathXs: number[] = [];
        const pathYs: number[] = [];
        if (color !== '') {
          for (let i = 0; i < STICKER_PATH.length; i++) {
            const su: number = STICKER_PATH[i][0];
            const sv: number = STICKER_PATH[i][1];
            const wp: Coord = {
              x: wc.x + wu.x * su + wv.x * sv,
              y: wc.y + wu.y * su + wv.y * sv,
              z: wc.z + wu.z * su + wv.z * sv
            };
            const vp: Coord = this.toView(wp);
            pathXs.push(cx + vp.x * scale);
            pathYs.push(cy - vp.y * scale);
          }
        }
        const marker: MarkerResult = this.centerMarkerOf(cubie, DIR_VECS[d], wc, onMovingLayer, axis, angle, cx, cy, scale);
        const face: DrawFace = {
          xs: xs,
          ys: ys,
          depth: depth / 4,
          seq: seq,
          color: color,
          bright: this.brightnessOf(vn),
          pathXs: pathXs,
          pathYs: pathYs,
          markerXs: marker.xs,
          markerYs: marker.ys
        };
        faces.push(face);
        seq++;
      }
    }
    // 稳定深度排序（D4）：主键面平均视深 + 次键生成序号，同几何同序，近共面不帧间翻转
    faces.sort((a: DrawFace, b: DrawFace): number => stableDepthCompare(a, b));
    // 深色剪影底板（D1 缺陷修正）：先于全部面绘制，正对视角缝隙通道透出深色塑料而非画布背景
    this.fillBackdrop(hullPts);
    for (const f of faces) {
      this.drawFace(f);
      if (f.markerXs.length === 3) {
        this.drawMarker(f);
      }
    }
    if (this.animInfo !== undefined && this.animTimer >= 0) {
      this.drawTurnArrow(this.animInfo, scale, cx, cy);
    }
  }

  /** 转层动画期间，在转动面上叠加方向弧线箭头（PRD F3：配箭头指示方向） */
  private drawTurnArrow(info: CubeMoveInfo, scale: number, cx: number, cy: number): void {
    const normal: Coord = { x: 0, y: 0, z: 0 };
    if (info.axis === 'x') {
      normal.x = info.layerVal;
    } else if (info.axis === 'y') {
      normal.y = info.layerVal;
    } else {
      normal.z = info.layerVal;
    }
    const vn = this.toView(normal);
    if (vn.z <= 0.05) {
      return;
    }
    const center: Coord = { x: normal.x * 1.5, y: normal.y * 1.5, z: normal.z * 1.5 };
    const u = this.tangent1Of(normal);
    const v = this.tangent2Of(normal);
    const totalAngle = info.animQuarters * info.cwSign * (Math.PI / 2);
    const dir = totalAngle > 0 ? 1 : -1;
    // 试探点：沿旋转实际起始方向转 45°，投影到 (u,v) 基判断扫动方向
    const probe: Coord = { x: center.x + u.x, y: center.y + u.y, z: center.z + u.z };
    const rp = rotateAny(probe, info.axis, dir * Math.PI / 4);
    const dx = (rp.x - center.x) * u.x + (rp.y - center.y) * u.y + (rp.z - center.z) * u.z;
    const dy = (rp.x - center.x) * v.x + (rp.y - center.y) * v.y + (rp.z - center.z) * v.z;
    const sweep = Math.atan2(dy, dx) >= 0 ? 1 : -1;
    const radius = 1.1;
    const span = 2.1;
    const segs = 20;
    const ctx = this.canvasCtx;
    const xs: number[] = [];
    const ys: number[] = [];
    const phi0 = 0 - sweep * span / 2;
    for (let i = 0; i <= segs; i++) {
      const phi = phi0 + sweep * span * i / segs;
      const co = Math.cos(phi);
      const si = Math.sin(phi);
      const p: Coord = {
        x: center.x + radius * (co * u.x + si * v.x),
        y: center.y + radius * (co * u.y + si * v.y),
        z: center.z + radius * (co * u.z + si * v.z)
      };
      const vc = this.toView(p);
      xs.push(cx + vc.x * scale);
      ys.push(cy - vc.y * scale);
    }
    ctx.strokeStyle = '#E63D5AFE';
    ctx.lineWidth = 4;
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(xs[0], ys[0]);
    for (let i = 1; i <= segs; i++) {
      ctx.lineTo(xs[i], ys[i]);
    }
    ctx.stroke();
    // 箭头头部（沿末端切线的三角形）
    let tx = xs[segs] - xs[segs - 1];
    let ty = ys[segs] - ys[segs - 1];
    const len = Math.sqrt(tx * tx + ty * ty);
    if (len < 0.01) {
      return;
    }
    tx /= len;
    ty /= len;
    const headLen = 16;
    const wing = 7;
    const tipX = xs[segs];
    const tipY = ys[segs];
    const baseX = tipX - tx * headLen;
    const baseY = tipY - ty * headLen;
    ctx.fillStyle = '#E63D5AFE';
    ctx.beginPath();
    ctx.moveTo(tipX, tipY);
    ctx.lineTo(baseX - ty * wing, baseY + tx * wing);
    ctx.lineTo(baseX + ty * wing, baseY - tx * wing);
    ctx.closePath();
    ctx.fill();
  }

  private tangent1Of(dir: Coord): Coord {
    if (dir.x !== 0) {
      return { x: 0, y: 1, z: 0 };
    }
    return { x: 1, y: 0, z: 0 };
  }

  private tangent2Of(dir: Coord): Coord {
    if (dir.z !== 0) {
      return { x: 0, y: 1, z: 0 };
    }
    return { x: 0, y: 0, z: 1 };
  }

  /** 单面绘制（D2/D3/D6）：明暗塑料壁面打底 + 同面明暗圆角贴纸（无贴纸则纯塑料面） */
  private drawFace(f: DrawFace): void {
    const ctx = this.canvasCtx;
    ctx.fillStyle = shadeHex(PLASTIC_COLOR, f.bright);
    this.fillPoly(f.xs, f.ys);
    if (f.pathXs.length > 0) {
      ctx.fillStyle = shade(f.color, f.bright);
      this.fillPoly(f.pathXs, f.pathYs);
    }
  }

  /** 深色剪影底板：全部可见面角点的 2D 凸包，先于任何面绘制（底层衬板，永不遮挡面） */
  private fillBackdrop(pts: number[][]): void {
    if (pts.length < 3) {
      return;
    }
    const hull: number[][] = convexHull2D(pts);
    const ctx = this.canvasCtx;
    ctx.fillStyle = PLASTIC_COLOR;
    ctx.beginPath();
    ctx.moveTo(hull[0][0], hull[0][1]);
    for (let i = 1; i < hull.length; i++) {
      ctx.lineTo(hull[i][0], hull[i][1]);
    }
    ctx.closePath();
    ctx.fill();
  }

  private fillPoly(xs: number[], ys: number[]): void {
    const ctx = this.canvasCtx;
    ctx.beginPath();
    ctx.moveTo(xs[0], ys[0]);
    for (let i = 1; i < xs.length; i++) {
      ctx.lineTo(xs[i], ys[i]);
    }
    ctx.closePath();
    ctx.fill();
  }

  /**
   * 图案魔方：中心贴纸朝向标记定位。
   * 中心贴纸 = 恰好一个非零坐标且绘制朝向与该坐标同向的小块面；
   * 中心块位于转轴上（wc 不随层转动），标记为贴纸平面内按 digit×90° 顺时针
   * （从面外看）旋转的模板三角形；转层动画期间偏移随层插值旋转，落位离散更新。
   */
  private centerMarkerOf(cubie: SceneCubie, dir: Coord, wc: Coord, onMovingLayer: boolean,
    axis: string, angle: number, cx: number, cy: number, scale: number): MarkerResult {
    const res: MarkerResult = { xs: [], ys: [] };
    const nonZero = (cubie.x !== 0 ? 1 : 0) + (cubie.y !== 0 ? 1 : 0) + (cubie.z !== 0 ? 1 : 0);
    if (nonZero !== 1) {
      return res;
    }
    const aligned = (dir.x !== 0 && dir.x === cubie.x) ||
      (dir.y !== 0 && dir.y === cubie.y) ||
      (dir.z !== 0 && dir.z === cubie.z);
    if (!aligned) {
      return res;
    }
    const faceLetter = this.faceLetterOf(dir);
    const digit = this.scene.centerOrientOf(faceLetter);
    if (digit <= 0) {
      return res;
    }
    const theta = digit * Math.PI / 2;
    const co = Math.cos(theta);
    const si = Math.sin(theta);
    const u = FACE_U[faceLetter];
    const v = FACE_V[faceLetter];
    for (let mi = 0; mi < MARKER_TEMPLATE.length; mi++) {
      const a = MARKER_TEMPLATE[mi][0];
      const b = MARKER_TEMPLATE[mi][1];
      // (u,v) 右手基内顺时针旋转 θ：(a,b) → (a·cosθ + b·sinθ, -a·sinθ + b·cosθ)
      const ra = a * co + b * si;
      const rb = -a * si + b * co;
      let off: Coord = {
        x: ra * u.x + rb * v.x,
        y: ra * u.y + rb * v.y,
        z: ra * u.z + rb * v.z
      };
      if (onMovingLayer) {
        off = rotateAny(off, axis, angle);
      }
      const mp: Coord = { x: wc.x + off.x, y: wc.y + off.y, z: wc.z + off.z };
      const vm = this.toView(mp);
      res.xs.push(cx + vm.x * scale);
      res.ys.push(cy - vm.y * scale);
    }
    return res;
  }

  private faceLetterOf(dir: Coord): string {
    if (dir.x === 1) {
      return 'R';
    }
    if (dir.x === -1) {
      return 'L';
    }
    if (dir.y === 1) {
      return 'U';
    }
    if (dir.y === -1) {
      return 'D';
    }
    if (dir.z === 1) {
      return 'F';
    }
    return 'B';
  }

  /** 图案魔方中心贴纸标记：半透明深色三角形，指示中心参考方向的旋转量 */
  private drawMarker(f: DrawFace): void {
    const ctx = this.canvasCtx;
    ctx.fillStyle = 'rgba(20,20,30,0.55)';
    ctx.beginPath();
    ctx.moveTo(f.markerXs[0], f.markerYs[0]);
    ctx.lineTo(f.markerXs[1], f.markerYs[1]);
    ctx.lineTo(f.markerXs[2], f.markerYs[2]);
    ctx.closePath();
    ctx.fill();
  }

  build() {
    Canvas(this.canvasCtx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.canvasW = this.canvasCtx.width;
        this.canvasH = this.canvasCtx.height;
        this.canvasReady = true;
        this.redraw();
      })
      .gesture(GestureGroup(GestureMode.Exclusive,
        PinchGesture({ fingers: 2 })
          .onActionStart(() => {
            this.baseZoom = this.zoom;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.zoom = Math.min(1.8, Math.max(0.6, this.baseZoom * event.scale));
            this.redraw();
          }),
        PanGesture({ fingers: 1 })
          .onActionStart(() => {
            this.baseYaw = this.yaw;
            this.basePitch = this.pitch;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.yaw = this.baseYaw + event.offsetX * 0.01;
            this.pitch = Math.min(1.2, Math.max(-1.2, this.basePitch + event.offsetY * 0.01));
            this.redraw();
          }),
        TapGesture({ count: 2 })
          .onAction(() => {
            this.controller.resetView();
          })
      ))
  }
}
