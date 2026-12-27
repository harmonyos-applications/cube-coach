/**
 * AppStore — 轻量全局状态（训练成绩、设置），基于 AppStorage（V1）
 */
import { TrainRecord } from './CubeConstants';

const KEY_RECORDS = 'cubeTrainRecords';
const KEY_TOTAL_SOLVES = 'cubeTotalSolves';
const KEY_BEST_MS = 'cubeBestMs';
const KEY_SOUND = 'cubeSoundOn';
const KEY_PICTURE_MODE = 'cubePictureMode';

export class AppStore {
  static init(): void {
    if (!AppStorage.has(KEY_RECORDS)) {
      AppStorage.setOrCreate<TrainRecord[]>(KEY_RECORDS, []);
    }
    if (!AppStorage.has(KEY_TOTAL_SOLVES)) {
      AppStorage.setOrCreate<number>(KEY_TOTAL_SOLVES, 0);
    }
    if (!AppStorage.has(KEY_BEST_MS)) {
      AppStore.setBest(0);
    }
    if (!AppStorage.has(KEY_SOUND)) {
      AppStorage.setOrCreate<boolean>(KEY_SOUND, true);
    }
    if (!AppStorage.has(KEY_PICTURE_MODE)) {
      AppStorage.setOrCreate<boolean>(KEY_PICTURE_MODE, false);
    }
  }

  static records(): TrainRecord[] {
    return AppStorage.get<TrainRecord[]>(KEY_RECORDS) ?? [];
  }

  static addRecord(rec: TrainRecord): void {
    const list = AppStore.records();
    list.unshift(rec);
    if (list.length > 50) {
      list.splice(50, list.length - 50);
    }
    AppStorage.setOrCreate<TrainRecord[]>(KEY_RECORDS, list);
    AppStorage.setOrCreate<number>(KEY_TOTAL_SOLVES, AppStore.totalSolves() + 1);
    if (AppStore.bestMs() === 0 || rec.ms < AppStore.bestMs()) {
      AppStore.setBest(rec.ms);
    }
  }

  static totalSolves(): number {
    return AppStorage.get<number>(KEY_TOTAL_SOLVES) ?? 0;
  }

  static bestMs(): number {
    return AppStorage.get<number>(KEY_BEST_MS) ?? 0;
  }

  private static setBest(ms: number): void {
    AppStorage.setOrCreate<number>(KEY_BEST_MS, ms);
  }

  static soundOn(): boolean {
    return AppStorage.get<boolean>(KEY_SOUND) ?? true;
  }

  static setSoundOn(on: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_SOUND, on);
  }

  /** 图案魔方模式（中心朝向录入/归正）；默认关闭，标准模式零变化 */
  static pictureMode(): boolean {
    return AppStorage.get<boolean>(KEY_PICTURE_MODE) ?? false;
  }

  static setPictureMode(on: boolean): void {
    AppStorage.setOrCreate<boolean>(KEY_PICTURE_MODE, on);
  }
}
