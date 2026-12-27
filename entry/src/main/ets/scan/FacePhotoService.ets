/**
 * FacePhotoService — 拍摄/相册照片 → 解码缩放 → 3×3 取色分类
 *
 * 统一走 fd 通道（fileIo.openSync → createImageSource(fd)），兼容应用沙箱
 * file:// 与相册 file://media/ 两种 URI；每步显式判空给出友好错误，
 * 资源清理失败仅记日志，不掩盖真实异常。
 */
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Rgb, sampleCellsBgra, classifyCells, exposureHint } from './FaceColorAnalyzer';

export interface FaceScanOutcome {
  cells: string[];
  hint: string;
}

const DECODE_SIZE = 480;
const SCAN_DOMAIN = 0xC0AC;
const SCAN_TAG = 'CubeScan';

export async function analyzePhotoUri(uri: string): Promise<FaceScanOutcome> {
  hilog.info(SCAN_DOMAIN, SCAN_TAG, 'analyzePhotoUri: %{public}s', uri);
  const file: fileIo.File | undefined = openPhoto(uri);
  try {
    const src = createSource(file.fd);
    try {
      const pm = await createPixelMap(src);
      try {
        const info = getImageInfo(pm);
        const w = info.size.width;
        const h = info.size.height;
        const area: image.PositionArea = {
          pixels: new ArrayBuffer(w * h * 4),
          offset: 0,
          stride: w * 4,
          region: { x: 0, y: 0, size: { width: w, height: h } }
        };
        await pm.readPixels(area);
        const rgbCells: Rgb[] = sampleCellsBgra(area.pixels, w, h);
        hilog.info(SCAN_DOMAIN, SCAN_TAG, 'analyze ok, cells sampled');
        return { cells: classifyCells(rgbCells), hint: exposureHint(rgbCells) };
      } finally {
        try {
          await pm.release();
        } catch (e) {
          hilog.warn(SCAN_DOMAIN, SCAN_TAG, 'pixelmap release failed');
        }
      }
    } finally {
      try {
        await src.release();
      } catch (e) {
        hilog.warn(SCAN_DOMAIN, SCAN_TAG, 'source release failed');
      }
    }
  } finally {
    try {
      fileIo.closeSync(file);
    } catch (e) {
      hilog.warn(SCAN_DOMAIN, SCAN_TAG, 'file close failed');
    }
  }
}

function openPhoto(uri: string): fileIo.File {
  try {
    const f: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    return f;
  } catch (e) {
    const err = e as BusinessError;
    hilog.error(SCAN_DOMAIN, SCAN_TAG, 'openSync failed: %{public}s', err.message);
    throw new Error('无法读取照片文件，请重拍或从相册选择');
  }
}

function createSource(fd: number): image.ImageSource {
  let src: image.ImageSource | undefined = undefined;
  try {
    src = image.createImageSource(fd);
  } catch (e) {
    const err = e as BusinessError;
    hilog.error(SCAN_DOMAIN, SCAN_TAG, 'createImageSource failed: %{public}s', err.message);
  }
  if (src === undefined) {
    throw new Error('无法解析照片，请重拍或从相册选择');
  }
  return src;
}

async function createPixelMap(src: image.ImageSource): Promise<image.PixelMap> {
  let pm: image.PixelMap | undefined = undefined;
  try {
    pm = await src.createPixelMap({
      desiredSize: { width: DECODE_SIZE, height: DECODE_SIZE }
    });
  } catch (e) {
    const err = e as BusinessError;
    hilog.error(SCAN_DOMAIN, SCAN_TAG, 'createPixelMap failed: %{public}s', err.message);
  }
  if (pm === undefined) {
    throw new Error('照片解码失败，请重拍或从相册选择');
  }
  return pm;
}

function getImageInfo(pm: image.PixelMap): image.ImageInfo {
  try {
    const info: image.ImageInfo = pm.getImageInfoSync();
    return info;
  } catch (e) {
    const err = e as BusinessError;
    hilog.error(SCAN_DOMAIN, SCAN_TAG, 'getImageInfoSync failed: %{public}s', err.message);
    throw new Error('读取照片信息失败，请重试');
  }
}
